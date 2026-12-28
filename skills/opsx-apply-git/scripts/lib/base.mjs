// base.mjs -- what every command of harness.mjs shares: git, the manifest,
// arguments, and the small state file kept between two shell calls.

import { spawnSync } from 'node:child_process';
import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname } from 'node:path';
import { parseArgs } from 'node:util';

export class Refusal extends Error {
  constructor(message, code = 1) {
    super(message);
    this.code = code;
  }
}

export const refuse = (message) => { throw new Refusal(message, 1); };
export const badUsage = (message) => { throw new Refusal(message, 2); };

export function run(args, options = {}) {
  const r = spawnSync('git', args, { encoding: 'utf8', maxBuffer: 256 * 1024 * 1024, ...options });
  return { ok: r.status === 0, out: r.stdout ?? '', err: (r.stderr ?? '').trim() };
}

export function git(...args) {
  const r = run(args);
  if (!r.ok) refuse(`git ${args[0]} failed: ${r.err || r.out.trim()}`);
  return r.out;
}

export const lines = (text) => text.split('\n').filter((l) => l !== '');

export function options(argv, spec) {
  const defs = Object.fromEntries(Object.entries(spec).map(([name, type]) => [name, { type }]));
  try {
    return parseArgs({ args: argv, options: defs, strict: true }).values;
  } catch (err) {
    return badUsage(err.message.split('\n')[0]);
  }
}

export function changeName(value) {
  if (!/^[a-z0-9][a-z0-9-]*$/.test(value ?? '')) badUsage('--change <slug> is required, in kebab-case');
  return value;
}

// A..B or A...B. Checked, because an option smuggled in here would reach git.
export function commitRange(value) {
  if (!/^[^\s-][^\s]*\.\.\.?[^\s.][^\s]*$/.test(value ?? '')) badUsage('--range <from>..<to> is required');
  return value;
}

export function manifest() {
  try {
    return JSON.parse(readFileSync('.claude/harness.json', 'utf8'));
  } catch {
    return {};
  }
}

// --- state: values one shell call leaves for the next --------------------------
// It lives inside .git, so it is never staged and never part of a diff.

const statePath = () => git('rev-parse', '--git-path', 'harness-state.json').trim();

export function readState() {
  const path = statePath();
  if (!existsSync(path)) return {};
  try {
    return JSON.parse(readFileSync(path, 'utf8'));
  } catch {
    return {};
  }
}

export function updateState(change) {
  const path = statePath();
  const state = readState();
  change(state);
  mkdirSync(dirname(path), { recursive: true });
  writeFileSync(path, `${JSON.stringify(state, null, 2)}\n`);
}

export const currentBranch = () => run(['branch', '--show-current']).out.trim() || 'detached';
