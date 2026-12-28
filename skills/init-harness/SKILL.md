---
name: init-harness
description: Sets up this harness in a web app or Node server with one package.json, and upgrades a repository an earlier version of the plugin set up. Use when adding the harness, and again after "/plugin update" — "set up the harness", "init the harness here", "I just updated the plugin".
---

Run this when adding the harness to a repository, and again after the plugin
itself is updated — Step 0 decides which of the two is happening. Run it
before using any other skill in this plugin.

Before Step 0, check the running Claude Code version — **read
`references/claude-code-version.md` now and follow it.** It holds the floor
this harness is built against and its three outcomes: at or above it the run
continues, below it the run stops having written nothing, unreadable prints
one explicit line and continues.

## Step 0 — first-time install, or upgrade of a repo an earlier version set up?

This skill is no longer a one-shot scaffolder: every release that adds a
file to the target repo (see the inventory in `references/upgrade-mode.md`)
has to reach repositories an earlier version set up, not just new ones.
`/plugin update` refreshes the skills, agents, and hooks — everything that
lives *in the plugin*. Nothing that lives *in the repository* changes until
this skill runs again. Deciding which mode to run in is therefore the first
thing that happens, before any detection or any question to the user.

Read the plugin's own version and the version this repo was last set up with:

```bash
plugin_version="$(jq -r '.version' "${CLAUDE_PLUGIN_ROOT}/.claude-plugin/plugin.json")"
repo_version="$(jq -r '.harnessVersion // empty' .claude/harness.json 2>/dev/null)"
```

Never hardcode the version or hand-assemble a `plugins/cache/...` path; read
it through `${CLAUDE_PLUGIN_ROOT}` as above. If `plugin_version` is empty or
not `X.Y.Z`, stop the run and say so — `harnessVersion` is never written.
`.claude/harness.json`'s `"version": 1` is a *different* number — the
manifest's own schema version, never compared against the plugin's or
collapsed into one field with it.

Then take exactly one of these four branches:

1. **`.claude/harness.json` doesn't exist** → FIRST-TIME INSTALL. Run Steps
   1-10 below as written.
2. **`harnessVersion` equals `plugin_version`** → nothing to do in the
   repository. Only if `.claude/settings.local.json` lacks this machine's
   script rules, write them (Step 6, second block): a colleague set the
   repository up. Say so, naming the version, and stop. (Re-running the
   whole questionnaire against an already-configured repo, which is what
   this skill did before, wastes the user's time re-answering questions the
   manifest already holds.) If the user explicitly asks for a re-run anyway
   — to repair a file they deleted, say — run the upgrade-mode step list.
3. **`harnessVersion` is absent, or lower than `plugin_version`** → UPGRADE
   MODE, below. Absent means the repo was set up by a version older than the
   one that introduced this field, so it is treated as the oldest possible
   version, not as a fresh install.
4. **`harnessVersion` is *higher* than `plugin_version`** → the installed
   plugin is older than the one that configured this repo. Say so and stop.
   Do not "upgrade" downward: rewriting the manifest to the older version
   would silently claim the repo lost features it still has.

Compare versions as versions, not as strings: `0.10.0` sorts *below* `0.9.0`
lexically. Use `sort -V` (or compare the three numeric components) —

```bash
older="$(printf '%s\n%s\n' "$repo_version" "$plugin_version" | sort -V | head -1)"
```

`$repo_version` is behind when it isn't equal to `$plugin_version` and is
the `$older` of the two.

### Upgrade mode, and the file inventory this skill owns

On branch 3, **read `references/upgrade-mode.md` now and follow it** — the
procedure (which steps run, which questions are skipped, when
`harnessVersion` may be written) plus the inventory of every file this skill
writes into a target repo, with each one's merge rule. That inventory is the
contract: a release that teaches this skill to write a new file **must add
it there in the same commit**, or the file reaches new repositories and no
existing one. Gate 6 reads the same table when it checks for drift.

Upgrade mode is the *only* way a repo picks up a new release's files. Do not
add automatic migration to `SessionStart` or any other hook: writing into
the user's repository unasked is something this harness does nowhere else.
Version drift is *detected* automatically (Gate 6, checklist item 6) and
*fixed* on command.

## Step 1 — detect the project

Follow `references/stack-detection.md` for the full procedure: package
manager (lockfile), framework (config file, else dependencies; an unknown one
is a question, never a stop), test runner, build output directory, dev server
and API addresses, and the script-name mapping. This is the single
detection procedure every other skill and hook defers to via the manifest
Step 8 writes below — don't inline a shorter or different version of it here
or anywhere else.

Also detect which code forge this repository is hosted on — **read
`references/forge-detection.md` now and follow it.** It covers the `git
remote get-url origin` check, the two-value `github`/`other` result Step 8
writes to the manifest's `forge` key, and the one-paragraph warning to show
the user when it resolves to `other`; setup still finishes and the repo is
still considered configured either way.

**Step 1b — test layers.** Read `references/test-layers.md` now and follow
it: one question per optional test layer, asked only when its sign is found
(a local service; `@playwright/test`). Neither found → no question.

## Step 2 — Node version, and the project's context for its specs

### 2a — Node version

Run `node --version`. The current `lint-staged` (Step 3) needs **Node >=
22.22.1**. Older → stop and tell the user to upgrade Node first; nothing has
been written yet.

### 2b — seed `openspec/config.yaml` with this project's context and rules

A change's documents and the common description of the system live in
`openspec/`, in OpenSpec's file format. There is no package to install: this
plugin writes and archives them itself. `openspec/config.yaml` is the only
file to create now; `specs/` and `changes/` appear with the first change.

The file is what `opsx-propose-review` and `opsx-update-review` read before
they write anything. Without it every change would be drafted by an agent that
knows nothing about the project, and Gates 1 and 2 would review it blind.

**Read `references/openspec-config-seed.md` now and follow it.** Note that
it asks the user one question — three to five lines on what the project
actually is — so this step is not fully unattended.

## Step 3 — install native git hooks (not just Claude Code hooks): fast checks on commit, full coverage on push

**First prove the commands these hooks will run.** Read
`references/toolchain-proof.md` now and run its checks 1-3, in both modes, on
a clean tree (dirty → ask the user to commit or stash first; a lint failure
from their own uncommitted work would be blamed on the harness). One not
satisfied → stop the whole run here, before a package, a hook or the manifest
is written: a wrong script name would otherwise block every commit.

This plugin's Claude Code hooks only fire when **Claude itself** commits or
pushes through the Bash tool — they do nothing when the human commits from a
terminal. Native git hooks close that gap. Do this now, **before Step 6**
writes `permissions.deny`: that step denies `npm install`/`add` and
equivalents, which would block installing Husky and `lint-staged` afterward.

**Then read `references/git-hooks.md` and follow it.** It covers both hook
files, the secret scan they share with this plugin, the `lint-staged` config, the package-manager-specific audit command
(including the yarn 1 vs yarn 2+ split), and the never-clobber rule for a
repo that already has hooks.

## Step 4 — ask the user for the coverage threshold

Ask what minimum test-coverage percentage to enforce (statements/lines/
functions). Default to 80% if they have no preference — do not hardcode a
number without asking; different projects have different baselines.

## Step 5 — write the harness docs

Write `.claude/docs/git-conventions.md`, `.claude/docs/review-gates.md`, and
`.claude/docs/laziness-ladder.md` into the target repo from
`references/git-conventions-template.md`, `references/review-gates-template.md`,
and `references/laziness-ladder-template.md` in this skill.

Only one of the three carries placeholders. Substitute **all four** of them —
a `{{...}}` left in a written file is a bug the user sees, and the template
says so itself at the bottom:

| Template | Substitute |
| --- | --- |
| `review-gates-template.md` | `{{PACKAGE_MANAGER}}`, `{{COVERAGE_THRESHOLD}}` (Step 4's answer), `{{FRAMEWORK}}`, `{{TEST_RUNNER}}` — all from Step 1's detection and the manifest |
| `git-conventions-template.md` | nothing — it has no placeholders; copy as-is |
| `laziness-ladder-template.md` | nothing; copy as-is |

Keep this table and the templates in step: a release that adds a placeholder
to one of these files **must** add it here in the same commit, the same rule
Step 0's file inventory follows. A placeholder listed in a template but not
here is the drift that ships a literal `{{FRAMEWORK}}` into someone's repo.

Do not silently overwrite any of the three on a re-run of this skill — the
same "never clobber existing config" rule this skill already applies to hooks
(Step 3), permissions (Step 6), `.claudeignore` (Step 7), and CLAUDE.md
(Step 9) also applies here, even though these are fully generated files
rather than merge targets. If a file already exists, read it first:
- If its content is identical to what this step would generate (modulo the
  substituted package-manager commands and coverage threshold), there's
  nothing to do — leave it.
- If it differs — a changed coverage threshold, a package-manager switch,
  or hand-edits the user made to the doc directly — tell the user
  specifically what's different and ask before overwriting. Never replace a
  file the user may have customized without them seeing what would change.
- Only write straight over the file with no confirmation when it doesn't exist yet.

Also seed this repo's continuity files and their `.gitignore` lines — new in both first-install and
upgrade mode, since a repo set up by an earlier version never got them:

- Write `CONTEXT.md` from `references/context-template.md` if absent — create-if-missing only, never diffed or touched on a re-run; starts empty, fills in as terms come up.
- Write an initial `PROGRESS.md` at the repo root from
  `references/progress-template.md` if one doesn't already exist — same
  never-overwrite rule as above. A fresh file starts with no current change,
  no next steps, and a clock-in of "now"; after this point only
  `opsx-apply-git` touches it, at its own run boundaries. It is local to
  this machine (0.12.0): append `PROGRESS.md` to `.gitignore` if missing; in upgrade
  mode also takes it out of git on the main branch (see
  `references/upgrade-mode.md`).
- Append `.playwright-mcp/` to `.gitignore` unless a line already ignores it (with or without `/`), on a new line (0.12.0):
  the plugin's Playwright MCP server writes its snapshots and screenshots there.
- Write no `merge=union` line into `.gitattributes` (0.12.0). The harness
  log is one file per branch under `.claude/harness-log/`, `PROGRESS.md` is
  not in git at all, and GitHub ignores merge drivers anyway. `docs/decisions/` never needed one either: two branches
  write two different files (`references/decision-template.md`).
- Check whether the project already has a `docs/adr/` directory. If it does,
  tell the user to keep using it and don't create a competing
  `docs/decisions/` alongside it. If it doesn't, there's nothing to create
  yet — `docs/decisions/` comes into existence the first time
  `opsx-apply-git` (§3 Case B) actually writes a decision that outlives its
  change, not before.

## Step 6 — merge permissions allow/deny into `.claude/settings.json`

This plugin's `${CLAUDE_PLUGIN_ROOT}/hooks/hooks.json` (commit/merge/push guards,
`.claudeignore` enforcement, typecheck-before-stop, session banner) is loaded
automatically for this repo as soon as the plugin is enabled — the same way
its skills and agents are. There is nothing to copy or merge for hooks; do
not write a `hooks` key into the target repo's own `.claude/settings.json`,
and do not maintain a second copy of `${CLAUDE_PLUGIN_ROOT}/hooks/hooks.json` there. A per-project
copy would drift from the plugin's version the first time either one is
edited, and there is no mechanism keeping the two in sync.

What the target repo's own `.claude/settings.json` **does** need is a
`"permissions"` key — that's a project-level setting, not something a plugin
can ship on the project's behalf. **Read `references/permissions-template.md`
now and follow it.** It has two blocks: `allow`/`ask`/`deny` for the target
repo's `.claude/settings.json`, and the rules for this plugin's own scripts
for `.claude/settings.local.json`. Substitute all six placeholders
(`{{PACKAGE_MANAGER}}`, `{{BUILD_DIR}}`, `{{SERVE_SCRIPT}}`, `{{LOCKFILE}}`,
`{{TEST_RUNNER_CMD}}`; values and the drop-the-line cases are in that file's
header; `{{PLUGIN_ROOT}}` is `${CLAUDE_PLUGIN_ROOT}`), and never overwrite an
existing `permissions` block: merge and de-duplicate entries into it instead.

By this point Step 3 has already installed Husky and `lint-staged`, so
denying further ad-hoc installs here doesn't block anything this skill still
needs to do.

## Step 7 — write `.claudeignore` and its enforcement hook

The user may expect a `.claudeignore` file the way `.gitignore` works.
**Be upfront that this isn't an official Claude Code mechanism** — nothing
reads a file of this name built-in, and Anthropic's guidance is
`permissions.deny` (Step 6) instead. This plugin makes it meaningful anyway
by pairing it with a `PreToolUse` hook (already active via `${CLAUDE_PLUGIN_ROOT}/hooks/hooks.json`,
matcher `Read|Grep|Glob`, nothing to install here) that reads `.claudeignore`
and denies matching reads — see `references/claudeignore-template.md`.

1. Write `.claudeignore` from that template, substituting its two
   placeholders — `{{BUILD_DIR}}` and `{{LOCKFILE}}`, same values as Step 6
   — or append missing lines if one already exists.
2. When reporting in Step 10, state plainly that `.claudeignore` is a
   convenience/noise-reduction layer enforced by this plugin's own hook, not
   a Claude Code native feature, and that secrets/destructive-command
   protection lives in `permissions.deny` instead. Add that those rules
   compare text and `/sandbox` is the stronger limit.

## Step 8 — write the full stack manifest: `.claude/harness.json`

This is the single machine-readable source of truth every other skill
(`opsx-apply-git`, `web-qa`, `code-review`, `harness-review`) and this
plugin's `Stop` typecheck hook read instead of re-detecting the stack.

**Read `references/manifest-schema.md` now and follow it** — it holds the
full key list and what each key means. An upgrade merges into the file that
is already there.

Two rules from that file are worth stating here too, because they are the
ones a run gets wrong: every field must be a real detected or user-confirmed
value (never a literal placeholder — ask rather than guess), and
`harnessVersion`/`toolchainVerifiedAt` are **not** written here — they are
claims about a finished run, which Step 8b writes once it passes.

## Step 8b — finish the toolchain proof

Step 3 ran the project's own commands before anything was installed. Since
then this run has added packages and files, so run `scripts.lint` and
`scripts.testCoverage` once more, as `references/toolchain-proof.md` section
5 says. Both pass → that section writes `harnessVersion` and
`toolchainVerifiedAt`. The pair is the difference between "the harness found
these names" and "the harness ran these commands" — do not write either one
on any other path.

Then **read `references/linter-ruleset.md` now and follow it** — a
recommendation, not a check: it reports which rule sets the project's linter
config is missing, without stopping the run or writing anything; a linter
other than ESLint skips this with one explicit line saying so.

## Step 9 — create or append CLAUDE.md's harness pointer block

Without this pointer, Step 5's docs (not auto-loaded) and the auto-commit
override `opsx-apply-git` §3/§5.3 relies on are undiscoverable.

**Read `references/claude-md-pointer-template.md` now and follow it** — it
holds the block to write and the create-vs-append rule. Never overwrite or
reorder existing content in a file that already exists, and keep the block
short (the line budget is in `references/claude-md-budget.md`).

## Step 10 — report

In upgrade mode, report the shorter form Step 0 describes — version
transition, files created, appended to, left alone — not the full summary below.
Either mode: state that the three scripts were run and passed (Steps 3 and 8b),
naming them — the one thing in the report the user can't infer from the file
list, and the difference between "the harness found these names" and "the
harness ran these commands". Also report both counts from
`bash "${CLAUDE_PLUGIN_ROOT}/skills/init-harness/scripts/claude-md-lines.sh"`;
over budget → `references/claude-md-budget.md`'s split proposal, never applied unasked.
Report Step 1b's test-layer lines (and the CI and audit job templates the user asked for), and each line appended to `.gitignore`.

For a first-time install: summarize what was detected (framework, package
manager, test runner), say whether
`openspec/config.yaml` (Step 2b) got the user's domain description or only
the technical half — they can still add it later, and knowing it's missing
is what prompts them to. State the coverage threshold chosen, and list the
files written — including confirming the native pre-commit and pre-push
hooks are now in place (Step 3), noting that this plugin's Claude Code hooks
are already active with nothing to install (Step 6), the
permissions/`.claudeignore` distinction from Steps 6-7 (what
`permissions.deny` actually enforces vs. what the `.claudeignore` guard hook
covers), that `.claude/harness.json` (Step 8) is now the source every other
skill reads for stack details, and whether `CLAUDE.md`/`AGENTS.md` (Step 9)
was created or appended to — say plainly that this is required for the
auto-commit override at group/archive boundaries (and a chore run's end) to apply. Tell the user
their harness is ready and that `opsx-propose-review` is next.

Either mode: mention that after a future `/plugin update`, running this skill
again is what brings this repository's own files up to the new version — the
plugin update alone doesn't, and Gate 6 will flag the gap in the meantime.

Either mode, last: check whether the user runs their own copy of a server
this plugin already ships — **read `references/mcp-duplicates.md` now and
follow it.** Found one → one short paragraph saying which, and that the
harness uses its own pinned copy regardless. Found none, or the check
couldn't run → say nothing at all.
