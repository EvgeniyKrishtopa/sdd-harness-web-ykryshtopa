#!/bin/sh
# Printed into every session: a warning when a version is behind, and where
# the work stopped. The branch and the recent commits are not here, because
# Claude Code adds them to the context by itself.

# older <a> <b>: a is a lower version than b.
older() { [ "$1" != "$2" ] && [ "$(printf '%s\n%s\n' "$1" "$2" | sort -V | head -1)" = "$1" ]; }
version_in() { sed -n "s/.*\"$2\"[[:space:]]*:[[:space:]]*\"\([0-9][0-9.]*\)\".*/\1/p" "$1" 2>/dev/null | head -1; }

floor='2.1.220'
cc=$("${CLAUDE_CODE_EXECPATH:-claude}" --version 2>/dev/null | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -1)
if [ -n "$cc" ] && older "$cc" "$floor"; then
  echo "=== Harness warning: Claude Code $cc is below the required $floor ==="
  echo 'The browser check gets no browser tools, the permissions block may not apply, and the typecheck at the end of a turn has no loop guard - all of them silently. Upgrade Claude Code, then re-run /init-harness.'
fi

cd "${CLAUDE_PROJECT_DIR:-.}" 2>/dev/null || exit 0

if [ -f .claude/harness.json ]; then
  set_up=$(version_in .claude/harness.json harnessVersion)
  plugin=$(version_in "${CLAUDE_PLUGIN_ROOT:-}/.claude-plugin/plugin.json" version)
  if [ -n "$set_up" ] && [ -n "$plugin" ] && older "$set_up" "$plugin"; then
    echo "=== Harness: this repository was set up by $set_up, the plugin is $plugin. Run /init-harness: until then its scripts ask for permission on every call. ==="
  fi
fi

if [ -f PROGRESS.md ]; then
  echo '=== Progress (PROGRESS.md) ==='
  awk '{ gsub(/\r$/, "") } /^## Status$/ { s = 1; next } /^## Next steps$/ { s = 2; next } /^## / { s = 0 }
    s == 1 && /^- (In progress|Blocked):/ { print } s == 2 && NF { print }' PROGRESS.md
fi
exit 0
