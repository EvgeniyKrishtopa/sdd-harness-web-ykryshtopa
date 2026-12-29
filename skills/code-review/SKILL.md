---
name: code-review
description: Reviews a run's commits for bugs, simplification and missing tests against this project's standards (Gates 4 and 5), and adds a security and architecture pass when a free check finds risk. Use once per run, before pushing, or to re-check a range of commits; --fix applies the findings.
---

Run **Gate 4** (code review) and **Gate 5** (test coverage) in one delegation,
plus a deep review when the changes carry risk.

## When

Once per run, not once per group: `opsx-apply-git` calls this from its §4
step 2, after every group is committed and Gate 3 is done, unless its §4
step 1 found the change too small. It hands over a commit range,
`<parent>..HEAD`, and says whether this is the change's final run. Called by
the user → take the range they name, else the current branch against its
parent.

## 1. Collect the context (0 tokens)

```bash
node "${CLAUDE_PLUGIN_ROOT}/skills/opsx-apply-git/scripts/harness.mjs" review-context --range <range> --change '<change-slug>' --final
```

`<range>` is the one you were handed. `--final` only on the change's final run: no `- [ ]` task left in `tasks.md`
once this run is counted, except those with a `<!-- blocked: … -->` marker.
Only blocked ones left → say so to the user next to the verdict. No OpenSpec
change → leave `--change` out.

It prints up to four sections. Each has an "unavailable" answer of its own;
pass that on as it is, never as "nothing found".

- `## Risk`: whether `deep-reviewer` runs. `risk=none` → no. `risk=path` or
  `risk=content`, with files → yes. `prefilter unavailable` → yes, on the whole
  range, and say so in the report. What the signals are and why:
  `references/deep-review.md`.
- `## Library docs`: `context7=none` → nothing to do. Names → follow
  `${CLAUDE_PLUGIN_ROOT}/skills/opsx-apply-git/references/context7-lookup.md`;
  a name under `already checked` needs no second call.
- `## Requirements`: which requirements have a test
  (`references/traceability-prefilter.md`).
- `## Test gaps`: the input for rule CR-14 (`references/cr-14-context.md`).

Then find the test plan: `openspec/changes/<change>/.route` says `short` → the
`## Test Plan` section of `proposal.md`; `full`, or no such file →
`test-plan.md` in the same folder. None → tell the reviewer there is no plan.

## 2. Delegate

Hand over the range, never the diff's text: the agents run `git diff` on it
themselves. Read `.claude/harness.json` for the values below; a missing file
or key never blocks the gate.

- **`code-reviewer`** (`Agent` tool), with `model` from `models.code` (none →
  the agent's own), and in the task: the range, whether it is the final run,
  whether Gate 5 applies, the four sections above, the test plan or its
  absence, the acceptance criteria, `testRunner`, `coverageThreshold`,
  `framework` and `disabledRules`. Gate 5 doesn't apply only when the range
  changes documents or configuration alone.
- **`deep-reviewer`**, only as `## Risk` says, or always when the caller hands
  over `depth=max` (a quick change; its reasons are then the signal), with `model` from `models.deep`,
  the range, `disabledRules`, and the signal with its files: that is the only
  clue it has about why it was called.

Both can run at the same time.

## 3. The result

`code-reviewer` returns a Gate 4 and a Gate 5 section, `deep-reviewer` one
more. The same rules hold for all three.

- **CONFIRMED** → show it and ask whether to fix now or continue. "Fix now"
  runs through the **`debug-loop`** skill (reproduce, isolate, diagnose, fix,
  reverify), one invocation for all sections, bounded by `maxFixAttempts`.
  Every fix is a new commit on the run's branch, never an amend, and the
  project's typecheck, lint and tests run again before the push. Attempts ran
  out → report only, no `blocked` marker, no push.
- **PLAUSIBLE** → a run with a human asks about each one; an isolated batch
  writes them into the report and the PR
  (`${CLAUDE_PLUGIN_ROOT}/skills/opsx-apply-git/references/plausible-fix.md`).
- **Clean** → back to the caller.

`--fix` → apply the findings the user picks.

## 4. Log

Three lines, after the verdict and once the agents' `<usage>` figures are in:

```bash
node "${CLAUDE_PLUGIN_ROOT}/skills/opsx-apply-git/scripts/harness.mjs" log --change '<change-slug>' --group '<groups>' --gate code-review --verdict <clean|plausible|confirmed> --duration-ms <ms> --tokens <subagent_tokens> --model <model> --confidence <high|low> --context7-lookups <n> --fix-iterations <n>
node "${CLAUDE_PLUGIN_ROOT}/skills/opsx-apply-git/scripts/harness.mjs" log --change '<change-slug>' --group '<groups>' --gate test-coverage --verdict <clean|plausible|confirmed> --tokens null --tokens-note 'counted on the code-review line' --model <model> --confidence <high|low>
node "${CLAUDE_PLUGIN_ROOT}/skills/opsx-apply-git/scripts/harness.mjs" log --change '<change-slug>' --group '<groups>' --gate deep-review --verdict <clean|plausible|confirmed> --duration-ms <ms> --tokens <subagent_tokens> --model <model> --confidence <high|low> --context7-lookups <n>
```

- A part that didn't run: `--verdict skipped --skip-reason` with `'docs only'`
  for `test-coverage` or `'no risk signals'` for `deep-review`, and none of
  the figures. The line is written every time: a check that logs only when it
  runs looks the same as one that broke.
- `--tokens` comes from that agent's own `<usage>` block. It never arrived →
  `null` with `--tokens-note` saying why; never `0`, never an estimate.
- `--fix-iterations` counts `debug-loop`'s attempts for all sections, on the
  first line only; add `--escalated` there when they ran out.
- `--confidence` and `--context7-lookups` are what the agents state in their
  answers.

A failed write never blocks the gate: say so and go on.
