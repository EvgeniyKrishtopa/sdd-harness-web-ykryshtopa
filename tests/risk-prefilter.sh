#!/usr/bin/env bash
# Behaviour test for the deep-review risk prefilter, `harness.mjs risk`.
#
# In 0.10.3 a diff adding .github/workflows/ci.yml (token permissions,
# pull_request trigger) logged "no risk signals" and skipped the only security
# review in the plugin. Each case here is a small repo and the verdict it must
# get, so a signal that silently stops firing, or one that starts firing on
# every run, fails here instead of in a project.
#
# Run from anywhere:
#   bash tests/risk-prefilter.sh
set -u

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$ROOT/skills/opsx-apply-git/scripts/harness.mjs"

pass_count=0
fail_count=0

ok()  { printf '  [OK]   %s\n' "$1"; pass_count=$((pass_count + 1)); }
bad() { printf '  [FAIL] %s\n' "$1"; fail_count=$((fail_count + 1)); }

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

echo "== deep-review risk prefilter :: behaviour test =="
echo

# new_repo -- a repo with one base commit, tagged `base`.
new_repo() {
  repo="$TMP/repo-$1"
  mkdir -p "$repo"
  git -C "$repo" init -q
  git -C "$repo" config user.email t@example.com
  git -C "$repo" config user.name t
  echo base > "$repo/base.txt"
  git -C "$repo" add -A && git -C "$repo" commit -qm base && git -C "$repo" tag base
}

# add_file <path> <content> -- adds and commits one file in the current repo.
add_file() {
  mkdir -p "$repo/$(dirname "$1")"
  printf '%s\n' "$2" > "$repo/$1"
  git -C "$repo" add -A && git -C "$repo" commit -qm "add $1"
}

run_prefilter() { (cd "$repo" && node "$SCRIPT" risk --range base..HEAD); }

# expect <case name> <expected first line> [expected filename]
expect() {
  out="$(run_prefilter)"
  first="$(printf '%s\n' "$out" | head -n 1)"
  if [ "$first" != "$2" ]; then
    bad "$1: expected '$2', got: $(printf '%s' "$out" | tr '\n' ' ')"
  elif [ -n "${3:-}" ] && ! printf '%s\n' "$out" | grep -qxF "$3"; then
    bad "$1: verdict '$2' but '$3' not listed: $(printf '%s' "$out" | tr '\n' ' ')"
  else
    ok "$1 -> $2"
  fi
}

echo "-- CI/CD paths fire --"

new_repo workflow
add_file .github/workflows/ci.yml 'on: pull_request
permissions:
  contents: read
jobs:
  test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@0123456789abcdef0123456789abcdef01234567'
expect "workflow-only diff" "risk=path" ".github/workflows/ci.yml"

new_repo local-action
add_file .github/actions/setup/action.yml 'runs:
  using: composite'
expect "local action" "risk=path" ".github/actions/setup/action.yml"

new_repo gitlab
add_file .gitlab-ci.yml 'test:
  script: npm test'
expect "GitLab CI config" "risk=path" ".gitlab-ci.yml"

new_repo dockerfile
add_file Dockerfile.prod 'FROM node:22-alpine'
expect "Dockerfile variant" "risk=path" "Dockerfile.prod"

new_repo vercel
add_file vercel.json '{ "headers": [] }'
expect "vercel.json" "risk=path" "vercel.json"

echo
echo "-- CI/CD content fires outside Markdown --"

new_repo script-token
add_file scripts/release.sh 'gh release create "$TAG" --repo "$REPO" # uses GITHUB_TOKEN'
expect "GITHUB_TOKEN in a script" "risk=content" "scripts/release.sh"

new_repo mdx
add_file src/pages/intro.mdx '<div dangerouslySetInnerHTML={{ __html: html }} />'
expect "risky JSX in .mdx (still scanned)" "risk=content" "src/pages/intro.mdx"

echo
echo "-- a test folder below the root is working code (0.12.0) --"

new_repo action-test
add_file .github/actions/test/action.yml 'runs:
  using: composite
  steps:
    - run: echo "${{ secrets.NPM_TOKEN }}"'
expect "local action in a test folder" "risk=path" ".github/actions/test/action.yml"

new_repo action-e2e
add_file .github/actions/e2e/action.yml 'runs:
  using: composite'
expect "local action in an e2e folder" "risk=path" ".github/actions/e2e/action.yml"

new_repo api-test-route
add_file src/app/api/test/route.ts 'import { execSync } from "node:child_process";
export function GET() { return new Response(execSync("ls").toString()); }'
expect "API route in a test folder" "risk=content" "src/app/api/test/route.ts"

echo
echo "-- server entry points fire (0.13.1) --"

new_repo middleware
add_file src/middleware.ts 'export function middleware() { return undefined; }'
expect "middleware" "risk=path" "src/middleware.ts"

new_repo next-config
add_file next.config.mjs 'export default { images: { remotePatterns: [] } };'
expect "next.config" "risk=path" "next.config.mjs"

new_repo pages-api
add_file pages/api/items.ts 'export default function handler(req, res) { res.json([]); }'
expect "Pages Router endpoint" "risk=path" "pages/api/items.ts"

new_repo route-handler
add_file 'app/items/[slug]/route.ts' 'export async function POST(request: Request) { return Response.json(await request.json()); }'
expect "route handler in a dynamic segment" "risk=content" "app/items/[slug]/route.ts"

new_repo server-action
add_file src/items/actions.ts "'use server'
export async function removeItem(id: string) { await db.item.delete({ where: { id } }); }"
expect "server action" "risk=content" "src/items/actions.ts"

new_repo moved-guard
add_file src/auth/guard.ts 'export const guard = (user: unknown) => Boolean(user);'
git -C "$repo" tag -f base >/dev/null
mkdir -p "$repo/src/lib" && git -C "$repo" mv src/auth/guard.ts src/lib/check.ts && git -C "$repo" commit -qm move
expect "a file moved out of auth/" "risk=path" "src/auth/guard.ts"

echo
echo "-- Node servers and other frameworks fire (0.17.0) --"

new_repo nest-controller
add_file src/orders/orders.controller.ts '@Controller("orders")
export class OrdersController {
  @Post() create(@Body() dto: CreateOrderDto) { return this.orders.create(dto); }
}'
expect "Nest controller" "risk=path" "src/orders/orders.controller.ts"

new_repo nest-guard-removed
add_file src/orders/orders.controller.ts '@UseGuards(JwtGuard)
@Controller("orders")
export class OrdersController {}'
git -C "$repo" tag -f base >/dev/null
add_file src/orders/orders.controller.ts '@Controller("orders")
export class OrdersController {}'
expect "a guard removed from a controller" "risk=path" "src/orders/orders.controller.ts"

new_repo nest-decorator
add_file src/health/health.ts 'export class Health { @Get("ready") ready() { return "ok"; } }'
expect "Nest endpoint outside a controller file" "risk=content" "src/health/health.ts"

new_repo nest-graphql
add_file src/orders/orders.ts 'export class Orders { @Mutation(() => Order) createOrder(@Args("input") input: CreateOrderInput) {} }'
expect "Nest GraphQL mutation" "risk=content" "src/orders/orders.ts"

new_repo express-router
add_file src/orders.ts "ordersRouter.post('/orders', createOrder);"
expect "Express route on a named router" "risk=content" "src/orders.ts"

new_repo express-app
add_file src/server.ts "  app.get('/health', (req, res) => res.send('ok'));"
expect "Express route on the app" "risk=content" "src/server.ts"

new_repo express-class
add_file src/app-server.ts "this.app.post('/orders', this.create);"
expect "Express route inside a class" "risk=content" "src/app-server.ts"

new_repo fastify-plugin
add_file src/index.ts "await fastify.register(orders, { prefix: '/orders' });"
expect "Fastify plugin" "risk=content" "src/index.ts"

new_repo routes-folder
add_file server/routes/orders.js 'module.exports = require("./handlers");'
expect "a file in routes/" "risk=path" "server/routes/orders.js"

new_repo graphql-sdl
add_file src/typedefs.graphql 'type Mutation {
  createOrder(input: CreateOrderInput!): Order
}'
expect "GraphQL mutation in the schema" "risk=content" "src/typedefs.graphql"

new_repo trpc
add_file src/api/orders.ts 'export const orders = { create: publicProcedure.input(schema).mutation(create) };'
expect "tRPC procedure" "risk=content" "src/api/orders.ts"

new_repo sveltekit
add_file src/lib/orders/+server.ts 'export const load = 1;'
expect "SvelteKit endpoint" "risk=path" "src/lib/orders/+server.ts"

new_repo nuxt
add_file server/api/orders.ts 'export default defineEventHandler(() => []);'
expect "Nuxt endpoint" "risk=content" "server/api/orders.ts"

new_repo react-router-action
add_file app/orders.tsx 'export async function action({ request }: ActionArgs) { return save(await request.formData()); }'
expect "React Router action" "risk=content" "app/orders.tsx"

new_repo prisma-raw
add_file src/report.ts 'const rows = await prisma.$queryRawUnsafe(sql);'
expect "raw SQL through Prisma" "risk=content" "src/report.ts"

echo
echo "-- a check that was taken away fires (0.18.0) --"

# rebase_file <path> <before> <after>: `before` is in the base, `after` in the diff.
rebase_file() {
  add_file "$1" "$2"; git -C "$repo" tag -f base >/dev/null; add_file "$1" "$3"
}

new_repo guard-call-removed
rebase_file src/orders.ts 'export async function list(req) {
  const user = await requireUser(req);
  return db.orders(user.id);
}' 'export async function list(req) {
  return db.orders();
}'
expect "requireUser(req) removed" "risk=content" "src/orders.ts"

new_repo sanitize-removed
rebase_file src/comment.tsx 'const html = sanitize(comment.body);' 'const html = comment.body;'
expect "sanitize(...) removed" "risk=content" "src/comment.tsx"

new_repo validation-removed
rebase_file src/orders.ts 'const input = orderInput.parse(await req.json());' 'const input = await req.json();'
expect "input validation removed" "risk=content" "src/orders.ts"

new_repo scope-removed
rebase_file src/report.ts 'const rows = await db.find({ where: { tenantId: ctx.id } });' 'const rows = await db.find({});'
expect "a query that lost its tenant" "risk=content" "src/report.ts"

new_repo guard-commented-out
rebase_file src/orders.ts '  await requireUser(req);' '  // await requireUser(req);'
expect "a check that was commented out" "risk=content" "src/orders.ts"

new_repo redirects
add_file public/_redirects '/login https://example.test/ 302'
expect "a redirect rule in public/" "risk=path" "public/_redirects"

echo
echo "-- words in a path are read whole (0.18.0) --"

new_repo auth-forms
add_file src/lib/OAuthCallback.ts 'export const a = 1;'
expect "OAuthCallback" "risk=path" "src/lib/OAuthCallback.ts"

new_repo auth-glued
add_file src/lib/authservice.ts 'export const a = 1;'
expect "a glued lowercase name" "risk=path" "src/lib/authservice.ts"

new_repo authorize
add_file src/lib/authorize.ts 'export const a = 1;'
expect "authorize is not author" "risk=path" "src/lib/authorize.ts"

new_repo sign-in
add_file src/app/sign-in/form.tsx 'export const a = 1;'
expect "sign-in in two words" "risk=path" "src/app/sign-in/form.tsx"

new_repo session-token
add_file src/lib/sessionToken.ts 'export const a = 1;'
expect "sessionToken" "risk=path" "src/lib/sessionToken.ts"

echo
echo "-- does not fire --"

new_repo author-card
add_file src/components/AuthorCard.tsx 'export const AuthorCard = () => null;'
add_file src/lib/authors.ts 'export const authors = [];'
expect "AuthorCard and authors (0.18.0)" "risk=none"

new_repo design-tokens
add_file src/styles/design-tokens.css ':root { --space: 4px; }'
add_file src/theme/tokens.ts 'export const space = 4;'
expect "design tokens (0.18.0)" "risk=none"

new_repo guard-moved
rebase_file src/orders.ts 'const user = await requireUser(req);
const page = 1;' 'const page = 1;
const user = await requireUser(req);'
expect "a check that only moved (0.18.0)" "risk=none"

new_repo storage-removed
rebase_file src/draft.ts 'localStorage.setItem("draft", text);' 'save(text);'
expect "a risky call that was removed (0.18.0)" "risk=none"

new_repo docs
add_file docs/guide.md '# Guide

How to run the app locally.'
expect "docs-only diff" "risk=none"

new_repo readme-prose
add_file README.md 'The release job reads GITHUB_TOKEN; set permissions: contents: write
and never use pull_request_target with secrets. on innerHTML too.'
expect "README prose naming CI signals (Markdown is not content-scanned)" "risk=none"

new_repo auth-docs-tests
add_file openspec/changes/add-login/proposal.md '# Login with session token'
add_file docs/auth/session.md 'The session cookie is HttpOnly.'
add_file src/auth/login.test.ts 'it("stores the jwt", () => { expect(localStorage.getItem("token")).toBe("x"); });'
add_file tests/e2e/login.spec.ts 'test("login", async () => {});'
expect "docs, spec and tests on sign-in only (0.12.0)" "risk=none"

new_repo src-test-setup
add_file src/test/setup.ts 'beforeEach(() => localStorage.clear());'
expect "test setup under src/test/ (content signals off for tests)" "risk=none"

new_repo root-tests
add_file e2e/login.spec.ts 'test("login", async () => {});'
add_file tests/auth.test.ts 'it("signs in", () => {});'
expect "tests in root e2e/ and tests/" "risk=none"

new_repo auth-source-with-tests
add_file src/auth/login.test.ts 'it("logs in", () => {});'
add_file src/auth/login.ts 'export const login = () => null;'
expect "the source next to its test still fires" "risk=path" "src/auth/login.ts"

new_repo component
add_file src/components/Button.tsx 'export function Button({ label }: { label: string }) {
  return <button type="button">{label}</button>;
}'
expect "ordinary component diff" "risk=none"

new_repo client-options
add_file src/lib/chart.ts 'export const options = { animate: false };
export function getItems() { return []; }'
expect "exports that only look like HTTP methods" "risk=none"

new_repo client-calls
add_file src/lib/orders.ts "export const list = () => api.get('/orders');
export const create = (order: Order) => axios.post('/orders', order);
const id = searchParams.get('id'); const hit = cache.get(id); http.get('/x', handler);"
expect "HTTP calls from the client (0.17.0)" "risk=none"

new_repo client-router
add_file src/components/Nav.tsx "const router = useRouter(); router.push({ pathname: '/', query: { tab: 'all' } }); router.replace('/');"
expect "client-side navigation (0.17.0)" "risk=none"

new_repo client-pages
add_file src/routes/Orders.tsx 'export function Orders() { return <main>Orders</main>; }'
expect "a page component in routes/ (0.17.0)" "risk=none"

new_repo nest-e2e
add_file src/orders/orders.e2e-spec.ts "it('/orders (GET)', () => request(app.getHttpServer()).get('/orders'));"
expect "Nest end-to-end spec (0.17.0)" "risk=none"

new_repo nest-service
add_file src/orders/pricing.service.ts '@Injectable()
export class PricingService { total(items: Item[]) { return items.length; } }'
expect "a Nest service with no endpoint (0.17.0)" "risk=none"

echo
echo "-- fails open --"

new_repo empty-range
expect "range with no changed files" "prefilter unavailable: git diff --name-only base..HEAD listed no files"

echo
echo "Passed: $pass_count  Failed: $fail_count"
[ "$fail_count" -eq 0 ]
