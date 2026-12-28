#!/usr/bin/env node
// spec-files.mjs -- the spec of a change whose spec PR is still open, on disk
// for a run but never in the run's commits.
//
// The code PR carries no spec file. The run still has to read the spec and
// tick tasks.md, so the files are taken from the spec branch into the working
// tree, and what the run changes in them is committed on the spec branch,
// without leaving the run's own branch.
//
// Usage (run from the repo root):
//   node spec-files.mjs take --change <slug> --branch <spec branch>
//   node spec-files.mjs save --change <slug> --message '<commit message>'
//   node spec-files.mjs drop --change <slug> [--unsaved]
//
// take  puts openspec/changes/<slug>/ in the working tree, nothing staged.
// save  commits that folder, and only it, on the local spec branch. It never
//       pushes: `git push origin <spec branch>` stays a command of its own.
// drop  takes the files away again. Unsaved edits stop it; --unsaved prints
//       them and goes on.
// Exit 0: done. Exit 1: refused, one line says why. Exit 2: bad usage.
// Needs git 2.38 or newer (merge-tree --write-tree).

import { spawnSync } from 'node:child_process';
import { existsSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { parseArgs } from 'node:util';

function stop(code, msg) {
  console.error(`spec-files.mjs: ${msg}`);
  process.exit(code);
}

function run(args, env = {}) {
  const r = spawnSync('git', args, { encoding: 'utf8', env: { ...process.env, ...env } });
  return { ok: r.status === 0, status: r.status, out: (r.stdout ?? '').trim(), err: (r.stderr ?? '').trim() };
}

function git(args, env) {
  const r = run(args, env);
  if (!r.ok) stop(1, `git ${args[0]} failed: ${r.err || r.out}`);
  return r.out;
}

function parse() {
  const string = { type: 'string' };
  try {
    return parseArgs({
      allowPositionals: true,
      options: { change: string, branch: string, message: string, unsaved: { type: 'boolean', default: false } },
    });
  } catch (err) {
    return stop(2, err.message.split('\n')[0]);
  }
}

const { values, positionals } = parse();
const { change } = values;
if (!/^[a-z0-9][a-z0-9-]*$/.test(change ?? '')) stop(2, '--change <slug> is required, in kebab-case');
const dir = `openspec/changes/${change}`;
// `save` commits without a question, so only a spec branch of this change is taken.
const SPEC_BRANCH = new RegExp(`^chore/spec-${change}(--\\d+)?$`);
const stateFile = git(['rev-parse', '--git-path', `harness-spec-${change}.json`]);

function readState() {
  if (!existsSync(stateFile)) stop(1, `the spec of ${change} was not taken, run take first`);
  return JSON.parse(readFileSync(stateFile, 'utf8'));
}

function writeState(state) {
  writeFileSync(stateFile, JSON.stringify(state));
}

// The folder as HEAD has it: a run's commit must never change it.
function folderInHead() {
  return run(['rev-parse', '--verify', '--quiet', `HEAD:${dir}`]).out;
}

function isAncestor(a, b) {
  return run(['merge-base', '--is-ancestor', a, b]).ok;
}

function mergeTrees(ours, theirs, what) {
  const r = run(['merge-tree', '--write-tree', ours, theirs]);
  if (r.status === 1) stop(1, `${what} conflict, resolve them by hand`);
  if (!r.ok) stop(1, `git merge-tree failed (git 2.38 or newer is needed): ${r.err}`);
  return r.out.split('\n')[0];
}

// The newest spec branch: origin's, or the local one with commits not pushed yet.
function specTip(branch) {
  const fetched = run(['fetch', '--quiet', 'origin', `+refs/heads/${branch}:refs/remotes/origin/${branch}`]);
  if (!fetched.ok) stop(1, `${branch} can't be fetched from origin, its PR may have merged: ${fetched.err}`);
  const remote = git(['rev-parse', `refs/remotes/origin/${branch}`]);
  const local = run(['rev-parse', '--verify', '--quiet', `refs/heads/${branch}`]).out;
  if (!local || isAncestor(local, remote)) return remote;
  if (isAncestor(remote, local)) return local;
  return stop(1, `${branch} and origin/${branch} have diverged`);
}

// `commit`'s tree with the change's folder replaced by the one on disk.
function treeWithFolder(commit) {
  const tmp = mkdtempSync(join(tmpdir(), 'spec-files-'));
  const env = { GIT_INDEX_FILE: join(tmp, 'index') };
  try {
    git(['read-tree', commit], env);
    git(['add', '--all', '--force', '--', dir], env);
    return git(['write-tree'], env);
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
}

function putFolder(tree) {
  git(['restore', `--source=${tree}`, '--worktree', '--', dir]);
}

function take() {
  const { branch } = values;
  if (!SPEC_BRANCH.test(branch ?? '')) stop(2, `--branch must be chore/spec-${change}, or chore/spec-${change}--2 and so on`);
  if (existsSync(stateFile)) stop(1, `the spec of ${change} is already taken, run save or drop first`);
  if (git(['branch', '--show-current']) === branch) stop(1, `${branch} is checked out, switch to the parent first`);
  if (git(['status', '--porcelain', '--untracked-files=all', '--', dir])) stop(1, `${dir} has uncommitted edits`);
  const tip = specTip(branch);
  // Merged with HEAD, so that ticks already on the parent are not lost.
  const tree = mergeTrees('HEAD', tip, `the current branch and ${branch}`);
  if (!run(['cat-file', '-e', `${tree}:${dir}/proposal.md`]).ok) stop(1, `${branch} has no ${dir}/proposal.md`);
  putFolder(tree);
  writeState({ branch, base: tip, taken: git(['rev-parse', `${tree}:${dir}`]), head: folderInHead() });
  console.log(`spec-files.mjs: ${dir} taken from ${branch}; never stage it on this branch`);
}

function save() {
  const { message } = values;
  if (!message) stop(2, "--message '<commit message>' is required");
  const state = readState();
  if (!SPEC_BRANCH.test(state.branch)) stop(1, `${state.branch} is not a spec branch of ${change}`);
  if (folderInHead() !== state.head) stop(1, `a commit on this branch changed ${dir}, take it out: the code PR carries no spec file`);
  if (!run(['diff', '--cached', '--quiet', '--', dir]).ok) stop(1, `${dir} is staged, unstage it: git restore --staged -- ${dir}`);
  const tree = treeWithFolder(state.base);
  if (tree === git(['rev-parse', `${state.base}^{tree}`])) {
    console.log('spec-files.mjs: nothing to save');
    return;
  }
  const tip = specTip(state.branch);
  let commit = git(['commit-tree', tree, '-p', state.base, '-m', message]);
  if (tip !== state.base) {
    // The spec was edited in review meanwhile: keep both.
    const merged = mergeTrees(tip, commit, `this run's edits and the new commits on ${state.branch}`);
    commit = git(['commit-tree', merged, '-p', tip, '-m', message]);
    putFolder(commit);
  }
  git(['update-ref', `refs/heads/${state.branch}`, commit]);
  writeState({ ...state, base: commit, taken: git(['rev-parse', `${commit}:${dir}`]) });
  console.log(`spec-files.mjs: saved on ${state.branch}; push it with: git push origin ${state.branch}`);
}

function drop() {
  const state = readState();
  const now = git(['rev-parse', `${treeWithFolder(state.base)}:${dir}`]);
  if (now !== state.taken) {
    const edits = git(['diff', '--no-color', '--no-ext-diff', '--unified=0', state.taken, now]);
    if (!values.unsaved) stop(1, `unsaved edits, run save first:\n${edits}`);
    console.log(`spec-files.mjs: edits not saved anywhere:\n${edits}`);
  }
  rmSync(dir, { recursive: true, force: true });
  if (state.head) putFolder('HEAD');
  rmSync(stateFile, { force: true });
  console.log(`spec-files.mjs: ${dir} is as the current branch has it`);
}

const commands = { take, save, drop };
const command = commands[positionals[0]];
if (!command) stop(2, 'usage: spec-files.mjs take|save|drop --change <slug> ... (see the header of this file)');
command();
