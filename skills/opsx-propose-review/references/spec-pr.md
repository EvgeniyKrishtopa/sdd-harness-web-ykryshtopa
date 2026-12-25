# The spec PR

A change's spec and its code go in separate PRs, spec first. Code starts only
after the spec PR has merged. Committing and pushing the spec branch is a
documented override, like the one `opsx-apply-git` has at group boundaries.

## Parent branch

The one the change's code PRs go into:

- `PROGRESS.md`'s `## PR target` names a branch → that one.
- On `main`/`master` otherwise → create `<type>/<change>` from it and
  `git push -u origin` it.
- On a leftover group, archive or spec branch → find the parent as
  `opsx-apply-git`'s `references/parent-branch.md` says.
- Any other branch → it is the parent.

## Open the PR

1. From the parent, `git checkout -b chore/spec-<change>`. A later revision
   gets a new branch: `chore/spec-<change>--2`, then `--3`. The double hyphen
   keeps it apart from a change whose own name ends in a number. Uncommitted
   spec files come along.
2. Stage the spec by explicit paths: `openspec/changes/<change>/`, a decision
   record written for this change, and this change's new files under
   `.claude/harness-log/`. No source or test files.
3. Commit `docs(<change>): spec` with what changed and the reviews' outcomes,
   then `git push -u origin <branch>`.
4. Read `forge` from `.claude/harness.json`. `"other"` → print the branch and
   the parent for the user to open the PR by hand. Otherwise
   `gh pr create --base <parent>`. The human merges it.
5. `git checkout <parent>`. The new spec files leave the working tree with
   the branch: they come back when the parent is synced after the merge.

Revising the spec while its PR is still open → check that branch out again,
commit and push there. No second PR.

## A requirement changed while code was being written

The edit goes in a spec PR of its own, not in the code PR:

1. Keep the spec edit uncommitted and out of the group's commits: stage those
   by explicit paths.
2. Once every group of the run is committed and before the run's PR opens
   (`opsx-apply-git` §4 step 6), `git checkout <parent>` — the edit comes
   along — and open the spec PR as above.
3. Check the code branch out again and go on. The code PR's body names the
   spec PR and says it merges first.

`opsx-scaffold`'s "Scaffold map" is the one section of `design.md` that
travels with code: it describes the files in that same PR.
