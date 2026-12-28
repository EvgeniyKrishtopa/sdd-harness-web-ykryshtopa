# The web-qa log lines: what goes in each value

Read from `SKILL.md` "Log this gate's run".

## The verdict line

- `--verdict`: `clean` when everything passed the first time; `confirmed` for
  any FAIL found along the way, even one fixed since, and for an environment
  failure; `skipped` when no pass applied.
- `--duration-ms`: the wall-clock time of the whole gate, fix loop included.
- `--tokens`: `subagent_tokens` from the agent's `<usage>` block. Write the
  line only once it has arrived. It never does → `null` with `--tokens-note`
  saying why; never `0`, never an estimate.
- Both passes ran → still one line: `confirmed` when either found a FAIL, the
  tokens of both added up, the lower confidence, the browser pass's model.
- `--fix-iterations`: the attempts `debug-loop` reports, summed over its
  invocations. `--escalated` when it ran out of them.

## The flows line

Right after the verdict line, whenever the gate ran.

- `--recorded`: only flows whose file was written and passed the three runs of
  `recording-rules.md` rule 4.
- `--declined`: every other flow the human was asked about, including a "yes"
  that never became a file. `code-review` reads both, so it never reminds the
  human of a flow they already decided on.
- An environment failure stopped the gate → `--failure-kind environment`.
- Nothing recorded and nothing declined, or only the API pass ran → call it
  without the lists. The line still says that the gate ran.

A failed write never blocks the gate: say so and go on.
