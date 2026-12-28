# Proving the toolchain actually runs (Steps 3 and 8b)

## Why, and when

Detection finds script names; it doesn't run them. The names go into
`.husky/pre-commit` and the manifest, so a project whose script is called
`type-check` rather than `typecheck` would get a hook that fails on every
commit with "script not found".

So checks 1-3 run at the start of Step 3, before any package or hook is
installed, on the names Step 1 detected (upgrade mode: the names in the
manifest). A failure then leaves the repository as it was. Section 5 runs at
Step 8b, when everything is in place.

Both modes need a clean tree (dirty → say so and ask the user to commit or
stash first).

## 1. The keys exist

Each name for `typecheck`, `lint` and `testCoverage`, and the integration
script when there is one, must be a real key in `package.json`
(`jq -r '.scripts | keys[]' package.json` lists them). `lint` and
`testCoverage` must be there; `typecheck` may be absent only when the project
has no `tsconfig.json`.

Anything missing: stop and ask the user which script actually does that job,
offering the closest matches. They name one → go on with that name; in
upgrade mode correct **both** `.claude/harness.json` and the `.husky/` hook
that embeds it. If the project genuinely has no such script, that is a real
gap in the project, not something to paper over with a guess: say so and stop.

## 2. Typecheck and lint pass

Run `<runCmd> <scripts.typecheck>` (skip it for a project without one) and
`<runCmd> <scripts.lint>`. Both must exit 0. A non-zero exit on a clean tree means this harness would block the
user's every commit from the moment it is installed — via
`.husky/pre-commit`, which chains exactly these two. Report which one failed
and its output, and stop. Don't offer to relax the hook: the hook is correct,
the repository isn't green.

## 3. The tests run *and* at least one passes

Run `<runCmd> <scripts.testCoverage>`. Read the count, don't just read the
exit code: Vitest and Jest both exit 1 on zero matched tests by default, but
`--passWithNoTests` flips that to 0, and it is common enough in starter
templates and CI scripts to be worth not trusting. A green exit from a runner
that matched nothing is an empty `pre-push`, not a passing one. Confirm from
the output that at least one test actually passed; the format follows the
detected `testRunner` (Vitest: `Tests  N passed`; Jest: `Tests:  N passed`;
`node --test`: `pass N`; any other prints its own count),
and "No test files found" / "0 total" is a failure of this step. Report it as
such and stop — a project with no tests can still use the rest of the
harness, but the user should decide that knowingly rather than discover it
when Gate 5 reviews coverage that was never collected.

**If the manifest names an integration script, run it too**, once, and
read its result the same way. This step is what stands between a mapped
script and a `.husky/pre-push` that blocks every push from day one: the
whole reason a project keeps integration tests in a second command is that
they need something — a database, a running server — which may simply not be
there on this machine.

**Check the services first.** When `tests.integration.healthCheck` is set,
run it before the script, its output to `/dev/null` (a stack's status
command can print its keys). Non-zero → the services aren't up, which says
nothing about the setup: don't run the script, and keep both
`tests.integration` in the manifest and its link in `.husky/pre-push`
(`references/git-hooks.md` step 4). The two must agree: every later step
trusts the manifest, so an integration block the hook doesn't run means
integration tests that nothing ever runs. The link is safe to keep — its
own services check stops a push with one line until the services are up,
and from then on it runs the tests. Put one line in the report —
`services not running, integration tests not verified; pushes stop until
you start them with <requires>` — then go on.
A script this run just added (`references/test-layers.md`) has no tests
yet; it passes on zero tests by design, so skip the count rule for it.

A non-zero exit here is **not** a reason to stop the setup, unlike the three
scripts above. Instead: leave `tests.integration` out of the manifest,
leave the middle link out of `.husky/pre-push` (`references/git-hooks.md`
step 4), and tell the user plainly what happened — the script exists, it
doesn't pass in this environment, so the harness didn't wire it up. Wiring a
command that fails here into the push check would hand them a repository
they can't push from, which is worse than not running those tests
automatically at all.

## 4. Any of the three not satisfied → stop the whole run

Name what didn't match and stop. Nothing has been installed yet, and
`harnessVersion` and `toolchainVerifiedAt` stay as they were, so the next run
starts here again instead of skipping as already current.

## 5. Step 8b: once more, then write both remaining manifest keys

Setup has added packages and files since the first run, and the project's
linter or test runner may read them. Run lint and the coverage script again.
A failure now comes from this setup, not from the project: name the file it
points at, fix it (usually an ignore line for a file this run wrote), and run
both again. Still failing → stop, and leave both keys unwritten.

Both pass → write:

```json
{ "harnessVersion": "<plugin version from Step 0>", "toolchainVerifiedAt": "2026-08-01T12:00:00Z" }
```

`harnessVersion` is exactly Step 0's `plugin_version`. Check it matches
`^[0-9]+\.[0-9]+\.[0-9]+` before writing; if it doesn't, write neither key
and stop.
`toolchainVerifiedAt` is an ISO-8601 UTC timestamp (`date -u
+%Y-%m-%dT%H:%M:%SZ`) — the shape above is not a value to copy. It is what
lets a later upgrade run, and Gate 6, tell "these commands were proven to
work" from "these names were assumed to be right", which is the whole
difference this step exists to record.
