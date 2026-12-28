#!/usr/bin/env bash
# harness-log.sh -- the harness log as `harness.mjs log*` writes and reads it:
# the file each check appends to, the exact fields of every line, and the
# merges the per-run files exist for.
#
# Usage: bash tests/harness-log.sh   (from the plugin root)
set -u

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SCRIPT="$ROOT/skills/opsx-apply-git/scripts/harness.mjs"
pass=0; fail=0
ok()  { printf '  [PASS] %s\n' "$1"; pass=$((pass + 1)); }
bad() { printf '  [FAIL] %s\n' "$1"; fail=$((fail + 1)); }
check() { if [ "$3" = "$2" ]; then ok "$1"; else bad "$1 (expected '$2', got '$3')"; fi; }

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

new_repo() { # new_repo <name> <branch>
  repo="$WORK/$1"; mkdir -p "$repo"
  git -C "$repo" init -q -b "$2"
  git -C "$repo" config user.email t@example.com; git -C "$repo" config user.name t
  git -C "$repo" commit -q --allow-empty -m base
}
h() { (cd "$repo" && node "$SCRIPT" "$@" 2>&1); }
last_line() { tail -n 1 "$repo/.claude/harness-log/$1"; }
fields() { node -e 'console.log(Object.keys(JSON.parse(process.argv[1])).join(","))' "$1"; }
field() { node -e 'console.log(JSON.stringify(JSON.parse(process.argv[1])[process.argv[2]]))' "$1" "$2"; }

echo "-- which file, which fields --"
new_repo lines feature/add-login
h log --change x --gate code-review --group 1-2 --verdict clean --duration-ms 5 --tokens 100 --model sonnet --confidence high --context7-lookups 2 >/dev/null
check "a/b branch -> a--b.jsonl" yes "$([ -f "$repo/.claude/harness-log/feature--add-login.jsonl" ] && echo yes)"
line=$(last_line feature--add-login.jsonl)
check "verdict line" "ts,change,group,gate,verdict,skipReason,durationMs,tokensTotal,tokensNote,model,reviewConfidence,fixIterations,escalatedToHuman,context7Lookups" "$(fields "$line")"
check "ts has no milliseconds" yes "$(field "$line" ts | grep -qE '^"[0-9-]{10}T[0-9:]{8}Z"$' && echo yes)"

h log --change x --gate code-review,test-coverage,deep-review --verdict skipped --skip-reason 'small change' >/dev/null
check "one call logs three skipped checks" 4 "$(wc -l < "$repo/.claude/harness-log/feature--add-login.jsonl" | tr -d ' ')"
check "a skipped check costs nothing" 0 "$(field "$(last_line feature--add-login.jsonl)" tokensTotal)"

h log --change x --gate e2e-replay --verdict confirmed --failure-kind app --scope affected --scenarios 3 --tokens null --tokens-note 'debug-loop ran inline' --fix-iterations 1 >/dev/null
line=$(last_line feature--add-login.jsonl)
check "replay line" "ts,change,group,gate,verdict,skipReason,durationMs,tokensTotal,tokensNote,model,reviewConfidence,fixIterations,escalatedToHuman,scope,scopeReason,scenarios,failureKind" "$(fields "$line")"
check "an unknown token figure is null, not 0" null "$(field "$line" tokensTotal)"
h log --change x --gate integration --verdict clean --tokens 0 >/dev/null
check "integration line" "ts,change,group,gate,verdict,skipReason,durationMs,tokensTotal,tokensNote,model,reviewConfidence,fixIterations,escalatedToHuman,failureKind" "$(fields "$(last_line feature--add-login.jsonl)")"

h log-finding --change x --gate deep-review --outcome fixed --rule DR-02 --finding 'the `id` isn'"'"'t checked' >/dev/null
line=$(last_line feature--add-login.jsonl)
check "finding line" "ts,change,kind,gate,finding,outcome,ruleNumber" "$(fields "$line")"
check "a finding keeps its quotes and backticks" "\"the \`id\` isn't checked\"" "$(field "$line" finding)"
h log-flows --change x --recorded '[{"flow":"sign in","file":"a.spec.ts"}]' --declined '["sign out"]' >/dev/null
check "flows line" "ts,change,kind,gate,recordedFlows,declinedFlows,failureKind" "$(fields "$(last_line feature--add-login.jsonl)")"

echo "-- wrong calls are refused and write nothing --"
before=$(wc -l < "$repo/.claude/harness-log/feature--add-login.jsonl")
refused() { name=$1; shift; h "$@" >/dev/null; check "$name" 2 "$?"; }
refused "a verdict outside the list" log --change x --gate web-qa --verdict passed --tokens 1
refused "a check outside the list" log --change x --gate webqa --verdict clean --tokens 1
refused "no token figure and no reason" log --change x --gate web-qa --verdict clean
refused "skipped without a reason" log --change x --gate web-qa --verdict skipped
refused "a finding with no text" log-finding --change x --gate web-qa --outcome fixed --finding ' '
refused "a replay that failed without saying why" log --change x --gate e2e-replay --verdict confirmed --tokens 0
refused "a change that is a path" log --change ../x --gate web-qa --verdict clean --tokens 1
check "nothing was written" "$before" "$(wc -l < "$repo/.claude/harness-log/feature--add-login.jsonl")"

echo "-- reading --"
printf '%s' '{"ts":"2020-01-01T00:00:00Z","change":"x","gate":"spec-review","verdict":"confirmed"}' > "$repo/.claude/harness-log.jsonl"
printf '%s\n%s\n' '{"ts":"2020-02-01T00:00:00Z","change":"x","gate":"spec-review","verdict":"plausible"}' '{"ts":"2020-03' > "$repo/.claude/harness-log/main.jsonl"
check "the latest by ts, old file included, a broken line skipped" '"plausible"' "$(field "$(h log-last --change x --gate spec-review)" verdict)"
h log --change x --gate spec-review --verdict clean --tokens 1 >/dev/null
check "and a newer line wins" '"clean"' "$(field "$(h log-last --change x --gate spec-review)" verdict)"
check "no line is said plainly" "architecture-review: no line for x" "$(h log-last --change x --gate architecture-review)"

# A change-level check runs on the parent branch, where nothing commits the
# log: spec-review writes on the parent, group 1 carries the file in its log
# commit, the plan is revised and spec-review writes again, group 2 carries
# that one, both PRs merge.
echo "-- a change-level check re-run between two groups --"
new_repo per-run main
git -C "$repo" checkout -q -b feature/x
commit_log() { git -C "$repo" add .claude/harness-log/ && git -C "$repo" commit -qm "chore: log this run's checks"; }
group() { git -C "$repo" checkout -q -b "feature/x-$1"; echo 1 > "$repo/$1.txt"; git -C "$repo" add "$1.txt"; git -C "$repo" commit -qm "$1"; commit_log; git -C "$repo" checkout -q feature/x; }
h log --change x --gate spec-review --verdict confirmed --tokens 1 >/dev/null; group g1
sleep 1.1   # the file name has the time to the second
h log --change x --gate spec-review --verdict clean --tokens 1 >/dev/null; group g2
git -C "$repo" merge -q --no-ff --no-edit feature/x-g1 >/dev/null 2>&1 && git -C "$repo" merge -q --no-ff --no-edit feature/x-g2 >/dev/null 2>&1
check "both group PRs merge" 0 "$?"
check "both spec-review lines are there" 2 "$(find "$repo/.claude/harness-log" -name 'feature--x--spec-review--*Z.jsonl' | wc -l | tr -d ' ')"

echo "-- statistics --"
new_repo stats main
mkdir -p "$repo/.claude/harness-log" "$repo/openspec/changes/x"
printf '%s\n' '## Current change' '- Change: x' '' '## Session log' '- Clock-in: 2026-10-01T10:30:00Z' > "$repo/PROGRESS.md"
printf '%s\n' '- [x] 1.1 a' '- [x] 1.2 b' '- [ ] 1.3 c <!-- blocked: no key -->' '- [ ] 2.1 d' > "$repo/openspec/changes/x/tasks.md"
printf '%s\n' \
  '{"ts":"2026-10-01T10:00:00Z","change":"x","gate":"code-review","verdict":"confirmed","durationMs":5,"tokensTotal":100,"reviewConfidence":"low","fixIterations":1}' \
  '{"ts":"2026-10-01T11:00:00Z","change":"x","gate":"code-review","verdict":"clean","durationMs":8,"tokensTotal":null,"reviewConfidence":"high","fixIterations":0}' > "$repo/.claude/harness-log/a.jsonl"
printf '%s\n' \
  '{"ts":"2026-10-01T12:00:00Z","change":"x","gate":"code-review","verdict":"skipped","skipReason":"small change","durationMs":0,"tokensTotal":0,"escalatedToHuman":true}' \
  '{"ts":"2026-10-01T12:00:00Z","change":"x","kind":"finding","gate":"code-review","finding":"f","outcome":"fixed","ruleNumber":""}' \
  '{"ts":"2026-10-01T12:00:00Z","change":"x","gate":"web-qa","verdict":"confirmed","durationMs":1,"tokensTotal":1}' \
  '{"ts":"2026-10-01T12:00:00Z","change":"x","kind":"web-qa-flows","gate":"web-qa","recordedFlows":[],"declinedFlows":[],"failureKind":"environment"}' > "$repo/.claude/harness-log/b.jsonl"
out=$(h stats)
has() { if printf '%s\n' "$out" | grep -qF -- "$2"; then ok "$1"; else bad "$1 (not found: $2)"; fi; }
has "completed tasks" "x: 2 passing / 3 started = 0.67"
has "one check's numbers" "code-review: 3 runs (clean=1, confirmed=1, skipped=1) — 33.3% skipped [small change=1], durationMs sum=13 median=6.5, tokensTotal sum=100 median=100 (n=1, null=1)"
has "fix attempts" "fixIterations distribution: 0 attempt(s): 3 run(s), 1 attempt(s): 1 run(s)"
has "confidence" "reviewConfidence: 50% low (2 rated)"
has "findings" "findings code-review: fixed=1 (1 total)"
has "environment failures" "environment failures web-qa: 1 of 1 confirmed"
has "rebuild cost" "clock-in 2026-10-01T10:30:00Z -> first passed gate 2026-10-01T11:00:00Z"
check "the one-line digest" "harness-stats: 25% of all logged checks skipped for free, 1 escalation(s) to a human." "$(h stats --digest)"

echo
echo "Passed: $pass  Failed: $fail"
[ "$fail" -eq 0 ]
