---
name: web-qa
description: Checks a change on the running app (Gate 3) — its screens in a real browser through the Playwright MCP server, its API endpoints with live requests. Must pass, with a fix loop. Use once per change, on its last task group, before code-review; not for changes with no UI and no endpoint.
---

Run **Gate 3** of this project's review pipeline: web QA.

## Trigger

The *last* OpenSpec task group with pending tasks, once its implementation
is green (typecheck/lint/tests pass), and **before** Gate 4 (code-review).
Groups that aren't the last one skip this gate entirely — a full browser
pass runs once per change, not once per group.

## What to check — which passes run

Everything below looks at the **whole change**, the range this prints:

```bash
node "${CLAUDE_PLUGIN_ROOT}/skills/opsx-apply-git/scripts/harness.mjs" task-base --change '<change-slug>'
```

Never compare with the parent branch: earlier runs are already merged into it,
so a page the first run added would not be in the diff of the last one. A
quick change, or the user calling this on its own → the branch against main.

| The range touches | Pass |
| --- | --- |
| user-facing UI | browser — this file |
| code that answers requests: a controller, a route, a resolver, a webhook | API — **read `references/api-pass.md` and follow it** |
| both | both on one server start, API first |
| neither | none — say so, log `skipped`, go straight to Gate 4 |

The API pass alone needs only the server, the environment check, the fix
loop, the teardown and the log below. Its requests go through
`node "${CLAUDE_PLUGIN_ROOT}/skills/web-qa/scripts/api-request.mjs"`.

## Start the server

1. `.claude/harness.json` has `framework`, `runCmd`, `scripts.dev`,
   `devServerUrl`, `apiUrl` and the scenarios directory. Never detect the
   stack here. No manifest → stop, `init-harness` comes first.
2. Start it with the plugin's script, which waits until it answers:
   ```bash
   node "${CLAUDE_PLUGIN_ROOT}/skills/opsx-apply-git/scripts/harness.mjs" server start
   ```
   `url=…` is the address to use from here on, not `devServerUrl`: a taken
   port moves some servers to the next one. A refusal says why:
   - another program already answers on that address → name the port to the
     human and stop; its answers would pass for this change's;
   - the server died or never answered → a Gate 3 failure, with the output it
     printed. Never guess an address.

   `server output` in place of `server start` prints what the server wrote
   since the last call.
3. Browser pass: the Playwright MCP server of this plugin uses its own
   Chromium. The agent reports that the browser is missing → installing is the
   human's step, once per version of that server. Ask for
   `! npx -y @playwright/mcp@0.0.78 install-browser chromium` and wait. The
   recorded scenarios run on the project's own Playwright, which has a browser
   of its own: `! npx playwright install chromium`.

## Check the environment before anything runs against it

Once the dev server answers, read `tests.e2e.preflight` from
`.claude/harness.json`. Absent → one line, "no environment check — a wrong
service address will read as an app failure; init-harness can add one", and
go on — not a failure. Present → run `<runCmd> <preflight>` (the project's
own script: it reaches each external service as the app is configured to —
`${CLAUDE_PLUGIN_ROOT}/skills/init-harness/references/local-stack-profile.md`
section 3). Exit 0 → go on as before. Non-zero → an **environment
failure**, kept apart from an app FAIL: report `Environment: <its output>`
as its own line before any flow; run neither the replay nor the manual pass
(both would fail for the same reason and blur it); do **not** start
`debug-loop` — the fix is configuration, the human's, and "the code is
wrong" is the false hypothesis this check exists to stop; log `verdict`
`confirmed` with `failureKind` `environment`; tear the dev server down.
Only when the script ran and exited 0, tell `web-qa-manual-tester`
"environment check passed" — never when there is no script.

## Replay recorded scenarios before the manual pass

Read the scenarios directory from `.claude/harness.json` — `tests.e2e.dir`
first, then the pre-0.11.0 `webQaScenariosDir`, then the default
`tests/web-qa-scenarios` (call it `<scenariosDir>`). If the
directory holds a recorded scenario file, run them first (0 tokens): `npx playwright test
<scenariosDir> --grep-invert "(<externalTag>|@local-stack)(?![\w-])"` —
`tests.e2e.externalTag` (default `@external`), the config may lack its own
filter; drop `|@local-stack` when `tests.integration.healthCheck` passes (its exit code only, output to `/dev/null`).

This is the only part of this gate that checks flows the *current* diff
didn't touch: a cart change can break checkout without showing up in
checkout's own diff.

- **Any failure here** feeds into the same fix loop as a manual-tester FAIL,
  below — a regression the replay catches is exactly as real as one the
  model finds by clicking, and blocks Gate 4 the same way.
- **All-PASS, or nothing recorded yet** → continue to the manual pass
  unchanged. A recorded scenario that's stale (selectors renamed, flow
  restructured) will surface as a failure here too, on its own — treat that
  the same as any other fix-loop failure rather than deleting the scenario
  to make the gate green.

## Action

1. List the flows (one per `ui-plan.md` screen row, else per page/route
   file or shared component in the diff) and pass the list to the `web-qa-manual-tester`
   subagent (`Agent` tool) as its start, with the output of
   `git diff --name-only <range>`: it has no shell of its own. Its `model`: `models.webQa` is
   `haiku` or missing and there are **more than three flows** → `sonnet`;
   otherwise `models.webQa` as set, missing → the agent's own default.
   Say it in one line: `5 flows → sonnet`; fix-loop re-runs keep that model. The subagent drives the **Playwright MCP server**
   (navigate, click, fill, snapshot via the accessibility tree, screenshot)
   against the running dev server — this plugin's own pinned server only
   (`mcp__plugin_sdd-harness-web-ykryshtopa_playwright__browser_*`), never a
   Playwright MCP the project or the user supplies at some other version;
   the reasoning is in `${CLAUDE_PLUGIN_ROOT}/agents/web-qa-manual-tester.md`. If
   `tests.integration.healthCheck` passes and `mailCatcherUrl` is set, pass
   that address so the agent reads emails itself. Disabled via `/mcp`
   → the agent refuses to launch, which is the intended loud failure. Scope
   its flows to the *whole change's* range above, which you pass to it, not
   just the last group, so the final pass covers everything the change
   touched — the replay above already re-verified whatever earlier changes
   recorded, so this pass is what covers what's actually new — including
   the UI States Matrix `${CLAUDE_PLUGIN_ROOT}/agents/web-qa-manual-tester.md` requires for each
   touched surface. An unaddressed state reads the same as an unexercised
   flow: incomplete, not a pass by default. **States, per surface, first
   match wins:** `design.md`'s Mermaid `sequenceDiagram` for that flow, if found (error branches plus happy path) → those states, overriding the subagent's default; else `ui-plan.md`'s screen row matching the flow's destination screen by screen name (a multi-screen flow consults each row crossed), if found → its states column, overriding the default the same way; else the subagent's own default matrix.
2. The subagent relays a per-flow PASS/FAIL report, the per-surface UI
   States Matrix (loading/error/empty/offline, syncing/conflict only with
   background sync, each PASS/FAIL, not applicable or not verified, with a
   reason), and a per-surface Keyboard Pass — reachability, focus
   visibility, tab order, modal focus-trap/Escape, same format, reported
   beside the matrix, not folded into it (`${CLAUDE_PLUGIN_ROOT}/agents/web-qa-manual-tester.md`).

## This is a must-pass gate with a fix loop, not CONFIRMED/PLAUSIBLE

- **All-PASS** (every flow, state, and keyboard-pass check that applies) → proceed to Gate 4, naming each "not verified" state to the human.
- **Any FAIL**, in a flow, state, or keyboard-pass check → run the
  `debug-loop` skill, scoped to what failed:
  reproduce / isolate (its environment-first check — rule out a third-party
  API rate limit, flaky animation timing, note it and re-run rather than
  treating it as a defect, though the app must still degrade gracefully — is
  what used to be this step's own step 1) / diagnose with a recorded
  expected effect / fix and reverify that exact scenario, bounded by
  `.claude/harness.json`'s `maxFixAttempts` (default 2). An approved fix
  folds into this group's own diff, so `code-review` (Gate 4 + Gate 5)
  reviews it too, and this gate re-runs on the affected flow(s) after each
  attempt.
  - **All-PASS within the limit** → proceed to Gate 4.
  - **Limit exhausted** → `debug-loop` escalates (blocked-marker + hypothesis
    report to the human). Do not proceed to Gate 4 on the default path. The
    only exception is an explicit human "proceed anyway," recorded in the
    group's commit body.

## Propose recording a passed scenario as a Playwright test

Once a flow reaches a final PASS — first try, or after the fix loop settles
— **propose** saving it as a regular Playwright test in the project, one
flow at a time. Never record automatically, and never bundle more than one
flow into a single yes/no: the human decides per scenario, because a report
that records everything that happened to pass turns into a pile of
overlapping, half-duplicate tests within a few months, and that pile is a
maintenance debt, not a safety net.

1. Ask (`AskUserQuestion` fits well here — one scenario, a clear yes/no) for
   each individually-passed flow, after the whole gate's fix loop has
   settled — don't ask mid-fix-loop about a flow that might still fail. A
   one-off or purely cosmetic flow is a reasonable one to decline. A flow whose requests reached a non-local host
   names it in the question, and the human picks `@external`, untagged (an
   incidental host) or not recorded — `references/recording-rules.md` rule 3.
2. On accept, write `<scenariosDir>/<flow-slug>.spec.ts` (kebab-case flow
   name) against `@playwright/test`'s own API (`page.goto`,
   `page.getByRole(...).click()`, `expect(...).toBeVisible()`, …) —
   translating the steps the MCP session took, not a transcript of MCP tool
   calls, which don't run outside that server. **Read
   `references/recording-rules.md` now and follow all six rules** — scoped
   `alert`/`status`, the hydration helper before any form action
   (`references/hydration-helper.md`), `@external`, three green runs, the
   `@<change-slug>` tag, the `// pages:` and `// pageFiles:` lines — plus its Suspense note: a
   doubled form is an app FAIL, never a `.first()`. A flow that sends an
   email (with `mailCatcherUrl` set) starts from section 4 of
   `${CLAUDE_PLUGIN_ROOT}/skills/init-harness/references/local-stack-profile.md`,
   tagged `@local-stack`.
3. **First scenario ever recorded in this project**: `permissions.deny`
   (written by `init-harness`) blocks every package manager's install
   command, on purpose, and this gate doesn't get an exception. If
   `@playwright/test` isn't already a devDependency, stop and ask the user
   to run `<pm> add -D @playwright/test` themselves, then continue once
   they confirm; likewise, if no `playwright.config.ts`/`.js` exists yet,
   write a minimal one with `testDir` pointing at `<scenariosDir>` — if
   one already exists, only check it covers that directory and tell the
   user if it doesn't, rather than rewriting a config they may have tuned.
4. Run `npx playwright test <the new file> --repeat-each=3` (once for an
   `@external` one) before calling the scenario recorded — rule 4. One red
   run and the file isn't kept: a file that doesn't pass protects nothing,
   it just looks like coverage. Never leave a red spec file behind.
5. Tell the user plainly what got recorded and what got declined this run —
   the report from step 1's per-flow answers, not a single aggregate line;
   what was actually written fills the `kind:"web-qa-flows"` log line below.

## Stop the server whenever this gate exits

```bash
node "${CLAUDE_PLUGIN_ROOT}/skills/opsx-apply-git/scripts/harness.mjs" server stop
```

On **every** way out, not only the good one: the fix loop settled, the
environment check failed, the agent broke off. It stops only the process
`server start` started. One left running takes the port the next step needs.

## Log this gate's run

After the fix loop settles (all-PASS, or an explicit human override), or right
after an environment failure stopped the gate. Two lines, or the third alone
when no pass applied:

```bash
node "${CLAUDE_PLUGIN_ROOT}/skills/opsx-apply-git/scripts/harness.mjs" log --change '<change-slug>' --gate web-qa --verdict <clean|confirmed> --duration-ms <ms> --tokens <subagent_tokens, both passes added up> --model <model> --confidence <high|low> --fix-iterations <n>
node "${CLAUDE_PLUGIN_ROOT}/skills/opsx-apply-git/scripts/harness.mjs" log-flows --change '<change-slug>' --recorded '[{"flow":"<name>","file":"<scenariosDir>/<flow-slug>.spec.ts"}]' --declined '["<name>"]'
node "${CLAUDE_PLUGIN_ROOT}/skills/opsx-apply-git/scripts/harness.mjs" log --change '<change-slug>' --gate web-qa --verdict skipped --skip-reason 'UI and API not touched'
```

What fills each value is in `references/log-fields.md`; read it now and follow
it.
