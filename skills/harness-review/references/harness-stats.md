# The harness's own numbers

`harness.mjs stats` reads the log under `.claude/harness-log/` (and the single
`.claude/harness-log.jsonl` of projects set up before 0.12.0), `PROGRESS.md`
and the current change's `tasks.md`. No model takes part: asking one to
summarize the log would make the measurement its own largest cost.

`<plugin folder>` is three levels above the folder you read this file from;
write its full path, without `..`:

```bash
node "<plugin folder>/skills/opsx-apply-git/scripts/harness.mjs" stats
```

Run it when someone asks how the harness is doing, and before and after the
monthly harness-diet experiment (`README.md`).

## What it prints

1. **Runs and verdicts per gate**, and the **share skipped**: whether the
   free checks before each gate save anything.
2. **Time and tokens per gate**, sum and median. Skipped runs don't count.
   `null=` is how many runs have no token figure: above zero, the sum is too
   low.
3. **Fix loops**: how many runs needed 0, 1, 2 … attempts, and how many ended
   with a human.
4. **Low confidence**: the share of reviews whose reviewer wasn't sure.
5. **Skip reasons per gate**. A good overall share can hide one gate that
   skips itself for a reason nobody meant.
6. **Findings**: `fixed`, `rejected`, `deferred` per gate. The one number that
   says whether a gate's findings are worth something. A run with a human also
   records the PLAUSIBLE findings they were asked about, so many `rejected`
   may be notes waved off, not wrong CONFIRMED ones.
7. **Environment failures** among `confirmed`, for `e2e-replay`, `integration`
   and `web-qa`: how often the environment check caught what a fix loop would
   have chased in the code.
8. **VCR** (Verified Completion Rate): ticked tasks ÷ (ticked + blocked) in
   the current change's `tasks.md`. Tasks nobody started don't count.
9. **Rebuild cost**: from the last clock-in in `PROGRESS.md` to the first gate
   that passed after it: how long it takes to get going again.

A missing or empty log is one line, not an error; VCR is still printed.

## What these numbers can't tell you

They cover whatever changes happened to run, a different set each time. A gate
that got worse and a month with fewer mistakes look the same here: fewer
CONFIRMED, less cost. Whether a gate is *right* is measured against a fixed
set, `evals/` in the plugin's own repository.
