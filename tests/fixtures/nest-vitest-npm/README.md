# Fixture: nest-vitest-npm

Minimal, real NestJS 12 API + TypeScript + Vitest + npm project, laid out as
`nest new` writes it. No interface, no Next.js, no Vite app: it checks that
the harness works on a server alone. Used by `tests/MANUAL-CHECKLIST.md`, and
set up the same way as the other two (see `../vite-vitest-yarn/README.md`),
with `npm install`. `package-lock.json` is a stub that `npm install` fills in.

## What `init-harness` (Step 1 / `stack-detection.md`) should detect here

| Signal             | Expected value                                   |
|--------------------|--------------------------------------------------|
| lockfile           | `package-lock.json` → package manager `npm`      |
| dependency         | `@nestjs/core` → `nestjs`                        |
| default dev server | `http://localhost:3000`, no `apiUrl`             |
| test runner        | `vitest` (devDependency)                         |
| build output dir   | `dist` (`outDir` in `tsconfig.json`)             |
| script: dev        | `start:dev`                                      |
| script: typecheck  | none — offers to add `"typecheck": "tsc --noEmit"` |
| script: lint       | `lint` (oxlint, so the rule-set check is skipped with one line) |
| script: coverage   | `test:cov`                                       |
| integration script | `test:e2e` → `tests.integration.script`          |

`vite` is in `devDependencies` only because Vitest needs it. There is no
`vite.config.*`, so the framework must not come out as `vite`.

## The API

`POST /orders` takes `{ "sku": string, "quantity": integer ≥ 1 }` and answers
201, or 400 for anything else. `GET /orders/:id` answers 200, 400 for an id
that isn't a number, 404 for an unknown one. Both are public. Nest prints no
address when it starts, which is what `web-qa`'s step 4 has to cope with.
