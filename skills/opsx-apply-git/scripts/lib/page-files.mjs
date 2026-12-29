// page-files.mjs -- the pages of an app whose addresses are written in code
// (Vite, React Router), where no folder name says which file is which address.
//
// The project names its page files in tests.e2e.pageFiles, each scenario names
// the ones it opens in "// pageFiles:". A changed file is followed upward and
// the walk stops at a page. Whatever gets past the pages to the entry of the
// app is on every page.
//
// That is only true while no import is missing from the graph, so every file
// the app loads is checked for one first.

import { existsSync, readFileSync } from 'node:fs';
import { isBuiltin } from 'node:module';
import { basename, dirname, join, relative, resolve, sep } from 'node:path';
import { globToRegExp, walk } from './files.mjs';
import { CODE_EXT, packageName } from './import-graph.mjs';

const PAGE_EXT = /\.[jt]sx$/;
// Wraps other pages, so a change of it is a change of all of them.
const LAYOUT = /layout|^__root/i;
// Their imports can't be read, so what they use is unknown.
const TEMPLATE = /\.(?:vue|svelte|astro|mdx)$/;
const TEST_CODE = /\.(?:spec|test|stories)\.[cm]?[jt]sx?$|(?:^|\/)__(?:tests|mocks)__\/|^(?:src\/)?(?:tests?|e2e|cypress|\.storybook)\//;

export function pageFilePatterns(projectDir) {
  try {
    const { pageFiles } = JSON.parse(readFileSync(join(projectDir, '.claude/harness.json'), 'utf8')).tests.e2e;
    return Array.isArray(pageFiles) ? pageFiles.filter((p) => typeof p === 'string' && p) : [];
  } catch {
    return [];
  }
}

export function pageMatcher(patterns) {
  const wanted = patterns.filter((p) => !p.startsWith('!')).map(globToRegExp);
  const excluded = patterns.filter((p) => p.startsWith('!')).map((p) => globToRegExp(p.slice(1)));
  return (file) => PAGE_EXT.test(file) && !LAYOUT.test(basename(file)) && !TEST_CODE.test(file)
    && wanted.some((re) => re.test(file)) && !excluded.some((re) => re.test(file));
}

// Where the browser starts: the scripts of the HTML files, or the fixed files
// of React Router's framework mode, which has no HTML file.
function entriesOf(projectDir) {
  const scripts = walk(projectDir).filter((f) => f.endsWith('.html')).flatMap((html) =>
    [...readFileSync(html, 'utf8').matchAll(/<script\b[^>]*\bsrc\s*=\s*["']([^"'?]+)/gi)].map(([, src]) => src).filter((src) => !/^(?:[a-z]+:)?\/\//i.test(src))
      .flatMap((src) => [join(dirname(html), src), join(projectDir, src)]));
  const config = ['ts', 'js', 'mjs'].map((ext) => join(projectDir, `react-router.config.${ext}`)).find(existsSync);
  const appDir = resolve(projectDir, (config && readFileSync(config, 'utf8').match(/\bappDirectory\s*:\s*["'`]([^"'`]+)/)?.[1]) || 'app');
  const framework = config ? ['root', 'routes', 'entry.client', 'entry.server'].flatMap((name) =>
    ['tsx', 'ts', 'jsx', 'js'].map((ext) => join(appDir, `${name}.${ext}`))) : [];
  return new Set([...scripts, ...framework].filter((f) => CODE_EXT.test(f) && existsSync(f)));
}

function declaredPackages(projectDir) {
  const pkg = JSON.parse(readFileSync(join(projectDir, 'package.json'), 'utf8'));
  return new Set(['dependencies', 'devDependencies', 'optionalDependencies', 'peerDependencies'].flatMap((g) => Object.keys(pkg[g] ?? {})));
}

// An import the graph couldn't follow, and shouldn't have: a package, a Node
// module, one a Vite plugin makes up, or React Router's generated types.
function leadsOutside(spec, packages) {
  if (/^virtual:|\/\+types\//.test(spec) || isBuiltin(spec)) return true;
  if (/^[./#]|^import[.(]/.test(spec)) return false;
  const name = packageName(spec);
  return packages.has(name) || packages.has(`@types/${name.replace(/^@([^/]+)\//, '$1__')}`);
}

// {reason, trigger} when the app can't be followed for sure, else
// {isPage, entries, isOtherRoot}, all taking full paths.
export function pageSite(projectDir, patterns, { importers, unresolved }) {
  const rel = (path) => relative(projectDir, path).split(sep).join('/');
  const matches = pageMatcher(patterns);
  const isPage = (path) => matches(rel(path));
  const isTest = (path) => TEST_CODE.test(rel(path));

  const entries = entriesOf(projectDir);
  if (!entries.size) return { reason: 'no app entry found', trigger: '' };

  const imports = new Map();
  for (const [target, users] of importers) {
    for (const user of users) imports.set(user, [...(imports.get(user) ?? []), target]);
  }
  const loaded = new Set([...entries, ...walk(projectDir).filter(isPage)]);
  const packages = declaredPackages(projectDir);
  // A Set grows while it is walked, so this reaches everything below.
  for (const file of loaded) {
    if (TEMPLATE.test(file)) return { reason: 'unreadable file imported', trigger: rel(file) };
    const lost = [...(unresolved.get(file) ?? [])].find((spec) => !leadsOutside(spec, packages));
    if (lost) return { reason: 'unresolved import', trigger: `${rel(file)} -> ${lost}` };
    (imports.get(file) ?? []).forEach((target) => loaded.add(target));
  }

  // Neither a page nor an entry, and only tests import it, if anything: a
  // server, a worker, a script. Pages may depend on it in ways no import shows.
  const isOtherRoot = (path) => !isPage(path) && !entries.has(path) && !isTest(path)
    && ![...(importers.get(path) ?? [])].some((user) => !isTest(user));
  return { isPage, entries, isOtherRoot };
}
