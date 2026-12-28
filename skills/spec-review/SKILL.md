---
name: spec-review
description: Reviews a whole OpenSpec change (Gate 2) for consistency, testable requirements and traceability, and marks each task group isolated or judgement-heavy. Use once all its documents are written, before implementation.
---

Run **Gate 2** of this project's review pipeline: spec review.

## Trigger

The change is fully drafted: `proposal.md`, `design.md` and `tasks.md` exist
and are filled in, and every capability `proposal.md` lists has its
`specs/<area>/spec.md`. A proposal that lists none needs no `specs/`.

## Action

1. Read `.claude/harness.json`'s `models.spec` key (written by
   `init-harness`) and pass it as the `model` parameter when delegating to
   the `spec-reviewer` subagent (`Agent` tool) for the whole change —
   overriding the agent's own frontmatter default for this run. If the
   manifest or the key is missing, fall back to the agent's own default;
   never block the gate on a missing override. Also read the manifest's
   `disabledRules` array and pass it along as context — an empty array or
   missing key means nothing is disabled; never invent a value. Also read
   the change's route — the first line of
   `openspec/changes/<change>/.route` (written by `opsx-propose-review`'s
   size assessment), `short` or `full`; if the file is missing, treat it as
   `full` — never assume a change opted into the cheaper route it never
   asked for.
2. Beyond surfacing gaps, this is also where **task-group classification**
   happens: the reviewer proposes `isolated` or `judgement-heavy` for each
   `## N.` heading in `tasks.md`, with a reason, and **you write it**: a
   trailing `<!-- isolated -->` or `<!-- judgement-heavy -->` on the heading,
   nothing else on the line changed. It is independent of findings, so record
   it on a clean review too: `opsx-apply-git` reads it to decide how far it
   may go alone, and treats an unmarked group as `judgement-heavy`.
3. On a **full** route, think through the call per group explicitly before
   writing it; the reviewer's proposal is a start, not a verdict. On a
   **short** route, take the proposal as it is. The checklist below runs in
   full on both.
4. Traceability is ID-based, not a general impression: `spec-reviewer`'s
   checklist item 1 collects every `FR-`/`NFR-` identifier `proposal.md`
   defines and checks `tasks.md` for both directions — every identifier
   named by a task, every task naming an identifier. A change whose
   `proposal.md` carries no identifiers is reported as **"traceability
   unavailable"**, never as passing; see `${CLAUDE_PLUGIN_ROOT}/agents/spec-reviewer.md`.
5. **Readiness checklist — assemble and print always, clean run or not.**
   Six conditions, each named individually when unmet — never a generic
   "not ready":
   1. **Every required document is written** — re-confirm the Trigger's own
      condition directly against the files; name whichever one is missing or
      still holds a placeholder.
   2. **Every `FR-`/`NFR-` identifier is traced** — reuse step 4's own
      result: pass, name the orphan identifier or task, or
      **"traceability unavailable"** under the same rule as step 4.
   3. **Every `tasks.md` group is classified** — reuse step 2's own
      classification; name any `## N.` heading still missing its
      `<!-- isolated -->`/`<!-- judgement-heavy -->` marker.
   4. **No open question is missing an owner or a due date** — read
      `proposal.md`'s `## Open Questions` section, if it has one, and check
      every entry `spec-clarify` writes (`- <file>:<line> — <finding> —
      owner: <owner>, due: <date>`) actually carries both fields; name any
      that doesn't. **Not applicable** if the repo has no `CONTEXT.md` at
      its root — this project hasn't been upgraded to the version that adds
      `spec-clarify`, so it can't have produced entries in this shape.
   5. **No domain term the change uses contradicts the glossary** — reuse
      `spec-reviewer`'s SR-05 result: pass, name the contradicting term, or
      **not applicable** under the same `CONTEXT.md`-absence rule as
      condition 4. This is narrower than "every term is defined" — SR-05
      only flags a term used against a meaning `CONTEXT.md` already states,
      not one missing from the glossary entirely; that's outside its scope
      today.

   6. **Every new package is on the list** — the reviewer's SR-06 result: a
      library `design.md` or `tasks.md` counts on, missing from both
      `package.json` and `proposal.md`'s `## New packages`, would stop an
      autonomous run halfway.

   An unmet condition (never one marked N/A) is handled exactly like a
   CONFIRMED finding below — name it, and don't declare the change ready
   until the user has seen it. Log each one, saying which condition and what
   is missing:
   ```bash
   node "${CLAUDE_PLUGIN_ROOT}/skills/opsx-apply-git/scripts/harness.mjs" log-finding --change '<change-slug>' --gate spec-review --finding '<condition and what is missing>' --outcome <fixed|deferred|rejected>
   ```
   `fixed`: the document was corrected on the spot; `deferred`: condition 4
   only, logged under Open Questions with an owner and a date; `rejected`: the
   user chose to go on anyway.

`tasks.md` carries a third, unrelated marker this skill never writes:
`<!-- blocked: <reason> -->`, on an individual task's own checkbox line
rather than a group's `##` heading. `opsx-apply-git` writes that one, at the
moment a run stops without resolving the task — it has nothing to do with
this skill's isolated/judgement-heavy classification, which is decided
before implementation ever starts. Don't conflate the two when reading
`tasks.md` back.

## Handling the result

- **CONFIRMED finding, or an unmet readiness condition (the checklist
  above)** — show it to the user and ask whether to revise the relevant
  artifact(s) before
  declaring the change ready for implementation. Log this run's `verdict`
  as `"confirmed"` even when `spec-reviewer` itself came back clean — an
  unmet readiness condition must not slip through silently just because
  nothing else was wrong — and log each unmet condition itself per the
  `kind: "finding"` instructions in the checklist above.
- **Clean, or PLAUSIBLE-only, and every readiness condition met or N/A** —
  declare the change ready for implementation. The classification is still
  recorded either way.

## Log this gate's run

After the verdict, once the agent's `<usage>` block has arrived:

```bash
node "${CLAUDE_PLUGIN_ROOT}/skills/opsx-apply-git/scripts/harness.mjs" log --change '<change-slug>' --group '<short|full>' --gate spec-review --verdict <clean|plausible|confirmed> --duration-ms <ms> --tokens <subagent_tokens> --model <model> --confidence <high|low>
```

`--group` carries the change's route, since this gate has no task group.
`confirmed` also covers an unmet readiness condition. `<usage>` never arrived →
`--tokens null` with `--tokens-note` saying why; never `0`, never an estimate.
A failed write never blocks the gate.
