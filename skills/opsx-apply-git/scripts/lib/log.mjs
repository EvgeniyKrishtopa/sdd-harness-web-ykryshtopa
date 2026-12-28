// log.mjs -- the only writer of .claude/harness-log/, and its readers.
// Fields and their meaning: references/log-findings.md.

import { appendFileSync, existsSync, mkdirSync, readFileSync, readdirSync } from 'node:fs';
import { join } from 'node:path';
import { badUsage, changeName, currentBranch, options } from './base.mjs';
import { readMark } from './marks.mjs';

const DIR = '.claude/harness-log';
// Written before 0.12.0. Read, never written.
const OLD_FILE = '.claude/harness-log.jsonl';

// These run on the parent branch, where nothing commits the log: a file per
// run, so two group PRs never carry two versions of one file.
const CHANGE_LEVEL = ['architecture-review', 'spec-review', 'spec-clarify', 'scaffold-review'];
const GATES = [...CHANGE_LEVEL, 'web-qa', 'code-review', 'test-coverage', 'deep-review', 'harness-review', 'e2e-replay', 'integration', 'audit'];

const now = () => new Date().toISOString().replace(/\.\d+Z$/, 'Z');

export function append(gate, entry) {
  const branch = currentBranch().replaceAll('/', '--');
  const run = CHANGE_LEVEL.includes(gate) ? `--${gate}--${now().replace(/[-:]/g, '')}` : '';
  const file = join(DIR, `${branch}${run}.jsonl`);
  mkdirSync(DIR, { recursive: true });
  appendFileSync(file, `${JSON.stringify(entry)}\n`);
  return file;
}

export function readAll() {
  const files = existsSync(DIR) ? readdirSync(DIR).filter((f) => f.endsWith('.jsonl')).map((f) => join(DIR, f)) : [];
  if (existsSync(OLD_FILE)) files.unshift(OLD_FILE);
  return files.flatMap((file) => readFileSync(file, 'utf8').split('\n')).flatMap((line) => {
    // A line cut off by a killed process must not hide the others.
    try {
      const entry = JSON.parse(line);
      return entry && typeof entry === 'object' ? [entry] : [];
    } catch {
      return [];
    }
  });
}

function oneOf(name, value, allowed) {
  if (!allowed.includes(value)) badUsage(`--${name} must be one of: ${allowed.join(', ')}`);
  return value;
}

function count(name, value, fallback) {
  if (value === undefined) return fallback;
  if (!/^\d+$/.test(value)) badUsage(`--${name} must be a whole number`);
  return Number(value);
}

// 0 means "nothing was spent". An unknown figure is null with its reason, or
// the statistics would count the run as free.
function tokens(value, note, skipped) {
  if (skipped) return { tokensTotal: 0, tokensNote: '' };
  if (value !== undefined && value !== 'null') return { tokensTotal: count('tokens', value), tokensNote: '' };
  if (!note) badUsage('--tokens <number> is required, or --tokens null --tokens-note <why it is unknown>');
  return { tokensTotal: null, tokensNote: note };
}

const VERDICT = {
  change: 'string', group: 'string', gate: 'string', verdict: 'string', 'skip-reason': 'string',
  'duration-ms': 'string', 'since-mark': 'string', tokens: 'string', 'tokens-note': 'string', model: 'string',
  confidence: 'string', 'fix-iterations': 'string', escalated: 'boolean', 'context7-lookups': 'string',
  scope: 'string', 'scope-reason': 'string', scenarios: 'string', 'failure-kind': 'string',
};

export function logVerdict(argv) {
  const v = options(argv, VERDICT);
  const change = changeName(v.change);
  const verdict = oneOf('verdict', v.verdict, ['clean', 'plausible', 'confirmed', 'skipped']);
  const skipped = verdict === 'skipped';
  if (skipped !== Boolean(v['skip-reason'])) badUsage('--skip-reason goes with --verdict skipped, and only with it');
  if (v.confidence) oneOf('confidence', v.confidence, ['high', 'low']);
  // Several checks skipped for one reason are one call: --gate code-review,deep-review
  for (const gate of (v.gate ?? '').split(',')) {
    oneOf('gate', gate, GATES);
    const elapsed = v['since-mark'] ? Date.now() - readMark(v['since-mark']).at : count('duration-ms', v['duration-ms'], 0);
    const entry = {
      ts: now(), change, group: v.group ?? '-', gate, verdict, skipReason: v['skip-reason'] ?? '',
      durationMs: skipped ? 0 : elapsed, ...tokens(v.tokens, v['tokens-note'], skipped),
      model: v.model ?? '', reviewConfidence: v.confidence ?? '',
      fixIterations: count('fix-iterations', v['fix-iterations'], 0), escalatedToHuman: v.escalated ?? false,
    };
    if (v['context7-lookups'] !== undefined) entry.context7Lookups = count('context7-lookups', v['context7-lookups']);
    if (gate === 'e2e-replay') {
      Object.assign(entry, { scope: v.scope ?? '', scopeReason: v['scope-reason'] ?? '', scenarios: count('scenarios', v.scenarios, 0) });
    }
    if (['e2e-replay', 'integration', 'audit'].includes(gate)) {
      if (v['failure-kind']) oneOf('failure-kind', v['failure-kind'], ['app', 'environment', 'unrelated']);
      if ((verdict === 'confirmed') !== Boolean(v['failure-kind'])) badUsage('--failure-kind goes with --verdict confirmed here, and only with it');
      entry.failureKind = v['failure-kind'] ?? '';
    }
    console.log(`logged ${gate} ${verdict} in ${append(gate, entry)}`);
  }
}

export function logFinding(argv) {
  const v = options(argv, { change: 'string', gate: 'string', finding: 'string', outcome: 'string', rule: 'string' });
  const gate = oneOf('gate', v.gate, GATES);
  if (!v.finding?.trim()) badUsage('--finding <short description> is required');
  const entry = {
    ts: now(), change: changeName(v.change), kind: 'finding', gate, finding: v.finding.trim(),
    outcome: oneOf('outcome', v.outcome, ['fixed', 'rejected', 'deferred']), ruleNumber: v.rule ?? '',
  };
  console.log(`logged a finding in ${append(gate, entry)}`);
}

function jsonList(name, value) {
  try {
    const list = JSON.parse(value ?? '[]');
    if (Array.isArray(list)) return list;
  } catch { /* reported below */ }
  return badUsage(`--${name} must be a JSON array`);
}

export function logFlows(argv) {
  const v = options(argv, { change: 'string', recorded: 'string', declined: 'string', 'failure-kind': 'string' });
  if (v['failure-kind']) oneOf('failure-kind', v['failure-kind'], ['environment']);
  const entry = {
    ts: now(), change: changeName(v.change), kind: 'web-qa-flows', gate: 'web-qa',
    recordedFlows: jsonList('recorded', v.recorded), declinedFlows: jsonList('declined', v.declined),
    failureKind: v['failure-kind'] ?? '',
  };
  console.log(`logged the flows in ${append('web-qa', entry)}`);
}

// The latest verdict line of one check, for the PR's "Review trail".
export function logLast(argv) {
  const v = options(argv, { change: 'string', gate: 'string' });
  const change = changeName(v.change);
  for (const gate of (v.gate ?? '').split(',')) {
    oneOf('gate', gate, GATES);
    const found = readAll().filter((e) => e.change === change && e.gate === gate && 'verdict' in e)
      .sort((a, b) => String(a.ts).localeCompare(String(b.ts))).at(-1);
    console.log(found ? JSON.stringify(found) : `${gate}: no line for ${change}`);
  }
}
