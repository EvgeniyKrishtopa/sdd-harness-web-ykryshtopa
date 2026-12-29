// checks.mjs -- the free checks that decide which review runs and what it is
// told. Plain text matching, no model. What each signal is for:
// skills/code-review/references/deep-review.md.

import { readFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { changeName, commitRange, git, lines, manifest, options, run } from './base.mjs';
import { readAll } from './log.mjs';

const HERE = dirname(fileURLToPath(import.meta.url));
export const LOG = ':(exclude).claude/harness-log';
const rangeOf = (argv) => commitRange(options(argv, { range: 'string' }).range);

// --no-renames: a moved file is listed under its old path too.
export function changedFiles(range, ...paths) {
  const r = run(['-c', 'core.quotePath=false', 'diff', '--name-only', '--no-renames', range, '--', ...paths]);
  return r.ok ? lines(r.out) : [];
}

function changedLines(range, file) {
  const diff = git('diff', '--no-color', '--no-ext-diff', '--no-renames', '-U0', range, '--', `:(literal)${file}`);
  const body = lines(diff.slice(Math.max(diff.indexOf('\n@@'), 0)));
  const pick = (sign) => body.filter((l) => l.startsWith(sign)).map((l) => l.slice(1));
  return { added: pick('+'), removed: pick('-') };
}

// --- trivial: small enough to skip the code review ------------------------------

const TRIVIAL_PATHS = ['*.md', '*.css', '*.svg', 'public/**'];
const RUNS_CODE = /\.([cm]?[jt]sx?|html?)$/i;
// Small files that still decide something: where visitors are sent, what the
// agent is told, what other sites trust.
export const ALWAYS_REVIEWED = /(^|\/)public\/_[^/]*$|(^|\/)\.well-known\/|(^|\/)\.claude\/|(^|\/)(CLAUDE|AGENTS)(\.local)?\.md$/i;
const ACTIVE_SVG = /<script|\son[a-z]+\s*=|javascript:|<foreignObject|<!ENTITY|href\s*=\s*["']\s*data:/i;

function globToRegExp(glob) {
  const body = glob.replace(/[\].[^$+(){}|\\]/g, '\\$&').replaceAll('?', '.').replace(/\*+/g, '.*');
  return new RegExp(`^${body}$`);
}

// files: the changed files to judge, all of them by default.
export function isSmall(range, files = changedFiles(range, '.', LOG)) {
  if (!files.length) return false;
  const { trivialDiffThreshold, trivialDiffPaths } = manifest();
  const threshold = Number.isInteger(trivialDiffThreshold) ? trivialDiffThreshold : 10;
  const globs = (Array.isArray(trivialDiffPaths) && trivialDiffPaths.length ? trivialDiffPaths : TRIVIAL_PATHS).map(globToRegExp);
  const stat = run(['diff', '--shortstat', '--no-renames', range, '--', ...files.map((f) => `:(literal)${f}`)]).out;
  const changed = [...stat.matchAll(/(\d+) (insertion|deletion)/g)].reduce((sum, m) => sum + Number(m[1]), 0);
  const to = range.split(/\.\.\.?/)[1];
  const reviewed = files.find((f) => RUNS_CODE.test(f) || ALWAYS_REVIEWED.test(f) || !globs.some((g) => g.test(f))
    || (/\.svg$/i.test(f) && ACTIVE_SVG.test(run(['show', `${to}:${f}`]).out)));
  return !reviewed && changed < threshold;
}

export const trivial = (argv) => console.log(isSmall(rangeOf(argv)) ? 'trivial' : 'review');

// --- risk: does the diff need the security and architecture review --------------

// Documents and tests run nothing in production.
export const NOT_PRODUCTION = /^(docs|openspec)\/|\.(md|markdown)$|^(src\/)?(tests?|e2e)\/|(^|\/)(__tests__|__mocks__)\/|\.(test|spec|e2e-spec)\.[cm]?[jt]sx?$/i;
const STYLES = /\.(css|scss|sass|less|styl|pcss|svg|png|jpe?g|webp|gif|ico|woff2?)$/i;
const RISK_PATH = new RegExp([
  '(^|/)\\.env', '\\.github/(workflows|actions)/', '\\.gitlab-ci\\.ya?ml$', '\\.circleci/', '(^|/)dockerfile[^/]*$',
  '(^|/)vercel\\.json$', '(^|/)netlify\\.toml$', '(^|/)public/_(redirects|headers)$', '(^|/)\\.well-known/',
  '(^|/)(middleware|proxy)\\.[cm]?[jt]s$', '(^|/)next\\.config\\.[cm]?[jt]s$', '(^|/)pages/api/',
  '\\.(controller|resolver|gateway|guard|strategy|middleware)\\.[cm]?[jt]s$',
  '(^|/)(routes|controllers|resolvers|middlewares?|guards)/.*\\.[cm]?[jt]s$',
  '(^|/)\\+(server|(page|layout)\\.server)\\.[jt]s$',
].join('|'), 'i');

// Compared with the start of a whole word of the path, so AuthorCard.tsx is
// not "auth" and "casserole" is not "role".
const RISK_WORD = /^(o|un|re|pre|next)?auth(?!or(?!i[sz]))|^(log|sign)(in|out|up)|^(session|passw|passkey|permission|payment|billing|checkout|invoice|migrat|schema|secret(?!ar)|credential|upload|csrf|rbac)|^(roles?|polic(y|ies)|acl|cors)$/;
const DESIGN_WORD = /^(design|themes?|styles?|css)$/;

const words = (path) => path.replace(/([a-z0-9])([A-Z])/g, '$1 $2').replace(/([A-Z]+)([A-Z][a-z])/g, '$1 $2')
  .toLowerCase().split(/[^a-z0-9]+/).filter(Boolean);

function riskyPath(file) {
  if (RISK_PATH.test(file)) return true;
  if (STYLES.test(file)) return false;
  const all = words(file);
  return all.some((word, i) => RISK_WORD.test(word)
    || (/^(log|sign)$/.test(word) && /^(in|out|up)$/.test(all[i + 1] ?? ''))
    || (/^tokens?$/.test(word) && !all.some((w) => DESIGN_WORD.test(w))));
}

const RISK_ADDED = /localStorage|sessionStorage|document\.cookie|dangerouslySetInnerHTML|innerHTML|eval\(|new Function\(|child_process|execSync|jwt|bcrypt|argon2|createHmac|randomBytes|cors\(|csrf|multipart|\.raw\(|SELECT .* FROM|INSERT INTO|DELETE FROM|permissions:|secrets\.|pull_request_target|workflow_run|GITHUB_TOKEN|id-token: *write|spawn\(|["']use server["']|export +(async +)?(function|const) +(GET|POST|PUT|PATCH|DELETE|loader|action)\b|@(Controller|Get|Post|Put|Patch|Delete|All|Resolver|Query|Mutation|Subscription|MessagePattern|EventPattern|SubscribeMessage|Public)\(|(^|[^a-z])(app|server|fastify|[a-z_]*router|[a-z_]*routes)\.(get|post|put|patch|delete|all|use|route|register)\(|type +(Query|Mutation) *\{|mutation: *\{|[a-z]+Procedure\b|defineEventHandler\(|(query|execute)Raw|ValidationPipe\(|trust proxy/i;

// A check that is taken away. It looks like an ordinary call, so it is known
// by its verb and what it guards.
const RISK_REMOVED = new RegExp([
  '\\b(require|ensure|assert|check|verify|validate|authenticate|authorize|protect|is|has|can|with|get)_?(current_?)?(user|auth|session|admin|owner|roles?\\b|permission|access|log(ged)?_?in|signed_?in|token|jwt|csrf|signature|tenant)',
  'saniti[sz]e', 'escapeHtml', 'DOMPurify', 'safeParse\\(', '(?<!\\b(JSON|Date|path|url|qs))\\.parse\\(',
  'rateLimit|rate-limit|helmet\\(|@UseGuards|ValidationPipe\\(|cors\\(|csrf', 'httpOnly|sameSite|timingSafeEqual|bcrypt|argon2|\\bjwt',
  'Unauthorized|Forbidden|\\b(401|403)\\b', '\\b(user|owner|tenant|org|account)_?id\\b.*(===?|!==?|:)',
].join('|'), 'i');
const COMMENT = /^\s*(\/\/|\/\*|\*|\{\/\*|#([\s!#]|$))/;

function riskyContent(range, files) {
  const changes = files.map((file) => ({ file, ...changedLines(range, file) }));
  // A line that only moved, inside a file or to another one, was not taken away.
  const kept = new Set(changes.flatMap((c) => c.added.map((l) => l.trim())));
  const takenAway = (line) => !COMMENT.test(line) && RISK_REMOVED.test(line) && !kept.has(line.trim());
  return changes.filter((c) => c.added.some((l) => RISK_ADDED.test(l)) || c.removed.some(takenAway)).map((c) => c.file);
}

// all: the changed files to judge, every one by default.
export function riskLines(range, all = changedFiles(range)) {
  if (!all.length) return [`prefilter unavailable: git diff --name-only ${range} listed no files`];
  const files = all.filter((f) => !NOT_PRODUCTION.test(f));
  const byPath = files.filter(riskyPath);
  if (byPath.length) return ['risk=path', ...byPath];
  const byContent = riskyContent(range, files);
  return byContent.length ? ['risk=content', ...byContent] : ['risk=none'];
}

export const risk = (argv) => console.log(riskLines(rangeOf(argv)).join('\n'));

// --- traceability: which requirements have a test -------------------------------

function traceabilityLine(change) {
  const proposal = `openspec/changes/${change}/proposal.md`;
  let text = '';
  try {
    text = readFileSync(proposal, 'utf8');
  } catch { /* the same answer as a proposal with no identifiers */ }
  const ids = [...new Set(text.match(/\b(FR|NFR)-\d+\b/g) ?? [])].sort();
  if (!ids.length) return `traceability unavailable: no FR-/NFR- identifiers in ${proposal}`;
  const found = run(['grep', '--untracked', '-hE', `implements .* of ${change}`, '--', '.', ':(exclude)openspec']).out;
  const item = '(?:FR|NFR)-\\d+';
  const sep = '(?: *, *(?:and +)?| +and +)';
  // The tail keeps "of add-auth" from matching a marker of add-auth-v2.
  const covered = (id) => new RegExp(`implements (?:${item}${sep})*${id}(?:${sep}${item})* of ${change}(?:[^A-Za-z0-9-]|$)`, 'm').test(found);
  const uncovered = ids.filter((id) => !covered(id));
  return uncovered.length ? `uncovered requirement IDs: ${uncovered.join(' ')}` : 'all requirement IDs covered';
}

export const traceability = (argv) => console.log(traceabilityLine(changeName(options(argv, { change: 'string' }).change)));

// --- context7: library APIs whose docs must be looked up ------------------------

const LIBRARY = /next\/navigation|next\/router|next\/image|next\/font|next\/headers|useTransition|useOptimistic|useFormState|useActionState|"use server"|"use client"|generateMetadata|generateStaticParams|revalidatePath|revalidateTag|middleware\.ts|Suspense|React\.use\(|(?<![.\w])use\(|@nestjs\/(?:jwt|passport|throttler|graphql|microservices)|ValidationPipe|express-rate-limit|helmet\(/gi;

function context7Lines(range) {
  const code = changedFiles(range).filter((f) => !/\.(md|markdown)$/i.test(f));
  const names = new Set(code.flatMap((f) => changedLines(range, f).added)
    .filter((l) => !COMMENT.test(l)).flatMap((l) => l.match(LIBRARY) ?? []));
  if (!names.size) return ['context7=none'];
  const notes = (run(['log', range, '--format=%B']).out.match(/context7: .*checked/g) ?? []).join('\n').toLowerCase();
  const done = [...names].filter((n) => notes.includes(n.toLowerCase()));
  const left = [...names].filter((n) => !done.includes(n));
  return [`context7=${left.length ? left.join(', ') : 'none'}`, ...(done.length ? [`already checked: ${done.join(', ')}`] : [])];
}

export const context7 = (argv) => console.log(context7Lines(rangeOf(argv)).join('\n'));

// --- flows and boundaries that may have no test (rule CR-14) --------------------

function testGapLines(change, final) {
  const { tests = {}, webQaScenariosDir } = manifest();
  const out = [];
  if (!tests.e2e || tests.e2e.replayBeforePush === false) {
    out.push('flows: not applicable — tests.e2e not configured');
  } else if (!final) {
    out.push('flows: not applicable — scenarios are recorded on the last group');
  } else {
    const mine = readAll().filter((e) => e.change === change);
    const flows = mine.filter((e) => e.kind === 'web-qa-flows');
    const unique = (list) => [...new Set(list)];
    out.push(`flows: scenarios in ${tests.e2e.dir ?? webQaScenariosDir ?? 'tests/web-qa-scenarios'}`,
      `recordedFlows: ${JSON.stringify(unique(flows.flatMap((e) => e.recordedFlows ?? []).map((f) => f.flow)))}`,
      `declinedFlows: ${JSON.stringify(unique(flows.flatMap((e) => e.declinedFlows ?? [])))}`);
    if (!mine.some((e) => e.gate === 'web-qa' && !('kind' in e) && e.verdict !== 'skipped')) out.push('web-qa never ran in this change');
  }
  const refs = resolve(HERE, '../../references');
  out.push(tests.integration
    ? `boundaries: defined in ${refs}/integration-tests.md, template in ${resolve(HERE, '../../../init-harness/references/local-stack-profile.md')} section 2`
    : 'boundaries: not applicable — tests.integration not configured');
  return out;
}

// --- everything code-review needs, in one call ----------------------------------

export function reviewContext(argv) {
  const v = options(argv, { range: 'string', change: 'string', final: 'boolean' });
  const range = commitRange(v.range);
  const sections = [['Risk', riskLines(range)], ['Library docs', context7Lines(range)]];
  // A quick change has no spec, so no requirements and no recorded flows.
  if (v.change) {
    const change = changeName(v.change);
    sections.push(['Requirements', [traceabilityLine(change)]], ['Test gaps', testGapLines(change, v.final ?? false)]);
  }
  console.log(sections.map(([title, body]) => `## ${title}\n${body.join('\n')}`).join('\n\n'));
}

// --- did the task touch the harness itself ---------------------------------------

const HARNESS = /^(CLAUDE|AGENTS)\.md|^\.claude\/|^\.husky\/|^openspec\/config\.yaml$/;
const PACKAGE_KEYS = ['scripts', 'dependencies', 'devDependencies', 'peerDependencies'];

// By key, not by line: a version bump next to "scripts" is not a change to it.
function packageKeys(ref) {
  try {
    const pkg = JSON.parse(git('show', `${ref}:package.json`));
    const sorted = (o) => JSON.stringify(Object.entries(o ?? {}).sort(([a], [b]) => a.localeCompare(b)));
    return PACKAGE_KEYS.map((key) => sorted(pkg[key])).join('\n');
  } catch {
    return '';
  }
}

export function harnessTouched(argv) {
  const range = rangeOf(argv);
  const [from, to] = range.split(/\.\.\.?/);
  const files = changedFiles(range, '.', LOG).filter((f) => HARNESS.test(f));
  if (packageKeys(from) !== packageKeys(to)) files.push('package.json (scripts or dependencies)');
  console.log(files.length ? ['harness=touched', ...files].join('\n') : 'harness=untouched');
}
