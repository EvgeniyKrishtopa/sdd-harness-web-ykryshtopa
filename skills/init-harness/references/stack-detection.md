# Stack detection

The one procedure for detecting a project's package manager, framework, and
test runner. `init-harness` runs this once and records the result in
`.claude/harness.json` (see its Step 1 and Step 8). No other skill or hook
re-implements any part of this — they read the manifest instead (Step 8's
schema). This file is also what a skill should point a user to if
`.claude/harness.json` is missing and they want to understand what rerunning
`init-harness` will detect, rather than re-deriving it themselves.

Detection previously lived duplicated, and already drifted, across four
places: `init-harness` knew about `next.config.mjs` but `web-qa`'s copy
didn't, and nothing checked `vite.config.mts`/`vite.config.mjs` at all. This
file is the fix — one text, one set of checks.

## Package manager

The `packageManager` field of `package.json` decides when it is there
(`"pnpm@9.1.0"` → `pnpm`). Without it, check for a lockfile in the repo root:

1. `yarn.lock` → `yarn` (run scripts as `yarn <script>`)
2. `package-lock.json` → `npm` (run scripts as `npm run <script>`)
3. `pnpm-lock.yaml` → `pnpm` (run scripts as `pnpm <script>`)

Ask the user which one they want when there is neither a field nor a
lockfile, when several lockfiles are there and no field, or when the field
and the only lockfile name different managers. Never guess.

## Framework

`framework` is a name, not a condition for setup: any web app or Node server
with one `package.json` works. First match wins:

1. `next.config.js` / `next.config.ts` / `next.config.mjs` → `next`.
   Default dev server: `http://localhost:3000`.
2. `vite.config.js` / `vite.config.ts` / `vite.config.mjs` / `vite.config.mts`
   → `vite`. Default dev server: `http://localhost:5173`. Skip this row when
   the config is there only for tests: a dependency from the table below is
   present and no script starts `vite` or a framework built on it.
3. Another interface framework's config (`nuxt.config.*`, `astro.config.*`,
   `angular.json`, `webpack.config.*`) → that framework's name. Go to the
   question below.
4. A server framework in `dependencies` → the table below.
5. Nothing of these → `none`. Go to the question below.

**The question**, one for rows 3 and 5: show what you read from
`package.json` and let the user correct it — the name, the dev server's
address, the build folder.

| Dependency | `framework` | Default dev server |
| --- | --- | --- |
| `@nestjs/core` | `nestjs` | `http://localhost:3000` |
| `fastify` | `fastify` | from the code |
| `express` | `express` | from the code |
| `koa`, `hono` | the same name | from the code |

`@nestjs/core` goes first: a Nest app often lists `express` or `fastify` too.
"From the code" is the number in the entry file's `listen(...)` call,
fallback included (`process.env.PORT ?? 3001` → 3001). No number there → ask;
never read `.env*` for it. If the dev script already pins a different port
with `-p`/`--port`, use that instead of any default.

**A server next to the interface.** Row 1, 2 or 3 matched and a dependency from
the table is there too (a Vite app with its own Express server) → `framework`
stays as matched. Ask once for the address the API answers on, offering the
one from the code, and write it to `apiUrl`. The dev server proxies the API
under its own address, or the server isn't started in development → no
`apiUrl`.

**Several `package.json` files** (a monorepo: `workspaces` in `package.json`,
`pnpm-workspace.yaml`) → say it plainly before going on: one repository gets
one set of settings, so only the root's scripts are used.

## Test runner

Check `package.json` devDependencies for `vitest` or `jest`. Neither is
present → read the test script (`node --test` → `node`, `mocha` → `mocha`),
and ask the user if it doesn't say.

## Build output directory

`dist` for Vite, `.next` for Next.js. Any other framework → `outDir` of
`tsconfig.build.json` or `tsconfig.json`, else the folder the user named
above. A project that builds nothing gets no `buildDir`.

## Script name mapping

Read `package.json`'s `scripts` object and map the real script **keys** to
the manifest's `dev`/`typecheck`/`lint`/`testCoverage` roles. Never invent a
script name that isn't there — if the mapping isn't obvious (e.g. no script
looks like a typecheck or coverage run), ask the user which script to use,
or whether one needs to be added first.

Names vary by framework, so match on what a script runs: Nest's own are
`start:dev` for `dev` and `test:cov` for `testCoverage`, and it ships no
typecheck script. Offer the line to add: `"typecheck": "tsc --noEmit"`.

- **No `tsconfig.json`** (plain JavaScript) → there is nothing to typecheck.
  Leave `scripts.typecheck` out and don't ask.
- **The lint script has `--fix`** (Nest's did before 12) → `pre-commit` would repair
  files after they were staged and commit the unrepaired version. Offer a
  second script, the same command without `--fix`, and map `lint` to
  that one.

One further role is **optional**: the integration script, the separate
script some projects use for integration tests that need a database or a
running server. It goes to `tests.integration.script` (before 0.11.0,
`scripts.testIntegration`). Look for a key like `test:integration`,
`test:it`, `integration`, or `e2e:integration`. `test:e2e` counts too when it
runs the project's test runner rather than a browser: Nest's own sends
requests to the app, and nothing else would ever run it. Found one → map it.

Found none → ask **only if the repository has a local service it can
start** (`supabase/config.toml`, or a Compose file with a database
service), and then ask once, for the whole layer — the question and what it
offers are in `references/test-layers.md`. No such service → write no key
and **don't ask**, as before: without a service to run against, a question
about a script that shouldn't exist costs the user more than the key is
worth. With one, the tests can actually run, which is what changes the
answer. This is still the opposite of the four roles above, where an
unclear mapping is always worth a question.

## Test layer signs

Two more signs are read here and acted on in `references/test-layers.md`:

- **Local service** — `supabase/config.toml`, or `docker-compose.yml` /
  `compose.yaml` with a service on a database image (`postgres`, `mysql`,
  `mongo`, `redis`).
- **End-to-end runner** — `@playwright/test` in `devDependencies`.

Neither found → nothing new is asked anywhere in setup.
