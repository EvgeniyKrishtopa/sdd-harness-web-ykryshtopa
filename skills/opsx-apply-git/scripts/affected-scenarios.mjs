#!/usr/bin/env node
// Picks the recorded web-qa scenarios a change could have broken, for the
// replay before push on a change's last run (SKILL.md §4 step 3a,
// references/e2e-replay.md) and on a quick change. 0 model tokens.
//
// Walks the import graph upward from every file the whole change touched to
// the route files that end up importing it, turns those into URL patterns,
// and keeps each scenario whose "// pages:" list hits one of them -- plus
// every scenario tagged with this change. Whenever the answer would be a
// guess, it says "run them all" instead, with the reason: a scenario run for
// nothing costs seconds, a skipped one that was broken costs a broken main.
// A changed file is such a guess when it reaches a file every page depends
// on (middleware, the root layout), a route handler (pages call it by URL,
// which no import shows), or no page at all (a config, a public/ asset).
//
// Only Next.js routes are read. Any other framework -- a Vite app keeps its
// routes in code, even when it has a src/pages/ or app/ folder -- runs every
// scenario, unless the change left the app itself alone.
//
// --package-updates, for a quick change: a minor or patch update in
// package.json counts as an edit of the files that import the package, not of
// every page. What else the lockfile moved along with it is not looked at.
//
// Imports are parsed and resolved with the project's own `typescript`
// package (ts.preProcessFile, ts.resolveModuleName with the project's
// tsconfig paths). TypeScript 7 no longer ships that JS API; such a project
// gets "import map failed" and every scenario runs.
//
// Usage: node affected-scenarios.mjs --base <rev> --dir <scenariosDir> --change <slug>
//          --framework <the manifest's framework> [--package-updates] [--project <dir>]
// Prints one JSON object: {scope, scopeReason, trigger, files}. scope is
// "affected" (files = the picked list, possibly empty) or "full" (files =
// every scenario; scopeReason says why, trigger names the changed file that
// decided it, "<file> -> <the file it reaches>" when that is an import away).
// Exit 2 on a usage error only.
import { readFileSync, readdirSync, existsSync, statSync, realpathSync } from 'node:fs';
import { join, relative, resolve, dirname, basename, extname, sep } from 'node:path';
import { createRequire } from 'node:module';
import { execFileSync } from 'node:child_process';
import { comparePackageJson, isBesideTheApp, LOCKFILE } from './lib/changed.mjs';

const args = parseArgs(process.argv.slice(2));
if (!args.base || !args.dir || !args.change) {
  console.error('usage: affected-scenarios.mjs --base <rev> --dir <scenariosDir> --change <slug> --framework <framework> [--package-updates] [--project <dir>]');
  process.exit(2);
}
// Real path: ts.resolveModuleName returns real paths, and a symlinked
// checkout (macOS /tmp, /var) would otherwise never match its own files.
const projectDir = realpathSync(resolve(args.project || '.'));
const scenariosDir = resolve(projectDir, args.dir);

const CODE_EXT = /\.(?:[cm]?[jt]sx?)$/;
const SCENARIO_FILE = /\.(?:spec|test)\.[cm]?[jt]sx?$/;
const STYLE_FILE = /\.(?:css|scss|sass|less)$/;
const SKIP_DIRS = new Set(['node_modules', '.git', '.next', 'dist', 'build', 'out', 'coverage']);
// Segment files in app/ that render for their whole subtree, not one address.
const SUBTREE_FILES = new Set(['layout', 'template', 'loading', 'error', 'not-found', 'default', 'global-error']);
const SHARED_FILES = [
  /^(?:src\/)?app\/layout\.[cm]?[jt]sx?$/,
  /^(?:src\/)?(?:middleware|proxy)\.[cm]?[jt]s$/,
  /^(?:src\/)?pages\/_(?:app|document)\.[cm]?[jt]sx?$/,
  /^package\.json$/,
  LOCKFILE,
  /^next\.config\.[cm]?[jt]s$/,
  /^(?:ts|js)config\.json$/,
  /^playwright\.config\.[cm]?[jt]s$/,
];
// Tools of the developer: no page ever loads them, whatever imports them.
const DEV_TOOL = /^(?:@types\/|eslint|@eslint\/|@typescript-eslint\/|typescript(?:-eslint)?$|prettier|vitest$|@vitest\/|jest|@jest\/|ts-jest$|@testing-library\/|husky$|lint-staged$|knip$|@commitlint\/)/;
const ON_EVERY_PAGE = /^(?:next|react|react-dom)$/;

console.log(JSON.stringify(pick()));

function pick() {
  const scenarios = listScenarios();
  const all = (scopeReason, trigger = '') => ({ scope: 'full', scopeReason, trigger, files: scenarios.map((s) => s.file) });

  let changed;
  try {
    // --no-renames: a moved page is listed under its old address too, which is
    // the one its scenarios still open.
    changed = git('-c', 'core.quotePath=false', 'diff', '--name-only', '--no-renames', `${args.base}..HEAD`).split('\n').filter(Boolean);
  } catch {
    return all('import map failed');
  }
  const patterns = [];
  const reachedScenarios = new Set();
  const affected = () => {
    const changedSet = new Set(changed.map((f) => join(projectDir, f)));
    const files = scenarios
      .filter((s) => s.taggedWithChange || s.pages === null || changedSet.has(s.path) || reachedScenarios.has(s.path)
        || s.pages.some((p) => patterns.some((re) => re.test(p))))
      .map((s) => s.file);
    return { scope: 'affected', scopeReason: '', trigger: '', files };
  };

  // null: package.json counts as a file every page depends on.
  const updates = args['package-updates'] ? packageUpdates(changed) : null;
  const relevant = changed.filter((f) => !isTestFile(f) && !isBesideTheApp(f)
    && !(updates && (f === 'package.json' || LOCKFILE.test(f))));
  if (!relevant.length && !updates?.length) return affected();

  if (!/next/i.test(args.framework || '')) return all('no route structure');
  const appDir = ['app', 'src/app'].map((d) => join(projectDir, d)).find(isDir);
  const pagesDir = ['pages', 'src/pages'].map((d) => join(projectDir, d)).find(isDir);
  if (!appDir && !pagesDir) return all('no route structure');

  const shared = relevant.find(isSharedFile);
  if (shared) return all('shared file changed', shared);
  const everywhere = updates?.find((name) => ON_EVERY_PAGE.test(name));
  if (everywhere) return all('shared package updated', `package.json (${everywhere})`);

  let importers;
  let packageUsers;
  try {
    ({ importers, packageUsers } = importGraph());
  } catch {
    return all('import map failed');
  }
  // What to follow upward: each changed file, and each file that uses an
  // updated package. label is how the report names it.
  const starts = relevant.map((file) => ({ path: join(projectDir, file), label: file }));
  for (const name of updates ?? []) {
    const users = [...(packageUsers.get(name) ?? []), ...stylesUsing(name)];
    if (!users.length) return all('unmapped package updated', `package.json (${name})`);
    starts.push(...users.map((path) => ({ path, label: `package.json (${name}) -> ${rel(path)}` })));
  }

  const scenarioPaths = new Set(scenarios.map((s) => s.path));
  for (const { path, label } of starts) {
    const reach = [...importersOf(path, importers)];
    const via = (hit) => (hit === path ? label : `${label} -> ${rel(hit)}`);

    const sharedHit = reach.find((p) => isSharedFile(rel(p)));
    if (sharedHit) return all('shared file changed', via(sharedHit));
    const routes = reach.filter((p) => isRouteFile(p, appDir, pagesDir));
    const handler = routes.find((p) => isRouteHandler(p, appDir, pagesDir));
    if (handler) return all('route handler changed', via(handler));
    const hits = reach.filter((p) => scenarioPaths.has(p));
    if (routes.length || hits.length) {
      patterns.push(...routes.map((p) => routePattern(p, appDir, pagesDir)).filter(Boolean));
      hits.forEach((p) => reachedScenarios.add(p));
      continue;
    }
    // Test code: every file at the top of its import chains is a test.
    const tops = reach.filter((p) => !importers.has(p));
    if (tops.length && tops.every((p) => isTestFile(rel(p)))) continue;
    // Deleted code: whatever imported it had to change in the same diff.
    if (!existsSync(path) && CODE_EXT.test(path)) continue;
    return all('unmapped file changed', label);
  }
  return affected();
}

// The packages of the app that package.json updated, or null when the change
// is more than small updates, or the lockfile moved with nothing to explain it.
function packageUpdates(changed) {
  if (!changed.includes('package.json')) return null;
  const at = (ref) => git('show', `${ref}:package.json`);
  let diff;
  try {
    diff = comparePackageJson(at(args.base), at('HEAD'));
  } catch {
    return null;
  }
  if (!diff || diff.added.length || diff.removed.length || diff.otherKeys.length || diff.updated.some((p) => p.breaking)) return null;
  const lockfile = changed.find((f) => LOCKFILE.test(f));
  if (!diff.updated.length && lockfile) {
    // The project's own version is written in the lockfile too, and only there.
    const moved = git('diff', '--no-color', '--no-ext-diff', '-U0', `${args.base}..HEAD`, '--', lockfile).split('\n')
      .filter((l) => /^[+-](?![+-]{2} )/.test(l));
    if (!moved.every((l) => /^[+-]\s*"version":/.test(l))) return null;
  }
  return [...new Set(diff.updated.map((p) => p.name))].filter((name) => !DEV_TOOL.test(name));
}

// @import "swiper/css" or @plugin "daisyui" in a stylesheet.
function stylesUsing(name) {
  const mention = new RegExp(`["'(]~?${escapeRegExp(name)}(?:/[^"')]*)?["')]`);
  return walk(projectDir).filter((f) => STYLE_FILE.test(f) && mention.test(readFileSync(f, 'utf8')));
}

function git(...gitArgs) {
  return execFileSync('git', gitArgs, { cwd: projectDir, encoding: 'utf8', maxBuffer: 256 * 1024 * 1024, stdio: ['ignore', 'pipe', 'ignore'] });
}

function isSharedFile(file) {
  if (STYLE_FILE.test(file) && !/\.module\.[^.]+$/.test(file)) return true;
  return SHARED_FILES.some((re) => re.test(file));
}

function isTestFile(file) {
  return SCENARIO_FILE.test(file) || /(?:^|\/)__(?:tests|mocks)__\//.test(file);
}

function listScenarios() {
  if (!isDir(scenariosDir)) return [];
  const tag = new RegExp(`${escapeRegExp(`@${args.change}`)}(?![\\w-])`);
  return walk(scenariosDir).filter((f) => SCENARIO_FILE.test(f)).sort().map((path) => {
    const text = readFileSync(path, 'utf8');
    const line = text.match(/^\s*\/\/\s*pages:(.*)$/m);
    const pages = line ? line[1].split(',').map(normalizePage).filter(Boolean) : [];
    return {
      path,
      file: rel(path),
      taggedWithChange: tag.test(text),
      // No list, or an empty one: nothing to match against, so it always runs.
      pages: pages.length ? pages : null,
    };
  });
}

// Every code file's importers, keyed by the imported file's path, and every
// package's, keyed by its name.
function importGraph() {
  const ts = createRequire(join(projectDir, 'package.json'))('typescript');
  if (typeof ts.preProcessFile !== 'function' || typeof ts.resolveModuleName !== 'function') {
    throw new Error('typescript has no preProcessFile/resolveModuleName');
  }
  const options = compilerOptions(ts);

  const importers = new Map();
  const packageUsers = new Map();
  const add = (map, key, file) => {
    if (!map.has(key)) map.set(key, new Set());
    map.get(key).add(file);
  };
  for (const file of walk(projectDir).filter((f) => CODE_EXT.test(f))) {
    const { importedFiles } = ts.preProcessFile(readFileSync(file, 'utf8'), true, true);
    for (const { fileName } of importedFiles) {
      const target = resolveImport(ts, options, fileName, file);
      if (target) add(importers, target, file);
      else if (!/^[./#]/.test(fileName)) add(packageUsers, fileName.match(/^(?:@[^/]+\/)?[^/]+/)[0], file);
    }
  }
  return { importers, packageUsers };
}

// The file itself and everything that imports it, directly or not.
function importersOf(path, importers) {
  const seen = new Set([path]);
  const queue = [path];
  while (queue.length) {
    for (const importer of importers.get(queue.shift()) || []) {
      if (!seen.has(importer)) { seen.add(importer); queue.push(importer); }
    }
  }
  return seen;
}

function compilerOptions(ts) {
  const configPath = ['tsconfig.json', 'jsconfig.json'].map((f) => join(projectDir, f)).find(existsSync);
  let options = {};
  if (configPath) {
    const { config, error } = ts.readConfigFile(configPath, ts.sys.readFile);
    if (error) throw new Error('unreadable tsconfig');
    options = ts.parseJsonConfigFileContent(config, ts.sys, dirname(configPath)).options;
  }
  // Resolution only, nothing is compiled: .js files must resolve too.
  return { ...options, allowJs: true };
}

// An import's file inside the project, or null for a package or anything
// that doesn't exist. ts.resolveModuleName only finds code; a CSS module or
// another asset is resolved by hand, relative or through tsconfig paths.
function resolveImport(ts, options, spec, fromFile) {
  const { resolvedModule } = ts.resolveModuleName(spec, fromFile, options, ts.sys);
  if (resolvedModule) {
    const target = resolve(resolvedModule.resolvedFileName);
    return resolvedModule.isExternalLibraryImport || !insideProject(target) ? null : target;
  }
  const candidates = spec.startsWith('.') ? [resolve(dirname(fromFile), spec)] : pathsCandidates(options, spec);
  return candidates.find((c) => insideProject(c) && existsSync(c) && !isDir(c)) || null;
}

function pathsCandidates(options, spec) {
  const base = options.pathsBasePath || options.baseUrl || projectDir;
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

function isRouteFile(file, appDir, pagesDir) {
  if (!CODE_EXT.test(file)) return false;
  const name = basename(file, extname(file));
  if (appDir && file.startsWith(appDir + sep)) return name === 'page' || name === 'route' || SUBTREE_FILES.has(name);
  if (pagesDir && file.startsWith(pagesDir + sep)) return !name.startsWith('_');
  return false;
}

// A route that answers requests instead of rendering a page: app/**/route.*
// and pages/api/**.
function isRouteHandler(file, appDir, pagesDir) {
  if (appDir && file.startsWith(appDir + sep)) return basename(file, extname(file)) === 'route';
  return Boolean(pagesDir) && file.startsWith(join(pagesDir, 'api') + sep);
}

// Route file -> a RegExp over normalized paths ("/login", "/items/42").
// Route groups "(x)" and slots "@x" are not part of the address; a private
// "_x" folder has none. A group's own layout is matched as its whole parent
// subtree -- broader than the group, never narrower.
function routePattern(file, appDir, pagesDir) {
  const inApp = appDir && file.startsWith(appDir + sep);
  const segs = relative(inApp ? appDir : pagesDir, file).split(sep);
  const name = basename(segs.pop(), extname(file));
  const segments = segs.filter((s) => !(s.startsWith('(') && s.endsWith(')')) && !s.startsWith('@'))
    .map((s) => s.replace(/^(?:\(\.{1,3}\))+/, ''));
  if (segments.some((s) => s.startsWith('_'))) return null;
  if (!inApp && name !== 'index') segments.push(name);

  let body = '';
  for (const s of segments) {
    if (/^\[\[\.\.\..+\]\]$/.test(s)) body += '(?:/.*)?';
    else if (/^\[\.\.\..+\]$/.test(s)) body += '/.+';
    else if (/^\[.+\]$/.test(s)) body += '/[^/]+';
    else body += `/${escapeRegExp(s)}`;
  }
  const subtree = inApp && SUBTREE_FILES.has(name);
  if (subtree) return new RegExp(`^${body}(?:/.*)?$`);
  return new RegExp(`^${body || '/'}$`);
}

function normalizePage(page) {
  let p = page.trim().replace(/^[a-z]+:\/\/[^/]+/i, '').replace(/[?#].*$/, '');
  if (!p) return '';
  if (!p.startsWith('/')) p = `/${p}`;
  return p.length > 1 ? p.replace(/\/+$/, '') : p;
}

function walk(dir) {
  const out = [];
  for (const entry of readdirSync(dir, { withFileTypes: true })) {
    if (entry.isDirectory()) {
      if (!SKIP_DIRS.has(entry.name)) out.push(...walk(join(dir, entry.name)));
    } else if (entry.isFile()) out.push(join(dir, entry.name));
  }
  return out;
}

// A project path as git prints it: relative, with forward slashes.
function rel(path) {
  return relative(projectDir, path).split(sep).join('/');
}

function insideProject(p) {
  return p.startsWith(projectDir + sep) && !p.split(sep).includes('node_modules');
}

function isDir(p) {
  try { return statSync(p).isDirectory(); } catch { return false; }
}

function escapeRegExp(s) {
  return s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
}

function parseArgs(argv) {
  const out = {};
  for (let i = 0; i < argv.length; i += 2) {
    if (!argv[i].startsWith('--')) break;
    const isFlag = argv[i] === '--package-updates';
    out[argv[i].slice(2)] = isFlag || argv[i + 1];
    if (isFlag) i -= 1;
  }
  return out;
}
