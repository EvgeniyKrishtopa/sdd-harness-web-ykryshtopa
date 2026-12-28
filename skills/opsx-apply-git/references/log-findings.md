# The run's findings, its Review trail and the log commit

Referenced from `SKILL.md` §4 step 6. `<skill folder>` is the folder above
the one you read this file from; write its full path, without `..`.

## The log

One file per branch under `.claude/harness-log/`, written only by
`scripts/harness.mjs`: it picks the file, the time and the fields itself.
Each gate writes one line with its verdict; the steps that own a line name the
command. Two kinds of line carry no verdict: a finding (below) and `web-qa`'s
list of recorded flows.

A failed write never blocks a run: say so and go on.

## Findings

Track every CONFIRMED finding and what became of it as the run goes, across
`web-qa`, `code-review`, `test-coverage`, `deep-review`, `harness-review` and
`e2e-replay` (one per red scenario). In a run with a human, every PLAUSIBLE
finding put to them counts too. Now, before the PR, write one line for each:

```bash
node "<skill folder>/scripts/harness.mjs" log-finding --change '<change>' --gate '<gate>' --finding '<short description>' --outcome fixed --rule CR-01
```

- `--outcome`: `fixed` — the fix is committed; `rejected` — a human looked and
  chose not to act; `deferred` — the fix loop ran out of attempts.
- `--rule`: the finding's rule code (`CR-…`, `SR-…`, `DR-…`); leave it out when
  the gate has none.
- The description is copied text: single quotes, as in `command-hygiene.md`.

No such findings → write nothing. Keep the list in this session: the log also
holds earlier runs' findings, with nothing to tell the runs apart.

Two gates write findings on their own timing, before any code exists:
`spec-clarify` (`fixed` or `deferred`) and `spec-review`'s readiness checklist
(all three outcomes).

## The "Review trail" section

Right after "What changed and why" in the PR body. Four parts, readable in
under a minute:

1. **Change**: one line with a link to `openspec/changes/<change>/`.
2. **Checks**: six lines at most, one per check: `architecture-review`,
   `spec-review`, `web-qa`, `code-review`, `test-coverage`, `harness-review`.
   The last four are this run's own verdicts. The first two ran before the
   code, maybe in another session:
   ```bash
   node "<skill folder>/scripts/harness.mjs" log-last --change '<change>' --gate architecture-review,spec-review
   ```
   A skipped check carries its reason; print it as it is. No line for a check →
   say so instead of leaving the check out.
3. **Findings**: from the list above: rule, one line, outcome. In an isolated
   batch add the PLAUSIBLE ones, marked "not checked by a human". More than ten
   → the first ten and "...and `<N>` more, see `.claude/harness-log/`". None →
   say so.
4. **Deferred**: every line under `## Open Questions` in `proposal.md` as it
   is, then this change's open entries in `docs/deferred.md`
   (`deferred-log.md`, "Reading it for the PR body"). None → say so.

## Committing the log

After the section is written and before the PR opens (`SKILL.md` §4 step 6.2):

```bash
git add .claude/harness-log/
git commit -m 'chore: log the checks of this run'
git push
```

The whole folder: the checks that ran on the parent branch left files of their
own there, and nothing else commits them. This is the run's last commit; it
isn't folded into an earlier one, because the gates write after every group is
committed.
