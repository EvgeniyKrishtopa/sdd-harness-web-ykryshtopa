# §5: bringing the finished change to main

Read this when the change has no pending tasks left and the last run's PR is
open or merged. `<skill folder>` is the folder above the one you read this
file from; write its full path, without `..`.

The runs' pull requests go into the change's own branch, so until this step
main has none of the work and nobody has looked at it as a whole.

## 1. The last run's PR

`forge` is `"other"` → ask the human whether it has merged. Otherwise
`gh pr view <branch-or-number> --json state --jq .state`. Three outcomes:

- **`MERGED`** → sync the parent. A `- [ ]` line left in the synced
  `tasks.md`, such as a `Rework:` group from a spec revision → the change
  isn't finished, back to `SKILL.md` §2 (a task the human called obsolete →
  ask). The change still has an open spec PR (the `gh pr list` command in
  `parent-branch.md`; `"other"` → ask) → stop and name it.
- **`OPEN`** → comments on it → `pr-comments.md`. None → report that the
  change is implemented and waits for this merge, clock out and stop. The next
  `opsx-apply-git` on this branch comes back here by itself.
- **`CLOSED`** without a merge → the merge isn't coming. Stop and ask what to
  do with the change.

**The parent is the main branch itself** (`PROGRESS.md`'s `## PR target`) →
every run already went into main. Skip steps 2 and 3.

## 2. Check the whole change

On the parent, in this order:

1. Main has moved on (`git rev-list --count HEAD..<main>` above 0) →
   `git merge --no-edit <main>`. A conflict → `git merge --abort`, name the
   files and ask.
2. The project's typecheck, lint and tests with coverage.
3. More than one run in the change → `sdd-harness-web-ykryshtopa:code-review`
   on the range `node "<skill folder>/scripts/harness.mjs" task-base --change '<change>'`
   prints, as the final run. Each run was reviewed on its own; this looks for
   what only shows between them: the same helper written twice, a field
   renamed in one place, a check one run added and another goes around. One
   run → its review already saw everything.

A finding to fix → a `fix/<change>-final` branch off the parent and a PR into
the parent, as in any run; then come back to step 1.

## 3. The PR into main

Push the parent, then open the PR from it into the main branch (`forge`
`"other"` → print the branch, the target and the text). The body:

- **What changed and why**: 3-5 plain sentences about the whole change;
- **Runs**: one line per run's PR, with its link;
- **Review trail**: as in `log-findings.md`, for step 2's checks, plus every
  finding of the change that stayed open or was deferred.

The human merges it.

## 4. The archive

Not now, and not in a PR of its own. The next change's `opsx-propose-review`
finds this one finished and moves it to the archive in its own spec PR: that
PR holds documents only, so spec and code still stay apart.

The user wants it archived without a next change → a `chore/archive-<change>`
branch off the main branch once the PR of step 3 has merged, then "Archive a
finished change" below, and a PR into main.

## 5. Clock out

`SKILL.md` §4 step 7's call with `--change none`, `--branch` the parent,
`--last-commit` its last commit, `--done` every group, and one `--next`: the
human merges the PR into main. Then report: every group with its PR, the PR
into main, and that the archive goes with the next change's spec.

## Archive a finished change

```bash
node "<skill folder>/scripts/changes.mjs" archive --change '<change>'
```

It merges the change's `specs/` into `openspec/specs/`, moves the folder to
the archive and prints where. It refuses, with nothing changed, when:

- a task is unticked. The human called it obsolete → run again with
  `--with-open-tasks`;
- a spec edit doesn't fit `openspec/specs/`, for example because another
  change renamed that requirement. Show the reason and the fix in this
  change's `specs/`, then run again.

`docs/deferred.md` has a `## <change>` heading → add the "Archived at" line
under it (`deferred-log.md`, write 3). Open entries stay open. Commit all of
it on its own: `chore: archive <change>`.
