#!/bin/sh
# The one Bash PreToolUse hook (hook JSON on stdin). It runs before every
# command, so it first looks for the few words any guard cares about and
# leaves. A guard that can't run asks, or refuses for a review agent: silence
# would let the command through.
here=$(dirname "$0")
input=$(cat)

answer() { printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"%s","permissionDecisionReason":"%s"}}' "$1" "$2"; exit 0; }

case "$input" in
  *sdd-harness-web-ykryshtopa:*)
    out=$(printf '%s' "$input" | node "$here/agent-guard.mjs") \
      || answer deny 'sdd-harness: hooks/agent-guard.mjs did not run, so this agent may run no commands.'
    [ -n "$out" ] && { printf '%s' "$out"; exit 0; } ;;
esac

modes=''
case "$input" in *git*) modes='commit merge push' ;; esac
case "$input" in *gh*) modes="$modes gh" ;; esac
case "$input" in *npx*|*bunx*|*dlx*|*exec*) modes="$modes packages" ;; esac
for mode in $modes; do
  out=$(printf '%s' "$input" | sh "$here/git-guard.sh" "$mode") \
    || answer ask 'sdd-harness: hooks/git-guard.sh did not run; confirm this command yourself.'
  [ -n "$out" ] && { printf '%s' "$out"; exit 0; }
done
exit 0
