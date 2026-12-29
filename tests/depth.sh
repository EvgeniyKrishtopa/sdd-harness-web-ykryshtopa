#!/usr/bin/env bash
# Behaviour test for `harness.mjs depth`: how deep a quick change is checked.
# Each case is a small repo, one change and the level it must get. Too low a
# level ships unreviewed code, too high a one makes the quick way slow.
#
# Run from anywhere:
#   bash tests/depth.sh
set -u

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$ROOT/skills/opsx-apply-git/scripts/harness.mjs"
pass_count=0
fail_count=0
ok()  { printf '  [OK]   %s\n' "$1"; pass_count=$((pass_count + 1)); }
bad() { printf '  [FAIL] %s\n' "$1"; fail_count=$((fail_count + 1)); }

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

put() { mkdir -p "$repo/$(dirname "$1")"; printf '%s\n' "$2" > "$repo/$1"; }
commit() { git -C "$repo" add -A && git -C "$repo" commit -qm change; }
APP='"zod": "^4.1.0", "nanoid": "0.4.1"'
DEV='"vitest": "3.1.0"'
# pkg <dependencies> <devDependencies> [more keys]
pkg() { put package.json "{ \"name\": \"demo\", \"version\": \"${VERSION:-1.0.0}\", \"dependencies\": { $1 }, \"devDependencies\": { $2 }${3:-} }"; }

n=0
new_repo() {
  n=$((n + 1)); repo="$TMP/$n"
  mkdir -p "$repo"
  git -C "$repo" init -q
  git -C "$repo" config user.email t@example.com
  git -C "$repo" config user.name t
  pkg "$APP" "$DEV"
  put package-lock.json '{ "v": 1 }'
  put src/components/Card.tsx 'export const Card = () => null;'
  put src/features/cart/total.ts 'export const total = 1;'
  put src/features/cart/total.test.ts 'it("adds", () => {});'
  put src/styles/card.css '.card { color: red; }'
  put src/auth/guard.ts 'export const guard = 1;'
  put CLAUDE.md rules
  commit; git -C "$repo" tag base
}

# expect <case> <depth> <scenarios> [<text one reason must hold>]
expect() {
  commit
  out="$(cd "$repo" && node "$SCRIPT" depth --range base..HEAD 2>&1)"
  if [ "$(printf '%s\n' "$out" | head -2 | tr '\n' ' ')" != "depth=$2 scenarios=$3 " ]; then
    bad "$1: expected $2/$3, got: $(printf '%s' "$out" | tr '\n' ' ')"
  elif [ -n "${4:-}" ] && ! printf '%s\n' "$out" | grep '^reason: ' | grep -qF -- "$4"; then
    bad "$1: no reason with '$4': $(printf '%s' "$out" | tr '\n' ' ')"
  else
    ok "$1 -> $2, $3 scenarios"
  fi
}

echo "-- light: versions, tests, documents --"
new_repo; pkg "${APP/4.1.0/4.2.0}" "$DEV"; put package-lock.json '{ "v": 2 }'
expect "a minor update with its lockfile" light affected "update: zod ^4.1.0 -> ^4.2.0"
new_repo; VERSION=1.0.1 pkg "$APP" "$DEV"; put package-lock.json '{ "v": 2 }'
expect "the project's own version" light affected
new_repo; put package-lock.json '{ "v": 2 }'
expect "the lockfile alone" light affected
new_repo; put src/features/cart/total.test.ts 'it("adds up", () => {});'; put e2e/login.spec.ts x; put src/__snapshots__/a.test.ts.snap x
expect "unit tests, scenarios and snapshots" light affected
new_repo; put README.md hi; put docs/guide.md hi
expect "documents" light affected
new_repo; put src/styles/card.css '.card { color: blue; }'
expect "one line of CSS" light affected "src/styles/card.css"
new_repo; put src/auth/login.test.ts x; pkg "${APP/4.1.0/4.1.1}" "$DEV"
expect "a test of sign-in is still a test" light affected

echo "-- standard: code of the app, a major update --"
new_repo; put src/components/Card.tsx 'export const Card = () => "x";'
expect "one line of a component" standard full "src/components/Card.tsx"
new_repo; put src/components/Badge.tsx 'export const Badge = () => null;'
expect "a new file in a module that exists" standard full
new_repo; put src/components/ui/Badge.tsx 'export const Badge = () => null;'
expect "a new folder inside such a module" standard full
new_repo; put src/styles/card.css "$(for i in $(seq 12); do echo ".c$i { color: red; }"; done)"
expect "a style edit over the threshold" standard full
new_repo; pkg "${APP/4.1.0/5.0.0}" "$DEV"
expect "a major update" standard full "major update: zod ^4.1.0 -> ^5.0.0"
new_repo; pkg "${APP/0.4.1/0.5.0}" "$DEV"
expect "a 0.x minor breaks like a major" standard full "major update: nanoid"
new_repo; pkg "${APP/^4.1.0/latest}" "$DEV"
expect "a tag instead of a version" standard full "major update: zod"
new_repo; pkg "$APP" "$DEV, \"knip\": \"5.0.0\""
expect "a new developer's tool" standard full "new package: knip"
new_repo; pkg "$APP" "$DEV" ', "scripts": { "dev": "vite" }'
expect "a script in package.json" standard full "package.json: scripts"
new_repo; put CLAUDE.md 'other rules'
expect "rules for the agent are never light" standard affected

new_repo; put openspec/config.yaml 'context: other'
expect "the rules every spec is written by" standard affected

echo "-- max: architecture or risk --"
new_repo; put src/features/export/csv.ts 'export const csv = 1;'
expect "a new module" max full "new module: src/features/export"
new_repo; git -C "$repo" rm -rq src/features/cart
expect "a removed module" max full "removed module: src/features/cart"
new_repo; pkg "$APP, \"stripe\": \"19.0.0\"" "$DEV"
expect "a new package of the app" max full "new package: stripe"
new_repo; pkg '"zod": "^4.1.0"' "$DEV"
expect "a removed package of the app" max full "removed package: nanoid"
new_repo; put src/auth/guard.ts 'export const guard = 2;'
expect "sign-in code" max full "risk=path: src/auth/guard.ts"
new_repo; put src/components/Card.tsx 'export const Card = () => localStorage.getItem("x");'
expect "browser storage" max full "risk=content: src/components/Card.tsx"
new_repo; put .github/workflows/ci.yml 'on: push'
expect "a workflow: reviewed, but no page depends on it" max affected "risk=path"
new_repo; put README.md hi; put src/features/cart/total.test.ts x; put prisma/migrations/1.sql 'ALTER TABLE a'
expect "a migration among documents and tests" max full "risk=path: prisma/migrations/1.sql"

echo "-- refusals --"
new_repo; put .claude/harness-log/a.jsonl '{}'; commit
(cd "$repo" && node "$SCRIPT" depth --range base..HEAD >/dev/null 2>&1); code=$?
if [ "$code" = 1 ]; then ok "nothing but the log: refused"; else bad "nothing but the log: exit $code"; fi
(cd "$repo" && node "$SCRIPT" depth >/dev/null 2>&1); code=$?
if [ "$code" = 2 ]; then ok "no range: bad usage"; else bad "no range: exit $code"; fi

echo
echo "Passed: $pass_count  Failed: $fail_count"
[ "$fail_count" -eq 0 ]
