// stats.mjs -- numbers from the harness log, PROGRESS.md and tasks.md.
// What each one means: skills/harness-review/references/harness-stats.md.

import { existsSync, readFileSync } from 'node:fs';
import { options } from './base.mjs';
import { readAll } from './log.mjs';

const sum = (list) => list.reduce((a, b) => a + b, 0);
const percent = (part, whole) => Math.round((1000 * part) / whole) / 10;
const byText = (a, b) => String(a).localeCompare(String(b), 'en', { numeric: true });

function median(list) {
  const sorted = [...list].sort((a, b) => a - b);
  const mid = Math.floor(sorted.length / 2);
  if (!sorted.length) return 0;
  return sorted.length % 2 ? sorted[mid] : (sorted[mid - 1] + sorted[mid]) / 2;
}

function tally(list, format = (key, n) => `${key}=${n}`) {
  return [...Map.groupBy(list, (x) => x)].sort(([a], [b]) => byText(a, b)).map(([key, all]) => format(key, all.length)).join(', ');
}

const grouped = (list) => [...Map.groupBy(list, (e) => e.gate)].sort(([a], [b]) => byText(a, b));

function section(text, title) {
  const rest = `\n${text}`.split(`\n## ${title}\n`)[1];
  return rest?.split('\n## ')[0] ?? '';
}

function completion(progress) {
  if (progress === undefined) return 'no PROGRESS.md in this repo — skipping';
  const change = section(progress, 'Current change').match(/^- Change: *(\S+)/m)?.[1];
  const file = `openspec/changes/${change}/tasks.md`;
  if (!change || change === 'none' || !existsSync(file)) return "no current change in PROGRESS.md, or its tasks.md isn't there — skipping";
  const tasks = readFileSync(file, 'utf8');
  const passing = (tasks.match(/^- \[x\]/gm) ?? []).length;
  const started = passing + (tasks.match(/^- \[ \].*<!-- blocked:/gm) ?? []).length;
  if (!started) return `${change}: no started tasks yet (nothing checked off, nothing blocked)`;
  return `${change}: ${passing} passing / ${started} started = ${(passing / started).toFixed(2)}`;
}

function gateLine([gate, entries]) {
  const ran = entries.filter((e) => e.verdict !== 'skipped');
  const reasons = tally(entries.filter((e) => e.verdict === 'skipped' && e.skipReason).map((e) => e.skipReason));
  const durations = ran.map((e) => e.durationMs || 0);
  const tokens = ran.filter((e) => typeof e.tokensTotal === 'number').map((e) => e.tokensTotal);
  return `${gate}: ${entries.length} runs (${tally(entries.map((e) => e.verdict))}) — ${percent(entries.length - ran.length, entries.length)}% skipped`
    + `${reasons ? ` [${reasons}]` : ''}, durationMs sum=${sum(durations)} median=${median(durations)}, `
    + `tokensTotal sum=${sum(tokens)} median=${median(tokens)} (n=${tokens.length}, null=${ran.length - tokens.length})`;
}

function confidence(runs) {
  const rated = runs.filter((e) => e.reviewConfidence === 'low' || e.reviewConfidence === 'high');
  if (!rated.length) return 'reviewConfidence: no rated reviews yet';
  return `reviewConfidence: ${percent(rated.filter((e) => e.reviewConfidence === 'low').length, rated.length)}% low (${rated.length} rated)`;
}

function environmentFailures(all, runs, gate) {
  const confirmed = runs.filter((e) => e.gate === gate && e.verdict === 'confirmed');
  if (!confirmed.length) return `environment failures ${gate}: no confirmed runs`;
  // web-qa keeps this field on its flows line, the others on the verdict line.
  const source = gate === 'web-qa' ? all.filter((e) => e.kind === 'web-qa-flows') : confirmed;
  return `environment failures ${gate}: ${source.filter((e) => e.failureKind === 'environment').length} of ${confirmed.length} confirmed`;
}

function rebuildCost(runs, progress) {
  const since = [...section(`${progress ?? ''}\n`, 'Session log').matchAll(/Clock-in: *([0-9T:.Z-]+)/g)].at(-1)?.[1];
  if (!since) return 'Rebuild Cost: no Clock-in found in PROGRESS.md — skipping';
  const first = runs.filter((e) => (e.ts ?? '') > since && !['confirmed', 'skipped'].includes(e.verdict)).map((e) => e.ts).sort()[0];
  return first ? `Rebuild Cost: clock-in ${since} -> first passed gate ${first}` : `Rebuild Cost: clock-in ${since}, no passed gate logged after it yet`;
}

export function stats(argv) {
  const { digest } = options(argv, { digest: 'boolean' });
  const all = readAll();
  const runs = all.filter((e) => !('kind' in e));
  const escalated = runs.filter((e) => e.escalatedToHuman === true).length;
  if (digest) {
    if (runs.length) console.log(`harness-stats: ${percent(runs.filter((e) => e.verdict === 'skipped').length, runs.length)}% of all logged checks skipped for free, ${escalated} escalation(s) to a human.`);
    return;
  }
  const progress = existsSync('PROGRESS.md') ? readFileSync('PROGRESS.md', 'utf8').replaceAll('\r', '') : undefined;
  console.log(`=== VCR (Verified Completion Rate) ===\n  ${completion(progress)}\n`);
  if (!all.length) {
    console.log('harness-stats: the harness log is missing or empty — no numbers yet. Run a change through opsx-apply-git first.');
    return;
  }
  const findings = grouped(all.filter((e) => e.kind === 'finding'))
    .map(([gate, entries]) => `findings ${gate}: ${tally(entries.map((e) => e.outcome))} (${entries.length} total)`);
  const blocks = [
    grouped(runs).map(gateLine),
    [`fixIterations distribution: ${tally(runs.map((e) => e.fixIterations || 0), (k, n) => `${k} attempt(s): ${n} run(s)`)}`,
      `escalatedToHuman=true: ${escalated} run(s)`],
    [confidence(runs)],
    findings.length ? findings : ['findings: none logged yet'],
    ['e2e-replay', 'integration', 'web-qa'].map((gate) => environmentFailures(all, runs, gate)),
    [rebuildCost(runs, progress)],
  ];
  console.log('=== Checks, tokens, fix loop, review confidence, findings, Rebuild Cost ===');
  console.log(blocks.map((block) => block.map((l) => `  ${l}`).join('\n')).join('\n\n'));
}
