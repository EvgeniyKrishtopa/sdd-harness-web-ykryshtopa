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
// Next.js: a page's address is its folder, and "// pages:" of a scenario is
// matched against it. Any other framework keeps its routes in code, even when
// it has a src/pages/ or app/ folder. There the project names its page files in
// tests.e2e.pageFiles of .claude/harness.json, and a scenario the ones it opens
// in "// pageFiles:" (lib/page-files.mjs). Without that setting every scenario
// runs, unless the change left the app itself alone.
//
// --package-updates, for a quick change: a minor or patch update in
// package.json counts as an edit of the files that import the package, not of
// every page. What else the lockfile moved along with it is not looked at.
//
// Imports are read with the project's own `typescript` package
// (lib/import-graph.mjs), version 7.0 excepted: it has no API, such a project
// gets "import map failed" and every scenario runs.
//
// Usage: node affected-scenarios.mjs --base <rev> --dir <scenariosDir> --change <slug>
//          --framework <the manifest's framework> [--package-updates] [--project <dir>]
// Prints one JSON object: {scope, scopeReason, trigger, files}. scope is
// "affected" (files = the picked list, possibly empty) or "full" (files =
// every scenario; scopeReason says why, trigger names the changed file that
// decided it, "<file> -> <the file it reaches>" when that is an import away).
// With page files also pagesWithoutScenario: changed pages no scenario opens.
// Exit 2 on a usage error only.
import { readFileSync, existsSync, realpathSync } from 'node:fs';
import { join, relative, resolve, basename, extname, sep } from 'node:path';
import { execFileSync } from 'node:child_process';
import { comparePackageJson, isBesideTheApp, LOCKFILE } from './lib/changed.mjs';
import { isDir, walk } from './lib/files.mjs';
import { CODE_EXT, importGraph } from './lib/import-graph.mjs';
import { pageFilePatterns, pageMatcher, pageSite } from './lib/page-files.mjs';

const args = parseArgs(process.argv.slice(2));
if (!args.base || !args.dir || !args.change) {
  console.error('usage: affected-scenarios.mjs --base <rev> --dir <scenariosDir> --change <slug> --framework <framework> [--package-updates] [--project <dir>]');
  process.exit(2);
}
// Real path: ts.resolveModuleName returns real paths, and a symlinked
// checkout (macOS /tmp, /var) would otherwise never match its own files.
const projectDir = realpathSync(resolve(args.project || '.'));
const scenariosDir = resolve(projectDir, args.dir);

const SCENARIO_FILE = /\.(?:spec|test)\.[cm]?[jt]sx?$/;
const STYLE_FILE = /\.(?:css|scss|sass|less)$/;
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

console.log(JSON.stringify(await pick()));

async function pick() {
  const isNext = /next/i.test(args.framework || '');
  const pagePatterns = isNext ? [] : pageFilePatterns(projectDir);
  const scenarios = listScenarios(pageMatcher(pagePatterns));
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
  const reachedPageFiles = new Set();
  const reachedScenarios = new Set();
  const affected = () => {
    const changedSet = new Set(changed.map((f) => join(projectDir, f)));
    const files = scenarios
      .filter((s) => s.taggedWithChange || changedSet.has(s.path) || reachedScenarios.has(s.path)
        || (pagePatterns.length
          ? s.pageFiles === null || s.pageFiles.some((f) => reachedPageFiles.has(f))
          : s.pages === null || s.pages.some((p) => patterns.some((re) => re.test(p)))))
      .map((s) => s.file);
    if (!pagePatterns.length) return { scope: 'affected', scopeReason: '', trigger: '', files };
    const opened = new Set(scenarios.flatMap((s) => s.pageFiles ?? []));
    return { scope: 'affected', scopeReason: '', trigger: '', files, pagesWithoutScenario: [...reachedPageFiles].filter((f) => !opened.has(f)) };
  };

  // null: package.json counts as a file every page depends on.
  const updates = args['package-updates'] ? packageUpdates(changed) : null;
  const relevant = changed.filter((f) => !isTestFile(f) && !isBesideTheApp(f)
    && !(updates && (f === 'package.json' || LOCKFILE.test(f))));
  if (!relevant.length && !updates?.length) return affected();

  const folder = (...names) => (isNext ? names.map((d) => join(projectDir, d)).find(isDir) : undefined);
  const appDir = folder('app', 'src/app');
  const pagesDir = folder('pages', 'src/pages');
  if (!appDir && !pagesDir && !pagePatterns.length) return all('no route structure');

  const shared = relevant.find(isSharedFile);
  if (shared) return all('shared file changed', shared);
  const everywhere = updates?.find((name) => ON_EVERY_PAGE.test(name));
  if (everywhere) return all('shared package updated', `package.json (${everywhere})`);

  let graph;
  try {
    graph = await importGraph(projectDir);
  } catch {
    return all('import map failed');
  }
  const { importers, packageUsers } = graph;
  const site = pagePatterns.length ? pageSite(projectDir, pagePatterns, graph) : null;
  if (site?.reason) return all(site.reason, site.trigger);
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
    const reach = [...importersOf(path, importers, site?.isPage)];
    const via = (hit) => (hit === path ? label : `${label} -> ${rel(hit)}`);

    const sharedHit = reach.find((p) => isSharedFile(rel(p)) || site?.entries.has(p));
    if (sharedHit) return all('shared file changed', via(sharedHit));
    const routes = reach.filter((p) => isRouteFile(p, appDir, pagesDir));
    const handler = routes.find((p) => isRouteHandler(p, appDir, pagesDir));
    if (handler) return all('route handler changed', via(handler));
    const hits = reach.filter((p) => scenarioPaths.has(p));
    const pageFiles = site ? reach.filter(site.isPage) : [];
    // Deleted code: whatever imported it had to change in the same diff.
    const isDeleted = !existsSync(path) && CODE_EXT.test(path);
    const otherRoot = site && !isDeleted && reach.find(site.isOtherRoot);
    if (otherRoot) return all('unmapped file changed', via(otherRoot));
    if (routes.length || hits.length || pageFiles.length) {
      pageFiles.forEach((p) => reachedPageFiles.add(rel(p)));
      patterns.push(...routes.map((p) => routePattern(p, appDir, pagesDir)).filter(Boolean));
      hits.forEach((p) => reachedScenarios.add(p));
      continue;
    }
    // Test code: every file at the top of its import chains is a test.
    const tops = reach.filter((p) => !importers.has(p));
    if (tops.length && tops.every((p) => isTestFile(rel(p)))) continue;
    if (isDeleted) continue;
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

function listScenarios(isPageFile) {
  if (!isDir(scenariosDir)) return [];
  const tag = new RegExp(`${escapeRegExp(`@${args.change}`)}(?![\\w-])`);
  return walk(scenariosDir).filter((f) => SCENARIO_FILE.test(f)).sort().map((path) => {
    const text = readFileSync(path, 'utf8');
    const list = (name) => (text.match(new RegExp(`^\\s*//\\s*${name}:(.*)$`, 'm'))?.[1] ?? '').split(',').map((s) => s.trim()).filter(Boolean);
    const pages = list('pages').map(normalizePage).filter(Boolean);
    const pageFiles = list('pageFiles');
    return {
      path,
      file: rel(path),
      taggedWithChange: tag.test(text),
      // No list, or an empty one: nothing to match against, so it always runs.
      pages: pages.length ? pages : null,
      // A name that is no page file any more says the list is out of date.
      pageFiles: pageFiles.length && pageFiles.every((f) => isPageFile(f) && existsSync(join(projectDir, f))) ? pageFiles : null,
    };
  });
}

// The file itself and everything that imports it, directly or not. The walk
// ends at a page file: what imports a page is the router, or another page.
function importersOf(path, importers, isPage = () => false) {
  const seen = new Set([path]);
  // A Set grows while it is walked, so this reaches everything above.
  for (const file of seen) {
    for (const importer of importers.get(file) ?? []) {
      if (!isPage(file) || isPage(importer)) seen.add(importer);
    }
  }
  return seen;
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

// A project path as git prints it: relative, with forward slashes.
function rel(path) {
  return relative(projectDir, path).split(sep).join('/');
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
