# The API pass — live requests to the endpoints a change touched

Read from `SKILL.md` "What to check", when the change's diff touches code
that answers requests. Tests stub things out; this pass asks the running
server. It uses the same dev server, environment check, fix loop, teardown
and log as the browser pass. `SKILL.md` has those; here is only what differs.

## 1. List the endpoints

From the **whole change's** range (`SKILL.md`, "What to check"), never the
diff against the parent branch: every endpoint whose handler, guard, validation or service the diff changed. One row each —
method, full path, and the acceptance criteria from `proposal.md` it has to
meet. A quick change has no proposal: write what the task promises.

- The full path comes from the code: a global prefix
  (`setGlobalPrefix('api')`), a version, the path a router is mounted on.
- GraphQL: one row per operation, all sent to the GraphQL address.
- Next.js: `route.ts` handlers and `pages/api/`. A server action has no
  address of its own; the browser pass covers it.
- No HTTP address (a queue consumer, a scheduled job, a WebSocket or a
  message handler) → a row with the verdict **not verified: no HTTP address**.

## 2. The address

`apiUrl` from `.claude/harness.json`, else the `url=` that `server start`
printed. `apiUrl` is set and doesn't answer within 60 s → an **environment
failure**, handled as `SKILL.md` "Check the environment" says (no
`debug-loop`): "the API at `<apiUrl>` doesn't answer: `scripts.dev` doesn't
start it, or the address is wrong".

## 3. Delegate to `api-tester`

`Agent` tool. Its `model` follows the browser pass's rule, with endpoints in
place of flows: `models.webQa` is `haiku` or missing and there are more than
three → `sonnet`; otherwise `models.webQa` as set. Say it in one line. Pass:

- the address and the list from section 1;
- the exact command from `SKILL.md`, quotes included — written another way it
  asks for permission on every request;
- the exact `server output` command from `SKILL.md`, for the server's log;
- how to sign in, if the project says it (a sign-in endpoint, a seeded local
  account). Never a value from `.env*`;
- "environment check passed", when it did.

## 4. The result

`api-tester` returns a table with four checks per endpoint, each PASS, FAIL,
not applicable or not verified.

- **Any FAIL** → `debug-loop`, exactly as for a browser flow, then this pass
  again on that endpoint.
- **Not verified for want of a sign-in** → ask the human once for a local test
  account, and re-run only those rows. No account → the rows stay as they are.
- **All PASS** → go on, naming to the human every row that is not verified
  and every record the pass created.

This pass saves no test files and asks nothing about recording. The test
plan already demands a test for every acceptance criterion, and
`code-review` checks that it exists.
