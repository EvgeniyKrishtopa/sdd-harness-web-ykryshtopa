#!/usr/bin/env bash
# harness-run.sh -- the parts of harness.mjs a run leans on between two shell
# calls: marks, the range of the whole task, the harness-config check, the
# context handed to code-review, and the dev server.
#
# Usage: bash tests/harness-run.sh   (from the plugin root)
set -u

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SCRIPT="$ROOT/skills/opsx-apply-git/scripts/harness.mjs"
pass=0; fail=0
ok()  { printf '  [PASS] %s\n' "$1"; pass=$((pass + 1)); }
bad() { printf '  [FAIL] %s\n' "$1"; fail=$((fail + 1)); }
check() { if [ "$3" = "$2" ]; then ok "$1"; else bad "$1 (expected '$2', got '$3')"; fi; }

WORK=$(mktemp -d)
repo="$WORK/none"
trap 'for r in "$WORK"/*/; do (cd "$r" && node "$SCRIPT" server stop) >/dev/null 2>&1; done; rm -rf "$WORK"' EXIT

new_repo() {
  repo="$WORK/$1"; mkdir -p "$repo"
  git -C "$repo" init -q -b main
  git -C "$repo" config user.email t@example.com; git -C "$repo" config user.name t
  put base.txt base; commit base
}
put() { mkdir -p "$repo/$(dirname "$1")"; printf '%s\n' "$2" > "$repo/$1"; }
commit() { git -C "$repo" add -A && git -C "$repo" commit -qm "$1"; }
on() { git -C "$repo" checkout -q "$@"; }
merge() { git -C "$repo" merge -q --no-ff --no-edit "$1" >/dev/null; }
sha() { git -C "$repo" rev-parse "$1"; }
h() { (cd "$repo" && node "$SCRIPT" "$@" 2>&1); }
names() { git -C "$repo" diff --name-only "$(h task-base --change x | sed -n 's/^range=//p')" | tr '\n' ' '; }

echo "-- a value set in one call is there in the next --"
new_repo marks
h mark --name pre-replay >/dev/null; at=$(sha HEAD)
put fix.ts x; commit fix
check "the range since the mark" "range=$at..HEAD" "$(h marked --name pre-replay | head -1)"
h marked --name push-start >/dev/null; check "a mark never set is an error, not an empty range" 1 "$?"
on -b other
h marked --name pre-replay >/dev/null; check "another branch's mark isn't used" 1 "$?"
h log --change x --gate integration --verdict clean --tokens 0 --since-mark push-start >/dev/null
check "a log line without its mark is refused" 1 "$?"
check "nothing of it is in the working tree" "" "$(git -C "$repo" status --porcelain)"

echo "-- the whole task, PRs into its own branch --"
new_repo own-branch
on -b feature/x
on -b feature/x-g1; h task-base --change x >/dev/null; put login.tsx page; commit g1; on feature/x; merge feature/x-g1
on main; put other.ts other; commit "someone else"; on feature/x
on -b feature/x-g2; put fmt.ts helper; commit g2
check "the last run sees the first run's page" "fmt.ts login.tsx " "$(names)"

echo "-- the whole task, PRs straight into main --"
new_repo into-main
put openspec/changes/x/tasks.md '- [ ] 1.1 a'; commit "docs(x): spec"
on -b feature/x-g1; h task-base --change x >/dev/null
put login.tsx page; put openspec/changes/x/tasks.md '- [x] 1.1 a'; commit g1; on main; merge feature/x-g1
on -b feature/x-g2; put fmt.ts helper; commit g2
check "remembered from the first run" "fmt.ts login.tsx openspec/changes/x/tasks.md " "$(names)"
rm "$repo/.git/harness-state.json"
check "on another machine: from the spec's first commit" "fmt.ts login.tsx openspec/changes/x/tasks.md " "$(names)"
check "and it says so" "source=first spec commit" "$(h task-base --change x | tail -1)"

echo "-- did the task touch the harness --"
new_repo touched
put package.json '{"version":"1.0.0","scripts":{"dev":"vite"}}'; commit pkg; git -C "$repo" tag base
put package.json '{"version":"1.0.1","scripts":{"dev":"vite"}}'; put .claude/harness-log/a.jsonl '{}'; commit bump
check "a version bump and the log" "harness=untouched" "$(h harness-touched --range base..HEAD)"
put package.json '{"version":"1.0.1","scripts":{"dev":"vite","lint":"eslint"}}'; commit script
check "a new script" "harness=touched package.json (scripts or dependencies)" "$(h harness-touched --range base..HEAD | tr '\n' ' ' | sed 's/ $//')"
put .husky/pre-commit x; commit hook
check "a git hook" yes "$(h harness-touched --range base..HEAD | grep -qx .husky/pre-commit && echo yes)"

echo "-- the context for code-review, in one call --"
new_repo context; git -C "$repo" tag base
put .claude/harness.json '{"tests":{"e2e":{"dir":"tests/flows"}}}'
put openspec/changes/x/proposal.md '### FR-1: a'; put src/a.test.ts '// implements FR-1 of x'; put src/a.ts 'const a = 1;'; commit work
h log-flows --change x --declined '["sign out"]' >/dev/null
out=$(h review-context --range base..HEAD --change x --final)
for want in 'risk=none' 'context7=none' 'all requirement IDs covered' 'flows: scenarios in tests/flows' 'declinedFlows: ["sign out"]' 'web-qa never ran in this change' 'boundaries: not applicable — tests.integration not configured'; do
  if printf '%s\n' "$out" | grep -qxF -- "$want"; then ok "$want"; else bad "missing: $want"; fi
done
check "a run without a change has no requirements to check" 0 "$(h review-context --range base..HEAD | grep -c '^## Requirements')"
h review-context --range '--output=x..HEAD' >/dev/null; check "an option in place of a range is refused" 2 "$?"

echo "-- the dev server --"
new_repo server
port=$((20000 + RANDOM % 20000))
put server.mjs "import { createServer } from 'node:http';
createServer((q, r) => { console.log('asked ' + q.url); r.end('ok'); }).listen($port, () => console.log('Local: http://localhost:$port/'));"
put package.json '{"scripts":{"dev":"node server.mjs","broken":"node -e \"console.error(1234567);process.exit(3)\""}}'
put .claude/harness.json "{\"runCmd\":\"npm run\",\"scripts\":{\"dev\":\"dev\"},\"devServerUrl\":\"http://localhost:$port\"}"
check "start waits for it and prints its address" "url=http://localhost:$port" "$(h server start)"
h server start >/dev/null; check "a second start is refused" 1 "$?"
h server output >/dev/null; curl -s "http://localhost:$port/hello" >/dev/null
check "output prints what is new since the last call" "asked /hello" "$(h server output)"
check "stop" stopped "$(h server stop)"
curl -s -m 2 "http://localhost:$port/" >/dev/null; check "nothing answers after it" 7 "$?"
(cd "$repo" && exec node server.mjs) >/dev/null 2>&1 & stranger=$!
for _ in 1 2 3 4 5 6 7 8 9 10; do curl -s -m 1 "http://localhost:$port/" >/dev/null && break; sleep 0.3; done
h server start >/dev/null; check "another program on the port is refused" 1 "$?"
h server stop >/dev/null; kill -0 "$stranger" 2>/dev/null; check "and stop leaves that program alone" 0 "$?"
kill "$stranger"; wait "$stranger" 2>/dev/null
put .claude/harness.json '{"runCmd":"npm run","scripts":{"dev":"broken"}}'
check "a server that dies shows its own output" yes "$(h server start | grep -q 1234567 && echo yes)"
put .claude/harness.json '{"runCmd":"sh -c","scripts":{"dev":"dev"}}'
h server start >/dev/null; check "a command that isn't a package manager is refused" 1 "$?"

echo
echo "Passed: $pass  Failed: $fail"
[ "$fail" -eq 0 ]
