// marks.mjs -- a point in the run to come back to (`mark`, `marked`), and the
// commit where the whole task left the main branch (`task-base`).

import { badUsage, changeName, currentBranch, git, options, readState, refuse, run, updateState } from './base.mjs';

function markName(value) {
  if (!/^[a-z][a-z-]*$/.test(value ?? '')) badUsage('--name <name> is required, for example pre-replay');
  return value;
}

export function readMark(name) {
  const mark = readState().marks?.[currentBranch()]?.[markName(name)];
  return mark ?? refuse(`no mark "${name}" on this branch; it was never set, so don't guess a value`);
}

export function mark(argv) {
  const name = markName(options(argv, { name: 'string' }).name);
  const value = { commit: git('rev-parse', 'HEAD').trim(), at: Date.now() };
  updateState((state) => {
    state.marks ??= {};
    (state.marks[currentBranch()] ??= {})[name] = value;
  });
  console.log(`${name}=${value.commit}`);
}

export function marked(argv) {
  const { commit, at } = readMark(options(argv, { name: 'string' }).name);
  console.log(`range=${commit}..HEAD`);
  console.log(`since=${Math.floor(at / 1000)}`);
}

const exists = (ref) => run(['rev-parse', '--verify', '--quiet', `${ref}^{commit}`]).ok;
const isAncestor = (a, b) => run(['merge-base', '--is-ancestor', a, b]).ok;

function mainBranch() {
  const head = run(['symbolic-ref', '--short', 'refs/remotes/origin/HEAD']).out.trim();
  const found = [head, 'origin/main', 'origin/master', 'main', 'master'].find((ref) => ref && exists(ref));
  return found ?? refuse('no main branch found; pass it as --main <ref>');
}

// The task's earlier runs are already on main when its boxes are ticked there.
const startedBefore = (commit, change) =>
  /^\s*- \[x\]/im.test(run(['show', `${commit}:openspec/changes/${change}/tasks.md`]).out);

function beforeFirstSpecCommit(change) {
  const first = run(['log', '--reverse', '--format=%H', '--', `openspec/changes/${change}`]).out.split('\n')[0];
  return first && exists(`${first}^`) ? git('rev-parse', `${first}^`).trim() : undefined;
}

// Where the whole task starts. The parent's fork point is enough while its
// PRs go into a branch of its own. Once they go straight into main, main
// already holds the earlier runs, so the commit remembered at the first run
// is used, and without one (another machine) the spec's first commit.
function findBase(change, main) {
  const fork = run(['merge-base', main, 'HEAD']).out.trim() || refuse(`HEAD and ${main} share no history`);
  const remembered = readState().bases?.[change];
  if (remembered && exists(remembered) && isAncestor(remembered, fork)) return { base: remembered, source: 'remembered' };
  if (!startedBefore(fork, change)) return { base: fork, source: 'fork point', start: true };
  const spec = beforeFirstSpecCommit(change);
  if (spec) return { base: spec, source: 'first spec commit' };
  return { base: fork, source: 'fork point; earlier runs may be missing, look at the merged PRs too' };
}

export function taskBase(argv) {
  const values = options(argv, { change: 'string', main: 'string' });
  const change = changeName(values.change);
  if (values.main && (values.main.startsWith('-') || !exists(values.main))) badUsage(`--main ${values.main} is not a commit`);
  const { base, source, start } = findBase(change, values.main ?? mainBranch());
  if (start) updateState((state) => { (state.bases ??= {})[change] = base; });
  console.log(`range=${base}..HEAD`);
  console.log(`source=${source}`);
}
