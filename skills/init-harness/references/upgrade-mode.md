# Upgrade mode, and the file inventory this skill owns

Read this when Step 0 lands on branch 3 (UPGRADE MODE), and whenever you
need the inventory of files this skill writes into a target repository.

Gate 6 (`harness-review`) reads the inventory too, when it checks for drift.

## The file inventory this skill owns

Upgrade mode walks this list. Every future release that teaches this skill
to write a new file into the target repo **must add it here in the same
commit** — a file that exists only in the first-time path reaches new
repositories and no one else, which is the whole failure this inventory
exists to prevent.

| Path | Written by | Merge rule |
| --- | --- | --- |
| `openspec/config.yaml` | Step 2b | create if absent; otherwise add missing `context`/`rules` keys **and any individual rule missing from a `rules.*` key that already exists** — a repo configured by an earlier version has `rules.proposal`, so "the key is there" is not "the rules are there" (0.5.0's Given/When/Then acceptance-criterion rule reaches configured repos only this way); never touch `schema`, never replace existing content without asking |
| `.husky/pre-commit`, `.husky/pre-push` | Step 3 | append missing checks, never clobber. `.husky/pre-push` (0.11.0, 0.12.0): see "The 0.11.0 pre-push" and "The 0.12.0 log-only check" below |
| `.husky/secret-scan.sh` | Step 3 | the plugin's file, copied (0.18.0): differs from the plugin's copy → replace it, saying so in the report |
| `scripts/deps-audit.mjs`, `scripts/audit-allowlist.json` (`references/deps-audit.md`) | Step 3, on a "yes" only (0.12.0) | copied only when `depsAudit` is `"script"`; an existing allowlist is never touched — its entries are the project's decisions. An existing script that differs from the reference (0.13.1 fixed one that let a high advisory without a GHSA id through) → show the diff and replace it on the user's yes. See "The 0.12.0 audit script" below |
| `.gitignore` (`.claude/.last-pre-push.json`) | Step 3 | append the line if missing, only when `.husky/pre-push` writes the note (0.11.0) |
| `.claude/docs/git-conventions.md` | Step 5 | create if absent; diff and ask if it differs |
| `.claude/docs/review-gates.md` | Step 5 | create if absent; diff and ask if it differs |
| `.claude/docs/laziness-ladder.md` | Step 5 | create if absent; diff and ask if it differs |
| `.claude/settings.json` (`permissions` only) | Step 6 | merge and de-duplicate `allow`, `ask` and `deny` entries, with the placeholders filled from the manifest. Old entries are removed only as "The 0.13.1 permissions", "The 0.16.0 end of the OpenSpec package" and "The 0.18.0 permissions and pre-commit" below say, each time as a diff the user confirms |
| `.claude/settings.local.json` (`permissions.allow` only) | Step 6 | the rules for this plugin's own scripts (0.18.0), **replaced on every upgrade**: the plugin's folder changes with its version. Also written when the repository is already up to date but this machine's file lacks them |
| `.gitignore` (`.claude/settings.local.json`) | Step 6 | append the line if missing (0.18.0) |
| `.claudeignore` | Step 7 | append missing lines |
| `playwright.config.*` | Step 1b, on a "yes" only | created only when absent and the user accepts it (`references/test-layers.md`); an existing one is never edited — its gaps are listed in the report |
| `package.json` `test:integration` script, `vitest.integration.config.ts` with `tests/integration/global-setup.ts` (`references/local-stack-profile.md`; or a second Jest config), the main test config's exclude | Step 1b, on a "yes" only | created only when the project has a local service, no integration script, and the user accepts (`references/test-layers.md`); the main config's change is shown as a diff first |
| `scripts/qa-preflight.mjs` and the `package.json` `qa:preflight` script (`references/local-stack-profile.md` section 3) | Step 1b, on a "yes" only | drafted with probes that name variables, never values, and written only on a second "yes", when `tests.e2e` has no `preflight` yet; an existing file is never overwritten (`references/test-layers.md`) |
| *(none — printed, never written)* CI job template | Step 10, on a "yes" only | printed into the report; no file is written, in `.github/workflows/` or anywhere else |
| *(none — printed, never written)* scheduled audit job template (`references/deps-audit.md`) | Step 10, on a "yes" only (0.12.0) | printed into the report; no file is written, in `.github/workflows/` or anywhere else |
| `.claude/harness.json` | Steps 8, 8b | merge keys (`disabledRules`, `models.clarify`, `models.deep`, and `sizeRouting`, all added 0.5.0; `forge`, added 0.6.0; `scaffold`, added 0.7.0; `makerChecker` with `models.testAuthor`, added 0.9.0; `designSystem`, added 0.10.0, always merged in as `{"enabled": false}` regardless of what else the upgrade found — see Step 8; `depsAudit`, added 0.12.0 — written only from the user's answer; `apiUrl`, added 0.17.0 — asked about once, only when a server framework sits next to the interface (`references/stack-detection.md`) and the key is absent; the optional `tests` block, added 0.11.0 — a `tests.integration` without `envCommand`/`mailCatcherUrl` gets them offered in the same one question as a first install, never written unasked); `models.*` full names become short names (0.12.0, see "The 0.12.0 model names" below); never drop keys already there, with two exceptions: the two keys `tests` replaced are moved into it and removed (see "Moving the pre-0.11.0 test keys" below), and `openspec` is removed (0.16.0, see "The 0.16.0 end of the OpenSpec package" below). `tests.integration` is not merged in blindly: look for the script the same way a first install does (`references/stack-detection.md`), and when the project has none, write no key — an upgrade must not invent one |
| `CLAUDE.md` / `AGENTS.md` pointer block | Step 9 | append missing lines only, inside the existing `## Harness (...)` block. The two-line Shell bullet (0.10.2) is skipped when the file already says the same thing in the user's own words anywhere: a `## Shell` section or any line telling the agent not to prefix commands with `cd` into the repo counts. Two versions of one rule are a maintenance problem, and the user's version is the one they chose |
| `CONTEXT.md` | Step 5 | create if absent, starting empty (heading only, no entries); never diffed or touched afterwards |
| `PROGRESS.md` | Step 5 | create if absent; afterwards only `opsx-apply-git` regenerates it at run boundaries, through `scripts/progress.mjs`, never freeform-edited. Local since 0.12.0: if the main branch tracks it, take it out of git there first and merge that into the current branch (see "Taking PROGRESS.md out of git on main" below); the file stays on disk |
| `.gitignore` (`PROGRESS.md`) | Step 5 | append the line if missing (0.12.0) |
| `.gitignore` (`.playwright-mcp/`) | Step 5 | append the line if missing (0.12.0) |
| `.gitattributes` (`PROGRESS.md merge=union`, `.claude/harness-log.jsonl merge=union`) | Step 5 | no longer written (0.12.0): **remove** each of these two lines if present, and nothing else — the file itself stays, even if that leaves it empty. The old `.claude/harness-log.jsonl` itself is never moved or deleted — `harness-stats` still reads it |
| `docs/decisions/NNNN-*.md` | `opsx-apply-git` §3 Case A or B, or `record-decision`, on demand | one new file per decision; never edited after acceptance — superseded by a new file instead (0.5.0: Case A and `record-decision` both added as writers alongside Case B) |
| `docs/deferred.md` | `opsx-apply-git` §3 and §5, on demand | never created here, on first install or on upgrade: `opsx-apply-git` creates it the first time a group leaves something blocked, skipped or obsolete, so a project with nothing deferred has no empty file. Upgrade only appends the pointer bullet (0.10.5) |
| *(none — reads only, writes nothing)* linter ruleset check | Step 8b | recommendation, not a merge target: compares the project's linter config against `references/linter-ruleset.md`, reported every upgrade run, never installs or edits config (0.6.0) |

## Moving the pre-0.11.0 test keys

0.11.0 moved two keys into the `tests` block
(`references/manifest-schema.md`). One value in two places is two sources
of truth, so an upgrade moves each one and deletes the old key:

1. `scripts.testIntegration` present → write its value to
   `tests.integration.script`, then remove `scripts.testIntegration`.
2. `webQaScenariosDir` present → write its value to `tests.e2e.dir`, write
   `"replayBeforePush": false` next to it, then remove `webQaScenariosDir`.
   The `false` is required: the block existing would otherwise turn the
   replay before push on by default, and turning it on is the user's
   decision, not the upgrade's. Write no other `tests.e2e` field.
3. `tests` already holds a value for the same field and it differs from the
   old key → show both and ask which one to keep. Never pick one, and never
   delete the old key before the user answers.
4. Report one line per key moved, e.g. `webQaScenariosDir →
   tests.e2e.dir (tests/web-qa-scenarios)`. Moving `webQaScenariosDir` adds
   one more line: `e2e replay before push is off; to turn it on, set
   tests.e2e.replayBeforePush: true`.

A manifest with neither old key gets nothing from this section.

## The 0.11.0 pre-push

0.11.0 changed `.husky/pre-push` from one chain into two parts
(`references/git-hooks.md` step 4): a block that lets a log-only push
through untested, and — with an integration script — a short script that
checks the services and leaves the note `opsx-apply-git` logs from.

1. The hook is exactly a chain this skill wrote before — `<pm>
   test:coverage && <audit>`, or with `<pm> <integration script> &&` in the
   middle, nothing else but blank lines and comments → show the new hook as
   a diff and replace it on the user's yes.
2. Anything else (a human edited it) → don't guess where the new parts go.
   Print both blocks, filled in, and ask the user to merge them by hand;
   one report line says so.

## The 0.12.0 log-only check

0.12.0 moved the harness log into one file per branch, so the first block
of `.husky/pre-push` (`references/git-hooks.md` step 4) matches a new
pattern. Find the line that still names the old file only:

```sh
grep -n "grep -vxF .claude/harness-log.jsonl" .husky/pre-push
```

1. Found, and the block around it is the one this skill wrote → show the
   one-line change as a diff (`grep -vxF .claude/harness-log.jsonl` →
   `grep -vxE '\.claude/harness-log(\.jsonl|/[^/]+\.jsonl)'`, and the
   comment line above the loop) and apply it on the user's yes.
2. Not found and no `only_log` block at all → the hook predates 0.11.0;
   "The 0.11.0 pre-push" above already brings in the new block.
3. Anything else → print the new block and ask the user to merge it by
   hand; one report line says so.

Skipping this costs time, not safety: the old pattern doesn't recognise a
push of the new log files as log-only, so that push runs every test.

## The 0.12.0 audit script

`.claude/harness.json` has no `depsAudit` → ask `references/deps-audit.md`'s
question once and record the answer, whichever it is.

1. `"plain"` → nothing else changes.
2. `"script"` → copy the two files as that reference says. Then find the
   plain audit command in `.husky/pre-push`: found exactly once → show the
   one-line change to the script call as a diff and apply it on the user's
   yes. Not found, or found more than once → print the script call and ask
   the user to put it in by hand; one report line says so.

Ask the regular-audit question from the same reference in the same run,
whatever the answer above: the printed job works with either hook.

## The 0.12.0 model names

Before 0.12.0, `models.*` held full names (`claude-sonnet-<version>`), which the
`Agent` tool's `model` parameter doesn't accept. Check every `models.*`
value against `references/manifest-schema.md`'s `models` entry:

1. A short name (`sonnet`, `opus`, `haiku`, `fable`) → keep it.
2. A full name (`claude-<family>-…`, that entry's rule — any version or
   date) → replace it with its family's short name; one report line lists
   each key changed, `old → new`.
3. Anything else → stop the upgrade with `models.<key> is "<value>": use
   sonnet, opus, haiku or fable`, before writing anything, and leave
   `harnessVersion` as it is. Guessing a family from an unknown name could
   send a review to a model the user never chose.

## The 0.13.1 permissions

Until 0.13.1 the plugin's git hooks answered "allow" to an ordinary commit,
merge or push, which approved the whole command line, whatever was chained
after it. They no longer approve anything, so `permissions.allow` has to
cover these commands itself. Merge the template's new entries as usual, then
show the removal of these old ones as a diff and apply it on the user's yes:

- `Bash(npx openspec:*)`: may download somebody else's package named
  `openspec`, whatever the answer about the package below;
- `Bash(curl -s http://localhost:*)`: lets anything follow the address,
  another host and a file to send included; replaced by one exact address;
- `Bash(pkill -f:*)`: used by nothing here.

`Bash(git commit -m *)` may stay: `Bash(git commit:*)` covers it. An entry
the user wrote themselves in another spelling is theirs: leave it.

## The 0.16.0 end of the OpenSpec package

Before 0.16.0 this harness installed `@fission-ai/openspec` and its skills.
Now the plugin writes a change's documents and archives it by itself. The
folder `openspec/` stays, and the changes in it, finished or not, need no
conversion. Run this section when `harnessVersion` is absent or below 0.16.0.

1. Remove the `openspec` key from `.claude/harness.json`, no question:
   nothing reads it any more. It is written at Step 8 with the rest.
2. Look for what OpenSpec left in the project:

   ```bash
   grep -ls '^  author: openspec' .claude/skills/openspec*/SKILL.md .agents/skills/openspec*/SKILL.md
   ls -d .claude/commands/opsx .agents/skills/.openspec-target 2>/dev/null
   grep -n '"@fission-ai/openspec"' package.json
   grep -rnsE '(^|[^/@[:alnum:]_-])openspec +[a-z]' package.json .husky .github/workflows .gitlab-ci.yml
   ```

   Nothing found → go on, say nothing. A line from the last command means the
   project calls OpenSpec itself: name the place and recommend keeping it.
3. Name what was found and ask once (`AskUserQuestion`): **remove it**
   (recommended) or **keep it**. Say when to keep it: the project uses
   OpenSpec without this plugin, or someone on the team hasn't updated the
   plugin yet, because its older versions need the package.
4. **Remove** →
   - the folders and links from the first two commands, by exact path:
     `git rm -r -q -- <path> …`. Every other skill in those folders is
     somebody else's. A path git doesn't track can't be restored, so don't
     delete it: print `! rm -r <path>` for the user;
   - `Bash(npx --no-install openspec:*)` and `Bash(openspec:*)` from
     `permissions.allow`, in the same diff as Step 6's other changes;
   - the package: print the line for the user,
     `! npm uninstall @fission-ai/openspec` / `! yarn remove …` /
     `! pnpm remove …`. Don't wait for it: nothing depends on it. The report
     says whether it is still there.
5. **Keep** → a normal answer; the upgrade goes on and `harnessVersion` is
   written as usual. Add one report line: OpenSpec's own `openspec-propose`
   skill may answer instead of `opsx-propose-review`, so call that one by
   name.

Whatever the answer, don't touch `openspec/`, `skillsScope` in its
`config.yaml`, or `~/.config/openspec/`, which other projects share.

## The 0.18.0 permissions and pre-commit

Merge the template's new `allow`, `ask` and `deny` entries as usual, then show
the removal of these old `allow` entries as one diff and apply it on the
user's yes. An entry the user wrote in another spelling is theirs: leave it.

- `Bash(git checkout *)`, `Bash(git branch:*)`: they also throw work away and
  delete branches. `Bash(git switch:*)` covers moving between branches.
- `Bash(kill:*)`, `Bash(sleep:*)` and `Bash(curl -s <devServerUrl>)`: the
  plugin's script now starts, polls and stops the development server.
- `Bash(cd:*)`, `Bash(echo:*)`, `Bash(which:*)`, `Bash(mkdir:*)`,
  `Bash(git status:*)`, `Bash(git diff:*)`, `Bash(git log:*)`,
  `Bash(git rev-parse:*)`, `Bash(git ls-remote:*)`: Claude Code runs the
  reading ones without a rule, and `Bash(mkdir -p *)` replaces the other.
- `Edit(./.claude/docs/**)`, `Edit(./.claude/harness.json)`: never had an
  effect.
- `Bash(node "/*/…/<script>.mjs" *)`: matched a file of that name in any
  folder. The exact rules go to `.claude/settings.local.json`.

`.husky/pre-commit` (`references/git-hooks.md` step 2) gained the secret scan
and skips a commit of the harness log alone:

1. The hook is exactly the chain this skill wrote before (`<pm> typecheck &&
   <pm> lint && npx lint-staged`, or without the first link) → show the new
   hook as a diff and replace it on the user's yes.
2. Anything else → print the new block and ask the user to merge it by hand;
   one report line says so.

`scripts/deps-audit.mjs` listed in the coverage report → offer the line from
`references/deps-audit.md`, "Script chosen", step 1.

## How upgrade mode runs

Run only the steps that create or extend files, and only for what is
actually missing. Concretely:

- **Check the model names first, before any write.** Run "The 0.12.0
  model names" above on `.claude/harness.json` before Step 1b, Step 3 or
  anything else that touches a file. Step 8 writes the manifest late, after
  the hooks (Step 3) and the docs (Step 5); a check left to Step 8 stopped
  the upgrade with those already rewritten. An unknown name stops here,
  with the same message: no file changed, `harnessVersion` as it was. The
  conversion of a full name is only decided here — it is written at Step 8
  with the rest of the manifest.
- **Then take `PROGRESS.md` out of git on the main branch**, before any
  other write — it switches branches, which needs a clean tree. See
  "Taking PROGRESS.md out of git on main" below.
- **Skip every question the manifest already answers.** The coverage
  threshold (Step 4), the detected framework, package manager, test runner,
  build dir, lockfile, and script names (Step 1) are all in
  `.claude/harness.json` already — read them from there. Only detect, or
  ask, what the manifest doesn't have (a key added by a newer version, or
  one a user removed).
- **Take the OpenSpec package out** (0.16.0): see "The 0.16.0 end of the
  OpenSpec package" above. An OpenSpec 1.x project needs no move to 2.x first.
- **The human runs every install.** An already configured repository denies
  `npm install`, `pnpm add`, `yarn add` and the rest, and `deny` can't be
  lifted for one command. Print the exact line for them to type,
  `! <pm> add -D <package>@<range>` (`!` runs it in this session), and wait;
  then check the version yourself. No install → say in the report which step
  waits for it, and leave `harnessVersion` as it was. Never look for a
  spelling the deny list misses.
- **Spec and code in separate PRs** (0.13.0): add the template's section
  of that name to `.claude/docs/git-conventions.md` if it is missing. The
  section says "Code is written only after it merges" (before 0.13.2) →
  replace it with the template's, showing the diff first.
- **Where an agent commits** (0.13.1): the template now lists every point in
  its own section. Replace the older sentence ("explicitly overrides the
  general …") with that section, showing the diff first.
- **Starting a new change** (0.16.0): "Project-level WIP=1" in
  `.claude/docs/git-conventions.md` names `openspec propose` → replace it with
  `opsx-propose-review`, showing the diff first.
- **The environment check** (0.13.1): a `scripts/qa-preflight.mjs` with
  `import { loadEnvConfig } from '@next/env'` never ran, that import fails.
  Show the two new lines from `local-stack-profile.md` section 3 and replace
  them on the user's yes.
- **Branches without a question** (0.13.2): add the template's paragraph
  that starts "The agent creates these branches" to the "Branch naming"
  section of `.claude/docs/git-conventions.md` if it is missing.
- **One run, one branch, one PR** (0.18.0): `.claude/docs/git-conventions.md`
  still says "One group = one branch = one", or has the archive move "after
  the run's PR has merged" among its commit points → show the template's
  "Branch naming", "Commit messages", "OpenSpec task granularity" and "Where an
  agent commits without being asked" as one diff and replace them on the
  user's yes. The same for `.claude/docs/review-gates.md`
  when it says "PLAUSIBLE-only or clean reviews never pause anything".
- **Small tasks** (0.19.0): `.claude/docs/git-conventions.md` says "chore run"
  → show the template's "Where an agent commits without being asked" and "Small
  tasks outside OpenSpec" as one diff and replace them on the user's yes.
  `.claude/docs/review-gates.md` has no "Quick changes" section → add the
  template's.
- **Page files** (0.20.0): "Page files" in `references/test-layers.md`, for a
  project that isn't Next.js and has recorded scenarios.
- **Walk the inventory above** and apply each row's merge rule: create what
  is absent, append what is missing from what exists, and never overwrite a
  file the user may have edited without showing them the diff first. This is
  the rule this skill already follows everywhere; upgrade mode adds no new
  license to overwrite.
- **Verify the toolchain** — Step 3's checks and Step 8b run in upgrade mode
  too. A script the
  project renamed since the repo was set up is exactly the kind of drift an
  upgrade should surface.
- **Then write `harnessVersion`** (Step 8b writes it, not Step 8), and only
  then, gated on exactly what Step 8b itself gates on: the three toolchain
  checks passing, and on the run not having
  stopped earlier. If it did stop, leave `harnessVersion` at its old value —
  a version number claiming an upgrade that didn't finish is worse than no
  version number, since the next run would skip via branch 2 above instead
  of re-attempting it. A user **declining a single file's template diff**
  (Step 5) is a different, narrower kind of outcome: only that one file is
  left as-is, the run continues, and it does not by itself withhold
  `harnessVersion` — the repo choosing to keep a customized doc over the
  newest template text is still fully configured for this plugin version.
- **Report what changed** (Step 10): the version transition
  (`<old or "unversioned"> → <new>`), each file created, each file appended
  to, and each file left alone. "Already up to date" is a real and common
  outcome — say it plainly rather than implying work happened. When this
  run took the fallback of "Taking PROGRESS.md out of git on main", add
  exactly one line: "Until this commit is in main, switching to a branch
  where PROGRESS.md is still in git will replace your file, and switching
  back will delete it." Main done, or nothing to do → no such line.

## Taking PROGRESS.md out of git on main (0.12.0)

`PROGRESS.md` is local since 0.12.0. Untracked on one branch only, it is
lost on a branch switch: git treats an ignored file as disposable, so a
checkout of a branch that still tracks it overwrites the local copy, and
switching back deletes it. So the upgrade takes it out of git on the main
branch itself, at once, and brings that into the current branch.

Run this only when the main branch tracks the file
(`git ls-tree --name-only <main> -- PROGRESS.md` prints it). `<main>` is
`git symbolic-ref --short refs/remotes/origin/HEAD` without `origin/`; no
`origin` → `main`, else `master` if `git rev-parse --verify -q master`
finds it — the same default `../../../hooks/git-guard.sh` uses. Before
anything else, check that nothing but `PROGRESS.md` is uncommitted:
`git status --porcelain --untracked-files=no` lists no other file. Another
file listed → skip this section, say why in the report, and take the
fallback below.

**Undo**, whenever a step below says so: on the main branch with this
section's changes staged, `git restore --staged .gitignore PROGRESS.md`
and `git checkout -- .gitignore`; then `git switch <current branch>` if
not on it; `cp "$keep" PROGRESS.md`,
`rm "$keep"`; take the fallback below, and name the
failed step in the report. Without the unstaging, the checkout back fails
whenever the two branches' `PROGRESS.md` differ.

1. Keep a copy: `cp PROGRESS.md "$keep"`, where `$keep` is
   `$(git rev-parse --absolute-git-dir)/PROGRESS.md.upgrade` (in a worktree
   `.git` is a file, not a folder). Write the full path out in every later
   command: a variable doesn't survive to the next call. Note the current
   branch. If `PROGRESS.md` has uncommitted changes,
   `git checkout -- PROGRESS.md` (the copy holds them).
2. `git switch <main>`, `git pull --ff-only origin <main>` (no `origin` →
   skip the pull). Either fails (an untracked file in the way, a local
   main that diverged from `origin`) → Undo.
3. On the main branch: `git rm --cached PROGRESS.md`, append `PROGRESS.md`
   to `.gitignore` if no line ignores it, `git add .gitignore`, and commit
   only these two: `chore: keep PROGRESS.md out of git`. The commit hook
   asks the user to confirm a commit on the main branch — that answer is
   the consent; a "no" → Undo.
4. `git push origin <main>` (no `origin` → skip). Rejected (a protected
   branch) → push the same commit to a branch and open a PR instead:
   `git push origin <main>:chore/progress-out-of-git`, then
   `gh pr create --base <main> --head chore/progress-out-of-git` (forge
   `"other"` → print the branch to open it by hand). Say so in the report.
5. Back to the current branch (skip when it is the main branch):
   `git switch <current branch>`, then `git merge <main> --no-edit`. A
   conflict on `PROGRESS.md` alone (the branch changed it, main deleted
   it) → `git rm --cached PROGRESS.md`, `git commit --no-edit`. Any other
   conflict → `git merge --abort`, and say in the report that this branch
   still tracks the file until main is merged into it.
6. Restore the file: `cp "$keep" PROGRESS.md`, then `rm "$keep"`.

Then go on with the rest of the upgrade on the current branch. Report one
line: `PROGRESS.md taken out of git on <main>` (plus "pushed", "PR opened"
or "local only"). Other open branches still track the file until the main
branch is merged into them; the report names them
(`git branch --list` minus the current one and the main branch, each with
`git ls-tree --name-only <branch> -- PROGRESS.md` non-empty).

**Fallback** — the main branch doesn't track the file but the current
branch does, the tree wasn't clean, or the user said no in step 3:
`git rm --cached PROGRESS.md` on the current branch only, committed with the
rest of the upgrade, and the report line from "Report what changed".

Upgrade mode is the *only* way a repo picks up a new release's files. Do not
add automatic migration to `SessionStart` or any other hook: writing into the
user's repository without them asking is something this harness does nowhere
else. Version drift is *detected* automatically (Gate 6, checklist item 6)
and *fixed* on command.
