# Reviewing the run: what to hand over and what to do with the answer

Referenced from `SKILL.md` §4 steps 2 and 3.

## What `code-review` gets (step 2)

The commit range `<parent>..HEAD` and whether this is the change's final run.
Never the diff itself, and no file with it: the reviewers run `git diff` on
the range themselves.

- **Case A**: the range covers every group of the batch.
- **Case B**: it covers the one group, which is the whole run.

Skip the test-coverage section only when the range changes documents or
configuration alone. A run that ships source with no tests is what that
section exists to catch.

## What its answer means

**CONFIRMED** → pause and ask: fix now or continue. "Fix now" goes through the
`debug-loop` skill, bounded by the manifest's `maxFixAttempts`.

- The fix is a new commit on the run's branch, never an amend: later groups
  may be built on the flawed one. Run typecheck, lint and tests again after
  it, over everything, before the push.
- `maxFixAttempts` used up → every group is already committed, so there is no
  task line for a `blocked` marker. Leave the branch as it is, don't push,
  report each attempt's hypothesis, clock out (`SKILL.md` §4 step 7) and stop.

**PLAUSIBLE** → Case B (and a quick change): ask about each one,
`plausible-fix.md`. Case A: nobody is there to ask, so they go into the PR's
Review trail and the report, and the run goes on.

**`reviewConfidence: low`** from `code-reviewer` or `deep-reviewer`, nothing
CONFIRMED → doesn't stop anything. Case A: print the reviewer's reason in the
chat before the push. Case B: the human reads it in the report anyway.

## After `harness-review` (step 3)

It looks at the whole change, since earlier runs may have touched the
configuration and their pull requests are merged already. An approved finding
is fixed in a commit of its own, `chore: harness review — <summary>`, staging
exactly the files the fix touched. They can only be `CLAUDE.md`/`AGENTS.md`,
`.claude/harness.json`, `.claude/settings.json`, `.claude/docs/**`,
`.husky/**` and `openspec/config.yaml`.
