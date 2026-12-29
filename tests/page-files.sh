#!/usr/bin/env bash
# Behaviour test for affected-scenarios.mjs in an app that keeps its routes in
# code: tests.e2e.pageFiles in .claude/harness.json and "// pageFiles:" in the
# scenarios (scripts/lib/page-files.mjs).
#
# Builds a small Vite + React app: two lazy pages and an eager one, a layout,
# components, an alias that only tsconfig.app.json knows, a module both the
# entry and a page import. Then a React Router 7 app, which has no index.html.
# The cases that matter most are the ones that must run everything: a picked
# list that misses a scenario is a broken page nobody saw.
#
# Every case runs with TypeScript 6 and 7, whose APIs differ, side by side.
# Each is installed once into a temp directory; offline every case is reported
# as SKIP.
#
# Run from anywhere:
#   bash tests/page-files.sh
set -u

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$ROOT/skills/opsx-apply-git/scripts/affected-scenarios.mjs"
pass_count=0
fail_count=0
ok()  { printf '  [OK]   %s\n' "$1"; pass_count=$((pass_count + 1)); }
bad() { printf '  [FAIL] %s\n' "$1"; fail_count=$((fail_count + 1)); }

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
echo "== page files, TypeScript $TS_VERSION =="
mkdir -p "$TMP/ts"
if ! (cd "$TMP/ts" && npm install --silent --no-audit --no-fund --no-save "typescript@$TS_VERSION" >/dev/null 2>&1); then
  echo "  [SKIP] typescript@$TS_VERSION could not be installed"; echo "Passed: 0  Failed: 0  Skipped: all"; exit 0
fi

put() { mkdir -p "$repo/$(dirname "$1")"; printf '%s\n' "$2" > "$repo/$1"; }
commit() { git -C "$repo" add -A && git -C "$repo" commit -qm change; }
rebase_here() { commit; git -C "$repo" tag -f base >/dev/null; }
scenario() { put "e2e/$1.spec.ts" "${2:+// pageFiles: $2
}test('$1', async () => {});"; }

n=0
start_repo() {
  n=$((n + 1)); repo="$TMP/$n"; FW=vite; FLAG=""
  mkdir -p "$repo/node_modules"
  git -C "$repo" init -q
  git -C "$repo" config user.email t@example.com
  git -C "$repo" config user.name t
  ln -s "$TMP/ts/node_modules/typescript" "$repo/node_modules/typescript"
  put .gitignore node_modules
}
settings() { put .claude/harness.json "{ \"framework\": \"vite\", \"tests\": { \"e2e\": { \"dir\": \"e2e\", \"pageFiles\": $1 } } }"; }
PKG='{ "dependencies": { "react": "19.1.0", "react-router": "7.1.0", "zod": "4.1.0" }, "devDependencies": { "vitest": "3.1.0" } }'

vite_repo() {
  start_repo
  settings '["src/pages/**/*.tsx"]'
  put package.json "$PKG"
  put index.html '<div id="root"></div><script type="module" src="/src/main.tsx"></script>'
  put vite.config.ts 'export default {};'
  put tsconfig.json '{ "files": [], "references": [{ "path": "./tsconfig.app.json" }] }'
  put tsconfig.app.json '{ "compilerOptions": { "jsx": "react-jsx", "module": "esnext", "moduleResolution": "bundler", "paths": { "@/*": ["./src/*"] } }, "include": ["src"] }'
  put src/main.tsx 'import { App } from "./App"; import "./index.css"; export const client = 1;'
  put src/index.css 'body { margin: 0; }'
  put src/App.tsx "import { lazy } from 'react'; import { createBrowserRouter } from 'react-router';
import { Layout } from '@/components/Layout'; import { AboutPage } from '@/pages/AboutPage';
const LoginPage = lazy(() => import('@/pages/LoginPage')); const CartPage = lazy(() => import('./pages/cart/CartPage'));
export const router = createBrowserRouter([]); export const App = () => <Layout>it's</Layout>;"
  put src/components/Layout.tsx 'import { Logo } from "./Logo"; export const Layout = () => <Logo />;'
  put src/components/Logo.tsx 'import icon from "../assets/logo.svg?react"; export const Logo = () => icon;'
  put src/assets/logo.svg '<svg/>'
  put src/components/Button.tsx 'export const Button = () => null;'
  put src/components/Button.test.tsx 'import { Button } from "./Button"; import { render } from "../test-kit"; render(Button);'
  put src/test-kit.ts 'export const render = (c: unknown) => c;'
  put src/components/LoginForm.tsx 'import { z } from "zod"; import { Button } from "@/components/Button"; export const LoginForm = () => <Button />;'
  put src/pages/LoginPage.tsx 'import { LoginForm } from "@/components/LoginForm"; import { router } from "@/App"; export default function LoginPage() { return <LoginForm />; }'
  put src/pages/cart/CartPage.tsx 'import { Button } from "@/components/Button"; import { api } from "@/lib/api"; export default function CartPage() { return <Button />; }'
  put src/pages/AboutPage.tsx 'import s from "./about.module.css"; export const AboutPage = () => null;'
  put src/pages/about.module.css '.a { color: red; }'
  put src/lib/api.ts 'import { client } from "../main"; export const api = client;'
  put src/lib/unused.ts 'export const unused = 1;'
  scenario login src/pages/LoginPage.tsx
  scenario cart src/pages/cart/CartPage.tsx
  scenario checkout 'src/pages/LoginPage.tsx, src/pages/cart/CartPage.tsx'
  rebase_here
}

run() { (cd "$repo" && node "$SCRIPT" --base base --dir e2e --change add-thing $FLAG --framework "$FW" 2>&1); }
field() {
  node -e 'const v = JSON.parse(process.argv[1])[process.argv[2]] ?? "";
    console.log(Array.isArray(v) ? v.map((f) => f.split("/").pop().replace(/\.spec\.ts$/, "")).sort().join(" ") : v);' "$1" "$2"
}
# picks <case> <scenarios, sorted>
picks() {
  commit; out="$(run)"
  if [ "$(field "$out" scope)" = affected ] && [ "$(field "$out" files)" = "$2" ]; then ok "$1 -> ${2:-nothing}"; else bad "$1: expected [$2], got $out"; fi
}
# everything <case> <scopeReason> [<trigger>]
everything() {
  commit; out="$(run)"
  if [ "$(field "$out" scope)" = full ] && [ "$(field "$out" scopeReason)" = "$2" ] && { [ $# -lt 3 ] || [ "$(field "$out" trigger)" = "$3" ]; }; then
    ok "$1 -> everything ($2${3:+: $3})"
  else bad "$1: expected everything, '$2' '${3:-}', got $out"; fi
}

echo "-- picked by page file --"
vite_repo; put src/components/LoginForm.tsx 'export const LoginForm = () => 1;'
picks "a component of one page" "checkout login"
vite_repo; put src/components/Button.tsx 'export const Button = () => 1;'
picks "a component of two pages, and of a unit test" "cart checkout login"
vite_repo; put src/pages/cart/CartPage.tsx 'export default function CartPage() { return 1; }'
picks "a page itself, in a subfolder" "cart checkout"
vite_repo; put src/pages/about.module.css '.a { color: blue; }'
picks "a CSS module of a page no scenario opens" ""
if [ "$(field "$out" pagesWithoutScenario)" = AboutPage.tsx ]; then ok "and that page is named"; else bad "pagesWithoutScenario: $out"; fi
vite_repo; put src/components/Button.test.tsx 'test'; put README.md hi
picks "a unit test and a document" ""
vite_repo; scenario old; scenario stale src/pages/GonePage.tsx; scenario part src/components/Button.tsx; rebase_here; put src/pages/AboutPage.tsx 'export const AboutPage = () => 1;'
picks "no list, a page that is gone, a file that is no page: always run" "old part stale"
vite_repo; put src/pages/AboutPage.tsx 'import "@/pages/LoginPage"; export const AboutPage = () => 1;'; scenario about src/pages/AboutPage.tsx; rebase_here
put src/components/LoginForm.tsx 'export const LoginForm = () => 1;'
picks "a page inside another page" "about checkout login"
vite_repo; git -C "$repo" rm -q src/components/LoginForm.tsx; put src/pages/LoginPage.tsx 'export default function LoginPage() { return 1; }'
picks "a deleted component, its page changed with it" "checkout login"
vite_repo; FLAG=--package-updates; put package.json "${PKG/4.1.0/4.2.0}"
picks "a small update of a package one page uses" "checkout login"
vite_repo; FLAG=--package-updates; put package.json "${PKG/react-router\": \"7.1.0/react-router\": \"7.2.0}"
everything "a small update of the router" "shared file changed" "package.json (react-router) -> src/App.tsx -> src/main.tsx"

echo "-- past the pages: everything --"
vite_repo; put src/components/Logo.tsx 'export const Logo = () => 1;'
everything "a component of the layout" "shared file changed" "src/components/Logo.tsx -> src/main.tsx"
vite_repo; put src/assets/logo.svg '<svg><g/></svg>'
everything "an image of the layout, imported with ?react" "shared file changed" "src/assets/logo.svg -> src/main.tsx"
vite_repo; put src/App.tsx 'export const App = () => 1;'
everything "the router" "shared file changed"
vite_repo; put src/lib/api.ts 'import { client } from "../main"; export const api = [client];'
picks "a module that imports the entry, used by one page" "cart checkout"
vite_repo; put src/index.css 'body { margin: 1px; }'
everything "a global stylesheet" "shared file changed" "src/index.css"
vite_repo; put vite.config.ts 'export default { base: "/x/" };'
everything "vite.config.ts" "unmapped file changed" "vite.config.ts"
vite_repo; put index.html '<script type="module" src="/src/main.tsx"></script>'
everything "index.html" "unmapped file changed" "index.html"
vite_repo; put src/lib/unused.ts 'export const unused = 2;'
everything "a file nothing imports" "unmapped file changed" "src/lib/unused.ts"
vite_repo; put server/index.ts 'import { rules } from "../src/lib/rules"; rules;'; put src/lib/rules.ts 'export const rules = 1;'
put src/pages/AboutPage.tsx 'import { rules } from "@/lib/rules"; export const AboutPage = () => rules;'; rebase_here; put src/lib/rules.ts 'export const rules = 2;'
everything "a module a page shares with a server" "unmapped file changed" "src/lib/rules.ts -> server/index.ts"
vite_repo; put src/pages/SideLayout.tsx 'export const SideLayout = () => null;'; put src/App.tsx 'import { SideLayout } from "./pages/SideLayout"; export const App = SideLayout;'; rebase_here
put src/pages/SideLayout.tsx 'export const SideLayout = () => 1;'
everything "a layout among the pages is no page" "shared file changed" "src/pages/SideLayout.tsx -> src/main.tsx"

echo "-- the app can't be followed for sure: everything --"
touch_login() { rebase_here; put src/components/LoginForm.tsx 'export const LoginForm = () => 1;'; }
vite_repo; put tsconfig.app.json '{ "compilerOptions": { "jsx": "react-jsx", "module": "esnext", "moduleResolution": "bundler" } }'; touch_login
everything "an alias only vite.config knows" "unresolved import" "src/pages/LoginPage.tsx -> @/components/LoginForm"
vite_repo; put src/components/Logo.tsx 'export const Logo = (n: string) => import(`./icons/${n}.tsx`);'; touch_login
everything "a computed import in the app" "unresolved import"
vite_repo; put src/components/Card.vue '<template/>'; put src/components/Logo.tsx 'import Card from "./Card.vue"; export const Logo = Card;'; touch_login
everything "a file whose imports can't be read" "unreadable file imported" "src/components/Card.vue"
vite_repo; git -C "$repo" rm -q index.html; touch_login
everything "no index.html" "no app entry found"
vite_repo; put scripts/tool.mjs 'import x from "not-installed"; export default x;'; touch_login
picks "a lost import outside the app doesn't matter" "checkout login"
vite_repo; settings '[]'; touch_login
everything "no page files in the settings" "no route structure"

echo "-- import.meta.glob --"
vite_repo; put src/i18n.ts 'export const texts = import.meta.glob(["./texts/*.ts", "!./texts/x.ts"]);'; put src/texts/en.ts 'export const en = 1;'
put src/components/Logo.tsx 'import { texts } from "../i18n"; export const Logo = () => texts;'
put src/pages/AboutPage.tsx 'import { en } from "@/texts/en"; export const AboutPage = () => en;'; rebase_here; put src/texts/en.ts 'export const en = 2;'
everything "a file the layout loads by pattern, and a page by name" "shared file changed" "src/texts/en.ts -> src/main.tsx"
vite_repo; put src/App.tsx 'export const pages = import.meta.glob("@/pages/**/*.tsx");'; touch_login
picks "pages loaded by pattern through an alias" "checkout login"

echo "-- React Router 7, no index.html --"
rr_repo() {
  start_repo; FW=react-router
  settings '["app/routes/*.tsx", "!app/routes/_auth.tsx"]'
  put package.json "$PKG"
  put react-router.config.ts 'export default { ssr: true };'
  put tsconfig.json '{ "compilerOptions": { "jsx": "react-jsx", "module": "esnext", "moduleResolution": "bundler", "paths": { "~/*": ["./app/*"] } } }'
  put app/root.tsx 'import { Header } from "./components/Header"; export default function Root() { return <Header />; }'
  put app/routes.ts 'import { flatRoutes } from "react-router"; export default flatRoutes();'
  put app/components/Header.tsx 'export const Header = () => null;'
  put app/components/Form.tsx 'export const Form = () => null;'
  put app/routes/_auth.tsx 'import { Side } from "~/components/Side"; export default Side;'
  put app/components/Side.tsx 'export const Side = () => null;'
  put app/routes/login.tsx 'import type { Route } from "./+types/login"; import type Root from "~/root"; import { Form } from "~/components/Form"; export default function Login() { return <Form />; }'
  put app/routes/home.tsx 'export default function Home() { return null; }'
  scenario login app/routes/login.tsx
  scenario home app/routes/home.tsx
  rebase_here
}
rr_repo; put app/components/Form.tsx 'export const Form = () => 1;'
picks "a component of one route" "login"
rr_repo; put app/components/Header.tsx 'export const Header = () => 1;'
everything "a component of the root, whose type a page imports" "shared file changed" "app/components/Header.tsx -> app/root.tsx"
rr_repo; put app/components/Side.tsx 'export const Side = () => 1;'
everything "a component of a layout route the settings leave out" "unmapped file changed" "app/components/Side.tsx -> app/routes/_auth.tsx"
rr_repo; git -C "$repo" mv app src; put react-router.config.ts "export default { appDirectory: 'src' };"; settings '["src/routes/*.tsx"]'
put tsconfig.json '{ "compilerOptions": { "jsx": "react-jsx", "module": "esnext", "moduleResolution": "bundler", "paths": { "~/*": ["./src/*"] } } }'
scenario login src/routes/login.tsx; scenario home src/routes/home.tsx; rebase_here; put src/components/Form.tsx 'export const Form = () => 1;'
picks "another app folder" "login"

echo
echo "Passed: $pass_count  Failed: $fail_count"
[ "$fail_count" -eq 0 ]
