// depth.mjs -- how deep a quick change is checked, decided from its commits.
//   light     versions, tests, documents: the project's own checks are enough
//   standard  code of the app, a major update: a review and every scenario
//   max       architecture or risk: the security and architecture review too
// What each level runs: skills/quick-change/SKILL.md, "Checks".

import { commitRange, lines, options, refuse, run } from './base.mjs';
import { comparePackageJson, isBesideTheApp, LOCKFILE } from './changed.mjs';
import { ALWAYS_REVIEWED, changedFiles, isSmall, LOG, NOT_PRODUCTION, riskLines } from './checks.mjs';

const CODE = /\.([cm]?[jt]sx?|vue|svelte|astro)$/i;
const SNAPSHOT = /\.snap$/;
// It sits among the specs, but it is a setting every later spec is written by.
const SPEC_RULES = 'openspec/config.yaml';
// A module is a first-level folder of the source, or a folder inside one that
// holds modules: src/components, src/features/export.
const MODULE = /^((?:src\/)?(?:(?:[^/]+\/)*?(?:features|modules|domains|services|entities|widgets|packages|libs?)\/)?[^/]+)\//;

const runsNothing = (file) => (NOT_PRODUCTION.test(file) || SNAPSHOT.test(file)) && !ALWAYS_REVIEWED.test(file) && file !== SPEC_RULES;
const some = (files) => files.slice(0, 5).join(', ') + (files.length > 5 ? ` and ${files.length - 5} more` : '');

function modulesAt(ref) {
  const files = lines(run(['-c', 'core.quotePath=false', 'ls-tree', '-r', '--name-only', ref]).out);
  return new Set(files.filter((f) => CODE.test(f) && !runsNothing(f)).map((f) => f.match(MODULE)?.[1]).filter(Boolean));
}

function moduleSigns(from, to) {
  const before = modulesAt(from);
  const after = modulesAt(to);
  return [
    ...[...after].filter((m) => !before.has(m)).map((m) => `new module: ${m}`),
    ...[...before].filter((m) => !after.has(m)).map((m) => `removed module: ${m}`),
  ];
}

function packageSigns(from, to) {
  const at = (ref) => run(['show', `${ref}:package.json`]).out;
  const diff = comparePackageJson(at(from), at(to));
  if (!diff) return { standard: ['package.json is new, deleted or unreadable'], max: [], light: [] };
  const inTheApp = (p) => p.group === 'dependencies';
  const change = (word, list) => list.map((p) => `${word} package: ${p.name}`);
  const version = (p) => `${p.name} ${p.from} -> ${p.to}`;
  return {
    max: [...change('new', diff.added.filter(inTheApp)), ...change('removed', diff.removed.filter(inTheApp))],
    standard: [
      ...change('new', diff.added.filter((p) => !inTheApp(p))), ...change('removed', diff.removed.filter((p) => !inTheApp(p))),
      ...diff.updated.filter((p) => p.breaking).map((p) => `major update: ${version(p)}`),
      ...diff.otherKeys.map((key) => `package.json: ${key}`),
    ],
    light: diff.updated.filter((p) => !p.breaking).map((p) => `update: ${version(p)}`),
  };
}

export function depth(argv) {
  const range = commitRange(options(argv, { range: 'string' }).range);
  const [from, to] = range.split(/\.\.\.?/);
  const files = changedFiles(range, '.', LOG);
  if (!files.length) refuse(`git diff --name-only ${range} lists no files: commit the change first`);

  const packages = files.includes('package.json') ? packageSigns(from, to) : { max: [], standard: [], light: [] };
  const rest = files.filter((f) => !runsNothing(f) && f !== 'package.json' && !LOCKFILE.test(f));
  const code = rest.length && !isSmall(range, rest) ? rest : [];
  const risk = code.length ? riskLines(range, code) : ['risk=none'];

  const max = [...packages.max, ...(code.length ? moduleSigns(from, to) : [])];
  if (risk[0] !== 'risk=none') max.push(`${risk[0]}: ${some(risk.slice(1))}`);
  const standard = [...packages.standard, ...(code.length ? [`not only versions, tests and documents: ${some(code)}`] : [])];

  const level = max.length ? 'max' : standard.length ? 'standard' : 'light';
  const reachesTheApp = packages.max.length || packages.standard.length || code.some((f) => !isBesideTheApp(f));
  const reasons = level === 'light' ? [...packages.light, `nothing else than versions, tests, documents and small style edits: ${some(files)}`] : [...max, ...standard];
  console.log([`depth=${level}`, `scenarios=${reachesTheApp ? 'full' : 'affected'}`, ...reasons.map((r) => `reason: ${r}`)].join('\n'));
}
