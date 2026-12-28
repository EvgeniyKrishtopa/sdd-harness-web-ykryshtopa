---
name: harness-review
description: Reviews the project's harness configuration (Gate 6) — CLAUDE.md, .claude/, .husky/, openspec/config.yaml — for stale claims and contradictions. Use before pushing the last run of a change that touched any of it, or whenever the harness setup changes.
---

Run **Gate 6** of this project's review pipeline: the only gate that looks at
the harness configuration and not at the application code.

## When

On the last run of a change, after `code-review`, and only when the change
touched the configuration: `opsx-apply-git` §4 step 3 checks that with a
script first. Called by the user → always.

It covers the **whole change**. The caller hands over the range that
`harness.mjs task-base` printed; earlier runs are already merged into the
parent, so a diff against the parent would miss a script the first run renamed.

## Action

Delegate to the `harness-reviewer` subagent (`Agent` tool), with `model` from
`models.harness` in `.claude/harness.json` (none → the agent's own; never block
on it). In the task:

- the range and the change's name, so it can look for what the change should
  have updated in the configuration and didn't;
- the scope: `CLAUDE.md`/`AGENTS.md`, `.claude/harness.json`,
  `.claude/settings.json`, `.claude/docs/**`, `.husky/**`,
  `openspec/config.yaml`; whether the manifest still matches reality (a script
  name, the coverage threshold, the package manager);
- `${CLAUDE_PLUGIN_ROOT}/.claude-plugin/plugin.json` for checklist item 6, the
  version comparison. No `.claude/harness.json` in the repo → the agent
  reports that this check couldn't run;
- this plugin's own repository under review → also
  `${CLAUDE_PLUGIN_ROOT}/skills/` and `${CLAUDE_PLUGIN_ROOT}/agents/`.

One check looks outside that scope on purpose: whether the repo has a
continuous-build file at all (item 10).

## The result

This gate doesn't follow the CONFIRMED/PLAUSIBLE pause rule: it suggests fixes.
Show every finding of either kind with its fix, and let the user choose.
Nothing is applied by itself.

- **Approved** → apply and commit on its own (`chore: harness review —
  <summary>`), staging exactly the files the fix touched.
- **Clean, or everything declined** → go on.

## Log this gate's run

```bash
node "${CLAUDE_PLUGIN_ROOT}/skills/opsx-apply-git/scripts/harness.mjs" log --change '<change-slug>' --gate harness-review --verdict <clean|plausible|confirmed> --duration-ms <ms> --tokens <subagent_tokens> --model <model> --confidence <high|low>
```

`--tokens` is the figure from the agent's `<usage>` block; it never arrived →
`null` with `--tokens-note` saying why, never `0`. A failed write never blocks
the gate. When the script in `opsx-apply-git` finds nothing to review, that
skill writes the `skipped` line itself.

## Baseline staleness — this plugin's own repo only

An eval baseline is a measurement of skill descriptions as they were on one
commit. Edit a description afterwards and the baseline keeps answering for
text that no longer exists — silently, since nothing re-runs on its own. This
gate already fires whenever the harness itself changed, which makes it the
one place that reliably notices. A plain `git` comparison, no model call:

```bash
if ls evals/baseline/*.meta >/dev/null 2>&1; then
  meta="$(ls -t evals/baseline/*.meta | head -n 1)"
  taken="$(sed -n 's/^commit:[[:space:]]*//p' "$meta")"
  moved="$(git log -1 --format=%H -- 'skills/*/SKILL.md' 'agents/*.md')"
  if [ -n "$taken" ] && [ -n "$moved" ] && [ "$taken" != "$moved" ] \
     && ! git merge-base --is-ancestor "$moved" "$taken" 2>/dev/null; then
    printf 'eval baseline %s was taken at %s, before the last edit to a skill or agent description (%s) — retake it before comparing anything against it.\n' \
      "$(basename "$meta")" "$taken" "$moved"
  fi
fi
```

Report it and move on. It blocks nothing, applies nowhere but this plugin's
own repository (no other repo has an `evals/`), and stays quiet when there is
no baseline yet.

## Stats digest

After the log line, print one line about how the whole harness is doing:

```bash
node "${CLAUDE_PLUGIN_ROOT}/skills/opsx-apply-git/scripts/harness.mjs" stats --digest
```

The full numbers, and what they can't tell: `references/harness-stats.md`.
