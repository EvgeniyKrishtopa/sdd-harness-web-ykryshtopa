#!/usr/bin/env bash
# spec-merged.sh -- skills/opsx-apply-git/scripts/spec-merged.mjs: code starts
# only when the change's spec is on the parent branch.
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
S="$ROOT/skills/opsx-apply-git/scripts/spec-merged.mjs"
T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
FAILED=0

cd "$T" || exit 1
git init -q --bare origin.git
git clone -q origin.git work 2>/dev/null
cd work || exit 1
git config user.email test@example.com
git config user.name test
git checkout -q -b feature/x
echo a >a && git add a && git commit -qm init && git push -q origin feature/x

expect() { # <exit code> <label>
  node "$S" demo >/dev/null 2>&1
  got=$?
  if [ "$got" = "$1" ]; then echo "  [OK]   $2"; else echo "  [FAIL] $2 (exit $got, want $1)"; FAILED=1; fi
}

mkdir -p openspec/changes/demo
echo p >openspec/changes/demo/proposal.md
printf '## 1. A\n- [ ] 1.1 one\n' >openspec/changes/demo/tasks.md
expect 1 "uncommitted spec does not count"
git add openspec && git commit -qm spec
expect 1 "committed but not pushed does not count"
git push -q origin feature/x
expect 0 "spec on origin counts"
printf '## 1. A\n- [x] 1.1 one <!-- blocked: waiting --> <!-- deferred: docs/deferred.md -->\n' >openspec/changes/demo/tasks.md
expect 0 "ticks, blocked and deferred markers are not spec changes"
printf '## 1. A\n- [ ] 1.1 two\n' >openspec/changes/demo/tasks.md
expect 1 "a reworded task is a spec change"
git checkout -q openspec
echo more >>openspec/changes/demo/proposal.md
expect 1 "an edited proposal is a spec change"
git checkout -q openspec
echo n >openspec/changes/demo/design.md
expect 1 "a new artifact is a spec change"
rm openspec/changes/demo/design.md

git clone -q -b feature/x ../origin.git ../other 2>/dev/null
(
  cd ../other || exit 1
  git config user.email test@example.com
  git config user.name test
  echo revised >>openspec/changes/demo/proposal.md
  git commit -qam revision
  git push -q origin feature/x
)
expect 1 "a parent behind origin must be synced first"
git pull -q --ff-only origin feature/x
expect 0 "synced parent passes"

# 0.13.1: nothing to compare with is not "merged".
git checkout -q --detach
expect 1 "no branch checked out"
git checkout -q -b feature/local-only
expect 1 "a parent that is not on origin has no merged spec"
git checkout -q feature/x
git remote set-url origin "$T/gone.git"
expect 0 "origin unreachable: the last known parent is compared"
if node "$S" demo | grep -q '^note: could not fetch feature/x'; then
  echo "  [OK]   ...and the failed fetch is reported"
else
  echo "  [FAIL] a failed fetch must be reported"; FAILED=1
fi
git remote remove origin
expect 0 "no origin at all: a committed spec is enough"

cd "$ROOT" || exit 1
exit "$FAILED"
