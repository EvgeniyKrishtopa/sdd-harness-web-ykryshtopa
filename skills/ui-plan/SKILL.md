---
name: ui-plan
description: Builds a change's ui-plan.md — its screens, their states, the components to reuse and where the values come from. Off unless designSystem.enabled. Use for a change that touches the interface, before its reviews — "ui-plan for <change>", "plan the UI for <change>", "план интерфейса".
---

Build the screen-by-screen table the scaffold stage and `opsx-apply-git`
later read before writing any component code, so a reusable component gets
named up front instead of rewritten after `code-review`'s CR-02 catches a
duplicate.

## Trigger

By change name, once its documents are written and their ambiguities settled.
Called by `opsx-propose-review` (its step 5), before the reviews and the test
plan: a mockup that adds a state would send both of them round again. On its
own only for a change that has no plan yet.

## Action

1. Gate: read `designSystem` in `.claude/harness.json` first — manifest
   missing, key missing, or `enabled: false` → one line saying so, then stop.
2. Applicability: only a change that touches the interface — it adds or
   alters something a user sees or operates: a screen, a component, a state,
   a text. In doubt → it does. No user-facing surface (settings, data work,
   maintenance) → one line saying so, create nothing.
3. Read `docs/design-system.md`. With the change's spec PR still open it may
   be only there: `git show origin/<spec branch>:docs/design-system.md`.
   Missing in both → invoke the **`design-system`** skill now and go on once
   the document is written; never invent tokens, state names, or components.
   The user stopped it → stop here too: no plan, and say that the step stays
   open until the document exists or `designSystem.enabled` is off.
4. Pick each screen's components before writing anything: existing ones by
   the document's names, plus at most one new one per screen with a
   one-phrase reason. Every existing name must resolve to the file path
   `docs/design-system.md` gives it — one that doesn't → the document is
   stale (compare its recorded Commit line to the current one): say so,
   invoke `design-system` to refresh it, and pick again. Still unresolved
   after one refresh → stop before writing the table and name it.
5. Get the mockup's values, by the document's Source line:
   - **It starts with `Claude Design`** → read `references/claude-design.md`
     and follow it: a brief for the mockup, a stop until the user sends the
     finished mockup's link, then a comparison with the spec. A change that
     only edits texts needs no mockup: "described".
   - **Anything else** → per screen with a mockup link in the change's own
     materials and a connected Figma/Pencil server (`claude mcp list`): pull
     that link's node values silently. No link, or no connected server →
     proceed from the change's description, mark the value-source column
     accordingly — ask nothing, a connection question belongs to
     `design-system`, not here.
6. Write `openspec/changes/<change>/ui-plan.md`: one row per screen, four
   columns — screen, states (named from `docs/design-system.md`, never
   invented), the components step 4 picked, value source (the mockup node or
   artboard, or "described").
7. Cross-check against the proposal's acceptance criteria: every criterion
   with a human-visible outcome must land on at least one screen row. One
   missing → name it by requirement ID; don't skip it silently.
   One-directional — a screen may show more than the spec asks, that's fine.
   Report the table, the criteria it covers, and any gap found here.

## What this skill never does

Draw or edit mockups, edit `docs/design-system.md` itself (that's
`design-system`), or write component code (that's the scaffold stage and
`opsx-apply-git`). It has no review-gate number, but with `designSystem.enabled`
a change that touches the interface doesn't go on without its table.
