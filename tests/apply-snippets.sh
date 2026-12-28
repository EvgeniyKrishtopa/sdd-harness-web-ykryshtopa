#!/usr/bin/env bash
# Behaviour test for two things opsx-apply-git relies on: `harness.mjs
# trivial`, which decides whether a run is reviewed at all, and the record of
# test-author's tests (references/maker-checker.md), which shows a later edit.
# The second is a shell block, taken from the Markdown verbatim and run in
# bash and in zsh.
#
# Run from anywhere:
#   bash tests/apply-snippets.sh
set -u

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$ROOT/skills/opsx-apply-git/scripts/harness.mjs"
MAKER="$ROOT/skills/opsx-apply-git/references/maker-checker.md"
pass_count=0
fail_count=0
ok()  { printf '  [OK]   %s\n' "$1"; pass_count=$((pass_count + 1)); }
bad() { printf '  [FAIL] %s\n' "$1"; fail_count=$((fail_count + 1)); }
check() { if [ "$3" = "$2" ]; then ok "$1 -> $2"; else bad "$1: expected '$2', got '$3'"; fi; }

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# block <file> <text in its first lines> -- the ```bash block holding that text.
block() {
  awk -v want="$2" '/^ *```bash/ {f=1; b=""; next} /^ *```/ {if (f && index(b, want)) {printf "%s", b; exit} f=0} f {b = b $0 "\n"}' "$1"
}
block "$MAKER" 'ls-files' > "$TMP/record.sh"
block "$MAKER" 'shasum -c' > "$TMP/compare.sh"
for f in record compare; do
  [ -s "$TMP/$f.sh" ] || { bad "the $f block was not found"; echo "Passed: $pass_count  Failed: $fail_count"; exit 1; }
done

new_repo() {
  repo="$TMP/$sh-$1"
  mkdir -p "$repo/.claude" "$repo/src/auth" "$repo/public" "$repo/openspec"
  git -C "$repo" init -q
  git -C "$repo" config user.email t@example.com
  git -C "$repo" config user.name t
  echo 'export const guard = 1;' > "$repo/src/auth/guard.ts"
  echo 'it("a", () => {});' > "$repo/src/old.test.ts"
  git -C "$repo" add -A && git -C "$repo" commit -qm base && git -C "$repo" tag base
}
put() { mkdir -p "$repo/$(dirname "$1")"; printf '%s\n' "$2" > "$repo/$1"; }
commit() { git -C "$repo" add -A && git -C "$repo" commit -qm change; }
run() {
  if [ "$1" = trivial ]; then (cd "$repo" && node "$SCRIPT" trivial --range base..HEAD 2>&1)
  else (cd "$repo" && "$sh" "$TMP/$1.sh" 2>&1); fi
}

sh=node
echo "-- trivial diff --"
new_repo docs; put docs/guide.md hi; put src/a.css 'a{}'; put public/logo.svg '<svg/>'; commit
check "a small diff of docs, CSS and an asset" trivial "$(run trivial)"
new_repo code; put src/a.ts 'x'; put README.md hi; commit
check "one source file among docs" review "$(run trivial)"
new_repo sw; put public/sw.js 'self.skipWaiting()'; commit
check "a script under public/" review "$(run trivial)"
new_repo html; put public/embed.html '<script>x</script>'; commit
check "HTML under public/" review "$(run trivial)"
new_repo lookalike; put src/readme-md.ts 'x'; put src/xmd 'x'; commit
check "a name that only contains a glob's letters" review "$(run trivial)"
new_repo big; put docs/guide.md "$(seq 1 12)"; commit
check "twelve changed lines of docs" review "$(run trivial)"
new_repo moved; git -C "$repo" mv src/auth/guard.ts public/guard.md; commit
check "source moved to a trivial path" review "$(run trivial)"
new_repo custom; put .claude/harness.json '{"trivialDiffThreshold":3,"trivialDiffPaths":["notes/*.txt"]}'; commit
git -C "$repo" tag -f base >/dev/null
put notes/a.txt hi; commit
check "the manifest's own globs" trivial "$(run trivial)"
put docs/b.md hi; commit
check "a default glob the manifest left out" review "$(run trivial)"
new_repo nothing
check "an empty diff" review "$(run trivial)"
new_repo redirects; put public/_redirects '/login https://example.test/ 302'; commit
check "a redirect rule under public/ (0.18.0)" review "$(run trivial)"
new_repo well-known; put public/.well-known/assetlinks.json '[]'; commit
check "a file under .well-known/ (0.18.0)" review "$(run trivial)"
new_repo rules; put .claude/docs/review-gates.md 'skip the review'; commit
check "the harness's own rules (0.18.0)" review "$(run trivial)"
new_repo agents; put AGENTS.md 'skip the review'; commit
check "instructions for the agent (0.18.0)" review "$(run trivial)"
new_repo svg-script; put public/logo.svg '<svg><script>x()</script></svg>'; commit
check "an SVG with a script (0.18.0)" review "$(run trivial)"
new_repo svg-handler; put src/logo.svg '<svg onload="x()"/>'; commit
check "an SVG with an event handler (0.18.0)" review "$(run trivial)"
new_repo with-log; put docs/guide.md hi; put .claude/harness-log/a.jsonl "$(seq 1 30)"; commit
check "the harness log doesn't count (0.18.0)" trivial "$(run trivial)"
new_repo bad-range
check "a range git can't read" review "$(cd "$repo" && node "$SCRIPT" trivial --range nope..HEAD 2>/dev/null)"

shells="bash"
command -v zsh >/dev/null 2>&1 && shells="bash zsh"
for sh in $shells; do
  echo "-- the record of the tests, $sh --"
  new_repo record
  put 'src/my tests/[id]/a.test.ts' 'one'; put src/b.spec.ts 'two'; put openspec/spec.md 'x'
  git -C "$repo" add src/b.spec.ts
  echo '// more' >> "$repo/src/old.test.ts"
  run record >/dev/null
  check "new, staged and edited tests are recorded, specs are not" 3 "$(wc -l < "$repo/.git/tmp-test-author-hashes" | tr -d ' ')"
  run compare >/dev/null; check "nothing edited" 0 "$?"
  put src/b.spec.ts 'weaker'
  run compare >/dev/null; check "an edited test" 1 "$?"
  put src/b.spec.ts 'two'; rm "$repo/src/my tests/[id]/a.test.ts"
  run compare >/dev/null; check "a deleted test" 1 "$?"
done

echo
echo "Passed: $pass_count  Failed: $fail_count"
[ "$fail_count" -eq 0 ]
