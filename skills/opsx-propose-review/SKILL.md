---
name: opsx-propose-review
description: Proposes a new OpenSpec change — writes proposal, specs, design and tasks, clears up ambiguities, runs the architecture and spec reviews and opens the spec PR. Use when starting a new feature or change proposal.
effort: high
---

Propose a new OpenSpec change and run it through Gates 1 and 2 before declaring
it ready to implement.

## Steps

0. **What is still open (0 tokens), before proposing anything.** No
   `openspec/` folder → step 1. Otherwise run
   `node "${CLAUDE_PLUGIN_ROOT}/skills/opsx-apply-git/scripts/changes.mjs" list`.
   It names the changes that aren't archived, with their ticked tasks, and the
   areas step 3 needs. It fails → show the error and stop. A spec still in
   review isn't in the working tree: an open `chore/spec-<change>` PR
   (`gh pr list`, unless `forge` is `"other"`) counts as an open change too.

   - **Finished ones**: every task is ticked. You are on that change's own
     branch → its code isn't in main yet: say so, name `opsx-apply-git`, which
     opens that PR, and ask whether to start from main anyway. On main → no
     question: archive it now, as "Archive a finished change" in
     `${CLAUDE_PLUGIN_ROOT}/skills/opsx-apply-git/references/finish-change.md`
     says, but leave the commit to step 10, which puts it in this change's spec
     PR. The new spec is then written against the up-to-date common description.
   - **Unfinished ones** → name them and ask via `AskUserQuestion`; none of the
     three is a hard block:
     1. **Continue the existing change** → stop here and name `opsx-apply-git`.
        Its `design-brief.md` starts with `Mockup: waiting` → name `ui-plan`
        with the finished mockup's link instead.
     2. **Pause it, with a reason** → on one line:
        `node "${CLAUDE_PLUGIN_ROOT}/skills/opsx-apply-git/scripts/progress.mjs" pause --change '<slug>' --reason '<one line>'`.
        It adds a line under `## Paused changes` in `PROGRESS.md`, never to the
        `Blocked:` line, which is about a task inside the active change.
        `opsx-apply-git` removes it when it resumes that change (§4 step 7 /
        §5 step 5). Then step 1.
     3. **Start the new one in parallel** → step 1. The point of the question
        is to make this a choice, not to forbid it.
   - **None** → step 1, without a word.
1. If `openspec/` doesn't exist yet in this repo, stop and tell the user to
   run `init-harness` first — it writes `openspec/config.yaml`, which step 3
   needs.
2. **Size assessment (deterministic, before any artifact exists).** Read the
   change as the user just described it and answer three purely observable
   questions — no judgement about how hard it sounds:
   - Does it touch more than one module?
   - Does it change the data schema — a table, column, migration, or any
     persisted shape?
   - Does it change a contract other code depends on — an API endpoint, an
     exported function signature, a shared type, a GraphQL/OpenAPI schema?
     (User-facing copy that nothing else calls is not a contract change — a
     button's label is not "the interface.")

   Any **yes** → **full route**: every step below runs as written. All three
   **no** → **short route**: step 4 (`spec-clarify`) is skipped.

   If `.claude/harness.json`'s `sizeRouting.enabled` is `false`, or the key
   is absent, skip this assessment and treat the change as full route — a
   project that hasn't opted in never gets guessed into the cheaper path.

   **Scaffold check — a separate block, not mixed with the route questions
   above: different output, different file.** First read `.claude/harness.json`'s
   `scaffold` key — before the two questions below, not after. Key missing,
   or `enabled` not `true` → scaffold `no`, skip the two questions entirely;
   a repo that hasn't opted into the stage has nothing to compute here. Only
   when `scaffold.enabled` is `true` do the two observable questions below
   apply:
   - Does the change create a new module — a folder that doesn't exist yet
     in the project, at the same level where existing modules live?
   - Does the change open a new boundary crossing — a new route handler, a
     new server-side endpoint, a new client to an external service?

   Any **yes** → scaffold `yes`. Both **no** → scaffold `no`. "The change is
   large" is not itself a reason for `yes` — a large change entirely inside
   existing modules still doesn't need a scaffold. No separate question to
   the human here; this is computed silently, the same way the route
   questions above are.
3. **Write the documents.** Read `references/artifacts.md` and follow it: it
   starts with `openspec/config.yaml`, whose `context` and `rules` reach the
   documents only if you read them, and gives the format of `proposal.md`,
   `specs/<area>/spec.md`, `design.md` and `tasks.md`, in that order. Never
   use an `openspec-propose` skill the project may still have.
   As soon as the change's folder exists, write step 2's route verdict as
   the first line of `openspec/changes/<change>/.route` (`short` or `full`),
   followed by a `# ` comment recording the three route answers for audit.
   Write the scaffold verdict the same way, at the same moment, into its own
   `openspec/changes/<change>/.scaffold` (`yes` or `no`, then a `# ` comment
   with the two scaffold answers) — a separate file because it drives a
   separate decision (step 10 below), not a variant of the route. A user can
   override a misjudged verdict later by editing either file's first line
   directly — both are a starting point, not a verdict.
   The order of the next steps matters: each one may still change what the
   later ones review, so nothing is reviewed twice.
4. **Clear up ambiguities** (skipped on the short route only). Invoke the
   **`spec-clarify`** skill against the whole change: it settles every
   ambiguous spot with the user. Nothing ambiguous → it passes silently.
5. **The interface plan.** Invoke the **`ui-plan`** skill, on both routes. With
   `designSystem.enabled` in `.claude/harness.json` and a change that touches
   the interface the step is mandatory: `ui-plan` runs `design-system` itself
   when `docs/design-system.md` is missing or stale, and
   `openspec/changes/<change>/ui-plan.md` must exist before step 6. It
   doesn't → stop, say what is missing. Disabled, or no user-facing surface →
   one line, and go on.

   With Claude Design as the project's mockup tool `ui-plan` writes a brief
   and ends the turn. That is a wait, not a failure: when the user sends the
   link, finish `ui-plan`, then go on. The mockup shows a screen or a state the
   documents don't have → add it to them now, before the reviews.
6. **Gate 1.** Invoke the **`architecture-review`** skill against `design.md`;
   it reads `.route` itself to decide how deep to go.
7. **Gate 2.** First check that the spec edits fit the common description:
   `node "${CLAUDE_PLUGIN_ROOT}/skills/opsx-apply-git/scripts/changes.mjs" check --change <change>`.
   It writes nothing. A refusal names the reason → fix this change's `specs/`
   and run it again; without this the mistake shows up only at archiving.
   Then invoke the **`spec-review`** skill against the whole change; it also
   classifies every group of `tasks.md`.

   Either gate raised a CONFIRMED finding → pause and let the user decide
   whether to revise. A revision that changes `design.md` goes through step 6
   again.
8. **The test plan.** Invoke the **`test-plan`** skill, on **both** routes: the
   route decides only where the table lands (`test-plan.md` on full, a
   `## Test Plan` section of `proposal.md` on short). It must run here:
   `code-review` checks the written tests against this table, and a plan
   written after the tests is a transcript. Skip it only if the change already
   carries one.
9. **New packages.** `proposal.md` has a `## New packages` table → print its
   install commands for the user, each as `! <command>`. The agent never runs
   them; the first run of `opsx-apply-git` waits until they are installed.
10. `specs/` was edited after step 7 → run its check again. Then read
    `openspec/changes/<change>/.scaffold`'s first line for the report,
    then **open the spec PR** — read `references/spec-pr.md` and follow it.
    The order matters: that file leaves the working tree with the branch.
11. On a clean pass (or PLAUSIBLE-only), report: change name, artifact
    summary, the route this change took (`short`/`full`), task-group
    classification table, where the test plan was written, whether
    `ui-plan.md` was written and from which mockup, the spec PR, and the next skill to run (it
    doesn't wait for that PR's merge) — `.scaffold` was `yes` → `opsx-scaffold`; `no` (or
    the file was missing) → `opsx-apply-git`.
