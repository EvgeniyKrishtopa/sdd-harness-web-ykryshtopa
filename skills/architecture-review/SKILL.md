---
name: architecture-review
description: Reviews an OpenSpec change's design.md (Gate 1) for boundary, coupling and duplication risks and missing sequence diagrams. Use right after the design is drafted, before any code. Code that already exists is reviewed by code-review, not here.
effort: high
---

Run **Gate 1** of this project's review pipeline: architecture review.

## Model

Before delegating, read `.claude/harness.json`'s `models.architecture` key
(written by `init-harness`) and pass it as the `model` parameter on the
`Agent` tool call, overriding `architecture-reviewer`'s own frontmatter
default for this run. If the manifest or the key is missing, fall back to
the agent's own default — a missing override never blocks the gate.

## Decisions

Before delegating, check for a decisions folder: `docs/adr/` first (an
existing project convention takes precedence, per `decision-template.md`'s
routing rule), then `docs/decisions/`. This is a 0-token directory check —
`test -d`, not a delegation. Pass whichever path exists to
`architecture-reviewer` as context, to read before its analysis; if neither
exists, say so plainly so it skips that step, rather than making it
discover the absence via a failed `Read`.

## Sequence diagrams

`design.md` is expected to carry a Mermaid `sequenceDiagram`, with a happy
path and its error branches, for every flow that crosses a system boundary
— browser↔server, server↔external service. A call between two modules on
the same side of a boundary doesn't need one; that would be internal detail,
not the thing this check exists to surface. This is a requirement on the
artifact, not a step this skill performs itself — `architecture-reviewer`
checks for it as part of its own checklist below.

## Route

Also read the target change's route: the first line of
`openspec/changes/<change>/.route` (written by `opsx-propose-review`'s size
assessment), `short` or `full`. If the file is missing — an older change, or
a repo that hasn't upgraded to this version — treat it as `full`; never
assume a change opted into the cheaper route it never asked for.

## When invoked against a design artifact (no diff yet)

1. Read the OpenSpec change's `design.md` (or equivalent proposal doc).
2. Delegate to the `architecture-reviewer` subagent (`Agent` tool, model per
   the note above), pointing it at the design artifact's path — it reviews
   the *proposed* architecture, not a diff, because none exists yet at this
   point in the workflow.
3. On a **full** route, think through the boundary/coupling implications
   step by step before handing a verdict to the user, rather than
   pattern-matching a snap judgment. On a **short** route, skip straight to the
   agent's own verdict — the checklist itself still runs in full; only this
   extra deliberation pass is size-gated.

## This gate never reviews a diff

Architecture-as-built — boundary violations, layer leaks, cycles and
duplicated domain rules in the code that actually got written — is reviewed
by `deep-reviewer`, from the `code-review` skill, on diffs its risk
prefilter flags. Gate 1 reviews the *proposed* architecture only.

That is deliberate: the two reads answer different questions at different
moments, and having one skill that could do either meant the diff mode was
never actually invoked by anything. If you want the code checked, run
`code-review` — do not point this gate at a diff.

## Handling the result

- **CONFIRMED finding** — show it to the user and ask whether to revise the
  design now or proceed anyway. Do not silently continue past an
  unresolved CONFIRMED finding.
- **Clean, or PLAUSIBLE-only** — continue the workflow (artifact-creation
  loop, or straight to the next gate).

Never invent your own architecture criteria here — all of the actual review
logic lives in `architecture-reviewer`; this skill only orchestrates when it
runs and what happens with its verdict.

## Log this gate's run

After the verdict, once the agent's `<usage>` block has arrived:

```bash
node "${CLAUDE_PLUGIN_ROOT}/skills/opsx-apply-git/scripts/harness.mjs" log --change '<change-slug>' --group '<short|full>' --gate architecture-review --verdict <clean|plausible|confirmed> --duration-ms <ms> --tokens <subagent_tokens> --model <model> --confidence <high|low>
```

`--group` carries the change's route, since this gate has no task group.
`<usage>` never arrived → `--tokens null` with `--tokens-note` saying why;
never `0`, never an estimate. A failed write never blocks the gate.
