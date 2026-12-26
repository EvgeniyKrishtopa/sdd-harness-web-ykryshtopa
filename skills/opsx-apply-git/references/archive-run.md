# §5 — auto-archiving once the run's own PR has merged

Read this when the change has no pending tasks left and §4 has already
opened this run's PR. It does not apply on any earlier run.

## Why this waits for the merge

Archiving mutates the parent branch's `openspec/changes/` tree. Doing that
before the run's own PR (opened in §4 step 6) has merged opens a second PR
into the same parent whose content depends on the first — if the run's PR is
later rejected or reworked, an already-opened archive PR would have archived
a change that was never actually accepted (#19).

## The procedure

1. Check the run's PR state. `.claude/harness.json`'s `forge` is `"other"`
   → ask the human directly: has this run's PR merged? Anything else
   (`"github"`, or absent — a manifest written before 0.6.0) → `gh pr view
   <branch-or-number> --json state --jq .state`. Either source resolves to
   the same three outcomes, not two:
   - **`MERGED`** (or the human confirms it) → sync the parent (§3, "Syncing the parent"). Then two checks,
     before any archive branch exists: a `- [ ]` line left in the synced
     `tasks.md`, such as a `Rework:` group from a spec revision → do not
     archive, go back to §2 (a task the human called obsolete → ask); the
     change still has an open spec PR (the `gh pr list` command in
     `parent-branch.md`; `forge` `"other"` → ask) → stop. Both clear →
     cut the archive branch off the now-current parent tip, which contains
     this run's work: `git checkout -b chore/archive-<change-name>`.
   - **`OPEN`** (or the human says not yet) → stop here and report — the
     change is fully implemented and its PR is open, but archiving waits on
     that merge. To resume once a human has merged it, re-invoke
     `opsx-apply-git` on **this run's own branch**: §1 step 1 sees its PR
     `MERGED`, switches to the PR's base branch by itself and comes back to
     this step.
   - **`CLOSED`** and not merged (or the human says it was rejected or
     reworked) → do **not** wait for a merge that isn't coming — stop and
     ask the human what to do with the change instead (re-open, rework, or
     abandon the archive entirely).
2. Run the script call from `SKILL.md` §5 step 2. It merges the change's
   `specs/` into `openspec/specs/`, moves the folder to the archive and
   prints where. It refuses, with nothing changed, when:
   - a task is unticked. The human called it obsolete in step 1 → run again
     with `--with-open-tasks`;
   - a spec edit doesn't fit `openspec/specs/`, for example because another
     change renamed that requirement. Show the user the reason and the fix in
     this change's `specs/`, then run again.

   If `docs/deferred.md` has a
   `## <change-name>` heading, add the "Archived at" line under it now
   (`deferred-log.md`, write 3). Open entries stay open.
3. Commit the archive move (`chore: archive <change-name>`), including
   `docs/deferred.md` when step 2 changed it — this is a
   second, narrower override of "never commit without being asked," same
   justification as §3's per-group commit override.
4. Push the archive branch. Same `forge` branch as §4 step 6.3: `"other"` →
   print the archive branch name and the parent branch instead of opening a
   PR; otherwise (`"github"`, or absent) open a PR into the parent
   (`gh pr create`). Leave it open.
5. Clock out in `PROGRESS.md` one final time for this change, with
   `SKILL.md` §4 step 7's script call: `--change none`, `--branch` the
   archive branch, `--last-commit` the archive commit, `--done` every group,
   no `--next`. The script prunes this change's `## Paused changes` line the
   same way. Nothing to commit: `PROGRESS.md` is gitignored, local to this
   machine (`progress-template.md`). Then report the full session: every group
   completed with PR URLs, final `N/N tasks complete`, archive location,
   archive PR URL.
