#!/usr/bin/env bash
# Behaviour test for skills/opsx-apply-git/scripts/affected-scenarios.mjs --
# the import map that picks which recorded scenarios the replay before push
# runs on a change's last run (references/e2e-replay.md).
#
# Builds a throwaway Next.js-shaped project: three pages (/login inside the
# route group (auth), /profile, /cart), a component shared by two of them, a
# component only /login imports, a CSS module, a dynamic route, one Pages
# Router page, a page no scenario lists, a module only middleware imports, a
# route handler, a test with helpers only tests import, a scenario helper,
# a Tailwind config and a public/ asset, plus scenarios with and without a
# page list. Each case commits one change and checks the scope, the picked
# files and, where it matters, the file that decided a full run. A few cases
# reshape the project into a Vite app: those must run every scenario.
#
# The import map runs the project's own `typescript` package; every case runs
# with version 6 and 7, whose APIs differ, side by side, each installed once
# into a temp directory. Offline, the cases that need it are reported as SKIP;
# the cases that need no TypeScript still run.
#
# Run from anywhere:
#   bash tests/affected-scenarios.sh
set -u

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$ROOT/skills/opsx-apply-git/scripts/affected-scenarios.mjs"

pass_count=0
fail_count=0
skip_count=0

ok()   { printf '  [OK]   %s\n' "$1"; pass_count=$((pass_count + 1)); }
bad()  { printf '  [FAIL] %s\n' "$1"; fail_count=$((fail_count + 1)); }
skip() { printf '  [SKIP] %s\n' "$1"; skip_count=$((skip_count + 1)); }

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
if [ -z "${TS_VERSION:-}" ]; then
  TS_VERSION=6.0.3 bash "$0" > "$TMP/6" & six=$!
  TS_VERSION=7.1.2 bash "$0" > "$TMP/7" & seven=$!
  failed=0
  wait "$six" || failed=1
  wait "$seven" || failed=1
  cat "$TMP/6" "$TMP/7"
  exit "$failed"
fi

echo "== affected-scenarios.mjs :: behaviour test, TypeScript $TS_VERSION =="
echo "Script: $SCRIPT"
echo

ts_dir="$TMP/ts"
mkdir -p "$ts_dir"
if (cd "$ts_dir" && npm install --silent --no-audit --no-fund --no-save "typescript@$TS_VERSION" >/dev/null 2>&1) \
   && [ -f "$ts_dir/node_modules/typescript/package.json" ]; then
  have_ts=true
else
  have_ts=false
  echo "  (typescript@$TS_VERSION could not be installed -- import-map cases will SKIP)"
fi

# put <path> <content> -- writes a file in the current repo.
put() { mkdir -p "$repo/$(dirname "$1")"; printf '%s\n' "$2" > "$repo/$1"; }
commit() { git -C "$repo" add -A && git -C "$repo" commit -qm "$1"; }
# rebase_here -- the current commit becomes `base`, for cases that reshape the project first.
rebase_here() { git -C "$repo" tag -f base >/dev/null; }

# new_next_repo <name> -- the project above, committed and tagged `base`.
new_next_repo() {
  repo="$TMP/repo-$1"
  mkdir -p "$repo"
  git -C "$repo" init -q
  git -C "$repo" config user.email t@example.com
  git -C "$repo" config user.name t
  put package.json '{ "name": "demo", "private": true }'
  put next.config.js 'module.exports = {};'
  put tsconfig.json '{ "compilerOptions": { "jsx": "preserve", "moduleResolution": "bundler", "module": "esnext", "baseUrl": ".", "paths": { "@/*": ["./*"] } } }'
  put tailwind.config.ts 'export default { content: [] };'
  put public/logo.svg '<svg/>'
  put app/layout.tsx 'import "./globals.css"; export default function L({ children }) { return children; }'
  put app/globals.css 'body { margin: 0; }'
  put 'app/(auth)/login/page.tsx' 'import { LoginForm } from "@/components/LoginForm"; import { Button } from "@/components/Button"; export default function P() { return <LoginForm />; }'
  put app/profile/page.tsx 'import { Avatar } from "../../components/Avatar"; import s from "@/styles/card.module.css"; export default function P() { return <Avatar />; }'
  put app/profile/layout.tsx 'export default function L({ children }) { return children; }'
  put 'app/(shop)/cart/page.tsx' 'import { Button } from "@/components/Button"; export default function P() { return <Button />; }'
  put 'app/items/[id]/page.tsx' 'import { format } from "@/lib/format"; export default function P() { return format(1); }'
  put app/settings/page.tsx 'export default function P() { return null; }'
  put app/api/session/route.ts 'import { readSession } from "@/lib/session"; export function GET() { return Response.json(readSession()); }'
  put pages/about.tsx 'export default function A() { return null; }'
  put components/LoginForm.tsx 'export function LoginForm() { return null; }'
  put components/Button.tsx 'export function Button() { return null; }'
  put components/Button.test.tsx 'import { Button } from "./Button"; import { render } from "@/tests/utils/render"; render(Button);'
  put components/Avatar.tsx 'export function Avatar() { return null; }'
  put tests/utils/render.ts 'import { wrap } from "./wrap"; export const render = (c: unknown) => wrap(c);'
  put tests/utils/wrap.ts 'export const wrap = (c: unknown) => c;'
  put styles/card.module.css '.card { padding: 1px; }'
  put lib/format.ts 'export const format = (n: number) => String(n);'
  put lib/unused.ts 'export const unused = 1;'
  put lib/guard.ts 'export const guard = () => undefined;'
  put lib/session.ts 'export const readSession = () => null;'
  put middleware.ts 'import { guard } from "./lib/guard"; export function middleware() { return guard(); }'
  put tests/web-qa-scenarios/support/hydration.ts 'export async function waitForHydration() {}'
  put tests/web-qa-scenarios/login.spec.ts "// pages: /login
import { waitForHydration } from './support/hydration';
test('sign in', { tag: ['@old-change'] }, async () => {});"
  put tests/web-qa-scenarios/profile.spec.ts "// pages: /profile
test('profile', { tag: ['@old-change'] }, async () => {});"
  put tests/web-qa-scenarios/cart.spec.ts "// pages: /cart?step=1
test('cart', { tag: ['@old-change'] }, async () => {});"
  put tests/web-qa-scenarios/item.spec.ts "// pages: http://localhost:3000/items/42/
test('item', { tag: ['@old-change'] }, async () => {});"
  put tests/web-qa-scenarios/about.spec.ts "// pages: /about
test('about', { tag: ['@old-change'] }, async () => {});"
  put tests/web-qa-scenarios/legacy.spec.ts "test('recorded before 0.11.0', async () => {});"
  put tests/web-qa-scenarios/current.spec.ts "// pages: /nowhere
test('this change', { tag: ['@add-thing'] }, async () => {});"
  put tests/web-qa-scenarios/later.spec.ts "// pages: /nowhere
test('a later change', { tag: ['@add-thing-v2'] }, async () => {});"
  if [ "${2:-}" != "no-ts" ] && $have_ts; then
    mkdir -p "$repo/node_modules"
    ln -s "$ts_dir/node_modules/typescript" "$repo/node_modules/typescript"
  fi
  printf 'node_modules\n' > "$repo/.gitignore"
  commit base && git -C "$repo" tag base
}

# FW is the manifest's `framework` the call passes; unset means Next.js.
# UPDATES=--package-updates is how a quick change calls it.
UPDATES=""
run() { (cd "$repo" && node "$SCRIPT" --base base --dir tests/web-qa-scenarios --change add-thing $UPDATES --framework "${FW-next}"); }

# field <json> <scope|scopeReason|trigger|files>
field() {
  node -e 'const o = JSON.parse(process.argv[1]); const v = o[process.argv[2]];
    console.log(Array.isArray(v) ? v.map((f) => f.split("/").pop().replace(/\.spec\.ts$/, "")).sort().join(" ") : v);' "$1" "$2"
}

# expect <case> <scope> <scopeReason> <space-separated scenario names, sorted> [<trigger>]
expect() {
  out="$(run)"
  scope="$(field "$out" scope)"; reason="$(field "$out" scopeReason)"; files="$(field "$out" files)"
  trigger="$(field "$out" trigger)"
  if [ "$scope" = "$2" ] && [ "$reason" = "$3" ] && [ "$files" = "$4" ] \
     && { [ $# -lt 5 ] || [ "$trigger" = "$5" ]; }; then
    ok "$1 -> $2${3:+ ($3${5:+: $5})}: $4"
  else
    bad "$1: expected $2 '$3' [$4]${5:+ trigger '$5'}, got $scope '$reason' [$files] trigger '$trigger'"
  fi
}

ALL="about cart current item later legacy login profile"
ALWAYS="current legacy"   # tagged with this change; no page list

echo "-- the import map --"
if $have_ts; then
  new_next_repo login
  put components/LoginForm.tsx 'export function LoginForm() { return "changed"; }'; commit login
  expect "LoginForm (only /login imports it, page inside group (auth))" affected "" "current legacy login"

  new_next_repo button
  put components/Button.tsx 'export function Button() { return "changed"; }'; commit button
  expect "Button (shared by /login and /cart, and a unit test)" affected "" "cart current legacy login"

  new_next_repo jsx-apostrophe
  put app/settings/page.tsx "export default function P() { return <p>it's</p>; } const Late = lazy(() => import('@/components/Avatar'));"
  put tests/web-qa-scenarios/later.spec.ts "// pages: /settings
test('settings', { tag: ['@old-change'] }, async () => {});"; commit late; rebase_here
  put components/Avatar.tsx 'export function Avatar() { return "changed"; }'; commit avatar
  expect "a lazy import after an apostrophe in JSX (0.20.0)" affected "" "current later legacy profile"

  new_next_repo css-module
  put styles/card.module.css '.card { padding: 2px; }'; commit css
  expect "CSS module through a tsconfig paths alias" affected "" "current legacy profile"

  new_next_repo layout
  put app/profile/layout.tsx 'export default function L({ children }) { return <main>{children}</main>; }'; commit layout
  expect "a nested layout touches its subtree" affected "" "current legacy profile"

  new_next_repo dynamic
  put lib/format.ts 'export const format = (n: number) => `#${n}`;'; commit dynamic
  expect "dynamic segment [id], a page list given as a full URL" affected "" "current item legacy"

  new_next_repo pages-router
  put pages/about.tsx 'export default function A() { return "about"; }'; commit about
  expect "Pages Router page" affected "" "about current legacy"

  new_next_repo scenario-edit
  put tests/web-qa-scenarios/cart.spec.ts "// pages: /cart
test('cart, edited', { tag: ['@old-change'] }, async () => {});"; commit scenario
  expect "an edited scenario file runs itself" affected "" "cart current legacy"

  new_next_repo scenario-helper
  put tests/web-qa-scenarios/support/hydration.ts 'export async function waitForHydration() { return 1; }'; commit helper
  expect "a scenario helper runs the scenarios that import it" affected "" "current legacy login"

  new_next_repo tests-only
  put components/Button.test.tsx 'import { Button } from "./Button"; import { render } from "@/tests/utils/render"; render(Button); render(Button);'
  put tests/utils/wrap.ts 'export const wrap = (c: unknown) => [c];'; commit tests
  expect "a unit test and a helper only tests import (through another helper)" affected "" "$ALWAYS"

  new_next_repo docs-and-harness
  put openspec/changes/add-thing/tasks.md '- [x] 1.1 done'
  put .claude/harness-log.jsonl '{"gate":"x"}'
  put .claude/harness-log/feature--add-thing.jsonl '{"gate":"x"}'
  put docs/notes.md 'notes'
  put types/global.d.ts 'declare const x: number;'
  put components/LoginForm.tsx 'export function LoginForm() { return "changed"; }'; commit mixed
  expect "docs, specs, the harness log and *.d.ts decide nothing" affected "" "current legacy login"

  new_next_repo deleted
  git -C "$repo" rm -q components/Avatar.tsx
  put app/profile/page.tsx 'import s from "@/styles/card.module.css"; export default function P() { return null; }'; commit deleted
  expect "a deleted component, its page changed with it" affected "" "current legacy profile"

  new_next_repo moved-page
  git -C "$repo" mv app/profile app/account; commit moved
  expect "a moved page runs the scenarios of its old address (0.13.1)" affected "" "current legacy profile"

  new_next_repo empty-pages
  put tests/web-qa-scenarios/about.spec.ts "// pages:
test('about', { tag: ['@old-change'] }, async () => {});"; commit empty-pages; rebase_here
  put app/settings/page.tsx 'export default function P() { return "settings"; }'; commit settings
  expect "an empty // pages: line counts as no list" affected "" "about current legacy"

  new_next_repo empty
  rm "$repo/tests/web-qa-scenarios/legacy.spec.ts" "$repo/tests/web-qa-scenarios/current.spec.ts"; commit trim; rebase_here
  put app/settings/page.tsx 'export default function P() { return "settings"; }'; commit settings
  expect "a page no scenario lists, nothing of this change" affected "" ""

  new_next_repo unused
  put lib/unused.ts 'export const unused = 2;'; commit unused
  expect "a file nothing imports" full "unmapped file changed" "$ALL" "lib/unused.ts"

  new_next_repo tailwind
  put tailwind.config.ts 'export default { content: ["./app/**/*.tsx"] };'; commit tailwind
  expect "tailwind.config.ts" full "unmapped file changed" "$ALL" "tailwind.config.ts"

  new_next_repo public-asset
  put public/logo.svg '<svg><circle r="1"/></svg>'; commit logo
  expect "a public/ asset" full "unmapped file changed" "$ALL" "public/logo.svg"

  new_next_repo middleware-import
  put lib/guard.ts 'export const guard = () => Response.redirect("/nowhere");'; commit guard
  expect "a module only middleware.ts imports" full "shared file changed" "$ALL" "lib/guard.ts -> middleware.ts"

  new_next_repo route-handler
  put lib/session.ts 'export const readSession = () => ({ user: null });'; commit session
  expect "a module only a route handler imports" full "route handler changed" "$ALL" "lib/session.ts -> app/api/session/route.ts"

  echo "-- a small package update, as a quick change calls it (0.19.0) --"
  # new_deps_repo <name> -- the project with packages in use.
  new_deps_repo() {
    new_next_repo "$1"
    pkg '"zod": "4.1.0", "swiper": "11.1.0", "react": "19.1.0", "sharp": "0.34.1", "clsx": "2.1.0"' '"eslint": "9.1.0", "msw": "2.1.0"'
    put package-lock.json '{ "name": "demo",
  "version": "1.0.0",
  "zod": "4.1.0" }'
    put components/LoginForm.tsx 'import { z } from "zod"; import clsx from "clsx"; export function LoginForm() { return z; }'
    put lib/guard.ts 'import clsx from "clsx"; export const guard = () => clsx();'
    put styles/card.module.css '@import "swiper/css"; .card { padding: 1px; }'
    put tests/utils/wrap.ts 'import { http } from "msw/node"; export const wrap = (c: unknown) => [c, http];'
    put eslint.config.mjs 'import eslint from "eslint"; export default [eslint];'
    commit deps; rebase_here
  }
  pkg() { put package.json "{ \"name\": \"demo\", \"version\": \"${VERSION:-1.0.0}\", \"dependencies\": { $1 }, \"devDependencies\": { $2 } }"; }
  APP='"zod": "4.1.0", "swiper": "11.1.0", "react": "19.1.0", "sharp": "0.34.1", "clsx": "2.1.0"'
  DEV='"eslint": "9.1.0", "msw": "2.1.0"'
  UPDATES=--package-updates

  new_deps_repo update-zod
  pkg "${APP/4.1.0/4.2.0}" "$DEV"; put package-lock.json '{ "zod": "4.2.0" }'; commit zod
  expect "a package one page uses" affected "" "current legacy login"
  UPDATES=""
  expect "the same update on a change's last run" full "shared file changed" "$ALL" "package-lock.json"
  UPDATES=--package-updates

  new_deps_repo update-css
  pkg "${APP/11.1.0/11.2.0}" "$DEV"; commit swiper
  expect "a package only a stylesheet imports" affected "" "current legacy profile"

  new_deps_repo update-test-tool
  pkg "$APP" "${DEV/2.1.0/2.2.0}"; commit msw
  expect "a package only test code imports" affected "" "$ALWAYS"

  new_deps_repo update-lint
  pkg "$APP" "${DEV/9.1.0/9.2.0}"; put package-lock.json '{ "eslint": "9.2.0" }'; commit eslint
  expect "a developer's tool, imported by its config" affected "" "$ALWAYS"
  FW=vite
  expect "the same in a Vite app" affected "" "$ALWAYS"
  unset FW

  new_deps_repo update-react
  pkg "${APP/19.1.0/19.2.0}" "$DEV"; commit react
  expect "react" full "shared package updated" "$ALL" "package.json (react)"

  new_deps_repo update-unseen
  pkg "${APP/0.34.1/0.34.2}" "$DEV"; commit sharp
  expect "a package no file imports" full "unmapped package updated" "$ALL" "package.json (sharp)"

  new_deps_repo update-shared
  pkg "${APP/2.1.0/2.2.0}" "$DEV"; commit clsx
  expect "a package middleware reaches" full "shared file changed" "$ALL" "package.json (clsx) -> lib/guard.ts -> middleware.ts"

  new_deps_repo update-major
  pkg "${APP/4.1.0/5.0.0}" "$DEV"; commit zod5
  expect "a major update" full "shared file changed" "$ALL" "package.json"

  new_deps_repo own-version
  VERSION=1.0.1 pkg "$APP" "$DEV"; put package-lock.json '{ "name": "demo",
  "version": "1.0.1",
  "zod": "4.1.0" }'; commit release
  expect "the project's own version" affected "" "$ALWAYS"
  put package-lock.json '{ "name": "demo",
  "version": "1.0.1",
  "zod": "4.3.0" }'; commit "and something else"
  expect "the project's own version, and a package only the lockfile moved" full "shared file changed" "$ALL"

  new_deps_repo lockfile-only
  put package-lock.json '{ "zod": "4.3.0" }'; commit lock
  expect "the lockfile alone" full "shared file changed" "$ALL" "package-lock.json"
  UPDATES=""
else
  skip "import-map cases (no typescript@$TS_VERSION)"
fi

echo "-- run everything --"
new_next_repo globals
put app/globals.css 'body { margin: 1px; }'; commit globals
expect "globals.css" full "shared file changed" "$ALL" "app/globals.css"

new_next_repo middleware
put middleware.ts 'export function middleware() { return 1; }'; commit mw
expect "middleware.ts" full "shared file changed" "$ALL" "middleware.ts"

new_next_repo root-layout
put app/layout.tsx 'export default function L({ children }) { return <body>{children}</body>; }'; commit rl
expect "root app/layout.tsx" full "shared file changed" "$ALL"

new_next_repo no-ts no-ts
put components/LoginForm.tsx 'export function LoginForm() { return 1; }'; commit l
expect "no typescript package" full "import map failed" "$ALL"

new_next_repo ts7 no-ts
mkdir -p "$repo/node_modules/typescript"
printf '{ "name": "typescript", "version": "7.0.2", "main": "index.js" }\n' > "$repo/node_modules/typescript/package.json"
printf 'module.exports = { version: "7.0.2" };\n' > "$repo/node_modules/typescript/index.js"
put components/LoginForm.tsx 'export function LoginForm() { return 1; }'; commit l
expect "typescript 7.0 (no API)" full "import map failed" "$ALL"

new_next_repo next-no-routes no-ts
git -C "$repo" rm -rq app pages next.config.js && commit "no route folders"; rebase_here
put src/main.ts 'export const x = 1;'; commit main
expect "Next.js manifest, no app/ or pages/" full "no route structure" "$ALL"

new_next_repo vite-pages
git -C "$repo" rm -rq app pages next.config.js && commit "now a Vite app"
put vite.config.ts 'export default {};'
put src/pages/LoginPage.tsx 'import { LoginForm } from "../components/LoginForm"; export function LoginPage() { return LoginForm; }'
put src/components/LoginForm.tsx 'export function LoginForm() { return null; }'; commit "src/pages"; rebase_here
put src/components/LoginForm.tsx 'export function LoginForm() { return "changed"; }'; commit l
FW=vite
expect "Vite app with src/pages/" full "no route structure" "$ALL"

new_next_repo react-router
git -C "$repo" rm -rq app pages next.config.js && commit "now React Router 7"
put vite.config.ts 'export default {};'
put app/root.tsx 'export default function Root() { return null; }'
put app/routes/login.tsx 'import { LoginForm } from "../components/LoginForm"; export default function Login() { return LoginForm; }'
put app/components/LoginForm.tsx 'export function LoginForm() { return null; }'; commit "app/routes"; rebase_here
put app/components/LoginForm.tsx 'export function LoginForm() { return "changed"; }'; commit l
expect "React Router 7 app with app/routes/" full "no route structure" "$ALL"

new_next_repo no-framework
put components/LoginForm.tsx 'export function LoginForm() { return 1; }'; commit l
FW=
expect "no framework in the manifest" full "no route structure" "$ALL"
unset FW

echo "-- the app itself is untouched: no framework needed (0.19.0) --"
new_next_repo vite-tests-only no-ts
put tests/web-qa-scenarios/cart.spec.ts "// pages: /cart
test('cart, edited', async () => {});"; put components/Button.test.tsx 'test'; put README.md hi; put .github/workflows/ci.yml 'on: push'; commit tests
FW=vite
expect "tests, documents and CI in a Vite app" affected "" "cart current legacy"
unset FW

echo "-- usage --"
if (cd "$TMP" && node "$SCRIPT" --dir x >/dev/null 2>&1); then
  bad "missing --base/--change should exit non-zero"
else
  [ "$(cd "$TMP" && node "$SCRIPT" --dir x >/dev/null 2>&1; echo $?)" = "2" ] \
    && ok "missing arguments -> exit 2" || bad "missing arguments: exit code is not 2"
fi

echo
echo "Passed: $pass_count  Failed: $fail_count  Skipped: $skip_count"
[ "$fail_count" -eq 0 ]
