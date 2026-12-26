#!/usr/bin/env bash
# Smoke test for this plugin's JSON manifests and markdown frontmatter.
#
# Catches the class of bug that reached commit e57b8ad unnoticed: #1 (
# hooks/hooks.json missing its top-level "hooks" wrapper) and #21 (.mcp.json
# not matching a shape Claude Code actually loads) were both silent,
# structurally-wrong JSON that no one ran the plugin against a real repo to
# catch. Note on #21: the two shapes are not right-and-wrong. Every official
# plugin in claude-plugins-official puts servers at the top level, while the
# plugin reference documents the "mcpServers" wrapper; both load, so this
# script checks that the servers themselves are launchable rather than
# policing which wrapper is used. This script needs nothing
# beyond a POSIX shell — jq is used if present, with a python3 or node
# fallback, and a degraded grep-based check if none of the three exist.
#
# Run from anywhere:
#   bash tests/smoke-json-schema.sh
set -u

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT" || exit 1

pass_count=0
fail_count=0
warn_count=0

ok()   { printf '  [OK]   %s\n' "$1"; pass_count=$((pass_count + 1)); }
bad()  { printf '  [FAIL] %s\n' "$1"; fail_count=$((fail_count + 1)); }
note() { printf '  [WARN] %s\n' "$1"; warn_count=$((warn_count + 1)); }

echo "== sdd-harness-web-ykryshtopa :: JSON schema + frontmatter smoke test =="
echo "Repo root: $ROOT"

if command -v jq >/dev/null 2>&1; then
  ENGINE=jq
elif command -v python3 >/dev/null 2>&1; then
  ENGINE=python3
elif command -v node >/dev/null 2>&1; then
  ENGINE=node
else
  ENGINE=none
fi
echo "JSON engine: $ENGINE"
if [ "$ENGINE" = none ]; then
  note "no jq, python3, or node found on PATH — JSON checks degrade to a crude grep-based sanity check that cannot fully validate syntax or shape"
fi
echo

# --- JSON helpers, one implementation per available engine -----------------

json_valid() {
  f="$1"
  case "$ENGINE" in
    jq) jq empty "$f" >/dev/null 2>&1 ;;
    python3) python3 -c 'import json,sys; json.load(open(sys.argv[1]))' "$f" >/dev/null 2>&1 ;;
    node) node -e 'JSON.parse(require("fs").readFileSync(process.argv[1],"utf8"))' "$f" >/dev/null 2>&1 ;;
    none) [ -s "$f" ] && head -c 1 "$f" | grep -q '[{[]' ;;
  esac
}

json_has_top_key() {
  f="$1"; key="$2"
  case "$ENGINE" in
    jq) jq -e --arg k "$key" 'has($k)' "$f" >/dev/null 2>&1 ;;
    python3) python3 -c '
import json, sys
d = json.load(open(sys.argv[1]))
sys.exit(0 if isinstance(d, dict) and sys.argv[2] in d else 1)
' "$f" "$key" ;;
    node) node -e '
const d = JSON.parse(require("fs").readFileSync(process.argv[1],"utf8"));
process.exit(d && typeof d === "object" && Object.prototype.hasOwnProperty.call(d, process.argv[2]) ? 0 : 1);
' "$f" "$key" ;;
    none) grep -qE "\"$key\"[[:space:]]*:" "$f" ;;
  esac
}

# Print a top-level string field, or nothing when absent.
json_str() {
  f="$1"; key="$2"
  case "$ENGINE" in
    jq) jq -r --arg k "$key" '.[$k] // "" | tostring' "$f" 2>/dev/null ;;
    python3) python3 -c '
import json, sys
d = json.load(open(sys.argv[1]))
v = d.get(sys.argv[2]) if isinstance(d, dict) else None
print("" if v is None else v)
' "$f" "$key" 2>/dev/null ;;
    node) node -e '
const d = JSON.parse(require("fs").readFileSync(process.argv[1],"utf8"));
const v = d && typeof d === "object" ? d[process.argv[2]] : undefined;
process.stdout.write(v === undefined || v === null ? "" : String(v));
' "$f" "$key" 2>/dev/null ;;
    none) sed -n "s/.*\"$key\"[[:space:]]*:[[:space:]]*\"\([^\"]*\)\".*/\1/p" "$f" | head -1 ;;
  esac
}

# Print a string field of the first entry in plugins[], or nothing.
json_plugin0_str() {
  f="$1"; key="$2"
  case "$ENGINE" in
    jq) jq -r --arg k "$key" '(.plugins[0][$k] // "") | tostring' "$f" 2>/dev/null ;;
    python3) python3 -c '
import json, sys
d = json.load(open(sys.argv[1]))
p = (d.get("plugins") or [{}])[0]
v = p.get(sys.argv[2]) if isinstance(p, dict) else None
print("" if v is None else v)
' "$f" "$key" 2>/dev/null ;;
    node) node -e '
const d = JSON.parse(require("fs").readFileSync(process.argv[1],"utf8"));
const p = (d.plugins || [{}])[0] || {};
const v = p[process.argv[2]];
process.stdout.write(v === undefined || v === null ? "" : String(v));
' "$f" "$key" 2>/dev/null ;;
    none) sed -n "s/.*\"$key\"[[:space:]]*:[[:space:]]*\"\([^\"]*\)\".*/\1/p" "$f" | head -1 ;;
  esac
}

json_lacks_top_key() {
  f="$1"; key="$2"
  if json_has_top_key "$f" "$key"; then
    return 1
  else
    return 0
  fi
}

# Every declared MCP server must be launchable: a stdio server has a
# "command", an http/sse one has a "url". Servers live either at the top
# level (the form every official plugin in claude-plugins-official ships) or
# under an "mcpServers" wrapper (the form the plugin reference documents) —
# Claude Code reads both, so this accepts both and only checks the entries.
mcp_entries_launchable() {
  f="$1"
  case "$ENGINE" in
    jq) jq -e '(if has("mcpServers") then .mcpServers else . end) | (to_entries | length) > 0 and (to_entries | all(.value | (has("command") or has("url"))))' "$f" >/dev/null 2>&1 ;;
    python3) python3 -c '
import json, sys
d = json.load(open(sys.argv[1]))
if isinstance(d, dict) and "mcpServers" in d:
    d = d["mcpServers"]
sys.exit(0 if isinstance(d, dict) and len(d) > 0 and all(isinstance(v, dict) and ("command" in v or "url" in v) for v in d.values()) else 1)
' "$f" ;;
    node) node -e '
let d = JSON.parse(require("fs").readFileSync(process.argv[1],"utf8"));
if (d && typeof d === "object" && d.mcpServers) d = d.mcpServers;
const vals = Object.values(d || {});
process.exit(vals.length > 0 && vals.every(v => v && typeof v === "object" && ("command" in v || "url" in v)) ? 0 : 1);
' "$f" ;;
    none) grep -qE '"(command|url)"' "$f" ;;
  esac
}

marketplace_plugins_shape_ok() {
  f="$1"
  case "$ENGINE" in
    jq) jq -e '(.plugins | type) == "array" and (.plugins | length) > 0 and (.plugins | all(has("name") and has("source")))' "$f" >/dev/null 2>&1 ;;
    python3) python3 -c '
import json, sys
d = json.load(open(sys.argv[1]))
p = d.get("plugins")
sys.exit(0 if isinstance(p, list) and len(p) > 0 and all(isinstance(x, dict) and "name" in x and "source" in x for x in p) else 1)
' "$f" ;;
    node) node -e '
const d = JSON.parse(require("fs").readFileSync(process.argv[1],"utf8"));
const p = d.plugins;
process.exit(Array.isArray(p) && p.length > 0 && p.every(x => x && typeof x === "object" && "name" in x && "source" in x) ? 0 : 1);
' "$f" ;;
    none) grep -q '"plugins"' "$f" && grep -q '"source"' "$f" ;;
  esac
}

# --- Checks 1 & 2: JSON syntax + shape --------------------------------------

echo "-- JSON syntax --"
for f in .claude-plugin/plugin.json .claude-plugin/marketplace.json hooks/hooks.json mcp-config.json; do
  if [ ! -f "$f" ]; then
    bad "$f does not exist"
    continue
  fi
  if json_valid "$f"; then
    ok "$f is valid JSON"
  else
    bad "$f is not valid JSON"
  fi
done
echo

echo "-- JSON shape --"

# #1: hooks.json must have a top-level "hooks" key, not be the bare
# {"PreToolUse": [...]} shape that broke the whole hook layer.
if [ -f hooks/hooks.json ] && json_valid hooks/hooks.json; then
  if json_has_top_key hooks/hooks.json hooks; then
    ok 'hooks/hooks.json has top-level "hooks" key'
  else
    bad 'hooks/hooks.json is MISSING the top-level "hooks" key (this is #1 — the hook layer silently never loads)'
  fi
fi

if [ -f .claude-plugin/plugin.json ] && json_valid .claude-plugin/plugin.json; then
  missing=""
  for key in name version description; do
    json_has_top_key .claude-plugin/plugin.json "$key" || missing="$missing $key"
  done
  if [ -z "$missing" ]; then
    ok ".claude-plugin/plugin.json has name, version, description"
  else
    bad ".claude-plugin/plugin.json is missing key(s):$missing"
  fi
fi

# A declared version pins installs: Claude Code caches by resolved version
# and skips a plugin whose version it already has, so a release pushed
# without a bump reaches nobody. These three checks make the release rule
# from the README enforceable rather than remembered.
if [ -f .claude-plugin/plugin.json ] && json_valid .claude-plugin/plugin.json; then
  ver="$(json_str .claude-plugin/plugin.json version)"
  if printf '%s' "$ver" | grep -qE '^[0-9]+\.[0-9]+\.[0-9]+([-+][0-9A-Za-z.-]+)?$'; then
    ok "plugin.json version \"$ver\" is semver"
  else
    bad "plugin.json version \"$ver\" is not semver (major.minor.patch)"
  fi

  if [ -f .claude-plugin/marketplace.json ] && json_valid .claude-plugin/marketplace.json; then
    if [ -n "$(json_plugin0_str .claude-plugin/marketplace.json version)" ]; then
      bad 'the marketplace entry also declares a "version" — Claude Code silently prefers plugin.json, so a stale manifest would mask it. Keep the version in plugin.json only'
    else
      ok 'the marketplace entry leaves "version" to plugin.json (no competing value)'
    fi
  fi

  if [ -f CHANGELOG.md ]; then
    if grep -qE "^##[[:space:]]+v?${ver}([[:space:]]|$)" CHANGELOG.md; then
      ok "CHANGELOG.md has a section for $ver"
    else
      bad "CHANGELOG.md has no \"## $ver\" section — bump and changelog entry go together"
    fi
  else
    bad "CHANGELOG.md does not exist, so no release is documented"
  fi
fi

if [ -f .claude-plugin/marketplace.json ] && json_valid .claude-plugin/marketplace.json; then
  missing=""
  for key in name owner plugins; do
    json_has_top_key .claude-plugin/marketplace.json "$key" || missing="$missing $key"
  done
  if [ -n "$missing" ]; then
    bad ".claude-plugin/marketplace.json is missing key(s):$missing"
  elif marketplace_plugins_shape_ok .claude-plugin/marketplace.json; then
    ok ".claude-plugin/marketplace.json has name, owner, and a non-empty plugins[] with name+source"
  else
    bad ".claude-plugin/marketplace.json's plugins[] entries are missing name/source, or plugins is empty/not an array"
  fi
fi

# #21: the server list must declare at least one launchable server, in either
# of the two shapes Claude Code accepts (see mcp_entries_launchable above).
#
# The file is mcp-config.json, named in plugin.json's "mcpServers" key, and
# deliberately NOT .mcp.json: a file of that name in the repo root is also read
# as this repository's own *project* MCP config, which requires the mcpServers
# wrapper and fails loudly in `claude mcp list` without it. Both spellings load
# fine as a plugin -- verified live, both servers Connected -- so the rename is
# about the plugin repo's own diagnostics staying readable, nothing else.
if [ -f .mcp.json ]; then
  bad ".mcp.json is back in the repo root -- it doubles as this repo's project MCP config and breaks \`claude mcp list\`; the plugin's list belongs in mcp-config.json"
else
  ok "no .mcp.json in the repo root (the plugin's server list lives in mcp-config.json)"
fi
if [ -f mcp-config.json ] && json_valid mcp-config.json; then
  if json_lacks_top_key mcp-config.json mcpServers; then
    shape='servers as top-level keys (the shipped-plugin form)'
  else
    shape='servers under an "mcpServers" wrapper (the documented form)'
  fi
  if mcp_entries_launchable mcp-config.json; then
    ok "mcp-config.json declares $shape, each with a \"command\" or \"url\""
  else
    bad "mcp-config.json has $shape but an entry is missing both \"command\" and \"url\", or there are no servers at all"
  fi
  declared="$(sed -n 's/.*"mcpServers"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' .claude-plugin/plugin.json | head -1)"
  if [ "$declared" = "./mcp-config.json" ]; then
    ok ".claude-plugin/plugin.json points \"mcpServers\" at ./mcp-config.json"
  else
    bad ".claude-plugin/plugin.json's \"mcpServers\" is \"$declared\", not \"./mcp-config.json\" -- the servers would not load"
  fi
else
  bad "mcp-config.json is missing or not valid JSON"
fi
echo

# --- Check 3: frontmatter ----------------------------------------------------

echo "-- Frontmatter --"

# Print the lines strictly between the file's first "---" and the next "---".
# Prints nothing if the frontmatter is never closed by a second "---" —
# an unterminated block is not valid frontmatter, not a pass.
extract_frontmatter() {
  awk '
    NR == 1 && $0 == "---" { infm = 1; next }
    infm && $0 == "---" { closed = 1; exit }
    infm { buf[n++] = $0 }
    END { if (closed) for (i = 0; i < n; i++) print buf[i] }
  ' "$1"
}

check_frontmatter() {
  file="$1"; shift
  fm="$(extract_frontmatter "$file")"
  if [ -z "$fm" ]; then
    bad "$file has no YAML frontmatter (must start with a --- line)"
    return
  fi
  missing=""
  for field in "$@"; do
    printf '%s\n' "$fm" | grep -qE "^${field}:" || missing="$missing $field"
  done
  if [ -n "$missing" ]; then
    bad "$file frontmatter is missing field(s):$missing"
  else
    ok "$file frontmatter has: $*"
  fi
}

shopt -s nullglob 2>/dev/null || true

for f in skills/*/SKILL.md; do
  check_frontmatter "$f" name description
done

for f in agents/*.md; do
  check_frontmatter "$f" name description tools model
done

# A field's presence isn't enough: the block has to be parseable YAML. An
# unquoted plain scalar containing ": " (e.g. `description: ... <example>
# Context: ...`) makes YAML read a nested mapping key and the whole
# frontmatter fails — at which point every field is dropped and a
# "read-only" agent silently inherits the full tool set. Quote such a value
# or make it a folded block scalar (`>-`), as the agents here do.
check_frontmatter_parseable() {
  file="$1"
  offenders="$(extract_frontmatter "$file" | awk '
    /^[A-Za-z_-]+:[[:space:]]/ {
      key = $0; sub(/:.*/, "", key)
      val = $0; sub(/^[A-Za-z_-]+:[[:space:]]+/, "", val)
      first = substr(val, 1, 1)
      if (first == ">" || first == "|" || first == "\"" || first == "'"'"'") next
      if (val ~ /: /) print key
    }')"
  if [ -n "$offenders" ]; then
    bad "$file frontmatter would fail to parse as YAML — unquoted value(s) containing \": \" in field(s): $(printf '%s' "$offenders" | tr '\n' ' ')"
  else
    ok "$file frontmatter is YAML-parseable (no unquoted \": \" in a plain scalar)"
  fi
}

for f in skills/*/SKILL.md agents/*.md; do
  check_frontmatter_parseable "$f"
done
echo

# --- Check: instruction length (V-4) ----------------------------------------

echo "-- Instruction length --"

# A hard 250-line cap would go red immediately on two instructions that
# already passed it before this rule existed, and the workflow requires a
# green test before merging any session -- so a flat cap would drag "split
# up two large instructions" into this change uninvited. Grandfathering
# today's size as a per-file ceiling avoids that: no file may grow, but
# nothing has to be split right now either. See
# harness-audit/v0.4.0-implemented/05-design-rationale.txt, decision 8.
# Ratchet: whenever one of these files is split, its cap tightens to the new
# size in the same commit. 0.4.1 moved the conditional and reference-shaped
# parts of both into references/ (init-harness 838 -> 408 -> 347, opsx-apply-git
# 475 -> 441), so the old ceilings would have left room to grow straight back
# into the size the split just removed.
#
# opsx-apply-git lands at 441 rather than the 433 the first pass reached: §5's
# numbered steps had to come back inline as a one-line-each outline, because
# four other files cite them ("§5.3", "§5 step 5") and one of those citations
# ships inside the block written into the user's own CLAUDE.md. A numbered step
# other skills cite is a public anchor, not detail — the §-citation check below
# is what now keeps that true.
SKILL_LINE_CAP=250
grandfathered_skill_cap() {
  case "$1" in
    init-harness) echo 347 ;;
    opsx-apply-git) echo 458 ;;
    # code-review was already sitting at the flat 250-line cap before 0.6.0's
    # context7 trigger (item 9) added its own 0-token prefilter section,
    # the same shape as the risk and traceability prefilters already there.
    code-review) echo 265 ;;
    *) echo "" ;;
  esac
}

for f in skills/*/SKILL.md; do
  skill_name="$(basename "$(dirname "$f")")"
  lines="$(wc -l < "$f" | tr -d ' ')"
  cap="$(grandfathered_skill_cap "$skill_name")"
  if [ -n "$cap" ]; then
    if [ "$lines" -le "$cap" ]; then
      ok "$f is $lines lines (grandfathered cap: $cap)"
    else
      bad "$f grew to $lines lines, past its grandfathered cap of $cap lines"
    fi
  else
    if [ "$lines" -le "$SKILL_LINE_CAP" ]; then
      ok "$f is $lines lines (limit: $SKILL_LINE_CAP)"
    else
      bad "$f is $lines lines, over the $SKILL_LINE_CAP-line limit"
    fi
  fi
done
echo

# --- Check: agent file length -------------------------------------------------

echo "-- Agent file length --"

# Same ratchet as the instruction-length check above, applied to agents/*.md,
# with no grandfathered exceptions: no agent file is over this limit today.
# A skill's body is split into SKILL.md (always loaded) and references/
# (loaded on demand), so moving detail out of SKILL.md actually shrinks what
# loads on every run. An agent has no such split: its file IS its request,
# loaded whole, every time it runs. A file that hits this limit is fixed by
# shortening its wording, not by moving rules to a reference file — the
# agent reads the rules either way, so moving them out saves nothing.
AGENT_LINE_CAP=200

for f in agents/*.md; do
  lines="$(wc -l < "$f" | tr -d ' ')"
  if [ "$lines" -le "$AGENT_LINE_CAP" ]; then
    ok "$f is $lines lines (limit: $AGENT_LINE_CAP)"
  else
    bad "$f is $lines lines, over the $AGENT_LINE_CAP-line limit"
  fi
done
echo

# --- Check for 0.3.0 surfaces (#U17) ----------------------------------------

echo "-- 0.3.0 surfaces --"

# harnessVersion's documented example in init-harness Step 8 must be
# semver-shaped, the same shape plugin.json's own "version" is checked
# against above. The SKILL.md text is explicit that the example value itself
# ("0.3.0") is "the shape, not a constant to copy" -- so this checks form,
# not equality with plugin.json.
INIT_SKILL="skills/init-harness/SKILL.md"
# The manifest example moved out of SKILL.md into this reference when Step 8
# was split for progressive disclosure. The checks below follow the content,
# not the filename: what matters is that the example a run copies from is
# semver-shaped and still names the keys later releases added.
MANIFEST_REF="skills/init-harness/references/manifest-schema.md"
if [ ! -f "$INIT_SKILL" ]; then
  bad "$INIT_SKILL does not exist"
elif [ ! -f "$MANIFEST_REF" ]; then
  bad "$MANIFEST_REF does not exist — Step 8's manifest example has no home"
else
  example_version="$(grep -m1 '"harnessVersion":' "$MANIFEST_REF" | sed -E 's/.*"harnessVersion":[[:space:]]*"([^"]*)".*/\1/')"
  if printf '%s' "$example_version" | grep -qE '^[0-9]+\.[0-9]+\.[0-9]+([-+][0-9A-Za-z.-]+)?$'; then
    ok "$MANIFEST_REF's harnessVersion example (\"$example_version\") is shaped like a semver version"
  else
    bad "$MANIFEST_REF's harnessVersion example is missing or not semver-shaped"
  fi

  if grep -q '"maxFixAttempts"' "$MANIFEST_REF" && grep -q '"toolchainVerifiedAt"' "$MANIFEST_REF"; then
    ok "$MANIFEST_REF documents maxFixAttempts and toolchainVerifiedAt in the manifest example"
  else
    bad "$MANIFEST_REF's manifest example is missing maxFixAttempts and/or toolchainVerifiedAt"
  fi

  # The tests block (0.11.0) is optional in a project's manifest but
  # mandatory in the example a run copies from: a key nobody can see in the
  # example is a key nobody writes, and the pre-push chain and the replay
  # before push that depend on it then quietly stay off forever. The two
  # keys it replaced must be gone from the example, or a run copies both.
  manifest_example="$(awk '/^```json$/{f=1;next} /^```$/{if(f)exit} f' "$MANIFEST_REF")"
  if printf '%s' "$manifest_example" | jq -e '
      (.tests.integration | has("script") and has("requires") and has("healthCheck")
                              and has("envCommand") and has("mailCatcherUrl"))
      and (.tests.e2e | has("command") and has("dir") and has("externalTag")
                        and has("replayBeforePush") and has("preflight"))' >/dev/null 2>&1; then
    ok "$MANIFEST_REF documents every tests.* field in the manifest example"
  else
    bad "$MANIFEST_REF's manifest example is missing the tests block or one of its fields"
  fi
  if printf '%s' "$manifest_example" | jq -e '(.scripts | has("testIntegration")) or has("webQaScenariosDir")' >/dev/null 2>&1; then
    bad "$MANIFEST_REF's manifest example still carries scripts.testIntegration or webQaScenariosDir"
  else
    ok "$MANIFEST_REF's manifest example carries neither pre-0.11.0 test key"
  fi

  # Model names (0.12.0): the Agent tool's model parameter takes only these
  # four. A full name in the example is copied into every new manifest and
  # then rejected on every delegation that reads it.
  bad_models="$(printf '%s' "$manifest_example" | jq -r '.models // {} | to_entries[] | select(.value | IN("sonnet","opus","haiku","fable") | not) | "\(.key)=\(.value)"' 2>/dev/null)"
  if [ -z "$bad_models" ] && printf '%s' "$manifest_example" | jq -e '.models | length > 0' >/dev/null 2>&1; then
    ok "$MANIFEST_REF's models example uses short names only"
  else
    bad "$MANIFEST_REF's models example has a non-short name or no models: ${bad_models:-none}"
  fi
  for f in agents/*.md evals/support/harness.json evals/support/make-repo.sh; do
    if [ "${f##*.}" = json ]; then
      vals="$(jq -r '.models // {} | .[]' "$f" 2>/dev/null)"
    elif [ "${f##*.}" = sh ]; then
      # make-repo.sh writes its manifest from a heredoc: read its models line.
      vals="$(grep -o '"models": {[^}]*}' "$f" | sed 's/^/{/; s/$/}/' | jq -r '.models[]' 2>/dev/null)"
      [ -n "$vals" ] || vals="no models block found"
    else
      vals="$(awk 'NR>1 && /^---$/{exit} /^model:/{print $2}' "$f")"
    fi
    odd="$(printf '%s\n' "$vals" | grep -vxE 'sonnet|opus|haiku|fable' | grep . || true)"
    if [ -z "$odd" ]; then ok "$f names models by short name"; else bad "$f has a full model name: $odd"; fi
  done

  # The readers' fallback chains, run against both manifest shapes: an
  # upgraded one must win with the tests key, a not-yet-upgraded one must
  # still resolve the old key, and one with neither must get the default.
  # The expressions are taken from the docs themselves, so a typo there
  # fails here.
  dir_expr="$(grep -o "\.tests\.e2e\.dir // \.webQaScenariosDir // \"tests/web-qa-scenarios\"" skills/web-qa/SKILL.md | head -1)"
  int_expr="$(grep -o '\.tests\.integration\.script // \.scripts\.testIntegration // empty' skills/init-harness/references/toolchain-proof.md | head -1)"
  old_shape='{"scripts":{"testIntegration":"it:old"},"webQaScenariosDir":"e2e-old"}'
  both_shape='{"scripts":{"testIntegration":"it:old"},"webQaScenariosDir":"e2e-old","tests":{"integration":{"script":"it:new"},"e2e":{"dir":"e2e-new"}}}'
  if [ -n "$dir_expr" ] && [ -n "$int_expr" ] \
     && [ "$(printf '%s' "$old_shape"  | jq -r "$dir_expr")" = "e2e-old" ] \
     && [ "$(printf '%s' "$old_shape"  | jq -r "$int_expr")" = "it:old" ] \
     && [ "$(printf '%s' "$both_shape" | jq -r "$dir_expr")" = "e2e-new" ] \
     && [ "$(printf '%s' "$both_shape" | jq -r "$int_expr")" = "it:new" ] \
     && [ "$(printf '%s' '{}' | jq -r "$dir_expr")" = "tests/web-qa-scenarios" ] \
     && [ -z "$(printf '%s' '{}' | jq -r "$int_expr")" ]; then
    ok "the tests-first, old-key-second reads resolve on new, old and empty manifests"
  else
    bad "a tests-first fallback read in web-qa/SKILL.md or toolchain-proof.md is missing or resolves wrongly"
  fi
fi

# Every harness-log.jsonl line literal -- one per gate skill, plus
# opsx-apply-git's two skip forms -- must emit the exact same field set.
# This is the check that would have caught "updated five places out of
# seven" (#U13's own risk, named in the plan) instead of a human noticing a
# missing field months later while reading harness-stats output.
log_line_fields() {
  # field names only, in order, comma-joined, from one object literal line.
  # context7Lookups (0.12.0) is the one per-gate extra a SKILL.md line may
  # carry: only the two reviewers that call context7 themselves log it, and
  # the shared fields before it are still compared in full.
  printf '%s\n' "$1" | grep -oE '[A-Za-z0-9]+:' | tr -d ':' | grep -vx 'context7Lookups' | tr '\n' ','
}

log_lines="$(grep -rn 'ts:\$ts' skills/*/SKILL.md 2>/dev/null)"
if [ -z "$log_lines" ]; then
  bad "no harness-log.jsonl line literals found under skills/*/SKILL.md"
else
  first_fields=""; first_loc=""; mismatches=""; total=0
  while IFS= read -r logline; do
    [ -z "$logline" ] && continue
    loc="$(printf '%s' "$logline" | cut -d: -f1,2)"
    content="$(printf '%s' "$logline" | cut -d: -f3-)"
    fields="$(log_line_fields "$content")"
    total=$((total + 1))
    if [ -z "$first_fields" ]; then
      first_fields="$fields"; first_loc="$loc"
    elif [ "$fields" != "$first_fields" ]; then
      mismatches="$mismatches $loc"
    fi
  done <<LOGEOF
$log_lines
LOGEOF
  if [ -n "$mismatches" ]; then
    bad "harness-log.jsonl line field set differs from $first_loc ($first_fields) at:$mismatches"
  else
    ok "all $total harness-log.jsonl line literals (every gate + opsx-apply-git's two skip forms) share the same field set"
  fi
fi

# Claude Code substitutes ${CLAUDE_PLUGIN_ROOT} only in SKILL.md, agents and
# commands. In a reference file the agent reads it as text and the shell
# expands it to nothing: `node "/skills/..."` fails and the step quietly does
# nothing. 0.10.3 removed it, 0.11.0 and 0.12.0 brought it back. References
# give paths relative to themselves instead.
in_refs="$(grep -rln 'CLAUDE_PLUGIN_ROOT' skills/*/references/ 2>/dev/null)"
if [ -n "$in_refs" ]; then
  bad "\${CLAUDE_PLUGIN_ROOT} in a reference file (not substituted there): $(printf '%s' "$in_refs" | tr '\n' ' ')"
else
  ok "no reference file relies on \${CLAUDE_PLUGIN_ROOT}"
fi

# Review agents run at high effort, whatever the session is set to (0.13.0).
for a in architecture-reviewer code-reviewer deep-reviewer devils-advocate harness-reviewer spec-reviewer; do
  if awk 'NR>1&&/^---$/{exit} NR>1' "agents/$a.md" | grep -qx 'effort: high'; then
    ok "agents/$a.md runs at high effort"
  else
    bad "agents/$a.md lacks \"effort: high\" in its frontmatter"
  fi
done

# So do the skills that write or check architecture.
for s in opsx-propose-review opsx-update-review architecture-review; do
  if awk 'NR>1&&/^---$/{exit} NR>1' "skills/$s/SKILL.md" | grep -qx 'effort: high'; then
    ok "skills/$s/SKILL.md runs at high effort"
  else
    bad "skills/$s/SKILL.md lacks \"effort: high\" in its frontmatter"
  fi
done

# The plugin writes and archives a change by itself (0.16.0). A call to the
# OpenSpec command left in a skill would fail in every project without the
# package. upgrade-mode.md alone may name it: it says what to remove.
openspec_calls="$(grep -rnE 'npx[^`]*openspec|(^|[^/[:alnum:]_-])openspec (archive|config|init|instructions|list|new|show|status|update|validate)([^[:alnum:]]|$)' \
  skills agents hooks 2>/dev/null | grep -v '^skills/init-harness/references/upgrade-mode\.md:')"
if [ -n "$openspec_calls" ]; then
  bad "the OpenSpec command is still called at: $(printf '%s' "$openspec_calls" | cut -d: -f1,2 | tr '\n' ' ')"
else
  ok "no skill, agent or hook calls the OpenSpec command"
fi
# Without an allow rule every call to these scripts would stop for a prompt.
for script in opsx-apply-git/scripts/changes.mjs web-qa/scripts/api-request.mjs; do
  if grep -qF "\"Bash(node \\\"/*/$script\\\" *)\"" skills/init-harness/references/permissions-template.md; then
    ok "permissions-template.md allows ${script##*/}"
  else
    bad "permissions-template.md has no allow rule for ${script##*/}"
  fi
done
# That command used to add openspec/config.yaml to every document. Now a
# skill that doesn't read the file loses the project's rules without a word.
for f in skills/opsx-propose-review/SKILL.md skills/opsx-propose-review/references/artifacts.md skills/opsx-update-review/SKILL.md; do
  if grep -q '`openspec/config.yaml`' "$f"; then
    ok "$f reads openspec/config.yaml"
  else
    bad "$f never names openspec/config.yaml, so the project's context and rules are lost"
  fi
done

# The security audit (0.15.0) is pinned to Opus at xhigh effort, and it is
# never a step of the change process: nothing else in the plugin may call it.
# The manifest schema is the one file allowed to name it -- it lists the rule
# codes and says why there is no models.* key.
audit_fm="$(extract_frontmatter agents/security-auditor.md)"
if printf '%s\n' "$audit_fm" | grep -qx 'model: opus' && printf '%s\n' "$audit_fm" | grep -qx 'effort: xhigh'; then
  ok "agents/security-auditor.md runs on opus at xhigh effort"
else
  bad "agents/security-auditor.md must have \"model: opus\" and \"effort: xhigh\" in its frontmatter"
fi
audit_callers="$(grep -rlE 'security-audit(or)?' skills agents hooks 2>/dev/null \
  | grep -vE '^skills/security-audit/|^agents/security-auditor\.md$|^skills/init-harness/references/manifest-schema\.md$')"
if [ -n "$audit_callers" ]; then
  bad "the security audit is on demand only, but it is named in: $(printf '%s' "$audit_callers" | tr '\n' ' ')"
else
  ok "no other skill, agent or hook calls the security audit"
fi

# No model version is written into the plugin's instructions: models.* holds
# short names that follow the newest model of a family, full names convert
# by the claude-<family>- rule, and a pin lives in the project's
# ANTHROPIC_DEFAULT_<FAMILY>_MODEL. A version in the text goes stale with the
# next release -- the old full-name table did, and stopped upgrades on a
# newer name.
versioned="$(grep -rnoiE 'claude-(opus|sonnet|haiku|fable)-[0-9][-0-9]*' skills agents hooks 2>/dev/null)"
if [ -n "$versioned" ]; then
  bad "a model version is named in plugin text: $(printf '%s' "$versioned" | tr '\n' ' ')"
else
  ok "no model version is named in skills/, agents/ or hooks/"
fi

# 0.12.0: the log is one file per branch. Every append must go to that file,
# spelled the same way everywhere, and nothing may write the pre-0.12.0
# single file any more -- one missed writer would quietly keep feeding the
# old file, and GitHub would show its PRs as conflicting again.
LOG_TARGET='>> ".claude/harness-log/$(git branch --show-current | sed "s#/#--#g").jsonl"'
old_writers="$(grep -rnE '(>>|git add) *"?\.claude/harness-log\.jsonl' skills agents hooks 2>/dev/null)"
if [ -n "$old_writers" ]; then
  bad "something still writes the pre-0.12.0 .claude/harness-log.jsonl: $(printf '%s' "$old_writers" | cut -d: -f1,2 | tr '\n' ' ')"
else
  ok "nothing writes the pre-0.12.0 .claude/harness-log.jsonl"
fi
# The second form: the four checks that run on the change's parent branch,
# where nothing commits the log, append to a new file per run, so two group
# PRs never carry the same file. Only those four skills (and log-findings.md,
# which documents it with a <check> placeholder) may use it.
CHANGE_TARGET_RE='>> "\.claude/harness-log/\$\(git branch --show-current \| sed "s#/#--#g"\)--(architecture-review|spec-review|spec-clarify|scaffold-review|<check>)--\$\(date -u \+%Y%m%dT%H%M%SZ\)\.jsonl"'
CHANGE_FILES_RE='^skills/(architecture-review|spec-review|spec-clarify|opsx-scaffold)/SKILL\.md:|^skills/opsx-apply-git/references/log-findings\.md:'
change_writers="$(grep -rnE "$CHANGE_TARGET_RE" skills agents hooks 2>/dev/null)"
misplaced="$(printf '%s\n' "$change_writers" | grep . | grep -vE "$CHANGE_FILES_RE")"
odd_targets="$(grep -rnE '>> *"?\.claude/harness-log/' skills agents hooks 2>/dev/null | grep -vF "$LOG_TARGET" | grep -vE "$CHANGE_TARGET_RE")"
writers="$(grep -rnF "$LOG_TARGET" skills agents hooks 2>/dev/null | wc -l | tr -d ' ')"
if [ -n "$misplaced" ]; then
  bad "the per-run log file is only for the four change-level checks, found at: $(printf '%s' "$misplaced" | cut -d: -f1,2 | tr '\n' ' ')"
elif [ "$(printf '%s\n' "$change_writers" | grep -cE '^skills/(architecture|spec)-review/SKILL\.md:')" -ne 2 ]; then
  bad "architecture-review and spec-review must each append their verdict line to a per-run log file"
elif [ -n "$odd_targets" ]; then
  bad "a log append spells the per-branch path differently: $(printf '%s' "$odd_targets" | cut -d: -f1,2 | tr '\n' ' ')"
elif [ "$writers" -lt 12 ]; then
  bad "only $writers per-branch log appends found, expected at least 12 -- did a writer lose its target?"
else
  ok "all log appends use one of the two paths ($writers per-branch, $(printf '%s\n' "$change_writers" | grep -c .) per-run)"
fi

# The kind:"finding" line (skills/opsx-apply-git/references/log-findings.md)
# is deliberately a different, shorter shape than the nine verdict lines
# above -- see that file's own note -- so it is checked against its own
# expected field set instead of being folded into the loop above. ruleNumber
# (0.5.0) is the one field added to this line since it was introduced;
# checking its presence here is what "update the field-set comparison" means
# for this session's only sanctioned journal-line change.
FINDING_LINE_REF="skills/opsx-apply-git/references/log-findings.md"
FINDING_LINE_EXPECTED="ts,change,kind,gate,finding,outcome,ruleNumber,"
if [ -f "$FINDING_LINE_REF" ]; then
  finding_line="$(grep 'ts:\$ts' "$FINDING_LINE_REF" 2>/dev/null | head -1)"
  if [ -z "$finding_line" ]; then
    bad "$FINDING_LINE_REF has no kind:\"finding\" line literal -- did it move?"
  else
    finding_fields="$(log_line_fields "$finding_line")"
    if [ "$finding_fields" = "$FINDING_LINE_EXPECTED" ]; then
      ok "$FINDING_LINE_REF's finding line has the expected field set (incl. ruleNumber)"
    else
      bad "$FINDING_LINE_REF's finding line field set is \"$finding_fields\", expected \"$FINDING_LINE_EXPECTED\""
    fi
  fi
else
  bad "$FINDING_LINE_REF does not exist"
fi

# web-qa's kind:"web-qa-flows" line (0.11.0) is the second kind-bearing
# shape. It lives in a reference so the verdict-line loop above never sees
# it, and harness-stats counts only kind-less lines as runs.
FLOWS_LINE_REF="skills/web-qa/references/log-fields.md"
FLOWS_LINE_EXPECTED="ts,change,kind,gate,recordedFlows,declinedFlows,failureKind,"
flows_line="$(grep 'ts:\$ts' "$FLOWS_LINE_REF" 2>/dev/null | grep 'web-qa-flows' | head -1)"
if [ -n "$flows_line" ] && [ "$(log_line_fields "$flows_line")" = "$FLOWS_LINE_EXPECTED" ]; then
  ok "$FLOWS_LINE_REF's web-qa-flows line has the expected field set"
else
  bad "$FLOWS_LINE_REF's web-qa-flows line is missing or its field set is not \"$FLOWS_LINE_EXPECTED\""
fi
stale_run_filters="$(grep -rlE 'kind != "finding"|kind !== .finding.|get\("kind"\) != "finding"' skills hooks 2>/dev/null)"
if [ -n "$stale_run_filters" ]; then
  bad "still counting every non-finding log line as a run, so web-qa-flows lines inflate it:" $stale_run_filters
else
  ok "every log reader under skills/ and hooks/ counts only kind-less lines as runs"
fi

# The Claude Code version floor is one number that has to be stated in three
# places at once -- the reference that explains it, the SessionStart hook that
# warns on it, and the README bullet a user reads before installing. Nothing
# in the plugin format can hold it once (`requirements` in plugin.json is an
# unknown key Claude Code ignores), so the copies are kept honest here: a
# release that raises the floor has to raise it everywhere or this goes red.
FLOOR_REF="skills/init-harness/references/claude-code-version.md"
if [ -f "$FLOOR_REF" ]; then
  ref_floor="$(grep -oE 'Claude Code >= [0-9]+\.[0-9]+\.[0-9]+' "$FLOOR_REF" | head -1 | grep -oE '[0-9]+\.[0-9]+\.[0-9]+')"
  hook_floor="$(grep -oE "floor='[0-9]+\.[0-9]+\.[0-9]+'" hooks/hooks.json | head -1 | grep -oE '[0-9]+\.[0-9]+\.[0-9]+')"
  readme_floor="$(grep -oE '\*\*Claude Code >= [0-9]+\.[0-9]+\.[0-9]+\*\*' README.md | head -1 | grep -oE '[0-9]+\.[0-9]+\.[0-9]+')"
  if [ -z "$ref_floor" ] || [ -z "$hook_floor" ] || [ -z "$readme_floor" ]; then
    bad "version floor not found in all three places (ref:\"$ref_floor\" hook:\"$hook_floor\" readme:\"$readme_floor\")"
  elif [ "$ref_floor" = "$hook_floor" ] && [ "$ref_floor" = "$readme_floor" ]; then
    ok "the Claude Code floor ($ref_floor) matches in $FLOOR_REF, hooks.json and README.md"
  else
    bad "Claude Code floor disagrees: $FLOOR_REF says $ref_floor, hooks.json says $hook_floor, README.md says $readme_floor"
  fi
else
  bad "$FLOOR_REF does not exist"
fi

# debug-loop's description needs to name concrete trigger phrases, not just
# describe what the skill generically does -- that's what lets Claude's own
# skill-matcher and a human reader tell when to reach for it.
DEBUG_LOOP_SKILL="skills/debug-loop/SKILL.md"
if [ -f "$DEBUG_LOOP_SKILL" ]; then
  desc="$(extract_frontmatter "$DEBUG_LOOP_SKILL" | grep '^description:')"
  missing=""
  for phrase in "maxFixAttempts" "web-qa FAIL" "CONFIRMED finding"; do
    printf '%s' "$desc" | grep -qF "$phrase" || missing="$missing [$phrase]"
  done
  if [ -n "$desc" ] && [ -z "$missing" ]; then
    ok "$DEBUG_LOOP_SKILL's frontmatter description names concrete trigger phrases"
  else
    bad "$DEBUG_LOOP_SKILL's frontmatter description is missing or missing trigger phrase(s):$missing"
  fi
else
  bad "$DEBUG_LOOP_SKILL does not exist"
fi

# Every {{PLACEHOLDER}} that appears in an init-harness reference template
# must also be named in SKILL.md, which is where the substitution is
# actually instructed. The two drift in one direction only: a placeholder
# added to a template and not to the skill ships a literal "{{FRAMEWORK}}"
# into a user's repo, and nothing else in this suite would notice. Both
# defects of this shape found so far -- a Vite script name hardcoded where a
# substitution belonged, and Step 5 naming two of four placeholders -- were
# caught by reading, which is exactly the method that doesn't scale.
tmpl_missing=""
tmpl_total=0
for tmpl in skills/init-harness/references/*.md; do
  [ -f "$tmpl" ] || continue
  for ph in $(grep -o '{{[A-Z_]*}}' "$tmpl" 2>/dev/null | sort -u); do
    tmpl_total=$((tmpl_total + 1))
    grep -qF "$ph" "$INIT_SKILL" 2>/dev/null \
      || tmpl_missing="$tmpl_missing [$(basename "$tmpl"):$ph]"
  done
done
if [ "$tmpl_total" -eq 0 ]; then
  bad "no {{PLACEHOLDER}} tokens found in skills/init-harness/references/ -- did the templates move?"
elif [ -n "$tmpl_missing" ]; then
  bad "placeholder(s) in a template but never named in $INIT_SKILL:$tmpl_missing"
else
  ok "all $tmpl_total template placeholders are named in $INIT_SKILL's substitution instructions"
fi
echo

# --- Check: progressive disclosure is wired up ------------------------------

echo "-- Progressive disclosure --"

# A SKILL.md loads in full every time its skill fires; a references/ file
# loads only when the instruction says to read it. That split is only safe
# while every extracted file is actually pointed at -- an unreferenced
# reference is not "documentation kept nearby", it is an instruction that
# silently stopped running. This is the check that keeps a future extraction
# from quietly dropping a step. A file counts as reachable when its basename
# appears in its own SKILL.md or in any sibling file within the same skill
# (record-rejection.mjs, for instance, is invoked by its .sh wrapper).
unreachable=""
reachable_total=0
for skill_dir in skills/*/; do
  skill_md="${skill_dir}SKILL.md"
  [ -f "$skill_md" ] || continue
  for aux in "$skill_dir"references/* "$skill_dir"scripts/*; do
    [ -f "$aux" ] || continue
    reachable_total=$((reachable_total + 1))
    base="$(basename "$aux")"
    if grep -qF "$base" "$skill_md" 2>/dev/null; then
      continue
    fi
    # not named directly -- look for an indirect mention from a sibling
    found=""
    for sib in "$skill_dir"references/* "$skill_dir"scripts/*; do
      [ -f "$sib" ] || continue
      [ "$sib" = "$aux" ] && continue
      grep -qF "$base" "$sib" 2>/dev/null && { found=1; break; }
    done
    [ -n "$found" ] || unreachable="$unreachable [$aux]"
  done
done
if [ "$reachable_total" -eq 0 ]; then
  bad "no references/ or scripts/ files found under skills/ -- did they move?"
elif [ -n "$unreachable" ]; then
  bad "file(s) never named by their own SKILL.md or any sibling, so nothing ever reads them:$unreachable"
else
  ok "all $reachable_total references/ and scripts/ files are reachable from their SKILL.md"
fi

# Every path a SKILL.md tells the model to read has to exist. A pointer to a
# renamed or deleted reference fails silently at run time: the model reads
# nothing and continues without the step.
dangling=""
link_total=0
for skill_md in skills/*/SKILL.md; do
  skill_dir="$(dirname "$skill_md")"
  for p in $(grep -o '`\(references\|scripts\)/[A-Za-z0-9._/-]*`' "$skill_md" 2>/dev/null | tr -d '`' | sort -u); do
    link_total=$((link_total + 1))
    [ -e "$skill_dir/$p" ] || dangling="$dangling [$skill_md -> $p]"
  done
done
if [ -n "$dangling" ]; then
  bad "SKILL.md points at path(s) that do not exist:$dangling"
else
  ok "all $link_total references/ and scripts/ paths named in a SKILL.md resolve"
fi

# Section citations (§4 step 2, §5.3, ...) are a second kind of pointer, and
# splitting a skill breaks them in a way no path check sees: move a numbered
# step into a reference and every "§5.3" elsewhere silently points at nothing.
# That happened during the 0.4.1 split -- six citations across four files went
# dangling when §5's numbered steps moved out, one of them inside the block
# written into the user's own CLAUDE.md. Only opsx-apply-git numbers its
# sections this way, so that is what these resolve against.
SECREF_TARGET="skills/opsx-apply-git/SKILL.md"
section_body() {
  awk -v n="$1" '$0 ~ "^## "n"[.]" {f=1; next} f && /^## / {exit} f' "$SECREF_TARGET"
}
if [ -f "$SECREF_TARGET" ]; then
  secref_bad=""; secref_total=0
  secrefs="$(grep -rhno '§[0-9]\{1,\}\(\.[0-9]\{1,\}\)\{0,1\}\( step [0-9]\{1,\}\)\{0,1\}' skills/ 2>/dev/null \
    | sed 's/^[0-9]*://' | sort -u)"
  while IFS= read -r ref; do
    [ -z "$ref" ] && continue
    secref_total=$((secref_total + 1))
    sec="$(printf '%s' "$ref" | sed -E 's/^§([0-9]+).*/\1/')"
    body="$(section_body "$sec")"
    if [ -z "$body" ]; then
      secref_bad="$secref_bad [$ref -> no \"## $sec.\" section]"
      continue
    fi
    # `sed -E` for the alternation: `\(a\|b\)` is a GNU extension that BSD sed
    # silently fails to match, which would make this whole check pass vacuously.
    step="$(printf '%s' "$ref" | sed -E -n 's/^§[0-9]+(\.| step )([0-9]+)$/\2/p')"
    [ -z "$step" ] && continue
    printf '%s\n' "$body" | grep -qE "^${step}\. " \
      || secref_bad="$secref_bad [$ref -> §$sec has no step $step]"
  done <<SECREFEOF
$secrefs
SECREFEOF
  if [ "$secref_total" -eq 0 ]; then
    note "no §-section citations found under skills/ — did the notation change?"
  elif [ -n "$secref_bad" ]; then
    bad "section citation(s) that no longer resolve in $SECREF_TARGET:$secref_bad"
  else
    ok "all $secref_total §-section citations resolve to a real section and step"
  fi
fi
echo

# --- Check: the eval set's own structure (0.8.0) ----------------------------

# These files are only ever exercised by `claude plugin eval`, which costs
# money and is not run on every change -- so a broken case would sit green
# for months. Everything checkable without a model call is checked here, for
# free, on every run. The one that matters most is the skill-name check: a
# grader naming a skill that does not exist passes forever while measuring
# nothing, which is the same shape of silence the whole set exists to catch.

echo "-- Eval set --"

# First value of a key inside the leading frontmatter, reusing the same
# extractor Check 3 uses -- which is the stricter one: an unterminated block
# is not frontmatter and yields nothing.
fm_field() {  # $1 file, $2 key
  extract_frontmatter "$1" | sed -n "s/^$2:[[:space:]]*//p" | head -n 1
}

GRADER_TYPES="regex tool_used tool_order file_exists llm baseline"

if [ -d evals ]; then
  eval_cases=0; eval_graders=0; eval_bad=""
  for case_dir in evals/*/*/; do
    case "$case_dir" in
      evals/baseline/*|evals/support/*|evals/results/*) continue ;; # results/: ignored run output, not cases
    esac
    [ -d "$case_dir" ] || continue
    case_name="$(basename "$case_dir")"
    set_name="$(basename "$(dirname "$case_dir")")"
    eval_cases=$((eval_cases + 1))

    # 1. a prompt with frontmatter and something under it
    prompt="${case_dir}prompt.md"
    if [ ! -f "$prompt" ]; then
      eval_bad="$eval_bad [$case_name: no prompt.md]"
      continue
    fi
    [ "$(head -n 1 "$prompt")" = "---" ] \
      || eval_bad="$eval_bad [$case_name: prompt.md does not open with frontmatter]"
    body="$(awk 'NR>1 && $0=="---" {f=1; next} f' "$prompt" | tr -d '[:space:]')"
    [ -n "$body" ] || eval_bad="$eval_bad [$case_name: prompt.md has no prompt under its frontmatter]"

    # 2. the name in the frontmatter is the name of the directory
    declared="$(fm_field "$prompt" name)"
    [ "$declared" = "$case_name" ] \
      || eval_bad="$eval_bad [$case_name: frontmatter name is \"$declared\"]"

    # 3. the cost rules that keep the routing set runnable
    if [ "$set_name" = "routing" ]; then
      runs="$(fm_field "$prompt" runs)"; turns="$(fm_field "$prompt" max_turns)"
      case "$runs" in
        ''|1) ;;
        *) eval_bad="$eval_bad [$case_name: runs: $runs, routing cases run once]" ;;
      esac
      case "$turns" in
        ''|1|2) ;;
        *) eval_bad="$eval_bad [$case_name: max_turns: $turns, routing is decided by turn 2]" ;;
      esac
    fi

    # 4. at least one grader, each with a type from the runner's closed list
    graders="$(find "${case_dir}graders" -name '*.md' 2>/dev/null | sort)"
    if [ -z "$graders" ]; then
      eval_bad="$eval_bad [$case_name: no graders/]"
      continue
    fi
    for g in $graders; do
      eval_graders=$((eval_graders + 1))
      gtype="$(fm_field "$g" type)"
      if [ -z "$gtype" ]; then
        eval_bad="$eval_bad [$g: no type: in frontmatter]"
        continue
      fi
      known=""
      for t in $GRADER_TYPES; do [ "$gtype" = "$t" ] && { known=1; break; }; done
      [ -n "$known" ] || eval_bad="$eval_bad [$g: type \"$gtype\" is not one the runner knows]"

      # 5. a Skill grader must name a skill that exists
      [ "$gtype" = "tool_used" ] || continue
      [ "$(fm_field "$g" tool)" = "Skill" ] || continue
      match="$(fm_field "$g" input_match)"
      # A bare Skill grader ("no skill of this plugin may fire") names none.
      [ -n "$match" ] || continue
      # The idiom is `(?:[\w-]+:)?<skill>`, so the name follows `)?`.
      named="$(printf '%s' "$match" | grep -oE '\)\?[a-z0-9-]+' | sed 's/^)?//')"
      if [ -z "$named" ]; then
        # Not readable means not checkable, and an unchecked grader is how a
        # typo lives forever -- say so instead of passing quietly.
        eval_bad="$eval_bad [$g: no skill name readable from input_match]"
      elif [ ! -d "skills/$named" ]; then
        eval_bad="$eval_bad [$g: names skill \"$named\", which does not exist]"
      fi
    done
  done

  if [ "$eval_cases" -eq 0 ]; then
    bad "evals/ exists but holds no cases -- did they move?"
  elif [ -n "$eval_bad" ]; then
    bad "eval case problem(s):$eval_bad"
  else
    ok "all $eval_cases eval cases are well-formed ($eval_graders graders, every named skill exists)"
  fi
else
  note "no evals/ directory -- skipped the eval-set structure checks"
fi
echo

# --- Check 4: the official validator, when the CLI is available ------------

echo "-- claude plugin validate --"

if command -v claude >/dev/null 2>&1; then
  # Validate the plugin, not the marketplace: given a directory containing
  # both manifests, `claude plugin validate` checks only marketplace.json
  # and never looks at agents/ at all. Copy the plugin half out to get the
  # agent and manifest checks to actually run.
  vtmp="$(mktemp -d)"
  trap 'rm -rf "$vtmp"' EXIT
  mkdir -p "$vtmp/.claude-plugin"
  cp .claude-plugin/plugin.json "$vtmp/.claude-plugin/" 2>/dev/null
  [ -f mcp-config.json ] && cp mcp-config.json "$vtmp/"
  for d in agents skills hooks commands; do
    [ -d "$d" ] && cp -R "$d" "$vtmp/"
  done
  if vout="$(claude plugin validate "$vtmp" --strict 2>&1)"; then
    ok "claude plugin validate --strict passes for the plugin manifest and every agent"
  else
    bad "claude plugin validate --strict failed:"
    printf '%s\n' "$vout" | sed 's/^/         /'
  fi
  if mout="$(claude plugin validate . --strict 2>&1)"; then
    ok "claude plugin validate --strict passes for the marketplace manifest"
  else
    bad "claude plugin validate --strict failed for the marketplace manifest:"
    printf '%s\n' "$mout" | sed 's/^/         /'
  fi
else
  note "claude CLI not on PATH — skipped the official 'claude plugin validate --strict' pass, which is the authoritative check for the two above"
fi
echo

# --- Summary -----------------------------------------------------------------

echo "== Summary =="
printf '  %d passed, %d failed, %d warning(s)\n' "$pass_count" "$fail_count" "$warn_count"

if [ "$fail_count" -gt 0 ]; then
  echo "SMOKE TEST FAILED"
  exit 1
fi

echo "SMOKE TEST PASSED"
exit 0
