# Installing, adding or updating a package

Referenced from `SKILL.md` §2 and from the `quick-change` skill.

**This is the human's step.** The project's `permissions.deny` forbids the
agent every install command, on purpose: a package runs its own scripts on
install. Stop and warn, in one message: what the task needs installed, why the
agent doesn't run it, and the exact command to run in the prompt, e.g.
`! npm install zod@4.1.0` (the project's package manager, the version the task
names).

Wait for the human. Once they say it ran, check the lockfile changed
(`git status --porcelain` lists it):

- **Changed** → go on: typecheck, lint, tests.
- **Unchanged** → don't go on. Say so and ask again with the same command: the
  checks would fail on a missing package, and `debug-loop` cannot fix what only
  an install can.
- **The human declines** → stop and say so.

Never route around the deny: no other package manager, no `npm update`, no
`npx`, no editing the lockfile by hand.
