// Typechecks at the end of a turn, so a session doesn't stop on broken types.
// Runs only in a repository init-harness has set up, only when a typed file
// changed, and only once per state of those files. The command is a script of
// package.json: .claude/harness.json gives its name, never a command.

import { createHash } from 'node:crypto';
import { spawnSync } from 'node:child_process';
import { readFileSync, statSync } from 'node:fs';
import { readState, run, updateState } from '../skills/opsx-apply-git/scripts/lib/base.mjs';

const TYPED = /\.([cm]?tsx?|vue|svelte|astro)$|(^|\/)(tsconfig[^/]*|package)\.json$/;
const SHOWN = 30;

const json = (source) => { try { return JSON.parse(readFileSync(source, 'utf8')); } catch { return {}; } };

function changedFiles() {
  const status = run(['status', '--porcelain', '-z', '--untracked-files=all', '--no-renames']);
  return status.out.split('\0').filter(Boolean).map((entry) => entry.slice(3)).filter((file) => TYPED.test(file));
}

function fingerprint(files) {
  const hash = createHash('sha256').update(run(['rev-parse', 'HEAD']).out);
  for (const file of files) {
    const stat = statSync(file, { throwIfNoEntry: false });
    hash.update(`${file}\0${stat ? `${stat.mtimeMs}:${stat.size}` : 'deleted'}\0`);
  }
  return hash.digest('hex');
}

// The first errors are usually the cause, the last ones their consequences.
function firstErrors(output) {
  const all = output.split('\n').filter((line) => line.trim());
  const start = Math.max(all.findIndex((line) => /\berror\b/i.test(line)), 0);
  const shown = all.slice(start, start + SHOWN);
  const more = all.length - start - shown.length;
  return [...shown, ...(more > 0 ? [`… and ${more} more lines`] : [])].join('\n');
}

function main() {
  if (json(0).stop_hook_active) return 0;
  process.chdir(process.env.CLAUDE_PROJECT_DIR || '.');
  const { packageManager = 'npm', scripts = {} } = json('.claude/harness.json');
  const manager = packageManager.split('@')[0];
  const script = scripts.typecheck;
  if (!['npm', 'pnpm', 'yarn', 'bun'].includes(manager) || !Object.hasOwn(json('package.json').scripts ?? {}, script ?? '')) return 0;
  const files = changedFiles();
  if (!files.length) return 0;
  const state = fingerprint(files);
  if (readState().typechecked === state) return 0;
  const result = spawnSync(manager, ['run', script], { encoding: 'utf8', maxBuffer: 64 * 1024 * 1024 });
  if (result.error) return 0;
  if (result.status !== 0) {
    console.error(firstErrors(`${result.stdout}\n${result.stderr}`));
    return 2;
  }
  updateState((s) => { s.typechecked = state; });
  return 0;
}

process.exit(main());
