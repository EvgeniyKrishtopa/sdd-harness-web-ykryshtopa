# Git Conventions

## Branch naming

`<type>/<short-description>` where `type` is one of `feature`, `fix`,
`chore`, `refactor`. One branch per OpenSpec change (parent), plus one
short-lived branch per task group or isolated batch (see `opsx-apply-git`).

## Commit messages — Conventional Commits

`<type>(<scope>): <summary>`, body covering what changed, why, how it was
validated (each gate's outcome), and remaining risks.

## OpenSpec task granularity

Commit once per numbered group in `tasks.md`. One group = one branch = one
session boundary for `opsx-apply-git`.

## Where an agent commits without being asked

This list overrides the general "never commit without being asked" default,
and nothing outside it does:

- a finished task group, with its fixes from review;
- a `blocked` marker or a deferred entry the run leaves behind;
- a review fix the human agreed to;
- the run's check log (`.claude/harness-log/`);
- a scaffold (`opsx-scaffold`), after its file map is approved;
- the spec PR below;
- the end of a chore run;
- the archive move, after the run's PR has merged.

## Spec and code in separate PRs

A change's spec goes in its own `chore/spec-<change>` PR into the parent
branch. Code is written only after it merges. A requirement that changes
later, even after the code is built, gets another spec PR, and the reworked
code its own.

## Small tasks outside OpenSpec

A small task with no OpenSpec change (a dependency bump, a config tweak, a
one-file fix) goes on its own `chore/<slug>` branch off the main branch,
through the same checks, log and PR shape as a normal run — see
`opsx-apply-git`'s `references/chore-run.md`.

## AI commit discipline

Every commit an agent makes documents: what changed, why, how it was
verified (gate outcomes, test results), and known remaining risk. Never
`--no-verify` past a failing pre-commit or pre-push hook — fix the root
cause instead.

## Project-level WIP=1

`opsx-apply-git` already keeps WIP=1 *within* a run (one run per invocation,
never chained in the same session). Nothing enforced it *across* runs: do
not start `openspec propose` for a new change while a previous one is still
unarchived, unless it's been explicitly paused with a reason recorded in
`PROGRESS.md` — otherwise the project drifts into either overreach (several
changes started, none finished) or under-finish (code everywhere, green
nowhere). `opsx-propose-review` checks this deterministically and asks
before proceeding; it never blocks outright.

**VCR (Verified Completion Rate)**: `passing ÷ (passing + blocked)` — tasks
marked `- [x]` divided by tasks that have actually been started (`- [x]` plus
`<!-- blocked: ... -->`, #U4). Not started (`- [ ]`, no marker) doesn't count
in either the numerator or the denominator. Computed by hand or by
`harness-stats` (#U14) — no separate mechanism for it in this release.
