# `harness-stats` — reading the log nobody was reading

The harness log — every `*.jsonl` under `.claude/harness-log/` since
0.12.0 (a file per branch, and a file per run of a change-level check), plus the single `.claude/harness-log.jsonl` written before it
(written by all seven gates, both skip-forms
in `opsx-apply-git`, its two test steps — `e2e-replay` and
`integration`, 0.11.0 — and a failed dependency audit, `audit`, 0.12.0;
see each one's own log section and #U13) is
appended to on every run. Until this file existed, nothing ever read it
back. This is that read path: one deterministic snippet, callable on demand
or as part of the monthly harness-diet ritual (`README.md`'s
"Harness diet" section, #U16).

## When to run this

- On demand, whenever someone asks "how's the harness doing" / "what's our
  fix-loop rate" / "how much are we skipping".
- As the "before" and "after" measurement in the harness-diet ritual (skip
  one gate's delegation, or downgrade one gate's model via `.claude/
  harness.json`'s `models.*`, for a month, run this before and after,
  compare).
- Gate 6 (`harness-review`) prints a one-line digest of just the skipped
  fraction and escalation count every time it runs — see that skill's own
  `## Stats digest` section. This file is the full version of that number.

## What these numbers cannot tell you

Every metric here is computed over whatever changes happened to run — a
different set of changes before and after any comparison. There is no fixed
reference in it. So a gate that got worse and a stretch that simply had
fewer defects in it produce the same picture: fewer CONFIRMED, the same
PLAUSIBLE, less cost. Read as "no measurable difference", that is how a
downgrade that lost real accuracy gets kept.

Accuracy against a fixed reference is measured elsewhere — the `evals/` set
in this plugin's own repo, run on both models in one sitting (see its
README). This file answers what the harness *did*; that set answers whether
it was *right*. The harness-diet ritual needs both, and its step 0 exists so
the cheap one runs first.

## Why no model calls

Every metric below comes from three deterministic sources: a JSONL log, a
flat progress file, and a markdown checklist. None of them need a model to
read. Spawning a subagent (or even just asking the calling model to "look at
the log and summarize") to compute a cost metric would make the
measurement itself the largest line item it reports on — so this snippet is
plain shell, `jq` first, `python3`/`node` fallback if `jq` isn't installed,
matching the fallback chain this plugin's own `hooks/hooks.json` already
uses for JSON parsing.

## What it computes

1. **Runs and verdict distribution per gate** — how many times each of the
   seven gates and the two test steps (`e2e-replay`, `integration`) ran,
   broken down by verdict (`clean`/`plausible`/`confirmed`/`skipped`). The
   snippet groups by the `gate` field, so a new step's lines show up on
   their own line without any change here.
2. **Skipped fraction per gate** — the whole reason `opsx-apply-git`'s
   0-token prefilters (#35 trivial-diff, #36 Gate 6 precondition) exist is
   to skip delegations that would come back clean anyway. This is the
   number that says whether they're working.
3. **`durationMs` sum and median per gate** — total and typical wall-clock
   cost per gate.
4. **`fixIterations` distribution and `escalatedToHuman` count** — how many
   runs needed 0/1/2/... `debug-loop` attempts, and how many exhausted
   `maxFixAttempts` and stopped for a human instead.
5. **Share of `reviewConfidence: low`** — across every rated line (empty
   values, e.g. skip-forms, excluded from both sides of that ratio).
6. **VCR (Verified Completion Rate)** — `passing ÷ (passing + blocked)` from
   the *current* change's `tasks.md`, per `git-conventions.md`'s definition:
   `- [x]` lines are the passing set (the numerator); `blocked` tasks — the
   ones marked with `- [ ]` plus a `<!-- blocked: ... -->` marker on the
   same line (see `debug-loop`'s Escalate section — the checkbox is
   reverted to unchecked before the marker is written) — join passing tasks
   in the denominator. Tasks never started (`- [ ]`, no marker) count in
   neither the numerator nor the denominator. This reads `tasks.md`
   directly, not the log — the log has no per-task granularity.
7. **Rebuild Cost** — wall-clock time from the most recent `Clock-in:` line
   in `PROGRESS.md`'s `## Session log` section to the first gate run logged
   *after* that timestamp with a real pass (`verdict` is neither
   `"confirmed"` nor `"skipped"` — i.e. the first gate that actually
   completed and didn't fail, not the first log line of any kind). This is
   the "how long from resuming a session to green again" number the
   continuity work (#U3) exists to shrink.
8. **`tokensTotal` sum and median per gate** — the token-cost counterpart to
   `durationMs`, next to it in the same per-gate line (#U17 point 5). A
   cheap-per-second model that needs three times the steps can still be the
   more expensive one; `durationMs` alone can't show that, this can.
   `durationMs` sum and median likewise skip `skipped` lines. Only runs
   that actually ran count: `skipped` lines (whose `0` is true but
   says nothing about cost) and lines whose `tokensTotal` is `null` are left
   out of both sum and median. `n=` is how many runs were counted, `null=`
   how many ran but have no figure — their `tokensNote` says why. A `null=`
   above zero means the sum understates the gate's real cost.
9. **`skipReason` breakdown per gate** — for every skipped run, which
   closed-list reason it was (#U17 point 6). The gates' five: `UI and API
   not touched` (`UI not touched` before 0.17.0), `docs only`, `small change`, `harness config unchanged`, `no
   risk signals` (`deep-review`, added 0.5.0). `e2e-replay`'s six (0.11.0):
   `e2e not configured`, `no recorded scenarios`, `no scenarios for this
   change`, `no affected scenarios`, `docs only`, `replayed by web-qa`.
   `integration`'s three: `integration not configured`, `no fresh hook
   result`, `earlier link failed`. Before 0.10.2 the reasons were
   logged in Russian, so a log spanning that upgrade shows each reason as
   two separate buckets until the old lines age out of the window. The point of this over
   the plain `skippedPct` in item 2 above: a headline skip percentage reads
   as "the trivial-diff filter is working" even when it's entirely one
   rarely-relevant gate skipping itself for an unrelated reason and the
   filter it was meant to measure never fires at all.
10. **Findings outcomes** — for every `kind:"finding"` line
    (`skills/opsx-apply-git/references/log-findings.md`, #U17 point 7), a
    per-gate count of `fixed`/`rejected`/`deferred`. This is the one number
    that says whether a gate's findings are trustworthy or noise —
    without it, "gate said confirmed" and "gate was right" are
    indistinguishable. The counts mix CONFIRMED findings with PLAUSIBLE ones
    a human was asked about (a Case B run since 0.12.0), so a high
    `rejected` share can mean PLAUSIBLE notes the human waved off, not
    wrong CONFIRMED ones. These lines carry no `verdict`/`durationMs`, so they
    are excluded from every metric above (1-9) and counted here instead.
11. **Environment failures among `confirmed`** (0.11.0) — for `e2e-replay`,
    `integration` and `web-qa`: how many `confirmed` runs had `failureKind`
    `environment` (the check stopped before the code was ever tried). For
    `e2e-replay` and `integration` the field is on the verdict line; for
    `web-qa` it is on the `web-qa-flows` line. This is the number that says
    whether the environment check is earning its place: a high share means
    it keeps catching what `debug-loop` would otherwise have chased in the
    code.

## Empty or missing log

If neither `.claude/harness-log/` nor `.claude/harness-log.jsonl` has a line, say so in one
line and stop — VCR still runs on its own since it doesn't depend on the
log. Never let a missing log surface as a shell trace (`No such file or
directory`, a `jq` parse error) — that reads as a bug, not as "nothing's
been logged yet."

## The snippet

```bash
#!/bin/sh
# harness-stats: 0-token summary of the harness log, PROGRESS.md,
# and the current change's tasks.md. No model calls anywhere in this path.
# The log is every *.jsonl under .claude/harness-log/ (0.12.0), plus
# the single .claude/harness-log.jsonl an upgraded project still has. Gather
# them into one temporary file so everything below reads a single path.
LOG=$(mktemp)
trap 'rm -f "$LOG"' EXIT
{ awk 1 .claude/harness-log.jsonl; find .claude/harness-log -name '*.jsonl' -exec awk 1 {} +; } 2>/dev/null > "$LOG"

echo "=== VCR (Verified Completion Rate) ==="
if [ -f PROGRESS.md ]; then
  change=$(awk '/^## Current change$/{f=1;next} /^## /{f=0} f && /^- Change:/{sub(/^- Change: */,""); print; exit}' PROGRESS.md)
  tasks_file="openspec/changes/${change}/tasks.md"
  if [ -n "$change" ] && [ "$change" != "none" ] && [ -f "$tasks_file" ]; then
    passing=$(grep -cE '^- \[x\]' "$tasks_file")
    blocked=$(grep -cE '^- \[ \].*<!-- blocked:' "$tasks_file")
    denom=$((passing + blocked))
    if [ "$denom" -gt 0 ]; then
      vcr=$(awk -v p="$passing" -v d="$denom" 'BEGIN{printf "%.2f", p/d}')
      echo "  $change: $passing passing / $denom started = $vcr"
    else
      echo "  $change: no started tasks yet (nothing checked off, nothing blocked)"
    fi
  else
    echo "  no current change in PROGRESS.md, or its tasks.md isn't at the expected path — skipping"
  fi
else
  echo "  no PROGRESS.md in this repo — skipping (pre-#U3 repository, or init-harness hasn't run in update mode yet)"
fi
echo

if [ ! -s "$LOG" ]; then
  echo "harness-stats: the harness log is missing or empty — no gate-run stats to show yet. Run a change through opsx-apply-git first."
  exit 0
fi

# Most recent Clock-in in PROGRESS.md's Session log section, for Rebuild Cost.
clockin=""
if [ -f PROGRESS.md ]; then
  clockin=$(awk '/^## Session log$/{f=1;next} /^## /{f=0} f && /Clock-in:/{ln=$0} END{print ln}' PROGRESS.md \
    | sed -n 's/.*Clock-in: *\([0-9T:.Z-]*\).*/\1/p')
fi

echo "=== Gates, tokens, fix loop, review confidence, findings, Rebuild Cost ==="
if command -v jq >/dev/null 2>&1; then
  # Two-stage: `fromjson?` drops any line that isn't valid JSON (a partial
  # write from a killed process, say) instead of one bad line aborting the
  # whole slurp with a parse error — the python3/node branches below already
  # skip bad lines the same way, via their own try/except and try/catch.
  jq -R 'fromjson?' "$LOG" | jq -s -r --arg since "$clockin" '
    (map(select(has("kind") | not))) as $runs |
    (map(select(.kind == "finding"))) as $findings |
    ($runs | group_by(.gate)[] | {
      gate: .[0].gate, runs: length,
      verdicts: (group_by(.verdict) | map("\(.[0].verdict)=\(length)") | join(", ")),
      skippedPct: ((([.[] | select(.verdict=="skipped")] | length) / length * 100 * 10 | round) / 10),
      skipReasons: ([.[] | select(.verdict=="skipped") | (.skipReason // "")] | map(select(length > 0)) |
        group_by(.) | map("\(.[0])=\(length)") | join(", ")),
      durSumMs: ([.[] | select(.verdict != "skipped") | (.durationMs // 0)] | add // 0),
      durMedianMs: ([.[] | select(.verdict != "skipped") | (.durationMs // 0)] | sort |
        (if length == 0 then 0 elif (length % 2) == 1 then .[(length-1)/2] else (.[length/2 - 1] + .[length/2]) / 2 end)),
      tok: [.[] | select(.verdict != "skipped" and (.tokensTotal | type) == "number") | .tokensTotal],
      tokNull: ([.[] | select(.verdict != "skipped" and (.tokensTotal | type) != "number")] | length)
    } | .tokSumTotal = (.tok | add // 0) |
      .tokMedianTotal = (.tok | sort |
        (if length == 0 then 0 elif (length % 2) == 1 then .[(length-1)/2] else (.[length/2 - 1] + .[length/2]) / 2 end)) | "  \(.gate): \(.runs) runs (\(.verdicts)) — \(.skippedPct)% skipped" +
        (if (.skipReasons | length) > 0 then " [\(.skipReasons)]" else "" end) +
        ", durationMs sum=\(.durSumMs) median=\(.durMedianMs), tokensTotal sum=\(.tokSumTotal) median=\(.tokMedianTotal) (n=\(.tok | length), null=\(.tokNull))"),
    "",
    (($runs | group_by(.fixIterations // 0) | map("\(.[0].fixIterations // 0) attempt(s): \(length) run(s)") | join("; ")) as $dist |
      (($runs | [.[] | select(.escalatedToHuman == true)]) | length) as $esc |
      "  fixIterations distribution: \($dist)\n  escalatedToHuman=true: \($esc) run(s)"),
    "",
    (($runs | [.[] | select(.reviewConfidence == "low" or .reviewConfidence == "high")]) as $rated |
      if ($rated | length) == 0 then "  reviewConfidence: no rated reviews yet"
      else "  reviewConfidence: \((([$rated[] | select(.reviewConfidence == "low")] | length) / ($rated | length) * 100 * 10 | round) / 10)% low (\($rated | length) rated)"
      end),
    "",
    (if ($findings | length) == 0 then "  findings: none logged yet"
     else ($findings | group_by(.gate) | map(
         "  findings \(.[0].gate): " +
         (group_by(.outcome) | map("\(.[0].outcome)=\(length)") | join(", ")) +
         " (\(length) total)"
       ) | join("\n"))
     end),
    "",
    (map(select(.kind == "web-qa-flows" and .failureKind == "environment")) | length) as $wqEnv |
    (["e2e-replay", "integration", "web-qa"] | map(. as $g |
      ($runs | map(select(.gate == $g and .verdict == "confirmed")) | length) as $conf |
      (if $g == "web-qa" then $wqEnv
       else ($runs | map(select(.gate == $g and .verdict == "confirmed" and .failureKind == "environment")) | length) end) as $env |
      if $conf == 0 then "  environment failures \($g): no confirmed runs"
      else "  environment failures \($g): \($env) of \($conf) confirmed" end) | join("\n")),
    "",
    (if ($since // "") == "" then "  Rebuild Cost: no Clock-in found in PROGRESS.md — skipping"
     else
       ([$runs[] | select(.ts > $since and .verdict != "confirmed" and .verdict != "skipped")] | sort_by(.ts) | .[0].ts // "") as $firstPass |
       if $firstPass == "" then "  Rebuild Cost: clock-in \($since), no passed gate logged after it yet"
       else "  Rebuild Cost: clock-in \($since) -> first passed gate \($firstPass)"
       end
     end)
  '
elif command -v python3 >/dev/null 2>&1; then
  python3 - "$LOG" "$clockin" <<'PY'
import json, sys, statistics
from collections import defaultdict

log_path, since = sys.argv[1], sys.argv[2]
all_rows = []
with open(log_path) as f:
    for line in f:
        line = line.strip()
        if not line:
            continue
        try:
            all_rows.append(json.loads(line))
        except json.JSONDecodeError:
            continue

runs = [r for r in all_rows if "kind" not in r]
findings = [r for r in all_rows if r.get("kind") == "finding"]

def num(x):
    # Print 12500.0 as 12500, the way the jq and node branches do.
    return int(x) if float(x).is_integer() else x

by_gate = defaultdict(list)
for r in runs:
    by_gate[r.get("gate", "?")].append(r)
for gate in sorted(by_gate):
    entries = by_gate[gate]
    verdicts = defaultdict(int)
    for e in entries:
        verdicts[e.get("verdict", "?")] += 1
    verdict_str = ", ".join(f"{k}={v}" for k, v in sorted(verdicts.items()))
    skipped_pct = num(round(100 * verdicts.get("skipped", 0) / len(entries), 1))
    skip_reasons = defaultdict(int)
    for e in entries:
        if e.get("verdict") == "skipped" and e.get("skipReason"):
            skip_reasons[e["skipReason"]] += 1
    skip_str = f" [{', '.join(f'{k}={v}' for k, v in sorted(skip_reasons.items()))}]" if skip_reasons else ""
    ran = [e for e in entries if e.get("verdict") != "skipped"]
    durations = [e.get("durationMs", 0) or 0 for e in ran]
    tokens = [e["tokensTotal"] for e in ran
              if isinstance(e.get("tokensTotal"), (int, float)) and not isinstance(e.get("tokensTotal"), bool)]
    tok_null = len(ran) - len(tokens)
    print(f"  {gate}: {len(entries)} runs ({verdict_str}) — {skipped_pct}% skipped{skip_str}, "
          f"durationMs sum={num(sum(durations))} median={num(statistics.median(durations)) if durations else 0}, "
          f"tokensTotal sum={num(sum(tokens))} median={num(statistics.median(tokens)) if tokens else 0} "
          f"(n={len(tokens)}, null={tok_null})")

print()
fix_dist = defaultdict(int)
escalations = 0
for r in runs:
    fix_dist[r.get("fixIterations", 0) or 0] += 1
    if r.get("escalatedToHuman") is True:
        escalations += 1
dist_str = "; ".join(f"{k} attempt(s): {v} run(s)" for k, v in sorted(fix_dist.items()))
print(f"  fixIterations distribution: {dist_str}")
print(f"  escalatedToHuman=true: {escalations} run(s)")

print()
rated = [r for r in runs if r.get("reviewConfidence") in ("low", "high")]
if not rated:
    print("  reviewConfidence: no rated reviews yet")
else:
    low_pct = num(round(100 * sum(1 for r in rated if r["reviewConfidence"] == "low") / len(rated), 1))
    print(f"  reviewConfidence: {low_pct}% low ({len(rated)} rated)")

print()
if not findings:
    print("  findings: none logged yet")
else:
    findings_by_gate = defaultdict(list)
    for r in findings:
        findings_by_gate[r.get("gate", "?")].append(r)
    for gate in sorted(findings_by_gate):
        entries = findings_by_gate[gate]
        outcomes = defaultdict(int)
        for e in entries:
            outcomes[e.get("outcome", "?")] += 1
        outcome_str = ", ".join(f"{k}={v}" for k, v in sorted(outcomes.items()))
        print(f"  findings {gate}: {outcome_str} ({len(entries)} total)")

print()
wq_env = sum(1 for r in all_rows if r.get("kind") == "web-qa-flows" and r.get("failureKind") == "environment")
for gate in ("e2e-replay", "integration", "web-qa"):
    conf = [r for r in runs if r.get("gate") == gate and r.get("verdict") == "confirmed"]
    env = wq_env if gate == "web-qa" else sum(1 for r in conf if r.get("failureKind") == "environment")
    if not conf:
        print(f"  environment failures {gate}: no confirmed runs")
    else:
        print(f"  environment failures {gate}: {env} of {len(conf)} confirmed")

print()
if not since:
    print("  Rebuild Cost: no Clock-in found in PROGRESS.md — skipping")
else:
    passed_after = sorted(
        (r["ts"] for r in runs if r.get("ts", "") > since and r.get("verdict") not in ("confirmed", "skipped"))
    )
    if not passed_after:
        print(f"  Rebuild Cost: clock-in {since}, no passed gate logged after it yet")
    else:
        print(f"  Rebuild Cost: clock-in {since} -> first passed gate {passed_after[0]}")
PY
elif command -v node >/dev/null 2>&1; then
  node - "$LOG" "$clockin" <<'JS'
const fs = require('fs');
const [logPath, since] = process.argv.slice(2);
const allRows = fs.readFileSync(logPath, 'utf8').split('\n').filter(Boolean).map(l => {
  try { return JSON.parse(l); } catch { return null; }
}).filter(Boolean);

const runs = allRows.filter(r => !('kind' in r));
const findings = allRows.filter(r => r.kind === 'finding');

const byGate = {};
for (const r of runs) (byGate[r.gate] ||= []).push(r);
for (const gate of Object.keys(byGate).sort()) {
  const entries = byGate[gate];
  const verdicts = {};
  for (const e of entries) verdicts[e.verdict] = (verdicts[e.verdict] || 0) + 1;
  const verdictStr = Object.keys(verdicts).sort().map(k => `${k}=${verdicts[k]}`).join(', ');
  const skippedPct = Math.round((100 * (verdicts.skipped || 0) / entries.length) * 10) / 10;
  const skipReasons = {};
  for (const e of entries) if (e.verdict === 'skipped' && e.skipReason) skipReasons[e.skipReason] = (skipReasons[e.skipReason] || 0) + 1;
  const skipStr = Object.keys(skipReasons).length
    ? ` [${Object.keys(skipReasons).sort().map(k => `${k}=${skipReasons[k]}`).join(', ')}]` : '';
  const median = arr => {
    const s = [...arr].sort((a, b) => a - b);
    const mid = Math.floor(s.length / 2);
    return s.length === 0 ? 0 : (s.length % 2 ? s[mid] : (s[mid - 1] + s[mid]) / 2);
  };
  const ran = entries.filter(e => e.verdict !== 'skipped');
  const durations = ran.map(e => e.durationMs || 0);
  const tokens = ran.filter(e => typeof e.tokensTotal === 'number').map(e => e.tokensTotal);
  const tokNull = ran.length - tokens.length;
  console.log(`  ${gate}: ${entries.length} runs (${verdictStr}) — ${skippedPct}% skipped${skipStr}, ` +
    `durationMs sum=${durations.reduce((a, b) => a + b, 0)} median=${median(durations)}, ` +
    `tokensTotal sum=${tokens.reduce((a, b) => a + b, 0)} median=${median(tokens)} (n=${tokens.length}, null=${tokNull})`);
}

console.log();
const fixDist = {};
let escalations = 0;
for (const r of runs) {
  const fi = r.fixIterations || 0;
  fixDist[fi] = (fixDist[fi] || 0) + 1;
  if (r.escalatedToHuman === true) escalations++;
}
const distStr = Object.keys(fixDist).sort((a, b) => a - b).map(k => `${k} attempt(s): ${fixDist[k]} run(s)`).join('; ');
console.log(`  fixIterations distribution: ${distStr}`);
console.log(`  escalatedToHuman=true: ${escalations} run(s)`);

console.log();
const rated = runs.filter(r => r.reviewConfidence === 'low' || r.reviewConfidence === 'high');
if (rated.length === 0) {
  console.log('  reviewConfidence: no rated reviews yet');
} else {
  const lowPct = Math.round((100 * rated.filter(r => r.reviewConfidence === 'low').length / rated.length) * 10) / 10;
  console.log(`  reviewConfidence: ${lowPct}% low (${rated.length} rated)`);
}

console.log();
if (findings.length === 0) {
  console.log('  findings: none logged yet');
} else {
  const findingsByGate = {};
  for (const r of findings) (findingsByGate[r.gate] ||= []).push(r);
  for (const gate of Object.keys(findingsByGate).sort()) {
    const entries = findingsByGate[gate];
    const outcomes = {};
    for (const e of entries) outcomes[e.outcome] = (outcomes[e.outcome] || 0) + 1;
    const outcomeStr = Object.keys(outcomes).sort().map(k => `${k}=${outcomes[k]}`).join(', ');
    console.log(`  findings ${gate}: ${outcomeStr} (${entries.length} total)`);
  }
}

console.log();
const wqEnv = allRows.filter(r => r.kind === 'web-qa-flows' && r.failureKind === 'environment').length;
for (const gate of ['e2e-replay', 'integration', 'web-qa']) {
  const conf = runs.filter(r => r.gate === gate && r.verdict === 'confirmed');
  const env = gate === 'web-qa' ? wqEnv : conf.filter(r => r.failureKind === 'environment').length;
  console.log(conf.length === 0
    ? `  environment failures ${gate}: no confirmed runs`
    : `  environment failures ${gate}: ${env} of ${conf.length} confirmed`);
}

console.log();
if (!since) {
  console.log('  Rebuild Cost: no Clock-in found in PROGRESS.md — skipping');
} else {
  const passedAfter = runs.filter(r => (r.ts || '') > since && r.verdict !== 'confirmed' && r.verdict !== 'skipped')
    .map(r => r.ts).sort();
  if (passedAfter.length === 0) {
    console.log(`  Rebuild Cost: clock-in ${since}, no passed gate logged after it yet`);
  } else {
    console.log(`  Rebuild Cost: clock-in ${since} -> first passed gate ${passedAfter[0]}`);
  }
}
JS
else
  echo "harness-stats: none of jq, python3, node is available — cannot compute gate stats deterministically."
fi
```

ISO-8601 UTC timestamps (`ts` in the log, `Clock-in:` in `PROGRESS.md`) sort
and compare correctly as plain strings — no date parsing needed for the
Rebuild Cost comparison in any of the three branches.
