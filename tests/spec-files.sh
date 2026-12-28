#!/usr/bin/env bash
# spec-files.sh -- skills/opsx-apply-git/scripts/spec-files.mjs: a run reads
# and ticks the spec of an open spec PR, and the code PR carries none of it.
#
# Usage: bash tests/spec-files.sh   (from the plugin root)
set -u

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
S="$ROOT/skills/opsx-apply-git/scripts/spec-files.mjs"
pass=0; fail=0
ok()  { printf '  [PASS] %s\n' "$1"; pass=$((pass + 1)); }
bad() { printf '  [FAIL] %s\n' "$1"; fail=$((fail + 1)); }
is() { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1 (got: $2)"; fi; }
refuses() { # <label> <text of the reason> <args...>
  local label=$1 why=$2 out; shift 2
  if out=$(node "$S" "$@" 2>&1); then bad "$label (accepted)"
  elif printf '%s' "$out" | grep -qF -- "$why"; then ok "$label"; else bad "$label (got: $out)"; fi
}
spec() { node "$S" "$@" >/dev/null || bad "spec-files $1 failed"; }

command -v node >/dev/null 2>&1 || { echo "node is required"; exit 1; }
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
D=openspec/changes/demo

new_repo() { # a parent on origin, and an open spec branch
  cd "$T" && rm -rf origin.git work && git init -q --bare origin.git && git clone -q origin.git work 2>/dev/null && cd work || exit 1
  git config user.email test@example.com; git config user.name test
  git checkout -q -b feature/demo; echo a >a; git add a; git commit -qm init; git push -q origin feature/demo
  git checkout -q -b chore/spec-demo; mkdir -p "$D/specs/login"
  printf 'limit: 5\n\nintro\n\nend\n' >"$D/proposal.md"; echo s >"$D/specs/login/spec.md"
  printf '## 1. A\n- [ ] 1.1 one\n\n## 2. B\n- [ ] 2.1 two\n' >"$D/tasks.md"
  git add openspec; git commit -qm spec; git push -q origin chore/spec-demo; git checkout -q feature/demo
}
tick() { sed "s/\[ \] $1/[x] $1/" "$D/tasks.md" >"$T/tasks" && cp "$T/tasks" "$D/tasks.md"; }
pr() { git diff --name-only "origin/feature/demo...$1" | tr '\n' ' '; }

echo "-- a run while the spec PR is open --"
new_repo
spec take --change demo --branch chore/spec-demo
is "the spec is on disk" "$(ls "$D" | tr '\n' ' ')" "proposal.md specs tasks.md "
is "nothing is staged" "$(git diff --cached --name-only)" ""
git checkout -q -b feature/demo-1; echo code >code.ts; tick 1.1; git add code.ts; git commit -qm "group 1"
spec save --change demo --message 'docs(demo): group 1 done'
is "the code PR carries only code" "$(pr HEAD)" "code.ts "
is "the tick is on the spec branch" "$(git show chore/spec-demo:$D/tasks.md | grep -c '\[x\] 1.1')" 1
is "the spec PR carries only the spec" "$(pr chore/spec-demo)" "$D/proposal.md $D/specs/login/spec.md $D/tasks.md "
is "the current branch did not change" "$(git branch --show-current)" feature/demo-1
is "nothing is pushed" "$(git show origin/chore/spec-demo:$D/tasks.md | grep -c '\[x\]')" 0
is "a second save has nothing to do" "$(node "$S" save --change demo --message m)" "spec-files.mjs: nothing to save"
spec drop --change demo
is "drop leaves a clean tree" "$(git status --porcelain)$(ls "$D" 2>/dev/null)" ""
git push -q origin chore/spec-demo

echo "-- either PR may merge first, the next run sees the ticks --"
git checkout -q feature/demo; git merge -q --no-ff --no-edit feature/demo-1; git push -q origin feature/demo
spec take --change demo --branch chore/spec-demo
is "code merged first: the tick comes from the spec branch" "$(grep -c '\[x\] 1.1' "$D/tasks.md")" 1
spec drop --change demo
git merge -q --squash chore/spec-demo >/dev/null 2>&1; git commit -qm "spec squashed"
is "then the spec, squashed: no conflict" "$(git status --porcelain)$(grep -c '\[x\] 1.1' "$D/tasks.md")" 1

echo "-- a review edits the spec during the run --"
new_repo
spec take --change demo --branch chore/spec-demo; git checkout -q -b feature/demo-1; tick 1.1
git clone -q -b chore/spec-demo ../origin.git ../other 2>/dev/null
(cd ../other && git config user.email t@example.com && git config user.name t &&
  sed 's/limit: 5/limit: 10/' "$D/proposal.md" >p && mv p "$D/proposal.md" && git commit -qam review && git push -q origin chore/spec-demo)
rm -rf ../other
spec save --change demo --message m
is "the review edit and the tick are both kept" \
  "$(git show chore/spec-demo:$D/proposal.md | head -1) $(git show chore/spec-demo:$D/tasks.md | grep -c '\[x\]')" "limit: 10 1"
is "and the files on disk follow" "$(head -1 "$D/proposal.md")" "limit: 10"
is "the spec branch still pushes" "$(git push -q origin chore/spec-demo 2>&1)" ""

echo "-- a revision of a spec already on the parent --"
new_repo
git merge -q --no-edit chore/spec-demo; git push -q origin feature/demo
git checkout -q -b chore/spec-demo--2; printf '\n## 3. Rework: C\n- [ ] 3.1 three\n' >>"$D/tasks.md"; git commit -qam revision; git push -q origin chore/spec-demo--2
git checkout -q feature/demo; tick 1.1; git commit -qam "group 1 merged"; git push -q origin feature/demo
spec take --change demo --branch chore/spec-demo--2
is "the parent's tick and the new group are both there" "$(grep -cE '\[x\] 1.1|3.1 three' "$D/tasks.md")" 2
git checkout -q -b feature/demo-3; echo c >c.ts; tick 3.1; git add c.ts; git commit -qm "group 3"
spec save --change demo --message m
is "the code PR carries only code" "$(pr HEAD)" "c.ts "
spec drop --change demo
is "drop restores the parent's spec" "$(git status --porcelain)$(grep -c '3.1' "$D/tasks.md")" 0

echo "-- what it refuses --"
new_repo
refuses "a slug that is a path" "kebab-case" take --change ../x --branch chore/spec-demo
refuses "save before take" "run take first" save --change demo --message m
refuses "a branch that isn't a spec branch" "must be chore/spec-demo" take --change demo --branch main
refuses "another change's spec branch" "must be chore/spec-demo" take --change demo --branch chore/spec-demo-v2
refuses "a spec branch that is gone" "may have merged" take --change demo --branch chore/spec-demo--9
spec take --change demo --branch chore/spec-demo
refuses "taking twice" "already taken" take --change demo --branch chore/spec-demo
tick 1.1
refuses "dropping unsaved edits" "unsaved edits" drop --change demo
is "...and the edit is still there" "$(grep -c '\[x\] 1.1' "$D/tasks.md")" 1
git add openspec
refuses "a staged spec" "is staged" save --change demo --message m
git commit -qm oops
refuses "a spec committed with the code" "carries no spec file" save --change demo --message m
git reset -q --mixed HEAD~1
is "drop --unsaved prints what is lost" "$(node "$S" drop --change demo --unsaved | grep -c '^+- \[x\] 1.1 one')" 1
mkdir -p "$D"; echo mine >"$D/notes.md"
refuses "overwriting the user's own files" "uncommitted edits" take --change demo --branch chore/spec-demo

echo
echo "Passed: $pass  Failed: $fail"
[ "$fail" -eq 0 ]
