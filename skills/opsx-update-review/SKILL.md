---
name: opsx-update-review
description: Revises an existing OpenSpec change's planning artifacts and re-runs the relevant review gates to keep them coherent. Use when reworking a change's plan after review feedback or a scope shift.
effort: high
---

Revise an existing OpenSpec change and re-validate it.

## Steps

1. Identify the change (explicit name, or infer from conversation — confirm
   with the user which change if ambiguous, via `AskUserQuestion`).
   Then pick the branch to revise on:
   - its spec PR is still open → that `chore/spec-<change>` branch;
   - otherwise → the synced parent branch. A code PR of this change still
     open → ask the user to merge or close it first;
   - the change is archived → stop: propose a new one with
     `opsx-propose-review`.

   **Something already built is changing** (`tasks.md` has ticked boxes) →
   never untick or reword a done task in step 2. Add a new unchecked group,
   `## <next number>. Rework: <what>`: without it `opsx-apply-git` has
   nothing to implement.
2. Read `openspec/config.yaml` — its `context` and every `rules.*` bind the
   edited text too, and nothing else feeds them to you — and
   `${CLAUDE_PLUGIN_ROOT}/skills/opsx-propose-review/references/artifacts.md`
   for the format. Then apply the requested revision to the relevant
   artifact(s) (`proposal.md`/`design.md`/specs/`tasks.md`).
3. Re-run whichever gates the revision touches, in this order — same as
   `opsx-propose-review`'s own sequence:
   - Changed `design.md` → re-run **`architecture-review`** (Gate 1) first.
   - Changed any artifact → then re-run **`spec-clarify`** — the revision
     itself may have introduced a new fork, and a change that already
     resolved ambiguities once is not exempt from raising new ones on a
     later edit. Changed anything in `specs/` → check that it still fits the
     common description, and fix what the check names:
     `node "${CLAUDE_PLUGIN_ROOT}/skills/opsx-apply-git/scripts/changes.mjs" check --change <change>`.
     Only then **`spec-review`** (Gate 2), which will also
     re-classify any `tasks.md` groups that changed shape.
4. Do not silently skip re-classification just because the change already
   had marks from a previous pass — a revised group may have shifted from
   isolated to judgement-heavy or vice versa.
5. If the revision added, removed, or reworded any acceptance criterion,
   re-run **`test-plan`** for a fresh table. A plan built against the
   previous wording is worse than none: `code-review`'s Gate 5 trusts it as
   the coverage floor, so a stale row quietly certifies a criterion nobody
   tests. Leave the plan alone when the revision touched neither the
   criteria nor the requirement identifiers.

   The revision touches the interface and `designSystem.enabled` is on →
   re-run **`ui-plan`** too, mandatory as in `opsx-propose-review`'s step 9:
   no spec PR without a current `ui-plan.md`, and none while its
   `design-brief.md` starts with `Mockup: waiting`.
6. If the revision changed whether the change adds a new module or opens a
   new boundary crossing, recompute `openspec/changes/<change>/.scaffold`
   the same way `opsx-propose-review`'s step 2 does — same two observable
   questions, same manifest `scaffold.enabled` precondition. A marker
   computed against the previous plan sends a change that now needs a
   scaffold straight past the stage; nothing downstream recomputes it.
   Revision touched neither → leave the file alone.
7. Read `.scaffold`'s first line for the report, then put the revision in a
   spec PR: read `${CLAUDE_PLUGIN_ROOT}/skills/opsx-propose-review/references/spec-pr.md`
   and follow it. The reworked code follows in its own PR.
8. Report what changed, the gates re-run, whether the test plan was
   rebuilt, the spec PR, and the next skill, which doesn't wait for its merge —
   `.scaffold` was `yes` → `opsx-scaffold`, otherwise `opsx-apply-git` — or that the change needs
   another round.

## Called from `debug-loop`

`debug-loop`'s post-fix spec classification (see `skills/debug-loop/
SKILL.md`, "After a successful fix: three cases") applies step 2 above to
the relevant criterion — locate the artifact, edit it in place — and shows
the user the diff itself, but stops there. It never continues into steps
3-4: those re-run gates through fresh subagent dispatches, and a defect
classification already inline in the calling session must not grow the
number of agent runs a fix takes. The edited artifact still gets a real
gate pass — on this change's own next ordinary cycle, not as a side effect
of the fix.
