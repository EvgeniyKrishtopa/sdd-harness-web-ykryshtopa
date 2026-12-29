// import-graph.mjs -- who imports what in the project, read with the
// project's own `typescript` package (typescript.mjs). None there, or one
// without an API: importGraph() throws, and the caller runs every scenario.

import { existsSync, readFileSync } from 'node:fs';
import { dirname, join, relative, resolve, sep } from 'node:path';
import { globToRegExp, isDir, walk } from './files.mjs';
import { openTypeScript } from './typescript.mjs';

export const CODE_EXT = /\.(?:[cm]?[jt]sx?)$/;

export const packageName = (spec) => spec.match(/^(?:@[^/]+\/)?[^/]+/)?.[0] ?? spec;

// {importers, packageUsers, unresolved}, each a Map to a Set:
//   importers     file -> the files that import it
//   packageUsers  package name -> the files that import it
//   unresolved    file -> its imports that lead to no file: a package, or an
//                 edge the graph is missing
export async function importGraph(projectDir) {
  const ts = await openTypeScript(projectDir);
  try {
    return readGraph(ts, projectDir);
  } finally {
    ts.close();
  }
}

function readGraph(ts, projectDir) {
  const options = compilerOptions(ts, projectDir);
  const resolveModule = ts.resolver(options);
  const graph = { importers: new Map(), packageUsers: new Map(), unresolved: new Map() };
  const add = (map, key, value) => {
    if (!map.has(key)) map.set(key, new Set());
    map.get(key).add(value);
  };
  const files = walk(projectDir);
  for (const file of files.filter((f) => CODE_EXT.test(f))) {
    const { specs, globs, computed } = importsOf(ts, file);
    for (const spec of specs) {
      const target = resolveImport(resolveModule, options, projectDir, spec, file);
      if (target) add(graph.importers, target, file);
      else {
        add(graph.unresolved, file, spec);
        if (!/^[./#]/.test(spec)) add(graph.packageUsers, packageName(spec), file);
      }
    }
    for (const glob of globs) {
      const candidates = candidatesOf(options, projectDir, glob, file).map(globToRegExp);
      if (!candidates.length) add(graph.unresolved, file, `import.meta.glob ${glob}`);
      files.filter((f) => f !== file && candidates.some((re) => re.test(f))).forEach((f) => add(graph.importers, f, file));
    }
    for (const text of computed) add(graph.unresolved, file, `import(${text})`);
  }
  return graph;
}

// The syntax tree, not ts.preProcessFile: that one stops seeing imports after
// an apostrophe or a backtick in JSX text.
function importsOf({ SyntaxKind: Kind, parse }, file) {
  const text = readFileSync(file, 'utf8');
  const specs = new Set();
  const globs = new Set();
  const computed = new Set();
  const is = (node, ...kinds) => kinds.some((kind) => node?.kind === Kind[kind]);
  const isText = (node) => is(node, 'StringLiteral', 'NoSubstitutionTemplateLiteral');
  const isImportMeta = (node) => is(node, 'MetaProperty') && node.keywordToken === Kind.ImportKeyword;

  const readCall = ({ expression: called, arguments: [first] }) => {
    if (is(called, 'ImportKeyword')) {
      if (isText(first)) specs.add(first.text);
      else computed.add(text.slice(first.pos, first.end).trim());
    } else if (is(called, 'Identifier') && called.text === 'require' && isText(first)) specs.add(first.text);
    else if (is(called, 'PropertyAccessExpression') && called.name.text === 'glob' && isImportMeta(called.expression)) {
      const list = is(first, 'ArrayLiteralExpression') ? [...first.elements] : [first];
      list.filter(isText).map((e) => e.text).filter((g) => !g.startsWith('!')).forEach((g) => globs.add(g));
    }
  };
  // new URL('./worker.ts', import.meta.url): a worker or an asset.
  const readNew = ({ expression, arguments: args }) => {
    if (expression.text !== 'URL' || args?.length !== 2 || !isText(args[0])) return;
    if (!is(args[1], 'PropertyAccessExpression') || !isImportMeta(args[1].expression)) return;
    specs.add(/^[./]/.test(args[0].text) ? args[0].text : `./${args[0].text}`);
  };
  const visit = (node) => {
    if (is(node, 'ImportDeclaration', 'ExportDeclaration') && node.moduleSpecifier) specs.add(node.moduleSpecifier.text);
    else if (is(node, 'ExternalModuleReference') && isText(node.expression)) specs.add(node.expression.text);
    else if (is(node, 'ImportType') && isText(node.argument?.literal)) specs.add(node.argument.literal.text);
    else if (is(node, 'CallExpression') && node.arguments.length) readCall(node);
    else if (is(node, 'NewExpression')) readNew(node);
    node.forEachChild(visit);
  };
  visit(parse(file, text));
  return { specs, globs, computed };
}

function compilerOptions(ts, projectDir) {
  const configPath = ['tsconfig.json', 'jsconfig.json'].map((f) => join(projectDir, f)).find(existsSync);
  let options = {};
  if (configPath) {
    const root = ts.readConfig(configPath);
    options = root.options;
    if (!options.paths && root.references.length) {
      const referenced = root.references.map((path) => ts.readConfig(path).options);
      options = referenced.find((o) => o.paths) ?? referenced[0];
    }
  }
  // Resolution only, nothing is compiled: .js files must resolve too.
  return { ...options, allowJs: true };
}

// An import's file inside the project, or null for a package or anything
// that doesn't exist. TypeScript only finds code; a CSS module or another
// asset is resolved by hand, relative or through tsconfig paths.
function resolveImport(resolveModule, options, projectDir, spec, fromFile) {
  const resolvedModule = resolveModule(spec, fromFile);
  if (resolvedModule) {
    const target = resolve(resolvedModule.resolvedFileName);
    return resolvedModule.isExternalLibraryImport || !insideProject(projectDir, target) ? null : target;
  }
  // Vite reads what follows "?" as how to load the file: ./icon.svg?react.
  const path = spec.replace(/\?.*$/, '');
  return candidatesOf(options, projectDir, path, fromFile).find((c) => insideProject(projectDir, c) && existsSync(c) && !isDir(c)) || null;
}

function candidatesOf(options, projectDir, spec, fromFile) {
  if (spec.startsWith('.')) return [resolve(dirname(fromFile), spec)];
  if (spec.startsWith('/')) return [join(projectDir, spec), join(projectDir, 'public', spec)];
  return pathsCandidates(options, projectDir, spec);
}

function pathsCandidates(options, projectDir, spec) {
  const base = options.pathsBasePath || options.baseUrl || (options.configFilePath ? dirname(options.configFilePath) : projectDir);
  const out = [];
  for (const [pattern, targets] of Object.entries(options.paths || {})) {
    const star = pattern.indexOf('*');
    let matched;
    if (star === -1) matched = pattern === spec ? '' : null;
    else {
      const prefix = pattern.slice(0, star);
      const suffix = pattern.slice(star + 1);
      matched = spec.startsWith(prefix) && spec.endsWith(suffix) && spec.length >= prefix.length + suffix.length
        ? spec.slice(prefix.length, spec.length - suffix.length) : null;
    }
    if (matched === null) continue;
    for (const t of targets) out.push(resolve(base, t.replace('*', matched)));
  }
  return out;
}

function insideProject(projectDir, p) {
  return p.startsWith(projectDir + sep) && !relative(projectDir, p).split(sep).includes('node_modules');
}
