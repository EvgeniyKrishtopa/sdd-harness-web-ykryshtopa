#!/usr/bin/env bash
# changes.sh -- skills/opsx-apply-git/scripts/changes.mjs: what a change does
# to openspec/specs/ when it is archived, and that a refusal touches nothing.
#
# The expected results were checked against OpenSpec 2.4.2. To check again,
# install it anywhere and run the merge cases through it:
#   OPENSPEC_BIN=/path/to/node_modules/.bin/openspec bash tests/changes.sh
# Four cases differ from it on purpose and are marked "own":
#   - a group title ("### Group two") stays when the requirement above it goes;
#   - REMOVED plus ADDED of one requirement is allowed: it is the way to drop
#     a scenario on purpose;
#   - an area whose last requirement is removed loses its file, with a note;
#     OpenSpec asks for a flag in a file this plugin doesn't write;
#   - "### Something" without "Requirement:" is refused, not lost.
#
# Usage: bash tests/changes.sh   (from the plugin root)
# Its working folder stays in the system's temporary directory.
set -u

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
S="$ROOT/skills/opsx-apply-git/scripts/changes.mjs"
BIN="${OPENSPEC_BIN:-}"
export OPENSPEC_TELEMETRY=0 DO_NOT_TRACK=1 CI=1
pass=0; fail=0
ok()  { printf '  [PASS] %s\n' "$1"; pass=$((pass + 1)); }
bad() { printf '  [FAIL] %s\n' "$1"; fail=$((fail + 1)); }
is() { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1 (got: $2)"; fi; }
has() { if printf '%s' "$2" | grep -qF -- "$3"; then ok "$1"; else bad "$1 (got: $2)"; fi; }

command -v node >/dev/null 2>&1 || { echo "node is required"; exit 1; }
T=$(mktemp -d)
export XDG_CONFIG_HOME="$T/config"
TODAY=$(date -u +%Y-%m-%d)
C=openspec/changes/demo
A=openspec/specs/auth/spec.md
n=0

# --- Texts: blocks are joined by one blank line ------------------------------

req() { # <name> <what the system does> <scenario>...
  local name=$1 does=$2 s; shift 2
  printf '### Requirement: %s\nThe system SHALL %s.\n' "$name" "$does"
  for s in "$@"; do printf '\n#### Scenario: %s\n- **WHEN** it happens\n- **THEN** it is done\n' "$s"; done
}
blocks() { local first=1 b; for b in "$@"; do [ -n "$first" ] || printf '\n'; first=; printf '%s\n' "$b"; done; }
spec() { printf '# auth Specification\n\n## Purpose\n\nLets registered people sign in and stay signed in for a while.\n\n## Requirements\n\n'; blocks "$@"; }
edit() { local kind=$1; shift; printf '## %s Requirements\n\n' "$kind"; blocks "$@"; }
rename() { printf '## RENAMED Requirements\n\n- FROM: `### Requirement: %s`\n- TO: `### Requirement: %s`\n' "$1" "$2"; }
gone() { printf '### Requirement: %s\n**Reason**: not needed\n**Migration**: none\n' "$1"; }

LENGTH=$(req 'Session length' 'end a session after 30 minutes' Idle Active)
LENGTH60=$(req 'Session length' 'end a session after 60 minutes' Idle Active)
LIFETIME=$(req 'Session lifetime' 'end a session after 30 minutes' Idle Active)
LIFETIME60=$(req 'Session lifetime' 'end a session after 60 minutes' Idle Active)
PASSWORD=$(req 'Password sign-in' 'accept a password' Right)
OUT=$(req 'Sign-out' 'end the session on request' Click)
OUT2=$(req 'Sign-out' 'end every session' Click Timeout)
PASSKEY=$(req Passkeys 'accept a passkey' Works)
EXPORT=$(req Export 'export all data' Click)
BASE=$(spec "$LENGTH" "$PASSWORD" "$OUT")
PURPOSE=$'## Purpose\n\nLets people take all of their data out of the product.'
NOTES=$'## Notes\n\nKept by hand.  A merge never touches it.'
GROUP=$'### Group two\n\nText between requirements.'
CODE=$'### Requirement: Import\nThe system SHALL read this file:\n\n```md\n## ADDED Requirements\n### Requirement: Not real\n#### Scenario: Not real\n```\n\n#### Scenario: Reads it\n- **WHEN** it is sent\n- **THEN** it is read'

# --- Running one case --------------------------------------------------------

project() { # <spec before, empty for a new area> <the change's spec>
  n=$((n + 1)); mkdir -p "$T/$n/$C/specs/auth" && cd "$T/$n" || exit 1
  printf 'schema: spec-driven\n' >openspec/config.yaml
  printf '## Why\n\nA reason long enough to pass the length check on this section.\n\n## What Changes\n\n- x\n' >"$C/proposal.md"
  printf '## 1. A\n- [x] 1.1 one\n' >"$C/tasks.md"
  if [ -n "$1" ]; then mkdir -p openspec/specs/auth; printf '%s\n' "$1" >"$A"; fi
  printf '%s\n' "$2" >"$C/specs/auth/spec.md"
}
archive() { if [ -n "$BIN" ]; then "$BIN" archive demo --yes 2>&1; else node "$S" archive --change demo 2>&1; fi; }
snapshot() { find openspec -type f -exec cksum {} + | sort; }

merges() { # <label> <before> <change> <after, empty for no file>
  local out
  project "$2" "$3"
  if ! out=$(archive); then bad "$1 (refused: $out)"
  elif [ -d "$C" ]; then bad "$1 (the change was not moved)"
  elif [ -n "$4" ]; then
    printf '%s\n' "$4" >"$T/expected"
    if cmp -s "$T/expected" "$A"; then ok "$1"; else bad "$1"; diff "$T/expected" "$A"; fi
  elif [ -f "$A" ]; then bad "$1 (the file is still there)"; else ok "$1"; fi
}
refuses() { # <label> <before> <change> <reason>
  local before out
  project "$2" "$3"; before=$(snapshot)
  if out=$(archive); then bad "$1 (accepted)"
  elif [ "$(snapshot)" != "$before" ]; then bad "$1 (files changed)"
  elif [ -n "$BIN" ]; then ok "$1"
  else has "$1" "$out" "$4"; fi
}
own() { [ -n "$BIN" ] || "$@"; }

echo "-- merging --"
merges "ADDED goes last, text after the section stays" "$(spec "$LENGTH" "$NOTES")" "$(edit ADDED "$OUT")" "$(spec "$LENGTH" "$OUT" "$NOTES")"
merges "ADDED that is there word for word changes nothing" "$BASE" "$(edit ADDED "$OUT")" "$BASE"
merges "MODIFIED replaces in place" "$BASE" "$(edit MODIFIED "$LENGTH60")" "$(spec "$LENGTH60" "$PASSWORD" "$OUT")"
merges "MODIFIED may add a scenario" "$BASE" "$(edit MODIFIED "$OUT2")" "$(spec "$LENGTH" "$PASSWORD" "$OUT2")"
merges "REMOVED from the middle" "$BASE" "$(edit REMOVED "$(gone 'Password sign-in')")" "$(spec "$LENGTH" "$OUT")"
merges "REMOVED from the end" "$BASE" "$(edit REMOVED "$(gone 'Sign-out')")" "$(spec "$LENGTH" "$PASSWORD")"
merges "REMOVED as a list" "$BASE" $'## REMOVED Requirements\n\n- `### Requirement: Sign-out`' "$(spec "$LENGTH" "$PASSWORD")"
merges "REMOVED that is not there changes nothing" "$BASE" "$(edit REMOVED "$(gone Passkeys)")" "$BASE"
merges "RENAMED keeps the text" "$BASE" "$(rename 'Session length' 'Session lifetime')" "$(spec "$LIFETIME" "$PASSWORD" "$OUT")"
merges "RENAMED and MODIFIED by the new name" "$BASE" \
  "$(blocks "$(edit MODIFIED "$LIFETIME60")" "$(rename 'Session length' 'Session lifetime')")" "$(spec "$LIFETIME60" "$PASSWORD" "$OUT")"
merges "all four at once" "$BASE" \
  "$(blocks "$(edit ADDED "$PASSKEY" "$EXPORT")" "$(edit MODIFIED "$LIFETIME60")" "$(edit REMOVED "$(gone 'Password sign-in')")" "$(rename 'Session length' 'Session lifetime')")" \
  "$(spec "$LIFETIME60" "$OUT" "$PASSKEY" "$EXPORT")"
merges "a new area takes its Purpose along" "" "$(blocks "$PURPOSE" "$(edit ADDED "$EXPORT")")" \
  "$(blocks '# auth Specification' "$PURPOSE" '## Requirements' "$EXPORT")"
merges "a new area without one says TBD" "" "$(edit ADDED "$EXPORT")" \
  "$(blocks '# auth Specification' '## Purpose' 'TBD - created by archiving change demo. Update Purpose after archive.' '## Requirements' "$EXPORT")"
merges "an existing area keeps its own Purpose" "$BASE" "$(blocks "$PURPOSE" "$(edit ADDED "$PASSKEY")")" "$(spec "$LENGTH" "$PASSWORD" "$OUT" "$PASSKEY")"
merges "headings inside a code block are text" "$(spec "$CODE" "$OUT")" "$(edit ADDED "$PASSKEY")" "$(spec "$CODE" "$OUT" "$PASSKEY")"
merges "...in the change too" "$(spec "$OUT")" "$(edit ADDED "$CODE")" "$(spec "$OUT" "$CODE")"
merges "a spec without a Requirements section gets one" "$(blocks '# auth Specification' "$PURPOSE")" "$(edit ADDED "$PASSKEY")" \
  "$(blocks '# auth Specification' "$PURPOSE" '## Requirements' "$PASSKEY")"
own merges "own: a group title stays" "$(spec "$LENGTH" "$GROUP" "$OUT")" "$(edit REMOVED "$(gone 'Session length')")" "$(spec "$GROUP" "$OUT")"
own merges "own: REMOVED plus ADDED drops a scenario" "$(spec "$OUT2" "$LENGTH")" \
  "$(blocks "$(edit REMOVED "$(gone 'Sign-out')")" "$(edit ADDED "$OUT")")" "$(spec "$LENGTH" "$OUT")"
own merges "own: the last requirement takes the file with it" "$(spec "$OUT")" "$(edit REMOVED "$(gone 'Sign-out')")" ""

echo "-- refusing, with every file left as it was --"
refuses "ADDED that exists with another text" "$BASE" "$(edit ADDED "$OUT2")" 'ADDED: "Sign-out" already exists'
refuses "...in another case" "$BASE" "$(edit ADDED "$(req 'sign-out' x Click)")" 'ADDED: "Sign-out" already exists'
refuses "ADDED twice" "$BASE" "$(edit ADDED "$PASSKEY" "$PASSKEY")" 'ADDED: "Passkeys" is there twice'
refuses "MODIFIED that is not there" "$BASE" "$(edit MODIFIED "$PASSKEY")" 'MODIFIED: there is no "Passkeys"'
refuses "...names the one that differs in case" "$BASE" "$(edit MODIFIED "$(req 'sign-out' x Click)")" 'only "Sign-out"'
refuses "MODIFIED that loses a scenario" "$BASE" "$(edit MODIFIED "$(req 'Session length' x Idle)")" 'loses the scenario "Active"'
refuses "MODIFIED by the old name of a rename" "$BASE" \
  "$(blocks "$(edit MODIFIED "$LENGTH60")" "$(rename 'Session length' 'Session lifetime')")" 'only "Session lifetime"'
refuses "MODIFIED in a new area" "" "$(edit MODIFIED "$EXPORT")" 'the area is new'
refuses "RENAMED that is not there" "$BASE" "$(rename Passkeys Keys)" 'RENAMED: there is no "Passkeys"'
refuses "RENAMED onto another" "$BASE" "$(rename 'Session length' 'Sign-out')" 'RENAMED: "Sign-out" already exists'
refuses "RENAMED without TO" "$BASE" $'## RENAMED Requirements\n\n- FROM: `### Requirement: Sign-out`' 'has a FROM line and no TO line'
refuses "a requirement without a scenario" "$BASE" "$(edit ADDED "$(req Passkeys x)")" 'has no "#### Scenario:"'
refuses "an empty section" "$BASE" $'## ADDED Requirements\n\nLater.' 'names no requirement'
refuses "a requirement outside the sections" "$BASE" "$PASSKEY" '"Passkeys" is not under'
refuses "a section of another name" "$BASE" "$(edit NEW "$PASSKEY")" '"Passkeys" is not under'
own refuses "own: a heading without Requirement:" "$BASE" "$(edit ADDED "$PASSKEY" $'### Magic link\nText.')" '"### Magic link" would be lost'

if [ -z "$BIN" ]; then
  echo "-- line ends and spacing --"
  project "$BASE" "$(edit ADDED "$PASSKEY")"
  for f in "$A" "$C/specs/auth/spec.md"; do sed $'s/$/\r/' "$f" >"$T/crlf" && cp "$T/crlf" "$f"; done
  archive >/dev/null
  is "a file with Windows line ends keeps them" "$(grep -vc $'\r$' "$A")" 0
  is "...and gets the requirement" "$(tr -d '\r' <"$A")" "$(spec "$LENGTH" "$PASSWORD" "$OUT" "$PASSKEY")"
  project "$(spec "$LENGTH"$'\n\n' "$PASSWORD" "$OUT")" "$(edit MODIFIED "$(req 'Sign-out' 'end it' Click)")"
  cp "$A" "$T/before"; archive >/dev/null
  is "a merge changes only its own requirement" "$(diff "$T/before" "$A" | grep -c '^[<>]')" 2

  echo "-- several areas --"
  project "$BASE" "$(edit ADDED "$PASSKEY")"
  mkdir -p "$C/specs/data/export"; edit MODIFIED "$EXPORT" >"$C/specs/data/export/spec.md"
  before=$(snapshot); out=$(archive); code=$?
  is "one bad area refuses the whole change" "$code $(snapshot | cksum)" "1 $(printf '%s\n' "$before" | cksum)"
  has "...and is named" "$out" "data/export: MODIFIED"
  edit ADDED "$EXPORT" >"$C/specs/data/export/spec.md"
  before=$(snapshot); out=$(node "$S" check --change demo)
  is "check writes nothing" "$(snapshot)" "$before"
  has "check says what will happen" "$out" 'auth: added "Passkeys"'
  has "check notes a missing Purpose" "$out" 'note: data/export: the area is new'
  archive >/dev/null
  is "a nested area lands in the same place" "$(grep -c 'Requirement: Export' openspec/specs/data/export/spec.md)" 1
  project "$BASE" "$(edit ADDED "$PASSKEY")"; echo x >"$C/specs/login.md"
  has "a spec file in the wrong place is refused" "$(archive)" "login.md would be ignored"

  echo "-- tasks and the archive folder --"
  project "$BASE" "$(edit ADDED "$PASSKEY")"; echo yes >"$C/.route"
  printf '## 1. A\n- [x] 1.1 one\n  - [ ] 1.2 two\n- [~] 1.3 three\n- [a](b)\n' >"$C/tasks.md"
  before=$(snapshot); out=$(archive)
  is "an open task stops it" "$(printf '%s\n' "$out" | tr '\n' '|')" "changes.mjs: not done: 1.2 two|changes.mjs: not done: 1.3 three|"
  is "...with nothing changed" "$(snapshot)" "$before"
  has "list counts tasks" "$(node "$S" list)" "demo: 1/3 tasks done"
  has "list names areas and requirements" "$(node "$S" list)" "auth: Session length; Password sign-in; Sign-out"
  out=$(node "$S" archive --change demo --with-open-tasks)
  has "--with-open-tasks archives and says so" "$out" "archived with an open task: 1.2 two"
  has "it prints the folder" "$out" "archived at openspec/changes/archive/$TODAY-demo/"
  is "hidden files move along" "$(cat "openspec/changes/archive/$TODAY-demo/.route")" yes
  has "an archived change is off the list" "$(node "$S" list)" "Changes: none"
  mkdir -p "$C/specs/auth"; edit ADDED "$EXPORT" >"$C/specs/auth/spec.md"; before=$(snapshot)
  has "the same name twice in a day is refused" "$(archive)" "$TODAY-demo already exists"
  is "...before anything is merged" "$(snapshot)" "$before"
  project "$BASE" x; mv "$C/specs" "$T/unused-$n"
  has "a change without spec edits is archived" "$(archive)" "demo has no spec edits"
  is "...and the spec stays" "$(cat "$A")" "$BASE"

  echo "-- the examples the agent copies --"
  DOC="$ROOT/skills/opsx-propose-review/references/artifacts.md"
  example() { awk -v h="## $1." 'index($0, h) == 1 {in_part=1} in_part && /^```$/ {exit} show {print} in_part && /^```md$/ {show=1}' "$DOC"; }
  project "" "$(example 2)"; example 4 >"$C/tasks.md"
  is "the spec example merges as it is" "$(node "$S" check --change demo 2>&1)" "$(printf 'auth: added "CSV export"\nchanges.mjs: demo fits openspec/specs/')"
  has "the task example is counted" "$(node "$S" list)" "demo: 0/4 tasks done"

  echo "-- bad calls --"
  code() { node "$S" "$@" >/dev/null 2>&1; echo $?; }
  is "no command" "$(code)" 2
  is "an unknown option" "$(code list --all)" 2
  is "a path instead of a name" "$(code archive --change ../x)" 2
  is "a change that is not there" "$(code check --change nope)" 1
  is "the archive folder is no change" "$(code archive --change archive)" 1
  cd "$T" && is "no openspec/ here" "$(code list)" 1
fi

echo
echo "Passed: $pass  Failed: $fail"
[ "$fail" -eq 0 ]
