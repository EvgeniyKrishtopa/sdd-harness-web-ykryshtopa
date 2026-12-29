// typescript.mjs -- the project's own `typescript` package behind one small
// interface. Up to version 6 it is a JS library; 7.1 has another API, which
// talks to the native compiler. 7.0 has none: openTypeScript() throws.

import { existsSync } from 'node:fs';
import { createRequire } from 'node:module';
import { dirname, join, resolve } from 'node:path';
import { pathToFileURL } from 'node:url';
import { isDir } from './files.mjs';

// {SyntaxKind, parse(file, text), resolver(options), readConfig(path), close()}
export async function openTypeScript(projectDir) {
  const { require: load, resolve: locate } = requireFrom(projectDir);
  const library = load('typescript');
  if (typeof library.createSourceFile === 'function') return classic(library);
  const open = (path) => import(pathToFileURL(locate(path)).href);
  const [{ API }, { SyntaxKind }] = await Promise.all([open('typescript/sync'), open('typescript/ast')]);
  return native(new API({ cwd: projectDir }), SyntaxKind);
}

function requireFrom(projectDir) {
  const load = createRequire(join(projectDir, 'package.json'));
  return { require: load, resolve: load.resolve };
}

// Vite's template keeps the real settings in tsconfig.app.json and only points
// to it from tsconfig.json.
const referencedConfigs = (from, references = []) => references.map(({ path }) => resolve(from, path))
  .map((path) => (isDir(path) ? join(path, 'tsconfig.json') : path)).filter(existsSync);

function classic(ts) {
  return {
    SyntaxKind: ts.SyntaxKind,
    parse: (file, text) => ts.createSourceFile(file, text, ts.ScriptTarget.Latest, false),
    resolver: (options) => (spec, fromFile) => ts.resolveModuleName(spec, fromFile, options, ts.sys).resolvedModule,
    readConfig(path) {
      const { config, error } = ts.readConfigFile(path, ts.sys.readFile);
      if (error) throw new Error(`unreadable ${path}`);
      const { options } = ts.parseJsonConfigFileContent(config, ts.sys, dirname(path), undefined, path);
      return { options, references: referencedConfigs(dirname(path), config.references) };
    },
    close() {},
  };
}

function native(api, SyntaxKind) {
  return {
    SyntaxKind,
    parse: (file, text) => api.createSourceFile(file, text).sourceFile,
    resolver(options) {
      const modules = api.createModuleResolver(options);
      return (spec, fromFile) => modules.resolveModuleName(spec, dirname(fromFile)).resolvedModule;
    },
    readConfig(path) {
      const { config, error } = api.readConfigFile(path);
      if (error || !config) throw new Error(`unreadable ${path}`);
      return { options: api.parseConfigFile(path).options, references: referencedConfigs(dirname(path), config.references) };
    },
    close: () => api.close(),
  };
}
