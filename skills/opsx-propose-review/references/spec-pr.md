# The spec PR

A change's spec and its code go in separate PRs, both into the parent. The
code doesn't wait for the spec PR's merge: until then a run reads the spec
from the spec branch and commits its ticks there. Creating, committing and
pushing the branches below is a documented override, like the one
`opsx-apply-git` has at group boundaries: do it without asking, and name each
new branch in one line.

## Parent branch

The one the change's code PRs go into:

- `PROGRESS.md`'s `## PR target` names a branch → that one.
- On `main`/`master` otherwise → `<type>/<change>`: switch to it if it
  exists, else create it from main and `git push -u origin` it.
- On a leftover group, archive or spec branch → find the parent as
  `../../opsx-apply-git/references/parent-branch.md` says.
- Any other branch → it is the parent.

## Open the PR

1. From the parent, `git checkout -b chore/spec-<change>`. A later revision
   gets a new branch: `chore/spec-<change>--2`, then `--3`. The double hyphen
   keeps it apart from a change whose own name ends in a number. Uncommitted
   spec files come along.
2. A finished change was archived in step 0 → its move is the first commit
   here, on its own: `git add openspec/specs openspec/changes/archive`, the old
   folder's removal (`git add -u openspec/changes`) and `docs/deferred.md` if
   it changed, `chore: archive <finished change>`. It is documents only, so it
   needs no PR of its own; the PR's body names it.
3. Stage the spec by explicit paths: `openspec/changes/<change>/`, a decision
   record written for this change, `docs/design-system.md` if this change
   wrote or refreshed it, and this change's new files under
   `.claude/harness-log/`. No source or test files.
4. Commit `docs(<change>): spec` with what changed and the reviews' outcomes,
   then `git push -u origin <branch>`.
5. Read `forge` from `.claude/harness.json`. `"other"` → print the branch and
   the parent for the user to open the PR by hand. Otherwise
   `gh pr create --base <parent>`. The human merges it.
6. `git switch <parent>`. The new spec files leave the working tree with
   the branch: they come back when the code starts, or with the merge.

Revising the spec while its PR is still open → check that branch out again,
commit and push there. No second PR.

## A requirement changed while code was being written

The edit goes in a spec PR of its own, not in the code PR:

1. Keep the spec edit uncommitted and out of the group's commits: stage those
   by explicit paths.
2. Once every group of the run is committed and before the run's PR opens
   (`opsx-apply-git` §4 step 6), `git switch <parent>` — the edit comes
   along — and open the spec PR as above. The run took the spec from an open
   spec PR → its `save` puts the edit there, no second PR and no step 3.
3. Check the code branch out again and go on. The code PR's body names the
   spec PR.

`opsx-scaffold`'s "Scaffold map" is the one section of `design.md` that
travels with code: it describes the files in that same PR.
