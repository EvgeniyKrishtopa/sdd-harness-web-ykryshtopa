#!/usr/bin/env bash
# Behaviour test for skills/web-qa/scripts/api-request.mjs.
#
# permissions-template.md allows this script without a prompt, so what it
# refuses matters more than what it does: a host other than localhost, a
# redirect that leads away, a file. Runs a small server on a free port.
#
# Run from anywhere:
#   bash tests/api-request.sh
set -u

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$ROOT/skills/web-qa/scripts/api-request.mjs"
WORK="$(mktemp -d)"
server_pid=""
trap '[ -n "$server_pid" ] && kill "$server_pid" 2>/dev/null; rm -rf "$WORK"' EXIT

pass=0; fail=0
ok()  { printf '  [OK]   %s\n' "$1"; pass=$((pass + 1)); }
bad() { printf '  [FAIL] %s\n' "$1"; fail=$((fail + 1)); }

echo "== api-request.mjs :: behaviour test =="

cat > "$WORK/server.mjs" <<'SERVER'
import { createServer } from 'node:http';
const server = createServer((req, res) => {
  let body = '';
  req.on('data', (c) => { body += c; });
  req.on('end', () => {
    if (req.url === '/away') { res.writeHead(302, { location: 'http://example.com/' }); return res.end(); }
    if (req.url === '/broken') { res.writeHead(500); return res.end('boom'); }
    if (req.url === '/slow') return; // never answers
    if (req.url === '/big') return res.end('x'.repeat(5000));
    res.setHeader('set-cookie', ['a=1', 'b=2']);
    res.end(JSON.stringify({ method: req.method, type: req.headers['content-type'] ?? null, auth: req.headers.authorization ?? null, body }));
  });
});
server.listen(0, '127.0.0.1', () => console.log(server.address().port));
SERVER
node "$WORK/server.mjs" > "$WORK/port" & server_pid=$!
for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do [ -s "$WORK/port" ] && break; sleep 0.1; done
base="http://127.0.0.1:$(cat "$WORK/port")"

# check <name> <expected exit> <text the output must hold> <args...>
check() {
  local name="$1" want="$2" text="$3" out code; shift 3
  out="$(node "$SCRIPT" "$@" 2>&1)"; code=$?
  if [ "$code" -ne "$want" ]; then bad "$name: exit $code, expected $want: $out"
  elif ! printf '%s\n' "$out" | grep -qF -- "$text"; then bad "$name: no \"$text\" in: $out"
  else ok "$name"; fi
}

echo "-- sends --"
check "GET by default" 0 '"method":"GET"' --url "$base/items"
check "a JSON body makes it POST with its type" 0 '"method":"POST","type":"application/json"' --url "$base/items" --json '{"a":1}'
check "the body arrives as given" 0 '{\"a\":1}' --url "$base/items" --json '{"a":1}'
check "broken JSON is sent, not refused" 0 '"body":"{oops"' --url "$base/items" --json '{oops'
check "method and header" 0 '"method":"DELETE","type":null,"auth":"Bearer x:y"' --url "$base/items/1" --method delete --header 'Authorization: Bearer x:y'
check "every cookie is shown" 0 'set-cookie: b=2' --url "$base/items"
check "a 500 is an answer" 0 '500 Internal Server Error' --url "$base/broken"
check "a long body is cut" 0 'cut, 5000 characters in all' --url "$base/big"

echo "-- refuses --"
check "another host" 2 'only localhost is allowed, got example.com' --url 'http://example.com/'
check "a host that only starts like localhost" 2 'only localhost is allowed' --url 'http://localhost.example.com/'
check "localhost as the user name" 2 'only localhost is allowed' --url 'http://localhost@example.com/'
check "a file address" 2 'only http and https' --url 'file:///etc/hosts'
check "no address" 2 '--url is required' --method GET
check "an unknown option" 2 'Unknown option' --url "$base/items" --upload-file x
check "both bodies" 2 'exclude each other' --url "$base/items" --json '{}' --body x
check "a body on GET" 2 'body' --url "$base/items" --method GET --json '{}'
check "a header without a colon" 2 "'Name: value'" --url "$base/items" --header nope
check "a redirect is shown, not followed" 0 'location: http://example.com/' --url "$base/away"
check "@file is text, not a file" 0 '"body":"@/etc/hosts"' --url "$base/items" --body '@/etc/hosts'

echo "-- no answer --"
check "a server that is silent" 1 'no answer within 300 ms' --url "$base/slow" --timeout 300
kill "$server_pid"; wait "$server_pid" 2>/dev/null; server_pid=""
check "the server is gone" 1 'ECONNREFUSED' --url "$base/items"

echo
echo "Passed: $pass  Failed: $fail"
[ "$fail" -eq 0 ]
