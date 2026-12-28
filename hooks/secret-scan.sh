#!/bin/sh
# Looks for secrets in the added lines of a diff:
#
#   sh secret-scan.sh            what is staged
#   sh secret-scan.sh HEAD       everything changed since the last commit
#
# One file, two users: the plugin's commit guard (hooks/git-guard.sh), and
# .husky/pre-commit in a project, where init-harness puts a copy so that
# commits made without Claude are checked too. Exit 1 and the names of the
# files when something looks like a secret; the value itself is never printed.
# A line that only looks like one can carry the words "secret-scan: allow".

# Known shapes count on any line, in their exact case.
tokens='-----BEGIN [A-Z ]*PRIVATE KEY-----|AKIA[0-9A-Z]{16}|gh[pousr]_[A-Za-z0-9]{36}|github_pat_[A-Za-z0-9_]{22}|glpat-[A-Za-z0-9_-]{20}|npm_[A-Za-z0-9]{36}|xox[abeprs]-[A-Za-z0-9-]{10}|sk-(ant|proj|svcacct|admin)-[A-Za-z0-9_-]{20}|sk-[A-Za-z0-9]{40}|[rs]k_live_[A-Za-z0-9]{16}|whsec_[A-Za-z0-9+/=]{24}|sb_secret_[A-Za-z0-9_-]{20}|AIza[A-Za-z0-9_-]{35}|eyJ[A-Za-z0-9_-]{10,}\.eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}'
# A login and password inside an address, unless the password is a variable.
url='[a-z][a-z0-9+.-]*://[^][:space:]:/@"'"'"'<>${}[]*:[^][:space:]/@"'"'"'<>${}[]+@'
local_url='@(localhost|127\.0\.0\.1|0\.0\.0\.0|\[::1\])([:/"'"'"'[:space:]]|$)'
# NAME=value, as in an env file.
env_name='(^|[^A-Za-z0-9_])[A-Z0-9_]*(SECRET|PASSWORD|API_?KEY|SERVICE_ROLE_KEY|PRIVATE_KEY|(ACCESS|AUTH|REFRESH)_TOKEN)[A-Z0-9_]*=["'"'"']?[A-Za-z0-9/+_.=~!@#%^&*-]{8,}'
# name: value, as in code. Everything but a key needs quotes, so that
# `password: z.string().min(8)` and `accessToken: string` are not secrets.
quote='["'"'"'`]'
key='(secret|api)_?key["'"'"']?[[:space:]]*[:=][[:space:]]*["'"'"']?[A-Za-z0-9/+_.-]{16,}'
quoted="(client_?secret|jwt_?secret|service_?role_?key|(access|auth|refresh)_?token)$quote?[[:space:]]*[:=][[:space:]]*$quote[A-Za-z0-9/+_.=-]{12,}$quote|(password|passwd)$quote?[[:space:]]*[:=][[:space:]]*$quote[^[:space:]\"'\`]{8,}$quote"
# Values read from the environment, and the usual stand-ins.
not_named='process\.env|import\.meta\.env|os\.environ|ENV\[|change_?me|example|placeholder|your[_-]|xxxx'

# Plain output whatever the user's git config says: a colour code or an
# external diff tool would hide the added lines. Added lines only: taking a
# secret out of the code is not a leak.
added=$(git -c core.quotePath=false diff --no-color --no-ext-diff -U0 "${1:---cached}" | awk '
  /^\+\+\+ / { file = substr($0, 5); sub(/^b\//, "", file); next }
  /^\+/ { print file "\t" substr($0, 2) }' | grep -v 'secret-scan: allow')

found=$({
  printf '%s\n' "$added" | grep -E -- "$tokens"
  printf '%s\n' "$added" | grep -E -- "$url" | grep -vE -- "$local_url"
  printf '%s\n' "$added" | grep -viE -- "$not_named" | grep -E -- "$env_name"
  printf '%s\n' "$added" | grep -viE -- "$not_named" | grep -iE -- "$key|$quoted"
} | cut -f1 | sort -u)

[ -z "$found" ] && exit 0
echo "Something that looks like a secret (a key, a token or a password) is being added in:"
printf '%s\n' "$found" | sed 's/^/  /'
echo "Take it out and read it from the environment. Not a secret? Add \"secret-scan: allow\" in a comment on that line."
exit 1
