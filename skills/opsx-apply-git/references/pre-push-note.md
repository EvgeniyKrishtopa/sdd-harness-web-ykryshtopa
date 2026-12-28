# The pre-push result: integration tests and a failed audit — step 4

Referenced from `SKILL.md` §4 step 4.

`<skill folder>` below is the folder above the one you read this file from;
write its full path, without `..`.

The integration tests run inside `.husky/pre-push`, where this skill only
sees whether the push went through — not how those tests ended. The hook
can't write the log itself: the log under `.claude/harness-log/` is tracked, and a
line written after the commit would leave the working tree dirty. So the
hook leaves a note in `.claude/.last-pre-push.json` (ignored by git) on
every exit, and this step turns it into a log line
(`../../init-harness/references/git-hooks.md` step 4, relative to this
file).

## Around step 4's push

1. Right before `git push`:
   ```bash
   node "<skill folder>/scripts/harness.mjs" mark --name push-start
   ```
2. After it — whether it went through or not — read the note
   `.claude/.last-pre-push.json` and compare its `ts` with the `since=` number
   this prints:
   ```bash
   node "<skill folder>/scripts/harness.mjs" marked --name push-start
   ```
   No note, an unreadable one, or `ts` below `since` (an earlier push left it)
   → don't trust it. If, on top of that, `tests.integration` is set and
   `grep -qF -- "<tests.integration.script>" .husky/pre-push` finds
   nothing, the integration tests never run before a push at all: tell the
   human in one line, on every such run — `integration tests are set up in
   .claude/harness.json, but .husky/pre-push doesn't run them; ask
   init-harness to re-run anyway and add the pre-push block it offers`. The log
   line stays `no fresh hook result`.
3. Write one `gate:"integration"` line (below), whatever the push did. It
   goes into this run's log commit at step 6.2.

The push of the log itself (step 6.2) changes only the log, so the hook
lets it through untested and writes no note — never read the note there.

## The outcome

| Note | `verdict` | `skipReason` / `failureKind` |
| --- | --- | --- |
| no `tests.integration` block | `skipped` | `integration not configured` |
| none fresh (step 2) | `skipped` | `no fresh hook result` |
| `pass` | `clean` | — |
| `fail` | `confirmed` | `failureKind` `app` |
| `services-down` | `confirmed` | `failureKind` `environment` |
| `not-reached` | `skipped` | `earlier link failed` |

`services-down` is not `skipped`: the push stopped, nothing was let past.

When the push failed, tell the human why in one line — `services-down` →
"local services are not running — start them with: `<requires>`"; `fail` →
the integration tests failed (their output is in the push's own output);
otherwise the hook's own last line. Then stop the run, as on any failed
push: don't retry, don't go on to step 5, clock out (`SKILL.md` §4 step 7). The log line is already written
and goes out with this run's log commit once the push is repeated.

## The audit failed (0.12.0)

The audit is the hook's last link, reached only after every earlier link
passed. The plain hook leaves no note saying which link failed, so check
both facts, not the look of the output:

1. The push output shows the test run (and, with one, the integration run)
   passed.
2. The audit alone fails now: run the hook's own audit line, the
   `<audit command>` in `.husky/pre-push`, on its own. It exits `0` → the
   audit was not what stopped the push; treat it as any failed push.

Both hold → check whether this run touched its dependencies at all. Three
dots compare from where this branch left the parent, so the parent's own
later changes don't count as this run's:

```bash
git diff --name-only origin/<parent>...HEAD -- package.json '<lockfile from .claude/harness.json>'
```

(`origin/<parent>` doesn't exist → `<parent>`.)

- Prints nothing (neither file changed) → say in one line: `The vulnerability is
  not related to this run: package.json and <lockfile> are unchanged from
  <parent>.` Then offer the way out, and do none of it yourself:
  1. a fix branch off the main branch that updates the vulnerable package;
  2. its PR merged into the main branch;
  3. the main branch merged into this run's branch;
  4. the push repeated.

  `depsAudit` is `"script"` → name the other way too: an entry in
  `audit-allowlist.json` in the project's `scripts/` folder, with a reason and
  an end date. Adding it is the human's decision, never this skill's.
- Prints a file → this run changed its dependencies; the vulnerability may be
  its own. Report the audit's findings as a failed push, nothing more.

Either way, write one `gate:"audit"` line (`verdict` `confirmed`,
`failureKind` `unrelated` when it printed nothing, `app` when it printed a
file) with the command below, and stop the run
as on any failed push. A push that went through, or failed elsewhere,
writes no audit line.

## The line

```bash
node "<skill folder>/scripts/harness.mjs" log --change '<change-slug>' --group '<groups>' --gate integration --verdict clean --tokens 0 --duration-ms <the note's durationMs>
node "<skill folder>/scripts/harness.mjs" log --change '<change-slug>' --group '<groups>' --gate integration --verdict skipped --skip-reason '<reason>'
node "<skill folder>/scripts/harness.mjs" log --change '<change-slug>' --group '<groups>' --gate audit --verdict confirmed --tokens 0 --failure-kind unrelated
```
