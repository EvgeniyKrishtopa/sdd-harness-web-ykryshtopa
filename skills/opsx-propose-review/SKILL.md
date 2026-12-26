---
name: opsx-propose-review
description: Proposes a new OpenSpec change, generating all artifacts (proposal, design, specs, tasks) in one step, wrapped with the architecture-review and spec-review gates. Use when starting a new feature or change proposal.
effort: high
---

Propose a new OpenSpec change and run it through Gates 1-2 before declaring
it ready to implement.

## Steps

0. **Project-level WIP check (deterministic, 0 tokens), before proposing
   anything.** `opsx-apply-git` already enforces WIP=1 *within* a single run
   ("one run per invocation... do not start the next run in the same
   session"); nothing enforced it across separate `opsx-propose-review`
   invocations. Both failure modes this guards against — overreach (several
   changes started, none finished) and under-finish (code scattered
   everywhere, green nowhere) — happen at exactly this gap.

   First check whether `openspec/` exists at all (`test -d openspec/`, 0
   tokens, no command invoked) — if it doesn't, there's nothing to check
   yet; skip straight to step 1, which stops and tells the user to run
   `init-harness` first. Only once it exists, run
   `node "${CLAUDE_PLUGIN_ROOT}/skills/opsx-apply-git/scripts/changes.mjs" list`.
   Its `Changes:` are proposed but not yet archived; the areas below them are
   for step 3.
   A spec still in review is not in the working tree: an open
   `chore/spec-<change>` PR (`gh pr list`, unless `forge` is `"other"`)
   counts as one too:
   - **None found** → continue silently to step 1. Asking on every clean
     proposal would just be noise.
   - **The command itself errors** (not "no changes" — a real failure) →
     surface the error to the user and stop; don't guess which case it was.
   - **One or more found** → name the change(s) and ask via
     `AskUserQuestion`, offering three options — none of them a hard block:
     1. **Continue the existing change** — stop this flow here and point the
        user at `opsx-apply-git` for it instead. Its `design-brief.md`
        starts with `Mockup: waiting` → it has no spec PR yet: point them at
        `ui-plan` with the finished mockup's link.
     2. **Pause it explicitly, with a reason** — add a line for it under
        `PROGRESS.md`'s `## Paused changes` section with the script, never
        by hand (it creates the section if needed;
        `${CLAUDE_PLUGIN_ROOT}/skills/init-harness/references/progress-template.md`):
        `node "${CLAUDE_PLUGIN_ROOT}/skills/opsx-apply-git/scripts/progress.mjs" pause --change '<slug>' --reason '<one line>'`,
        on one line. That makes it visible to anyone reading the file. This
        is a *different* change than whatever `PROGRESS.md`'s own
        `Current change`/`Status` sections describe — never write it into
        the `Blocked:` line there, which is `opsx-apply-git`'s and scoped to
        a task-level `<!-- blocked: ... -->` marker (#U4) inside the
        *active* change, not a whole other change being set aside.
        `opsx-apply-git` removes this change's own line from
        `## Paused changes` the next time it resumes work on it (§4 step
        7 / §5 step 5) — this skill only ever appends. Then continue to
        step 1 for the new change.
     3. **Start the new one anyway, in parallel** — continue to step 1
        without pausing the existing change. A deliberate choice the user is
        allowed to make; the point of this check is to make it a choice, not
        to forbid it.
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
   **no** → **short route**: step 5 (`spec-clarify`) is skipped.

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
4. Once `design.md` exists, invoke the **`architecture-review`** skill
   (Gate 1) against it — it reads `.route` itself to decide how deep to go.
5. **Short route only skips this step.** Once every document is written,
   invoke the **`spec-clarify`** skill against the whole change —
   it sweeps for ambiguous wording and resolves every finding with the user
   (edit on the spot, or defer to `proposal.md`'s Open Questions with an
   owner and due date) before the change reaches the next step. A change
   with nothing ambiguous passes this silently.
6. Check that the spec edits fit the common description:
   `node "${CLAUDE_PLUGIN_ROOT}/skills/opsx-apply-git/scripts/changes.mjs" check --change <change>`.
   It writes nothing. A refusal names the reason → fix this change's
   `specs/` and run it again; without this the mistake shows up only at
   archiving, when the code is already merged. Then
   invoke the **`spec-review`** skill (Gate 2) against the whole change —
   this also classifies every `tasks.md` group as isolated/judgement-heavy;
   it too reads `.route` itself for depth.
7. If either gate raises a CONFIRMED finding, pause and let the user decide
   whether to revise before declaring the change ready.
8. Once the change is ready, invoke the **`test-plan`** skill against it —
   one row per acceptance criterion, naming the test(s) that will close it
   and the level. This runs on **both** routes: the route decides only where
   the table lands (`test-plan.md` on full, a `## Test Plan` section of
   `proposal.md` on short), never whether a plan exists. It must run here,
   not on demand: `code-review`'s Gate 5 checks written tests against this
   table, and a plan written after the tests exist is a transcript, not a
   plan. Skip it only if the change already carries one — re-running
   `test-plan` for a revised change is `opsx-update-review`'s job, not this
   skill's.
9. **Design system step.** Once the test plan is written, invoke the
   **`ui-plan`** skill against the change, on both routes. With
   `designSystem.enabled` in `.claude/harness.json` and a change that touches
   the interface the step is mandatory: `ui-plan` runs `design-system` itself
   when `docs/design-system.md` is missing or stale, and
   `openspec/changes/<change>/ui-plan.md` must exist before step 10. It
   doesn't → stop, say what is missing, open no spec PR. Disabled, or no
   user-facing surface → one line, and go on.

   With Claude Design as the project's mockup tool `ui-plan` writes a brief
   and ends the turn. That is a wait, not a failure: when the user sends the
   link, finish `ui-plan`, then go on to step 10.
10. `specs/` was edited after step 6 → run its check again. Then read
    `openspec/changes/<change>/.scaffold`'s first line for the report,
    then **open the spec PR** — read `references/spec-pr.md` and follow it.
    The order matters: that file leaves the working tree with the branch.
11. On a clean pass (or PLAUSIBLE-only), report: change name, artifact
    summary, the route this change took (`short`/`full`), task-group
    classification table, where the test plan was written, whether
    `ui-plan.md` was written and from which mockup, the spec PR, and the next skill to run (it
    doesn't wait for that PR's merge) — `.scaffold` was `yes` → `opsx-scaffold`; `no` (or
    the file was missing) → `opsx-apply-git`.
