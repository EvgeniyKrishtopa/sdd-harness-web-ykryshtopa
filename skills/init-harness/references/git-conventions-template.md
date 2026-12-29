# Git Conventions

## Branch naming

`<type>/<short-description>` where `type` is one of `feature`, `fix`,
`chore`, `refactor`. One branch per OpenSpec change (parent), plus one
short-lived branch per run of `opsx-apply-git`, named with the task groups it
takes: `feature/export-g4-5`. One run = one branch = one PR into the parent;
the last step of a change is a PR from the parent into the main branch.

The agent creates these branches and switches to them without asking, and
names each new one in one line. It asks only when it can't tell which branch
is the parent.

## Commit messages — Conventional Commits

`<type>(<scope>): <summary>`, body covering what changed, why, which checks
ran before the commit (typecheck, lint, tests), and remaining risks. The
reviews run after the commits, so their outcomes are written in the PR.

## OpenSpec task granularity

Commit once per numbered group in `tasks.md`. A run takes one group that needs
a human, or up to five isolated ones; a new run starts in a new session.

## Where an agent commits without being asked

This list overrides the general "never commit without being asked" default,
and nothing outside it does:

- a finished task group, with its fixes from review;
- a `blocked` marker or a deferred entry the run leaves behind;
- a review fix the human agreed to, comments on a PR included;
- `package.json` and the lockfile after the human installed a package;
- the run's check log (`.claude/harness-log/`);
- a scaffold (`opsx-scaffold`), after its file map is approved;
- the spec PR below;
- a quick change (`quick-change`): its commit, its fixes, its description PR;
- the archive move of a finished change, in the next change's spec PR.

## Spec and code in separate PRs

A change's spec goes in its own `chore/spec-<change>` PR into the parent
branch, its code in another PR into the same branch. Code doesn't wait for
the spec PR's merge, and either may merge first. The code PR never carries the
spec: at most ticks in `tasks.md`, once the spec is merged. A requirement that
changes later, even after the code is built, gets another spec PR, and the
reworked code its own.

## Small tasks outside OpenSpec

A small task with no OpenSpec change (a dependency bump, a config tweak, a
one-file fix) goes through the `quick-change` skill: its own `chore/<slug>`
branch off the main branch, checks as deep as the change needs, the same log
and PR shape as a normal run. It changes a requirement → the edit to
`openspec/specs/` is a second PR, `chore/<slug>-description`.

## AI commit discipline

Every commit an agent makes documents: what changed, why, which checks it
passed, and known remaining risk, and claims nothing that hasn't run yet. Never
`--no-verify` past a failing pre-commit or pre-push hook — fix the root
cause instead.

## Project-level WIP=1

`opsx-apply-git` already keeps WIP=1 *within* a run (one run per invocation,
never chained in the same session). The same holds *across* changes: do
not start `opsx-propose-review` for a new change while a previous one still has
open tasks, unless it's been explicitly paused with a reason recorded in
`PROGRESS.md` — otherwise the project drifts into either overreach (several
changes started, none finished) or under-finish (code everywhere, green
nowhere). `opsx-propose-review` checks this deterministically and asks
before proceeding; it never blocks outright.

**VCR (Verified Completion Rate)**: `passing ÷ (passing + blocked)` — tasks
marked `- [x]` divided by tasks that have actually been started (`- [x]` plus
`<!-- blocked: ... -->`). Not started (`- [ ]`, no marker) doesn't count
in either the numerator or the denominator. `harness-review`'s statistics
print it.
