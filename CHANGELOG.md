# Changelog

This plugin declares a `version` in `.claude-plugin/plugin.json`, which
means Claude Code pins installs to that string: pushing commits without
bumping it delivers nothing to anyone who already installed. Every release
therefore gets a version bump and an entry here. See "Versioning and
releases" in the README for the procedure.

Versions follow semver. Before 1.0.0, breaking changes land in the minor
position.

## 0.20.0

- **Vite and React Router replay only the scenarios a change touches.** It used
  to be Next.js only, where a page's folder is its address. Now a project names
  its page files (`tests.e2e.pageFiles`, for example `src/pages/**/*.tsx`), and
  each recorded scenario the ones it opens (`// pageFiles:`, written by
  `web-qa`). The script goes from a changed file up to the first page. What
  reaches the router, the layout or the entry of the app still runs everything.
  Small package updates in `quick-change` are picked the same way.
- **When it can't follow the app, it runs everything.** That is an alias only
  `vite.config` knows, a computed import, or a `.vue`, `.svelte`, `.astro` or
  `.mdx` file in the app. The answer names the file that caused it.
- **Works with TypeScript 7.1**, Next.js included. Its API is a different one,
  so such projects always ran every scenario. 7.0 has no API and still does.
- The replay names changed pages that no scenario opens.
- Fixed, Next.js too: a lazy `import()` after an apostrophe or a backtick in JSX
  text wasn't seen, so a change of that component could skip its scenarios.

**Upgrade** — run `init-harness`. It offers the page files it found in your
router and the missing line in scenarios you already have. Say no and
everything stays as it was. Next.js projects have nothing to do.

## 0.19.0

A quick way for small changes: `/quick-change <what to do>`.

- **From the request to a PR in one session, without a spec.** It compares the
  request with past decisions, `openspec/specs/` and open changes, asks only
  about what disagrees or reads two ways, then codes. It replaces the chore
  run of `opsx-apply-git`, which ran nearly every check whatever the size.
- **The checks follow the change.** A new command, `harness.mjs depth`, reads
  the commits. *Light* (versions, tests, documents): the project's own checks,
  GitHub, and the recorded scenarios the change touches, with no separate
  review. *Standard* (code of the app, a major update): QA, code review and
  every scenario. *Max* (architecture or risk): the security and architecture
  review too, and a plan you approve before any code. The agent may go deeper
  than the script, never shallower.
- **A package update no longer replays every scenario** in a quick change: only
  those whose pages use the package. `next`, `react`, a major update, and a
  package no file imports still run them all. Next.js only, as before.
- **It waits for GitHub** and fixes what the change broke there.
- **A changed requirement doesn't go stale**: the edit to `openspec/specs/`
  goes out in a second small PR.
- On a change's last run, one that left the app alone (tests, documents, CI)
  no longer replays every scenario outside Next.js.

**Upgrade** — run `init-harness`. It adds permission to read the results on
GitHub (`gh pr checks`, `gh run view`) and shows the new wording of
`git-conventions.md` and `review-gates.md` as a diff. Until then `quick-change`
works, with more questions. Asked for a chore run, `opsx-apply-git` hands over
to `quick-change`.

## 0.18.0

Fixes from a full check of 0.17.0: mistakes, security, the process and how
much context the plugin takes.

**Reviews see everything they should**

- On a change's last run the QA and the harness review cover the whole change.
  They used to look only at the last run's code, since the earlier ones were
  already merged into the change's branch.
- After the last run there is one more PR, from the change's branch into
  `main`, opened after a check of the whole change. Nothing did that before.
- The security review also reads removed lines: a guard, a check or a rate
  limit taken out of the code went unnoticed.
- A small edit to `.claude/`, `CLAUDE.md`, `AGENTS.md`, `.well-known/`,
  `public/_headers` and the like, or to an SVG with a script, is always
  reviewed.
- Comments on a PR: run `opsx-apply-git` while it is open. It goes through
  them with you and pushes the fixes to the same PR.
- Doubtful findings follow one rule everywhere: a question when you are in the
  run, a line in the PR when a batch works on its own.

**Security**

- The guard on `main` sees through wrappers such as `timeout` and `env`, full
  paths and hooks switched off in an earlier part of the command. It also asks
  before a merge or a branch change through `gh`, before a push that deletes a
  branch, and before `npx` downloads a package the project doesn't have.
- Review agents can only read: a hook refuses every other command. It was only
  written in their instructions. `spec-reviewer` can't edit files any more.
- The secret scan knows more key formats and also runs in `pre-commit`, so it
  works without Claude Code too. It names files, never the values. A false
  alarm: `secret-scan: allow` on that line.
- More paths and commands are denied, and what throws work away asks first.
  README says plainly that these rules aren't a security boundary, and names
  `/sandbox`.

**Fewer questions and stops**

- Routine steps (the log, the free checks, the server, statistics) moved from
  commands pasted into the instructions to one script, `harness.mjs`, which
  one permission rule covers.
- New packages are listed in the proposal with their install commands. An
  autonomous batch used to stop halfway at the first one.
- Ambiguities are settled and the UI plan is written before the reviews, so a
  mockup with a new state no longer sends them round again.
- A finished change is archived in the next change's spec PR, not in a PR of
  its own.
- An early stop is written to `PROGRESS.md`, and a second batch gets a branch
  name of its own (`feature/export-g4-5`).

**Less context**

- `opsx-apply-git` is half as long, so it survives a session summary whole.
  Before, its last third was lost.
- Short descriptions of skills and agents. Four agents that get everything in
  their task no longer load the project's documents (Claude Code 2.1.271+).
- The start of a session shows only `PROGRESS.md` and version warnings; Claude
  Code prints the git status itself.
- The typecheck at the end of a turn runs only in a project that is set up,
  and only when typed files changed since the last clean one.

**Also fixed**

- The browser that gets installed is the one the QA really uses. You install
  it, once per machine.
- Setup checks that typecheck, lint and tests pass before it adds the git
  hooks; it used to block every commit in a project with old errors.
- Dead paths in the instructions: a test now looks for them.
- The plugin has a licence (MIT) and its tests run on GitHub.

**Upgrade** — run `init-harness`. It adds the new permissions and offers to
remove the old ones, writes the rules for the plugin's scripts to
`.claude/settings.local.json`, adds the secret scan to `pre-commit`, and shows
the new wording of `git-conventions.md` and `review-gates.md`, each as a diff.
Run it again after every plugin update, since those rules hold the plugin's
folder, which changes with its version; the start of a session reminds you.
Install the browser once:
`! npx -y @playwright/mcp@0.0.78 install-browser chromium`. A change in the
middle of its work goes on as it is; finished but not archived ones are
archived with your next proposal.

## 0.17.0

- **Next.js and Vite are no longer required.** `init-harness` works for any
  web app or Node server with one `package.json`. It takes the framework from
  a config file or the dependencies, and asks one question when it knows
  neither, instead of stopping. Script names come from the project
  (`start:dev`, `test:cov`), and plain JavaScript needs no typecheck script.
  Monorepos still aren't supported: one repository, one set of settings.
- **API endpoints are checked with live requests.** When a change touches
  code that answers requests, `web-qa` starts the server and the new agent
  `api-tester` calls each endpoint: a valid request, bad input, no right to
  call it, someone else's record. A failure blocks like a browser one. This
  includes Next.js route handlers, which nothing called before. Requests go
  through a script that reaches localhost only.
- **The security review sees Node servers.** A new endpoint in Nest, Express,
  Fastify, GraphQL, tRPC, SvelteKit, Nuxt or React Router logged "no risk
  signals", because only Next.js endpoints were in the list. So did a guard
  removed from a controller. On a server project this review now runs often.
- New rule `CR-15` for server code: one request's data visible to another,
  writes with no transaction, a query in a loop, an error that never reaches
  the caller. `DR-01`, `DR-02` and `DR-08` name server cases: a DTO with no
  validation, an endpoint its guard never reaches, a price computed in a
  controller.
- The test plan asks for a test that sends a request when a criterion is
  about an endpoint's answer.
- Lint advice fits the stack: no `react-hooks` or `jsx-a11y` for a project
  without React; `no-floating-promises` for a server.
- Fixed: `app.use(` in Express was taken for React's `use()` and cost a
  documentation lookup on every such change.
- Fixed: the audit script that setup offers (since 0.12.0) failed `no-undef`
  in a project whose ESLint config knows no Node globals, so setup stopped at
  the lint check and the pre-commit hook blocked every commit.
- Fixed: in a repository not set up yet, the typecheck at the end of a turn
  left `tsconfig.tsbuildinfo` in the project. Its cache is now in
  `node_modules/.cache`.
- New optional setting `apiUrl`, for an API on another address than the dev
  server. The skip reason of `web-qa` is now `UI and API not touched`.

**Upgrade** — run `init-harness`. It adds the permission for the request
script (without it every request asks), shows the new wording of
`.claude/docs/review-gates.md`, and asks for `apiUrl` only if a server
framework sits next to your interface. Your settings stay as they are.

## 0.16.0

- **The OpenSpec package is no longer needed.** The plugin writes a change's
  documents, checks them and archives them itself. The `openspec/` folder,
  the file format and the common description of the system in
  `openspec/specs/` stay, so old changes and unfinished ones work as they are.
- `opsx-propose-review` writes the documents by its own short instructions.
  It reads the project's description and rules from `openspec/config.yaml`
  itself, and so does `opsx-update-review`.
- A spec edit that doesn't fit `openspec/specs/` is found before the spec
  review. It used to show up only at archiving, with the code already merged.
- Archiving is done by the new script `changes.mjs`. If anything doesn't
  fit, it says why and changes no file. Where it differs from OpenSpec on
  purpose:
  - an unticked task stops it, unless you call the task obsolete;
  - a scenario can be dropped: put the old requirement under REMOVED and the
    new text under ADDED;
  - removing an area's last requirement removes its file;
  - a heading without `Requirement:` is refused instead of being lost.
- `init-harness` creates only `openspec/config.yaml`: no package, no extra
  skills, no machine-wide setting.
- OpenSpec's `explore` skill goes away with the package and has no
  replacement: talk the idea through in a normal session.
- Needs Node 22.22.1 or newer. The current `lint-staged` already needed it;
  the README said 22.20.0.

**Upgrade** — run `init-harness`. It finds what OpenSpec left in the project
and asks once whether to remove it. "Yes" removes OpenSpec's own skills and
commands through git and prints the command that removes the package. "Keep it"
is fine too. In a team, update the plugin for everyone first: versions
before 0.16.0 stop working without the package.

## 0.15.0

- New skill `security-audit` with its own agent, `security-auditor`: a deep
  security audit of the whole project, one area (`/security-audit
  src/payments`) or the branch (`/security-audit branch`). It lists every
  entry point, traces each one to the data, tries to disprove its own
  findings, and reports the attack, the damage, the fix and the test for each.
  Rules `SA-01`…`SA-13`, switched off through `disabledRules` like the others.
- It always runs on Opus at `xhigh` effort, so it is slow and costly.
- It is not a step of the workflow. No skill or hook calls it, it blocks
  nothing, changes no files and writes nothing to the harness log. The
  security check inside `code-review` works as before.

**Upgrade** — nothing to run.

## 0.14.0

- Mockups can be made in Claude Design. Choose it in `/design-system`, and
  for every change that touches the interface `ui-plan` now writes
  `design-brief.md` (artboards, states, components, values), stops, and waits
  for the finished mockup's link. It then reads the mockup, shows every
  difference from the spec, and writes `ui-plan.md` once you have settled
  them. The spec PR opens only after that.
- New components take their colors, sizes and fonts from the mockup.
- The mockup can't be read (artifacts are off, or the canvas is someone
  else's) → the plugin asks for an exported file. "Go on without a mockup"
  works too.
- Figma, Pencil and working from a description: nothing changes.

**Upgrade** — nothing to run. To switch a project that already has
`docs/design-system.md`, run `/design-system` and name Claude Design. Needs
`designSystem.enabled`.

## 0.13.3

- With `designSystem.enabled`, the design system step is mandatory for every
  change that touches the interface. `opsx-propose-review` used to go on
  without a UI plan when `docs/design-system.md` was missing. Now `ui-plan`
  runs `design-system` itself when the document is missing or stale, and no
  spec PR opens without `ui-plan.md`. `opsx-update-review` re-runs the plan
  when a revision touches the interface; `opsx-scaffold` and `opsx-apply-git`
  write no component code without it.
- Off, or a change with no interface: nothing changes.

**Upgrade** — run `init-harness`: it shows the new wording of
`.claude/docs/review-gates.md`. A change already in progress gets its UI plan
before its next component is written.

## 0.13.2

- Components no longer get `implements FR-1 of <change>` comments. The
  marker goes only above the test that verifies the requirement, and the
  coverage check finds it there. A change already in progress keeps its
  coverage: markers in its code still count.
- Branches are created and switched without a question. Started on `main`,
  `opsx-apply-git` switches to the change's branch or creates it. It asks
  only when it can't tell which branch is the parent.
- Code no longer waits for the spec PR's merge. Spec and code are still
  separate PRs into the parent, and either may merge first. The code PR never
  carries the spec's files: while the spec PR is open, `spec-files.mjs` reads
  the spec from its branch and commits the ticks there; once it is merged,
  the ticks in `tasks.md` go with the code. Needs git 2.38 or newer.
  `spec-merged.mjs` is gone. Archiving still waits for an open spec PR.
- Writing `PROGRESS.md` no longer asks for permission: `progress.mjs` is on
  the allow list, is called in one line and fills in the dates itself. A
  second clock-out of the same session replaces its log line.
  `spec-files.mjs` is allowed the same way.

**Upgrade** — run `init-harness`: it updates the branch and PR rules in
`.claude/docs/git-conventions.md` and adds `Bash(git switch:*)` and the two
scripts to the permissions. Markers already in your components stay; once
their change is archived nothing reads them, so they can be deleted.

## 0.13.1

Fixes from an audit of the whole plugin: hooks, permissions, scripts and
instructions. No new features.

**Security**

- The git hooks no longer approve anything. They answered "allow" for a
  clean `git commit`, and Claude Code applies that to the whole command, so
  `git commit … && <anything>` ran without a question. They now only ask,
  block or stay silent.
- The hooks see `git -C <dir> …`, `git -c … …`, shortened flags
  (`--forc`, `--no-veri`) and a push of every branch (`--all`, `--mirror`).
- The secret scan finds known token shapes on any added line, also next to
  `process.env`, and no longer trips on removed lines.
- The permission list drops `pkill -f`, `npx openspec` (it could download a
  package of another author) and `curl` with an open end; it denies editing
  `.env` files and reading private keys, `~/.ssh` and `~/.aws`.
- Text copied into a command goes in single quotes, so a backtick in a task
  name or a finding doesn't run.
- Every agent treats text in diffs, specs and pages as material, never as
  instructions.

**Checks that could be skipped or passed by mistake**

- A script or HTML file under `public/` is always reviewed.
- The deep review also runs on middleware, `next.config`, API routes, route
  handlers, server actions and files moved out of a guarded folder.
- The dependency audit blocks on a high advisory that has no GHSA id.
- "Spec merged" is no longer reported with no branch checked out or a parent
  that isn't on `origin`.
- A moved page runs the scenarios of its old address.
- The scaffold is committed before its review; the review used to read an
  empty diff.
- The browser tester says "not verified" for states it can't reach, such as
  offline.
- The dead-code report finds unused `[slug]` routes, and its second run no
  longer downgrades every finding.

**Steps that got stuck**

- The environment check runs on Next.js (its import failed) and on Vite.
- OpenSpec is called as `npx --no-install openspec`; the bare command needed
  a global install.
- During an upgrade the human runs the install the deny list forbids.
- Recovering a diverged parent branch is a command the human types; the old
  instruction couldn't be followed.
- `npx playwright install` no longer asks for admin rights on Linux.

New test: `tests/apply-snippets.sh`.

### Upgrade

`/plugin update` brings the hooks, skills and agents. Then run
`/init-harness` in every configured repository. Without it `git merge`, and
any `git commit` other than `git commit -m …`, start asking for
confirmation: the hooks used to approve them, now the project's permission
list does. It also offers the fixed audit script, the fixed environment
check and the list of points where an agent may commit, each with a diff
first.

## 0.13.0

The plugin now works with OpenSpec 2.x. OpenSpec is installed without a
pinned version, so a new project was already getting 2.x.

- OpenSpec `^2.4.2` and Node >= 22.20.0 are required.
- Skills are installed in the project (`--scope project`), not in the home
  folder.
- Only the `propose` and `explore` workflows are asked for; `new`,
  `continue` and `verify` are no longer required, and no step stops over the
  workflow list.
- Spec and code go in separate PRs, spec first. Scaffold and implementation
  stop until the spec PR has merged.
- Changing something already built: `opsx-update-review` adds a new task
  group and opens a spec PR; the reworked code follows in its own PR.
- Archiving uses the `openspec archive` command.
- The six review agents run at `effort: high` whatever the session's effort
  level is.
- Writing the architecture runs at `effort: high` too:
  `opsx-propose-review`, `opsx-update-review` and `architecture-review`. A
  skill's level lasts until your next message. A session at `xhigh` or `max`
  runs these at `high` too; `CLAUDE_CODE_EFFORT_LEVEL` overrides both.

### Upgrade

Run `/init-harness` in every configured repository. It raises the
devDependency, shows what `openspec update` will remove, and runs it after
you agree. It also adds the spec PR rule to `.claude/docs/git-conventions.md`.
A change whose spec was never committed gets its spec PR on the next
`opsx-apply-git`.

## 0.12.0

This release carries the fixes a full change cycle on a real project asked
for — one large change of seven groups from implementation to archive, a
long-open change closed, and four small tasks outside OpenSpec — plus the
findings of an independent review of this version before release.

What broke in real use: two group PRs that both appended to the one
harness log showed as conflicting on GitHub (it ignores the
`merge=union` rule), and resolving it in the web UI could commit to a
protected branch; regex edits to `PROGRESS.md` dropped a numbered step
twice; a vulnerability in a dependency nobody touched blocked every push,
with no way out; a parent branch already merged into main stayed the base
of new groups, so they were built on old code; a leftover group branch
whose PR had merged stopped every run with a question; `models.*` held full
model names the `Agent` tool rejects; reviewers could not confirm a
library's behaviour; a change of only documents and tests about sign-in
started the deep security review; `implements FR-4, NFR-3 of x` counted for
neither; and small tasks outside OpenSpec had no path at all.

**Upgrade:** `/plugin update`, then `/init-harness` in each configured
repository. What the upgrade does by itself:

- checks `models.*` first, before it writes any file: a full name
  (`claude-<family>-…`, any version) becomes its short name (`opus`,
  `sonnet`, `haiku`, `fable`); an unknown one stops the upgrade with
  nothing written and `harnessVersion` unchanged;
- takes `PROGRESS.md` out of git **on the main branch** at once: it keeps a
  copy, commits `chore: keep PROGRESS.md out of git` there (you confirm the
  commit on main), pushes it or opens a PR when main is protected, merges
  main into your current branch and restores the file. Branches cut before
  the upgrade still track it until main is merged into them — the report
  names them;
- removes the two `merge=union` lines from `.gitattributes` (the old
  `.claude/harness-log.jsonl` stays and is still read);
- appends `.playwright-mcp/` to `.gitignore`;
- changes the "log only" line in `.husky/pre-push` to the log folder;
- asks once how `pre-push` audits dependencies: the plain audit command, or
  the new script with an allowlist.

Without the upgrade, `models.*` keeps full names, which the `Agent` tool
does not accept.

### Added

- **One log file per branch** — `.claude/harness-log/<branch>.jsonl` (`/` →
  `--`). Only that branch writes and commits it. The four checks that run
  on the change's parent branch — `architecture-review`, `spec-review`,
  `spec-clarify`, the scaffold review — write a new file per run,
  `<branch>--<check>--<UTC time>.jsonl`, so two group PRs never add the
  same file. Every reader takes the whole folder plus the old single file.
- **`opsx-apply-git/scripts/progress.mjs`** — every change to `PROGRESS.md`
  goes through it (clock-out, pause, PR target): the same call gives the
  same file, steps are always numbered 1..n. `PROGRESS.md` is local to the
  machine and never in git.
- **Parent-branch checks** (`opsx-apply-git/references/parent-branch.md`) —
  a leftover group branch whose PR has merged switches to that PR's base
  without asking. A parent that is an ancestor of main which has moved on
  gets a question: send PRs into main, catch the parent up to main (a
  fast-forward), or keep it — recommended by whether a PR from the parent
  was ever merged (`gh pr list --state merged`), so a fresh parent with no
  commits of its own isn't taken for a merged one. The answer is kept in
  `PROGRESS.md`'s `## PR target`.
- **A way out of an unrelated audit failure** — when `pre-push` fails on the
  audit and this run did not change `package.json` or the lockfile, the
  run says so and names the fix: a branch off main, merged, then main into
  the run's branch.
- **`scripts/deps-audit.mjs` with `scripts/audit-allowlist.json`**
  (`init-harness/references/deps-audit.md`), offered by `init-harness` and
  kept in the new `depsAudit` key: high and critical advisories fail unless
  an entry with a live `expires` day covers them. One call per package
  manager. A weekly audit job template is printed on request, never
  written.
- **Chore runs** (`opsx-apply-git/references/chore-run.md`) — a small task
  outside OpenSpec on `chore/<slug>` off main, with the same checks, skip
  rules, log and PR shape. Installing or updating a package stays the
  human's step: the agent stops, warns and prints the exact command.
- **"Fix before push?"** in a judgement-heavy run — one question per
  PLAUSIBLE finding, Fix or Keep as is; each fix is its own commit and every
  answer is logged.
- **context7 in the reviewers** — `code-reviewer` and `deep-reviewer` look up
  library behaviour themselves; a claim either cites the docs or says
  "library behaviour not confirmed" and stays PLAUSIBLE. `context7Lookups`
  is logged.
- **`harness-reviewer` parses a suggested JSON/YAML/TOML edit** before
  offering it; an edit that doesn't parse is never shown as a fix.
- **The browser agent** gets `browser_evaluate` (reading the page, the
  clock, a cookie — never the app's data) and the cookie tools to expire a
  login (`--caps=storage` in `mcp-config.json`). `web-qa` runs more than
  three flows on `sonnet` when `models.webQa` is `haiku` or missing.
- **Tests** — `tests/harness-log.sh`, `tests/progress.sh`,
  `tests/traceability.sh`, `tests/context7-trigger.sh`,
  `tests/deps-audit.sh`.

### Changed

- **`models.*` and agent frontmatter use short names** — each follows the
  newest model of its family, so nothing goes stale. No model version is
  written anywhere in the plugin (the smoke test checks it). To pin one, set
  `ANTHROPIC_DEFAULT_<FAMILY>_MODEL` in the project's
  `.claude/settings.json` `env`.
- **`init-harness`** writes no `merge=union` line, ignores `PROGRESS.md`
  and `.playwright-mcp/`, and takes variable names for the environment
  check from code only (`.env.example` stays denied).
- **One requirement marker may list several identifiers** —
  `implements FR-4, NFR-3 of x` counts for both.

### Fixed

- **The deep review prefilter** skips documents (Markdown, `docs/`,
  `openspec/`) and tests: `*.test.*`, `*.spec.*`, `__tests__/`,
  `__mocks__/`, and `tests/`, `test/`, `e2e/` only at the root or directly
  under `src/` — a deeper `test` folder (an API route, a CI action) is
  working code and is still checked.
- **The context7 trigger** skips Markdown and comment lines.
- **Reference files give paths relative to themselves** —
  `${CLAUDE_PLUGIN_ROOT}` is substituted only in `SKILL.md`, agents and
  commands, so in references it expanded to nothing (`pr-target` never
  recorded the choice). The smoke test keeps it out of `references/`.

## 0.11.0

Integration and end-to-end tests become a dependable, opt-in part of the
plugin, built into the layers and steps it already has. No new numbered
gate, and no dependence on the project's CI.

What broke in real use: the integration link in `pre-push` existed but was
never offered, so it stayed empty; recorded web-qa scenarios ran only in
the next `web-qa`, so a broken flow could sit in `main` for weeks; the same
three defects turned up in recorded scenarios (an `alert` matching Next's
route announcer, a click before hydration, a Suspense fallback doubling a
form); one scenario reached a real cloud service unmarked; and the first
`web-qa` failure was the environment, not the app, which `debug-loop` then
chased in the code.

**Upgrade:** `/plugin update`, then `/init-harness` in each configured
repository. It moves the two old keys (below), offers the test layers the
project can have, and updates `.husky/pre-push`. The replay before push
stays **off** for an upgraded project until you set
`tests.e2e.replayBeforePush: true`.

**Two keys moved into the new `tests` block:** `scripts.testIntegration` →
`tests.integration.script`, `webQaScenariosDir` → `tests.e2e.dir`. Upgrade
mode moves each value and deletes the old key, and asks when both exist
and differ. Every reader takes the new key first and the old one as a
fallback, so a manifest not yet upgraded keeps working.

### Added

- **`tests` block in `.claude/harness.json`** — `tests.integration`
  (`script`, `requires`, `healthCheck`, `envCommand`, `mailCatcherUrl`) and
  `tests.e2e` (`command`, `dir`, `externalTag`, `replayBeforePush`,
  `preflight`). The plugin knows no stack by name: it reads only these
  fields.
- **`init-harness` Step 1b** (`references/test-layers.md`) — one question
  per layer, asked only when its sign is found: an integration layer for a
  local service, a Playwright config for `@playwright/test` with the
  environment check offered next to it (a drafted
  `scripts/qa-preflight.mjs` that names variables, never values), and a CI
  job template that is printed, never written.
- **`init-harness/references/local-stack-profile.md`** — integration test
  config whose global setup takes addresses from `envCommand`, never from
  `.env*`, and stops on a non-local address, and which resolves `@/…`
  imports the way the main test config does; an environment-check template
  that prints a service's host, never its full address (an address can
  carry a password or a token, and the output reaches the chat); an
  email-flow scenario through Mailpit; the `@local-stack` tag. Whoever runs
  `healthCheck` reads its exit code only, with the output discarded — a
  stack's status command can print its keys.
- **Replay before push** — `opsx-apply-git` §4 step 3a
  (`references/e2e-replay.md`). An ordinary run replays this change's
  tagged scenarios; the change's last run adds older scenarios whose pages
  the whole change touched, picked by
  `opsx-apply-git/scripts/affected-scenarios.mjs` from the project's import
  graph. Whenever that would be a guess, all scenarios run, with the reason
  logged and the deciding file named in the report: a project that isn't
  Next.js by the manifest's `framework` (a Vite app's `src/pages/` or
  `app/` folder says nothing about its routes), a shared file or a file one
  imports (a module middleware imports), a route handler or a file one
  imports, a changed file that reaches no page (`tailwind.config.*`, a
  `public/` asset), or TypeScript 7 (no JS API). Docs, `*.d.ts`, tests and
  the harness's own folders decide nothing; an empty `// pages:` list runs
  always, and so does a scenario that imports a changed helper. A run that
  changed only `*.md` skips the replay; on a change's last run that is
  judged on the whole change, so a docs-only last run still checks the
  code earlier runs changed. Environment failures never reach
  `debug-loop`; `debug-loop` fixes get a second `code-review` before push.
- **`web-qa` recording rules** (`references/recording-rules.md`) and a
  hydration marker helper (`references/hydration-helper.md`); every
  scenario carries `@<change-slug>` and a `// pages:` line. A flow is
  `@external` only when the human says it needs the non-local host it
  reached: one that only loads analytics, fonts or CDN files can be recorded
  untagged, so it stays in the replay before push.
- **`web-qa` environment check** — `tests.e2e.preflight` runs before the
  replay and the manual pass; a failure is reported as the environment, not
  the app.
- **Integration tests written with the code** —
  `opsx-apply-git/references/integration-tests.md`: a group adding a new
  boundary to a local-stack service writes its `*.integration.test.ts`
  (`test-author` does it under `makerChecker`). Services down → the test is
  written and reported as not verified; the group goes on. `init-harness`
  with the services down keeps both the `tests.integration` block and its
  `pre-push` link — the hook then stops pushes until they're up — so the
  manifest never promises tests the hook doesn't run; a hook that still
  doesn't run them (a declined diff, a hand edit) is reported on every run.
- **`CR-14`** (`code-reviewer`, PLAUSIBLE only) — a new user flow with no
  scenario on the change's last run, unless the human already recorded or
  declined it in `web-qa`; a new service boundary with no integration
  test.
- **Log lines** — `gate:"e2e-replay"` (with `scope`, `scopeReason`,
  `scenarios`), `gate:"integration"` from the pre-push note,
  `kind:"web-qa-flows"` (`recordedFlows`, `declinedFlows`), and the
  `failureKind` field (`app` / `environment`).
- **`tests/affected-scenarios.sh`** for the import map; pre-push template
  cases in `tests/hook-behaviour.sh`.

### Changed

- **`.husky/pre-push`** — a push whose commits change only
  `.claude/harness-log.jsonl` is let through untested (the run's log-commit
  push used to re-run every test). With an integration script, the
  services are checked right before that link — one line naming
  `requires` when they are down; the check runs as one group, so a
  compound command is judged whole and prints nothing — and the hook leaves
  `.claude/.last-pre-push.json` (gitignored) for the log.
- **`web-qa`'s replay** excludes `tests.e2e.externalTag` on the command
  line instead of trusting the project's Playwright config.
- **`harness-stats`** shows the two test steps, all their skip reasons, and
  the share of environment failures among `confirmed`.
- **`test-plan`** marks a criterion crossing a new local-stack boundary
  `integration`.
- **The git guards** ask before a commit or push that skips the git hooks:
  `--no-verify` (and `-n` on commit), `HUSKY=0`, or a `git -c
  core.hooksPath=…` override. The harness already forbade `--no-verify`,
  but nothing checked it, and with this version `pre-push` carries the
  integration tests too.

## 0.10.6

The budget for a project's root `CLAUDE.md`/`AGENTS.md` was "roughly 200
lines". That is too loose: the file loads into every session, and past
about 100 lines rules for one kind of work (styling, tests, environment
variables) crowd out the ones that always matter. One real project split
its file by hand into an always-loaded root plus a "Read when relevant"
table of `docs/*.md` files; the plugin now proposes that split itself.

**Upgrade:** `/plugin update`. Nothing new is written into a configured
repository; the next `/init-harness` or Gate 6 run reports the count.

### Changed

- **Budget is 100 lines**, stated once in the new
  `init-harness/references/claude-md-budget.md`. `harness-reviewer` check 2,
  `init-harness` Step 9 and `claude-md-pointer-template.md` point there
  instead of repeating a number.
- **Gate 6 (`harness-reviewer`)**: a root file over budget is a CONFIRMED
  finding whose fix is a split proposal — Deletion Test first, then what
  stays in the root, which section moves to which `docs/<topic>.md`, and
  `Doc | Read before…` rows with a specific trigger each. Content with no
  specific trigger is proposed for deletion, not moved.
- **`init-harness` Step 10** reports the same count and, when over budget,
  the same proposal. The user's file is never split without approval.

### Added

- **`init-harness/scripts/claude-md-lines.sh`** counts the root file
  against the budget and, separately, the effective total with every
  `@`-import loaded (up to five hops, each file once, skipping code blocks
  and paths that don't exist). `@`-imports load in full, so they are not
  progressive disclosure; the effective total is reported as information.
- **`tests/claude-md-budget.sh`** checks the counter (edges, imports,
  cycles, fenced references), that the doc and the script state the same
  budget, and that no 200-line budget is left in `skills/` or `agents/`.
- **`tests/MANUAL-CHECKLIST.md` §8 steps 7-9** for the agents' side: the
  split proposal from Gate 6 and from `init-harness`.

## 0.10.5

A point a task group didn't fully deliver (blocked, verification waived by
the human, or obsolete) lived only in a `<!-- blocked: … -->` marker or a
note in `tasks.md`. `openspec archive` moves that file out of sight, so the
open point was lost after the archive. One real project kept a
`docs/deferred.md` log by hand to work around this; the plugin now writes
the same log itself.

**Upgrade:** `/plugin update`, then `/init-harness` in each configured
repository, so its `CLAUDE.md` pointer block gets the `docs/deferred.md`
line. No file is created up front.

### Added

- **`opsx-apply-git/references/deferred-log-template.md`** — the header and
  entry format of `docs/deferred.md` (states, when to add an entry, how to
  resolve one). The path is fixed; there is no `.claude/harness.json` key.
- **`opsx-apply-git/references/deferred-log.md`** — when the log is
  written: before the commit that leaves a task blocked, skipped or
  obsolete (the file is created on first need, and the task line gets a
  `<!-- deferred: docs/deferred.md -->` pointer; checkbox and `blocked`
  marker stay as they are); when a blocked task is ticked (Status becomes
  `resolved (…)`, the entry stays); and at archive (an "Archived at" line,
  open entries stay open). An existing hand-written file is appended to,
  never reformatted.
- **PR body "Deferred" line** (`log-findings.md`) lists the change's open
  `docs/deferred.md` entries after `proposal.md`'s Open Questions, one
  linked line each.
- **`init-harness`** — one pointer bullet for `docs/deferred.md`, and an
  `upgrade-mode.md` row saying the file is never created by `init-harness`.
- **`tests/MANUAL-CHECKLIST.md` §9 steps 8-13** — manual checks for the
  above.

## 0.10.4

The deep-review risk prefilter had no CI/CD signals. In a real project a
diff adding `.github/workflows/ci.yml` (token `permissions:`, a
`pull_request` trigger) and later a scheduled workflow logged "no risk
signals" and skipped `deep-reviewer`, although `review-gates.md` promises a
deep review for config and secrets.

**Upgrade:** `/plugin update`, then `/init-harness` in each configured
repository, so its `.claude/docs/review-gates.md` lists CI/CD configuration
among the risk signals.

### Fixed

- **`code-review/references/deep-review.md`** — the prefilter now fires on
  CI/CD paths (`.github/workflows/`, `.github/actions/`, `.gitlab-ci.yml`,
  `.circleci/`, `Dockerfile*`, `vercel.json`, `netlify.toml`) and content
  (`permissions:`, `secrets.`, `pull_request_target`, `workflow_run`,
  `GITHUB_TOKEN`, `id-token: write`). Each signal is justified in the file.
- **Content signals skip `.md`/`.markdown` files.** A README that mentions
  `GITHUB_TOKEN` or `innerHTML` in prose no longer triggers a deep review.
  `.mdx` is still scanned; path signals still apply to Markdown.
- **`agents/deep-reviewer.md`** — new rule **`DR-12` — CI/CD workflows**:
  `pull_request_target`/`workflow_run` running PR code, `${{ github.event.* }}`
  inside `run:`, `uses:` not pinned to a SHA, missing or over-wide
  `permissions:`, `persist-credentials`, secrets reachable from forks.
- **`init-harness/references/review-gates-template.md`** and the README list
  CI/CD configuration among the risk signals, matching the prefilter.

### Added

- **`tests/risk-prefilter.sh`** runs the prefilter block from
  `deep-review.md` as written against throwaway repos: CI/CD paths and a
  script using `GITHUB_TOKEN` fire; a docs-only diff, README prose naming
  CI signals, and an ordinary component do not; an empty range fails open.

## 0.10.3

Three reference files pointed at plugin files through `${CLAUDE_PLUGIN_ROOT}`.
Claude Code substitutes that variable only in the body of a `SKILL.md`, an
agent, or a command — not in a file the agent opens itself, and not in the
Bash environment. In these files the agent saw the literal text.

**Upgrade:** `/plugin update`, then `/init-harness` in each configured
repository, so its `.claude/docs/review-gates.md` picks up the new line.

### Fixed

- **`opsx-apply-git/references/decision-threshold.md`** now points at the
  decision template by a path relative to itself,
  `../../init-harness/references/decision-template.md`.
- **`init-harness/references/review-gates-template.md`** names the
  `harness-review` skill's `references/harness-stats.md` instead of a plugin
  path. This text is copied into the project, where no plugin path resolves.
- **`init-harness/references/manifest-schema.md`** refers to the Step 0
  command in `SKILL.md` for the plugin version instead of repeating the path.

### Fixed — `tokensTotal: 0` for runs that cost tokens

A background delegation hands back its report before the notification that
carries `<usage>`. The skills said "no `<usage>` block — write `0`", so a
line written on the report alone logged `0`; this happened four times in one
real project before the agent patched each line by hand. `harness-stats`
then averaged those zeros, and the skipped runs' zeros, into each gate's
median.

- **Five gate skills** (`architecture-review`, `spec-review`,
  `harness-review`, `code-review`, `web-qa`) now write the line only after
  the `<usage>` block arrives. If it never does, `tokensTotal` is `null`
  and the new `tokensNote` field says why — never `0`.
- **New `tokensNote` field** on every gate-run line, empty unless
  `tokensTotal` is `null`. The `opsx-apply-git` skip lines carry it too.
- **`test-coverage`** logs `null` with `tokensNote: "counted on the
  code-review line"` instead of `0` when its section ran; skipped stays `0`.
- **`harness-stats`** (jq, Python and Node variants) leaves skipped runs and
  `null` values out of the token sum and median, and prints `n=` (runs
  counted) and `null=` (runs with no figure) beside them. Older
  `test-coverage` lines logged before this release still count as `0` until
  they leave the window.
- **`harness-stats` `durationMs`** sum and median also leave out skipped
  runs. Before, a gate skipped half the time showed a median of `0`.
- **`init-harness` Step 0** stops when `plugin_version` is empty or not
  `X.Y.Z`, and says never to hand-assemble a `plugins/cache/...` path;
  `toolchain-proof.md` checks the value again before writing
  `harnessVersion`.

## 0.10.2

Agents in harness-initialized projects stop causing permission prompts
through their own command style, and stop hiding failed pushes. Everything
here was seen in one real project on 0.10.0.

**Upgrade:** `/plugin update`, then `/init-harness` in each configured
repository. Upgrade mode adds the new `CLAUDE.md` line and the new allow
entry; the skill changes need nothing else.

### Fixed — prompts the agent caused itself

- **A Shell line in the `CLAUDE.md` pointer block.** Agents started
  commands with `cd "<repo>" && ...` although the session already runs in
  the repo root. Claude Code asks for manual approval on every compound
  command that pairs `cd` with a write, before allow rules are checked, so
  `Bash(cd:*)` never helped. The new two-line bullet says to use relative
  paths and to put one-off probes in the session scratchpad instead of
  `src/`. Upgrade mode skips it when `CLAUDE.md` already has an equivalent
  rule in the user's own words.
- **Direct test-runner runs are allowed.** `Bash(npx vitest run:*)` or
  `Bash(npx jest:*)`, from the detected `testRunner`, through the new
  `{{TEST_RUNNER_CMD}}` placeholder. Running one test file used to prompt
  every time. An unknown runner gets no line. The permissions notes also
  explain why the answer to these prompts is never a broad allow such as
  `Bash(python3:*)`: each would route around the deny list.
- **`opsx-apply-git` has command-hygiene rules**
  (`references/command-hygiene.md`): edit files with Edit/Write, never
  `python3 - <<EOF` or `sed -i` (each needs a prompt, shows no diff, and a
  missed anchor fails silently); never pipe `git push` (the pipeline's
  status hides a failed pre-push, so the push silently didn't happen);
  claim "pre-push passed" in a PR body only after the push returned 0;
  prefer several short Bash calls to one long chain.

### Fixed — skip reasons in English

The five closed-list `skipReason` values were Russian and landed in English
PR bodies and in `.claude/harness-log.jsonl`. They are now `UI not touched`,
`docs only`, `small change`, `harness config unchanged` and
`no risk signals`. `harness-stats` groups reasons by exact text, so a log
spanning this upgrade shows each reason twice (old and new spelling) until
the old lines leave the window.

### Added — a sanctioned path for intentional-red CI probes

Tasks like "CI goes red on a lint warning" or "branch protection blocks the
merge" must push code the local hooks refuse. Agents improvised with the
GitHub Git Data API, opened the first probe PR as a normal mergeable PR, and
cleaned up only if they remembered. `opsx-apply-git` now follows
`references/ci-probes.md`: ask the human once, a `chore/<...>-throwaway`
branch off the branch under test, commits through the GitHub API (why that
doesn't contradict the `--no-verify` ban is explained there), a draft PR
for CI-result probes but a normal PR for merge-blocking probes (a draft
would hide whether the ruleset blocked it), never merged, and done only when
the PR is closed and the branch deleted, both verified.

## 0.10.1

The commit, merge and push guards stop asking about commands that don't
commit, merge or push. In one real project they paused autonomous runs about
twenty times over two changes, and all but one or two of those asks were
wrong. Wrong asks teach the person to click "Yes" without reading, which
defeats the right ones.

### Fixed — the guards decide on the git command, not the whole text

- **Each guard now reads the command and finds the parts that really run its
  git subcommand.** Claude Code's `if` filter is best-effort: a guard also
  runs when only one part of a compound command matches, and on any command
  with `$(...)`, a heredoc, a loop or several lines. The push guard used to
  search the whole text, so `main..HEAD`, "Re**main**ing" in a commit
  message, `rm -f` and `gh api -f` all triggered it. The commit and merge
  guards didn't read the command at all, so any such command run on `main`
  was asked about as a commit or a merge. Heredoc bodies and quoted strings
  are now set aside, the rest is split into separate commands, and a guard
  decides only from `git [global options] <its subcommand>` parts. A command
  with no such part gets no decision from the guard, and Claude Code's normal
  permission rules apply to it.
- **Push: branch names are compared as whole refspec destinations.**
  `main`, `HEAD:main`, `HEAD:refs/heads/main`, `+main` and `:main` are asked
  about; `feature/maintenance`, `main-feature` and `origin/main` in a log
  range are not. Force flags (`-f`, `--force`, `--force-with-lease`,
  `+refspec`, combined short flags such as `-uf`) count only inside a push.
- **Commit: size measures what the commit will contain.** The staged diff,
  or `git diff HEAD` only for `-a`/`--all`/`-am`. When the same command runs
  `git add <paths>` before `git commit`, the hook replays those adds on a
  temporary copy of the index and measures that, because the hook runs
  before the command. Every count uses rename detection, so a moved folder
  counts as zero lines. It never falls back to the whole dirty tree any more,
  which is what produced "Large commit (3068 changed lines)" for a command
  that committed nothing.
- **Commit: the manifest's lockfile is left out of the 500-line count.** A
  generated lockfile diff isn't reviewed line by line. Two new
  devDependencies used to read as a 929-line commit. The lockfile is still
  scanned for secrets.
- **The shared logic lives in `hooks/git-guard.sh`.** Doing this parsing
  three times inside one-line JSON strings would have made them unreadable.
  If the script can't run, the commit, merge and push hooks ask, as they did
  before.
- **The `.claudeignore` hook no longer approves the reads it doesn't block.**
  For every `Read`/`Grep`/`Glob` call outside `.claudeignore` it answered
  `allow`, and a hook's `allow` skips the permission prompt. That included
  reading files outside the project, such as `~/.ssh`, which Claude Code
  normally asks about. It now gives no decision for those calls, so the
  normal permission rules apply. Matching paths are still denied.

### Added

- **A guard for commits and refs written through the GitHub API.**
  `gh api` writes to `git/refs` or `git/commits` create history that no local
  git hook ever sees. Agents used this on purpose to get deliberately failing
  code past pre-commit and pre-push for "CI must go red" tasks. The old push
  guard caught it only by accident, through `-f`. It is now asked about
  explicitly; read-only `gh api` calls are not.

## 0.10.0

Two new skills, off by default, closing the gap between a UI mockup and the
component code a change actually ships: nothing in the pipeline used to read
one.

**`design-system` writes the project's one design record
(`docs/design-system.md`).** Tokens, primitives, state names, and where they
came from — a short Q&A on a project with no UI yet, or extraction from
already-written code on one that has it. Manual, run once per project and
again after a notable UI change; it never runs on its own from a feature
flow. Gated on `designSystem.enabled` in `.claude/harness.json`, absent by
default, so a project that hasn't opted in behaves exactly as it did before
this version.

**`ui-plan` builds the per-change screen/states/components/value-source
table (`ui-plan.md`).** Reads `docs/design-system.md` instead of inventing
component names or state names — an existing component gets reused by name,
a genuinely new one gets at most one per screen with a one-phrase reason.
Where a screen's mockup carries a connected Figma/Pencil node, a new
component's variables come from that node; without a connection or a link,
from the table's text description alone. Gated on the same `designSystem`
key as `design-system` — one is meaningless without the other.

**Wired into the existing flow, not a parallel path.** `opsx-propose-review`
calls `ui-plan` as a step right after the test plan; `opsx-scaffold` reads
it when drawing the file map, reusing named components instead of
scaffolding duplicates; `web-qa` falls back to its states column for a
surface with no `design.md` sequence diagram; `opsx-apply-git` reads it
before writing any component's code — the step that actually closes the
gap, since a plan the implementation step never reads doesn't change what
ships. A change with no `ui-plan.md`, or a repo that hasn't opted in, runs
exactly as before this version at every one of those points.

**Two new routing eval cases, plus a negative one.** `design-system-fires`
and `ui-plan-fires` follow the existing positive cases' pattern;
`no-skill-color-tweak` checks that a trivial one-property style edit — the
kind of request both new skills' UI/design wording could plausibly, and
wrongly, claim — triggers neither.

**What this version deliberately doesn't do.** Neither skill draws a
mockup — that stays an external tool's job, read from a connection or a
text description, never generated here. Neither compares the built result
against the mockup pixel-for-pixel; that's Gate 3's real-browser QA and
human review's job, not a new automated check.

## 0.9.0

Two gaps around integration tests, both at the seams between steps that
already existed. No new skill, no new gate.

**The level a test plan asks for is now checked (`CR-13`).** `test-plan`
writes a level in every row — unit, integration, end-to-end — and until now
nothing read that column back. `CR-06` confirmed a test existed and covered
what the row described; a row marked `integration` could be closed by a unit
test with its dependencies stubbed out, and the pipeline reported coverage
as fine. `CR-13` raises a CONFIRMED finding when a row is satisfied below
the level it asked for, naming the requirement identifier and what the test
actually exercises. Higher than asked is never a finding — the plan is a
floor. No plan for the change, and the rule says so and skips rather than
guessing a level from a filename. Like every other rule it carries its own
code, so a project that doesn't write integration tests yet can switch off
`CR-13` alone and keep `CR-06` running.

**Integration tests that live in their own command are actually run
(`scripts.testIntegration`).** A project whose integration tests need a
database or a running server usually keeps them behind a second
`package.json` script. The manifest tracked one test command and
`.husky/pre-push` chained only that one, so those tests were written,
committed, and executed by nothing — the quietest kind of failure, since
nothing ever turns red. The new manifest key is optional and absent by
default: a repo without a second script behaves exactly as it did in 0.8.0,
and `init-harness` doesn't ask about a script most projects don't have.
Where it is found, `pre-push` becomes coverage → integration → audit, the
faster check failing first and the audit still last. Setup runs the command
once before wiring it up: a non-zero exit leaves the key out of the manifest
and the link out of the hook and says why, because a push check that can't
pass on this machine is worse than tests nothing runs. There is deliberately
no flag to skip the run — a project that finds the push too slow leaves the
key unset, rather than carrying a switch that gets turned off once and never
back on.

**Tests are written by a different actor than the code
(`makerChecker.enabled`).** Until now one session wrote a task group's code
and its tests. A test written by the author of the code proves the code does
what its author meant — so when the author misread the requirement, the test
preserves the misreading: it exists, it names the right requirement, it
passes, and Gate 5 is satisfied. What diverged is the test and the
requirement, and nothing in the pipeline was looking there. Opt in and a new
`test-author` agent writes the group's tests from the test plan *before* any
of that group's code exists — first tests, then code until they pass — and
the implementing session may not edit them. It doesn't ask it not to: the
files are hashed before implementation and compared before the commit, and a
difference stops the group and asks you, since either the test misreads the
requirement or the requirement reads two ways and neither is the
implementer's call. Tests come first rather than after because "don't look
at the implementation" can't be enforced on an agent that can read the
repository; writing them before it exists is what enforces it. This is the
plugin's first agent that writes anything — the other seven only read — and
it is confined to test files. Off by default: it costs one extra subagent
per group that has test-plan rows.

## 0.8.0

Nothing in this release changes what the pipeline does to your code. It adds
the measurement that was missing from the plugin itself.

Until now two things measured this harness: structural tests over its own
files, and the production log the `harness-stats` procedure reads back.
Neither can see a routing regression. A structural test never reads a skill
description, and the log only ever records the skills that *did* fire —
never the one that should have and didn't. A false fire is invisible from
either side: something ran, produced output, and read as normal.

**The eval set (`evals/`).** 24 routing cases — one per skill for "this must
fire", eight pairs whose descriptions sit close enough to steal each other's
requests, and one plain question where any fire is the failure. Prompts are
written the way people actually ask, in both languages the plugin is used
in, rather than as paraphrases of the descriptions being tested. The format
is Claude Code's own `claude plugin eval`; this plugin ships no runner of
its own and adds no skill for running it. That command is in early access —
`evals/README.md` says how to check whether it is enabled for you, and how
to measure the set by hand until it is.

**Regression cases from real defects.** When `debug-loop` fixes something
and the fix landed in the harness itself — a gate that stayed silent, the
wrong skill firing, a verdict that came back too weak — it now offers to
keep that failure as a permanent case. A defect in your project's code is
not offered: it already has a test and Gate 5 already measures it. In a
project that merely installed this plugin, the loop writes the draft into
its own debug record and tells you where it belongs; it never writes outside
the project you are in. The first case ships with the release: the
seven-gates drift 0.7.0 shipped and `60530c6` closed by hand.

**The harness diet now starts with accuracy, not with a month.** Its
before/after comparison is taken over two different sets of changes with no
fixed reference between them, so a model that started missing defects and a
month that simply had fewer of them look identical — fewer CONFIRMED, same
PLAUSIBLE, less cost, "no measurable difference". Step 0 measures the
candidate model against the fixed set first; if it loses a case the current
model passes, the month is not spent. The decision record now carries both
numbers. `harness-stats.md` states the same limit next to the metrics it
applies to, and `harness-review` gained a 0-token check that reports a
baseline taken before the last edit to a skill description.

**Free checks over the set itself.** `tests/smoke-json-schema.sh` validates
every case structurally on each run: frontmatter, grader types, the cost
rules that keep the set runnable, and — the one that matters — that every
skill named by a grader exists. A grader pointing at a skill that doesn't
passes forever while measuring nothing; so does a check that looks for the
wrong thing, which is how the first version of this one was written.

**Fixed:** the README told you to expect 14 skills from `claude plugin
details`; there have been 15 since 0.7.0 added `opsx-scaffold`.

## 0.7.0

**Run `/init-harness` again, in upgrade mode, after updating this plugin,
or the new stage stays off.** `.claude/harness.json` gains a `scaffold` key
this release, and unlike every other flag it added before, a missing key
(or `enabled: false`) means the new stage does **not** run — a repository
last configured by an earlier plugin version won't have a new step sprung on
it the moment the plugin updates. Upgrade mode seeds the key `{"enabled":
true}`; turn it back off in `.claude/harness.json` afterward if you don't
want the stage.

A `design.md` can describe a boundary in words — "data fetching lives in the
access layer" — without saying where the files actually go, and nothing
catches the gap until code review, when the feature is already written and
fixing it means moving files instead of editing a line. This release adds a
stage between proposing a change and implementing it that turns an
already-approved `design.md` into real files first: typed signatures at
their final paths, stub bodies only, no logic.

### Added — the scaffold stage

- **A new skill, `opsx-scaffold`.** On a change whose proposal step judged
  it needs one, it reads `design.md`'s already-approved boundaries, draws a
  file map (path / responsibility / export), confirms it with you in one
  question, then creates the files as typed stubs and runs typecheck and
  lint. It never reopens the architecture — that stays Gate 1's job; the
  only question here is whether the file map is correct. Runs on its own
  branch, one commit, merged before the change's first task group starts.
- **`opsx-propose-review` now also computes a `.scaffold` marker**
  (`openspec/changes/<change>/.scaffold`, `yes` or `no`) alongside the
  existing `.route` marker, from two observable questions — does the change
  add a new module, or a new boundary crossing? — asked only when the
  manifest's `scaffold` key is enabled. `no`, or the file missing, sends the
  change straight to `opsx-apply-git` as before; the everyday workflow for a
  change that doesn't need a scaffold does not change at all.
- **A "Scaffold map" section in `design.md`**, written by `opsx-scaffold`
  once the files exist, not before — real paths and real exports rather than
  a plan. No new per-change document.
- **Gate 2b — scaffold-review.** `architecture-reviewer` gains a
  scaffold-review mode (rules `SC-1`..`SC-6`) that checks the scaffold's
  layout, signatures and imports against `design.md`'s already-approved
  boundaries — never the architecture itself. It runs only when a change's
  own `.scaffold` marker is `yes` and the manifest has the stage enabled;
  otherwise no scaffold-review line is logged at all. The eight existing
  `architecture-reviewer` rules over `design.md` itself are untouched.
- **`scaffold` in `.claude/harness.json`** — a single `enabled` toggle for
  the whole stage. See the upgrade note above for why its default runs
  backwards from every other manifest flag.

### Changed — the pipeline is seven gates now

- README and the plugin description both said six automated review gates;
  both now say seven, and name the scaffold check alongside the rest. So do
  the four other places that had their own copy of the count: the
  marketplace entry's description, the CLAUDE.md pointer block
  `init-harness` writes into every configured repo, `harness-stats`'
  per-gate metric, and `dead-code-report`'s three "not one of the gates"
  disclaimers.
- **README's two rule surfaces name Gate 2b.** The design-principle section
  listed the gates that pause only on a CONFIRMED finding without it, and
  the rule-code section listed `CR-*`/`SR-*`/`DR-*` without the new `SC-*`
  — which is switched off through the same `disabledRules` array. The eight
  design-review checks still carry no codes, and the section now says so.
- **`opsx-update-review` recomputes the `.scaffold` marker** when its
  revision changed whether the change adds a module or opens a boundary
  crossing. The marker is computed once at proposal time; without this a
  change reworked into needing a scaffold went straight to
  `opsx-apply-git`, since nothing downstream recomputes it. Its final report
  names the next skill from that marker, the way `opsx-propose-review` does.

## 0.6.2

Gate 3 and the context7 lookup now run on the servers this plugin pins,
instead of quietly accepting whichever copy the user happens to have
configured. Both holes were the same shape: the version was pinned in
`.mcp.json`, and then the instructions named a tool that belongs to a
different server.

### Fixed — the pinned servers are the ones actually used

- **`web-qa-manual-tester` lists only the plugin-namespaced browser tools.**
  It used to carry each of the eleven twice — once as
  `mcp__plugin_sdd-harness-web-ykryshtopa_playwright__browser_*`, once bare.
  The bare spelling is a *different* server, supplied by the project or the
  user at whatever version they asked for, frequently `@latest`. The
  fallback made a browser pass on an unverified Playwright possible without
  anyone noticing. Disabling the plugin's own server now leaves nothing that
  resolves, so the agent refuses to launch — a loud failure in place of a
  quiet one. All eleven names were confirmed against a live server, and a
  real browser pass was driven end to end against
  `tests/fixtures/vite-vitest-yarn`.
- **The context7 lookup names the plugin's own tools.**
  `references/context7-lookup.md` said to call `mcp__context7__*`, which is
  the user's server if they have one and nothing at all if they don't. It
  now names
  `mcp__plugin_sdd-harness-web-ykryshtopa_context7__{resolve-library-id,query-docs}`,
  pinned to `@upstash/context7-mcp@4.0.0`.

### Changed — the server list is no longer `.mcp.json`

- **It lives in `mcp-config.json`, named by `plugin.json`'s `mcpServers`
  key.** A file called `.mcp.json` in the plugin's root doubles as *this
  repository's* project MCP config, which requires an `mcpServers` wrapper
  and reported `Invalid input: expected record, received undefined` on every
  `claude mcp list`. Consumers never saw it; the plugin's own diagnostics
  carried a permanent red line, which is how a real one gets missed. The
  content also moved to the documented wrapper shape. Both shapes load — the
  bare one was verified working before the change — so this is about
  readable diagnostics, not a broken load.

### Added — the report names a duplicate server

- **`init-harness` says so when you already run your own `playwright` or
  `context7`.** They coexist, tools are namespaced apart, the harness uses
  its own pinned copy, and `/mcp` disables either side; the only cost is a
  second process. Found nothing, or `claude mcp list` unavailable → it says
  nothing. `references/mcp-duplicates.md` also records the two things not to
  say: that the user must remove theirs, and that disabling the plugin's own
  copy is equivalent.

### Fixed — a test that failed for the wrong reason

- **`hook-behaviour.sh` drops `node_modules` when copying the fixture.**
  The fixture is a runnable app, so a live browser pass leaves dependencies
  behind; they are gitignored, invisible in `git status`, and a real
  `node_modules/.bin/tsc` in the copy makes the Stop hook's
  "no manifest and no local tsc" case unreachable. The suite went red with
  nothing about the plugin changed.

## 0.6.1

The `Claude Code >= 2.1.220` requirement is now checked, not just written
down. It sat in the README where nothing enforced it, so an install on an
older version was recorded as fully configured while the four behaviours the
harness leans on — plugin-bundled MCP tool names, `Edit(path)`/`Read(path)`
permission rules, a subagent refusing to launch with unresolvable `tools:`,
and `stop_hook_active` — failed silently instead of loudly.

The plugin format offers no place to declare a minimum host version:
`requirements` in `plugin.json` validates as an unknown key Claude Code
ignores at load time. So the check happens in the two places that can
actually run.

### Added — the version floor is enforced twice

- **`init-harness` checks it before Step 0** and stops without writing a
  single file when the running version is below the floor — the same shape
  as the existing Node check, for the same reason: a repo half-configured
  against an unsupported runtime is worse than one not configured at all.
  Procedure and reasoning in the new
  `skills/init-harness/references/claude-code-version.md`.
- **The `SessionStart` hook re-checks every session**, printing a two-line
  warning above the git banner. Setup runs once per repository; the version
  can change under it any day after that, and a repo configured months ago
  would otherwise never look again.
- **The version is read from `CLAUDE_CODE_EXECPATH` before `PATH`** — that
  is the binary hosting the session, which can be an older install than the
  `claude` on `PATH` — and compared with `sort -V`, so `2.1.9` doesn't read
  as newer than `2.1.220`.
- **Unreadable version behaves differently in the two places, on purpose.**
  Setup prints one explicit "skipped, and why" line and continues; the
  banner prints nothing. A warning shown every session in every repository,
  for what is usually a `PATH` quirk, trains people to ignore the banner.
- **The floor is one number in three files**, so `smoke-json-schema.sh` now
  asserts the reference, the hook and the README agree on it, and
  `hook-behaviour.sh` drives all three branches through a stub binary.

## 0.6.0

**context7 is now a mandatory dependency of this plugin**, declared in its
own `.mcp.json` next to Playwright. It installs and starts with the plugin —
nothing to set up separately, and no API key is required (without one it
runs at a lower request limit).

Two halves. The first makes the plugin honest about what it does *not* do:
it was written for GitHub only and said nothing about it, and it let a repo
with no continuous build at all believe the harness covered that too. The
second closes the gap the first-line promise opened — "a harness for Vite
and Next.js" whose twenty review rules would apply unchanged to a backend
in another language. Nine items.

### Added — the plugin says what it doesn't cover

- **The code forge is detected, recorded, and warned about.**
  `init-harness` reads `git remote get-url origin` and writes
  `.claude/harness.json`'s new `forge` key — `"github"` or `"other"`, two
  values because this harness's delivery step fails identically on GitLab,
  Bitbucket and Azure DevOps. On `"other"` setup says so in one paragraph
  and finishes normally; the repo is fully configured, it just loses one
  step. At delivery, `opsx-apply-git` reads the same key: `"github"` opens
  the PR through `gh pr create` exactly as before, `"other"` skips `gh` and
  prints the branch, the target branch and the composed PR body for you to
  paste. Archiving asks you whether the run's PR merged instead of calling
  `gh pr view`.
- **Gate 6 notices a missing continuous build.** One presence check for
  `.github/workflows/*.yml|yaml`, `.gitlab-ci.yml`,
  `bitbucket-pipelines.yml` or `azure-pipelines.yml` — found, and it says
  nothing; absent, and it reports once per run that quality here is
  verified only on whichever machine runs this harness. It never opens the
  file it finds, never grades it, and never names a file to create: this
  plugin does not write a continuous-build description for any forge, and
  reading one to judge it would take that decision back through a side
  door.

### Added — the review leaves a trail

- **A second section in every PR body, "Review trail"**, right after "What
  changed and why": a link to `openspec/changes/<name>/`, one line per each
  of the six checks with its verdict (or its skip reason, from the closed
  list already in the journal), this run's CONFIRMED findings with rule
  code and outcome, and the ambiguities deferred with an owner and a due
  date. PLAUSIBLE notes stay out on purpose, more than ten findings prints
  ten plus a pointer to the journal, and a clean run prints the section too
  with an explicit "no findings" — a section that appears only when
  something was found is indistinguishable from one that stopped being
  printed. No new journal field: it is assembled from what the pipeline
  already writes.
- **`.claude/harness-log.jsonl` is committed with the run.** It was a local
  file nine writers appended to and nobody staged, which is also what made
  the monthly harness-diet comparison meaningless. `init-harness` now seeds
  `.gitattributes` with `.claude/harness-log.jsonl merge=union` (the same
  treatment `PROGRESS.md` gets, for the same reason), and the run's closing
  commit carries the journal. Nothing trims it automatically — that button
  stays out, same call as 0.5.0.

### Added — the code review knows it is reviewing a frontend

- **A line-count cap on `agents/*.md`**, 200 lines, checked by
  `tests/smoke-json-schema.sh` with no grandfathered exceptions. Introduced
  *before* the rules below, so the cap is a limit rather than a
  rubber-stamp of whatever the files grew to. An agent file has no
  `references/` escape hatch the way a `SKILL.md` does — it is its prompt,
  in full, every time — so the fix for hitting the cap is tighter wording,
  which is written next to the check.
- **`init-harness` reports which linter rule sets the project is missing** —
  `react-hooks`, `jsx-a11y`, `@typescript-eslint` always, `@next/next` on
  Next.js only — naming what each one stops catching. A recommendation, not
  a requirement: it installs nothing, writes nothing into your linter
  config, and never stops setup. A project on Biome (or with no linter
  config) gets one explicit line saying the check was skipped and why,
  because silence there reads exactly like a pass. Gate 6 reports the same
  list on every later review, from the same single file, so a rule set
  dropped later doesn't go unnoticed.
- **Three frontend rules in `code-reviewer`: `CR-10`, `CR-11`, `CR-12`.**
  Effect cleanup and lifecycle leaks; unstable references crossing a
  component boundary (PLAUSIBLE by default — it is a cost, not a breakage —
  CONFIRMED only when the unstable value sits in an effect's dependency
  array and loops); and the server/client boundary, which fires only when
  the manifest's `framework` is Next.js and stays entirely silent on Vite.
  Exactly three, because the five classes a linter catches deterministically
  and for free are left to the linter — written down next to the rules so
  the next release doesn't add a fourth that duplicates a lint rule.
- **A required keyboard pass in Gate 3**, per user-facing surface, beside
  the UI States Matrix rather than inside it: the primary action reachable
  without a mouse, focus visible at each step, a sensible tab order, and a
  modal that traps focus and closes on Escape. PASS / FAIL /
  not-applicable-with-a-reason, never a silent skip — and a FAIL blocks the
  run into `debug-loop` like any other Gate 3 failure, because a check that
  only prints is a check that gets skipped.

### Added — current library docs, at generation and at review

- **context7 is consulted before framework-specific code is written**, and
  again at code review when the diff touches a library that wasn't checked.
  One trigger list, one mark format, two readers
  (`skills/opsx-apply-git/references/context7-lookup.md`): a task naming a
  library or framework-specific API gets the lookup before the first line
  of code, and the group's commit message carries `context7: <name>
  checked`. Gate 4's own 0-token diff scan reads that mark and does not ask
  twice. The result reaches `code-reviewer` as further evidence for `CR-01`
  — not a new rule code. Unavailable at either point, the work continues
  and the output says plainly what failed and why; a silent skip is not
  allowed. Nothing about this touches the journal — it is not one of the
  six checks.

## 0.5.0

**Every repository `init-harness` already configured must run
`/init-harness` again, in upgrade mode, after updating this plugin.** This
is a breaking change on the same grounds 0.3.0 was: `/plugin update`
refreshes the plugin only, and until upgrade mode runs in your repository it
has no `CONTEXT.md` glossary, no Given/When/Then rule in
`openspec/config.yaml`, and none of the four new `.claude/harness.json`
keys — so several of the checks below silently mark themselves *not
applicable* instead of running. Breaking changes land in the minor position
before 1.0.0, which is why this is 0.5.0 and not 0.4.2.

The file-by-file list, all of it written by upgrade mode:

- **`CONTEXT.md`** at the repo root — the project glossary, created empty
  (heading only) and filled in as terms come up. Without it,
  `spec-reviewer`'s `SR-05` and two of `spec-review`'s five readiness
  conditions report *not applicable* on every run.
- **A Given/When/Then rule appended to `openspec/config.yaml`'s existing
  `rules.proposal` list.** Without it OpenSpec keeps drafting free-form
  acceptance criteria and the form check has nothing to check.
- **Four `.claude/harness.json` keys** — `disabledRules`, `sizeRouting`,
  `models.clarify`, `models.deep`.
- **A `CONTEXT.md` pointer** appended to the `CLAUDE.md`/`AGENTS.md` block,
  without which the glossary never reaches a session's context.

The per-change files this release adds —
`openspec/changes/<change>/.route`, `test-plan.md`, and the `_debug/`
records — need nothing here; the skills that own them create them on demand
on the next change you propose.

Through 0.4.1 this plugin reviewed a specification well and helped write one
not at all. Documents were generated by OpenSpec in a single shot and went
straight to review, with no question asked of you in between — everything
the model didn't know, it decided for you, silently and unmarked. Decision
records had the same shape of problem from the other end: they could only be
written in one of the two work branches, and nothing ever read them back.
This release brings the specification-and-decision half of the harness up to
the level the code-review half already had. Fourteen items, in six groups.

The ideas come from the `sdd` skill set, taken as separate mechanisms rather
than as a methodology — the same call already made for `superpowers`,
`ponytail` and `clear-progress`. One constraint shaped all fourteen: this
plugin does not generate specification documents, OpenSpec does. What is
borrowed is everything *around* the document — the interview, the critique,
the threshold for recording a decision, the tie between tests and acceptance
criteria — never a second command that writes a `proposal.md`.

### Added — a shared language and a checkable form

- **`CONTEXT.md`, a project glossary**, created empty by `init-harness` at
  the repo root and pointed at from `CLAUDE.md`. One line per domain term,
  in two required parts: the definition, and what it must *not* be confused
  with and why. The second part is not decoration — a term is disputed
  because of a neighbouring term, not in isolation. `spec-reviewer` reads it
  on every run (`SR-05`) and reports a term used against its glossary
  meaning as a CONFIRMED finding. Generic technical vocabulary (request,
  cache, queue) is explicitly out of scope.
- **Acceptance criteria are now Given/When/Then**, as a rule seeded into
  `openspec/config.yaml` next to the existing requirement-identifier rule.
  This is a deliberate exception to the plugin's own "don't impose a house
  style on a proposal" rule, admitted on the one ground that rule allows:
  without a form, there is nothing for a check to check. `spec-reviewer`
  (`SR-02`) now reports a missing When or Then as CONFIRMED and names which
  part is absent — a form check, not a judgement about the wording — and
  `code-reviewer`'s coverage check matches a test against a concrete Then
  line instead of a paragraph.
- **Every rule in `code-reviewer`, `spec-reviewer` and the new
  `deep-reviewer` carries a permanent code** (`CR-01`, `SR-02`, `DR-03`),
  which never changes even when the rule's wording is rewritten. A finding
  names its code, so you can argue with one rule instead of with "the code
  review", and `.claude/harness.json`'s new `disabledRules` array switches
  a single rule off while every other rule in the same review keeps running.
  The code is also written to the journal's `kind: "finding"` line — the
  one journal field this release adds, added everywhere the line is written
  and read plus the test, in the same commit. The per-rule report that would
  read those numbers back is deliberately *not* here: it would be counting
  an empty journal today. It is deferred, with its return condition, in
  `harness-audit/deferred-ideas.txt`.

### Added — the specification gets questioned before work starts

- **`devils-advocate`, a read-only agent with exactly one job**: find the
  places where two competent engineers would read the same sentence and
  build different things. It runs on a clean context on purpose — an agent
  that remembers what it meant reads its own memory back off the page. It
  proposes no fixes and cannot write; each finding is a file:line, the
  quoted text, and two defensible readings.
- **`spec-clarify`, a new step between drafting and review**, which takes
  those findings and closes every one of them *with you*, one question at a
  time — a list of seven questions gets seven inattentive answers. Two
  outcomes exist and no third: **clarify**, which edits the specification on
  the spot, or **defer**, which writes the question under `proposal.md`'s
  Open Questions with an owner and a due date. A deferred entry missing
  either is not written. "Looked at it and moved on" is not an outcome.
- **`spec-review` prints an explicit five-condition readiness checklist**,
  on every run — clean or not; a list shown only on failure is a list nobody
  reads. Artifacts done · every `FR-`/`NFR-` traced · every task group
  classified · no ownerless open question · no term contradicting the
  glossary. An unmet condition is named individually, never as a generic
  "not ready", and gets its own journal line. On a repository not yet
  upgraded the last two mark themselves *not applicable* rather than failing.

### Added — decisions that get written, and read back

- **A decision is recorded by a threshold, in both work branches.** The bar:
  irreversible or expensive to reverse, touches more than one module, or had
  live alternatives someone could reasonably have picked. Until now a record
  could only be born in a judgement-heavy group — whether a decision
  survived depended on how the task group happened to be classified, which
  was decided on entirely unrelated grounds. An autonomous group now writes
  the record as **Proposed** and keeps going; a human promotes it to
  **Accepted**. Below the bar, still no file: the threshold works in both
  directions or the folder fills with noise in a week.
- **`record-decision`**, a new skill for the decisions made outside the
  pipeline entirely — in chat, on a whiteboard, straight in the code. Those
  exist always and had nowhere to go, since the only writing point was
  buried inside another skill's step. It also detects that a `Proposed`
  record already covers the decision and promotes it instead of writing a
  second file.
- **`architecture-review` reads the accepted decisions before it reviews
  anything.** The word "decisions" did not appear in `architecture-reviewer`
  at all before this release: the gate analysed a design knowing not one
  decision ever made on the project — precisely the situation decision
  records are supposed to prevent. It now reads titles and `## Status` /
  `## Decision` ranges only (a project with fifty records would otherwise
  spend the whole review budget here), opens a full file only where a
  contradiction is suspected, skips `Proposed` and superseded records, and
  reports a contradiction as CONFIRMED citing the decision by number. No
  decisions folder → the step is skipped silently.

### Added — the specification stays tied to the work

- **Sequence diagrams for boundary-crossing flows.** `design.md` is expected
  to carry a Mermaid `sequenceDiagram` per flow that crosses a system
  boundary (browser↔server, server↔external service), with a happy path
  *and* its error branches. Mermaid because it is text: it renders in a
  preview and reads to a model, which a picture doesn't.
  `architecture-reviewer` raises two separate findings — no diagram, and a
  diagram with no error branches — because they are different defects. Calls
  between modules on one side of a boundary need none; that would be noise.
  Gate 3 (`web-qa`) now takes a surface's states from the diagram covering
  it, instead of guessing them from the change list.
- **`test-plan`, a coverage table written before implementation starts** —
  one row per acceptance criterion: requirement identifier, the tests that
  close it, and the level (unit / integration / end-to-end, never a
  test-runner name, since this plugin supports two). Gate 5 then compares
  plan against fact instead of judging sufficiency by impression: a plan row
  with no test is CONFIRMED, and a test beyond the plan is never a finding —
  the plan is a floor, not a ceiling. On the short route the table goes into
  `proposal.md` rather than a separate file.
- **A fixed defect is classified against the specification** before
  `debug-loop` reports success — three cases: the criterion exists and was
  violated (a regression; pin it with a test, the spec is untouched), the
  criterion exists but was ambiguous (fix the wording), or no criterion
  covered the behaviour at all (add one, tagged `(added by defect fix)`).
  The third is the most common and the least comfortable: it means the
  change shipped with a hole in its requirements. The classification happens
  inline in the same conversation — no additional agent run — and the spec
  edit is committed separately from the code fix.

### Added — cost, and depth where it is earned

- **Size-based routing.** Every other item in this release *adds* steps to a
  change's path; this one subtracts. Before any artifact exists,
  `opsx-propose-review` answers three purely observable questions — more
  than one module, a data-schema change, a change to a contract other code
  depends on — and writes `short` or `full` to
  `openspec/changes/<change>/.route`. The short route skips the ambiguity
  sweep and the two gates' extra deliberation pass, and writes the test plan
  into the proposal instead of a separate file. What it never skips is code
  review or coverage: the saving is on documents, never on checking the
  result. The route is one editable line, because an estimate made before
  any code exists is easy to get wrong. `sizeRouting.enabled: false` turns
  the assessment off entirely.
- **`deep-reviewer`, a security and architecture-as-built pass** on top of
  Gates 4/5. This plugin had no security review of any kind — nine rules in
  `code-reviewer`, not one of them about security; the only mention of the
  word anywhere was a secret-shaped-diff pattern match in a commit hook.
  Six security rules (`DR-01`…`DR-06`: untrusted input, authorization,
  secrets, external calls, uploads, data access) and five architecture rules
  (`DR-07`…`DR-11`: boundary violations, layer leaks, cycles, duplicated
  domain logic, responsibility creep) now read the code that actually got
  written, not the design that was approved before it existed. It is
  **conditional**: a 0-token shell prefilter greps the diff's paths and added
  lines for risk signals, and on the common no-signal run the agent is never
  spawned and the skip is logged with its reason. It is deliberately *not*
  tied to the size route — one low estimate must not be able to switch off
  the only security review in the plugin.
- **`debug-loop` leaves a record on disk**, written as the loop runs rather
  than assembled at the end — the run that most needs a record is the one
  that spends every attempt and stops, which is exactly the run with nobody
  left to summarize it. One file per failure, at
  `openspec/changes/<change>/_debug/<failure>.md` (or `.claude/debug/` for a
  direct invocation with no change in play), holding the failure and its
  reproduction, each attempt's hypothesis and its expected effect recorded
  *before* the fix, what actually happened, and the spec case above. A flake
  gets a record too, though no fix was attempted — until now the first phase
  named it and forgot it inside one conversation. On exhaustion the human is
  given the file's path, not only a retelling that dies with the session.
  The loop still writes no journal line and adds no journal field: counts in
  the journal, content in the record.

### Changed

- `architecture-review`'s "when invoked against a diff" mode is **removed**.
  It was written, was invoked by nothing, and duplicated what
  `deep-reviewer` now does on a schedule rather than on a manual call nobody
  made. Gate 1 reviews a proposed design; architecture in written code is
  `deep-reviewer`'s. There is no longer a second way to do the same thing.
- `test-plan` is invoked by `opsx-propose-review` after the gates pass, and
  re-run by `opsx-update-review` when a revision changes an acceptance
  criterion — a plan built against superseded wording is worse than none,
  since Gate 5 trusts it as the coverage floor.
- `.claude/harness.json` gains four keys, all picked up by upgrade mode:
  `disabledRules`, `sizeRouting`, `models.clarify` and `models.deep`.
  `models.deep` is seeded on a larger model than `models.code` precisely
  because it runs rarely.

## 0.4.1

A correctness fix in `dead-code-report`'s safety net, first automated
coverage for the scripts 0.4.0 added, and a progressive-disclosure pass over
the two largest instructions. Nothing in this release adds a manifest key or
changes a configured repository.

**That does not mean you can skip `/init-harness`.** 0.4.0 and 0.4.1 reach
users as one update, so a repository last configured under 0.3.0 still needs
the upgrade-mode run 0.4.0 describes below, to pick up `webQaScenariosDir`.
Only a repository already at 0.4.0 has nothing to do here.

### Fixed

- **`dead-code-report` could call a referenced file safe to delete.**
  `verify-string-reference.sh` excluded the candidate's own lines by
  filtering whole `grep` output lines on the candidate's path. A line in a
  *different* file that mentions that path — `"dynamicEntry":
  "src/formatPrice.ts"` in a build config, the exact reference the check
  exists to catch — contains the path too, so it was discarded along with
  the self-match and the script reported "nothing found". A file reachable
  only through a config string was therefore promoted into Group 1,
  "reliable / safe to delete". The exclusion now compares `grep`'s path
  field instead of the whole line, and handles a candidate passed as an
  absolute path (which previously failed to match itself at all).

### Added — tests

- `tests/dead-code-scripts.sh`: 10 checks over the five scripts 0.4.0
  added, which shipped with no automated coverage at all. Covers the
  string-reference safety net in both directions, generic-stem
  over-matching, `record-rejection`'s comment preservation / duplicate
  handling / JSONC validity, and `run-knip`'s unavailable-tool path.
- Three structural checks in `tests/smoke-json-schema.sh`: every
  `references/` and `scripts/` file must be reachable from its `SKILL.md`,
  every such path a `SKILL.md` names must exist, and every §-section
  citation (`§4 step 2`, `§5.3`) must resolve to a real section and step.
  An extracted file nobody points at is not documentation kept nearby — it
  is an instruction that silently stopped running, which is the one failure
  mode progressive disclosure introduces.
  The third check exists because the split itself caused that failure:
  moving §5's numbered steps out of `opsx-apply-git` left six citations
  across four files pointing at nothing, one of them inside the block
  written into the user's own `CLAUDE.md`. Those steps are back inline as a
  one-line-each outline — a numbered step other skills cite is a public
  anchor, not detail.

### Changed — instruction size

- `init-harness/SKILL.md` 838 → 408 lines and `opsx-apply-git/SKILL.md`
  475 → 433, by moving conditional and reference-shaped material into
  `references/`. A `SKILL.md` body loads in full every time its skill
  fires; a `references/` file loads only when an instruction says to read
  it. What moved is branch-specific (upgrade mode, the OpenSpec profile
  conversation, archiving, blocked-task handling) or lookup material (the
  manifest schema and field notes, the git-hook procedure, the CLAUDE.md
  block). What stayed inline is every step's existence, its trigger, and
  its stop condition — a run that never opens a reference still knows what
  it must do and when to halt.
- The grandfathered line ceilings in `tests/smoke-json-schema.sh` tightened
  to the new sizes in the same commit, so neither file can grow back into
  the space the split just freed.

## 0.4.0

The six review gates only ever look at what changed in the current task, so
anything that just sits in the project unreferenced was invisible to all of
them. This release gives the harness a way to see the whole project, not
just the diff, and adds the token/skip/outcome fields the journal needed to
answer any question about cost. No breaking change — `init-harness` in
upgrade mode picks up the one new manifest key on its own.

### Added — whole-project blind spots

- `code-reviewer`'s coverage criterion no longer treats a rising coverage
  percentage as reassurance when a diff is deletion-dominated — deleted code
  is by definition uncovered, so coverage always rises on that class of
  change regardless of whether the deletion was safe. The check now asks
  whether the removed code is actually unreferenced instead.
- `dead-code-report` skill: finds unused files, exports, and dependencies
  with `knip` plus the project's own lint rules, sorts findings into three
  confidence groups, and ends with a change-proposal draft — it never
  deletes anything itself. A string-reference safety net downgrades any
  "confident" finding still mentioned as a string anywhere in the project.
  Rejected findings are recorded in `knip.json` with a reason, so repeat
  runs get quieter instead of staying noisy forever. Not a gate; run
  manually, roughly monthly, alongside the existing review-ladder ritual.
- `web-qa` now offers to save each passed browser scenario as a real
  `@playwright/test` file, one at a time, under `.claude/harness.json`'s new
  `webQaScenariosDir`. Later Gate 3 runs replay the accumulated set first,
  at zero model cost, before the manual click pass covers what's actually
  new — closing the gap where a regression in an untouched surface went
  unnoticed until a user hit it.

### Added — plugin size discipline

- A per-`skills/*/SKILL.md` line-count ceiling, checked by
  `tests/smoke-json-schema.sh`. Today's two largest instructions
  (`init-harness`, `opsx-apply-git`) are grandfathered at their current
  length — nothing has to shrink today, but neither may grow further
  unnoticed.

### Added — measurability

- `tokensTotal` — combined token count per gate run, sourced from the
  environment's usage block, added to `.claude/harness-log.jsonl`.
- `skipReason` — closed four-value reason recorded on every skipped gate
  run, instead of a bare "skipped" that couldn't distinguish a healthy
  trivial-diff filter from a gate nobody uses.
- A new `kind: "finding"` log line, written once per CONFIRMED finding when
  `opsx-apply-git` forms a run's summary, recording which gate raised it and
  whether it was fixed, rejected, or deferred — closing the gap where a
  gate's verdict was never checked against what actually happened to it.
- `harness-stats` updated to read all three new fields; `kind: "finding"`
  lines are excluded from the existing per-gate run statistics so they don't
  deflate Gate 6's skipped-percentage denominator.

## 0.3.0

**Repositories `init-harness` already configured under 0.2.0 must run
`/init-harness` again, in upgrade mode, after updating this plugin.**
`/plugin update` only refreshes the plugin itself — its skills, agents, and
hooks; nothing in your repository changes until `/init-harness` runs there
again. This is the one breaking change in this release. See README's
"Keeping a configured repository in step with the plugin" for what upgrade
mode does and how it protects your existing customizations.

### Added — continuity across sessions

- `PROGRESS.md` and `docs/decisions/` ADRs, plus a `SessionStart` digest
  that now prints `PROGRESS.md`'s Status and Next steps, not just
  branch/status/recent commits — a new session's first read now answers
  what `git log -5` alone couldn't.
- `blocked` as a third `tasks.md` task state, alongside done/pending.
- Project-level WIP=1: `opsx-propose-review` refuses to start a new change
  while a previous one sits unarchived, naming it instead of silently
  proceeding.

### Added — bounded debug loop and recovery

- `debug-loop` skill: a bounded, four-phase fix loop (reproduce, isolate,
  diagnose, fix-and-reverify) that escalates to a human at `maxFixAttempts`
  instead of retrying forever — the one place in this harness where cost
  could previously run unbounded. Not a gate; doesn't block on its own.
- A plain-language run summary (3-5 sentences, what changed and why) now
  required in the run's PR body and chat output, not just a commit list.
- Definition of Done named explicitly as an ordered Static -> Runtime ->
  System contract, with "don't refactor before green" as a stated rule.

### Added — review quality

- Laziness ladder (`.claude/docs/laziness-ladder.md`): checked before
  writing new code, referenced from `code-reviewer`'s Simplification
  criterion and from `opsx-apply-git` before implementing a group.
- `code-reviewer` now also judges the observability of the application
  being built (PLAUSIBLE-only) — error handling that swallows context,
  critical paths with no log checkpoint.
- `reviewConfidence: high`/`low` added to all five review agents' Output —
  confidence in the review itself, separate from CONFIRMED/PLAUSIBLE on any
  individual finding; `low` never blocks on its own.
- A blocking dependency-vulnerability audit (`<pm> audit`/equivalent,
  high-or-above severity) chained onto `.husky/pre-push` after the coverage
  run.
- Requirement-ID (`FR-`/`NFR-`) traceability: a 0-token grep check surfaces
  an uncovered identifier by name before `code-reviewer` even runs, and
  reports "traceability unavailable" rather than a false "all covered" when
  a proposal defines no identifiers.
- Gate 6 (`harness-review`)'s CLAUDE.md hygiene check expanded into a
  Deletion Test with a knowledge-routing table.
- Gate 3 (`web-qa`) now requires a UI States Matrix per user-facing
  surface — loading/error/empty/offline, each with a verdict or an explicit
  "not applicable," never a silent skip.

### Added — measurability

- `fixIterations`, `escalatedToHuman`, and `reviewConfidence` fields added
  to every `.claude/harness-log.jsonl` line — all six gates and both of
  `opsx-apply-git`'s skip forms write the identical field set.
- `harness-stats` (`skills/harness-review/references/harness-stats.md`): a
  0-token shell+jq read over the log — verdict/duration distribution,
  fixIterations spread, escalation count, VCR, Rebuild Cost. No model call
  in this path.
- File-handoff: a run's diff over ~50 KB is written to a temp file and
  handed to `code-reviewer` by path instead of inlined as text.
- A monthly "harness diet" ritual, operationalizing this plugin's own
  ratchet principle: temporarily trim one gate or model, compare
  `harness-stats` before/after, keep the trim only on a real difference.

### Fixed — release blockers

- **Upgrade path.** `init-harness` now detects whether a repo was already
  configured by an earlier version (`.claude/harness.json`'s new
  `harnessVersion` key) and switches to upgrade mode: fill in what's
  missing, never silently overwrite a customized file. Gate 6 also checks
  for version drift independently.
- **Toolchain proof.** `init-harness` now actually *runs* the detected
  `typecheck`/`lint`/`test:coverage` scripts and confirms they pass — not
  just that the names exist in `package.json` — before writing
  `toolchainVerifiedAt` and `harnessVersion`. A renamed script now fails
  setup instead of silently shipping a dead `.husky/pre-commit`.
- `init-harness` seeds `openspec/config.yaml` with the project's detected
  context and artifact rules; the file is now in Gate 6's drift-check scope.

### Tests and docs

- `tests/hook-behaviour.sh` and `tests/smoke-json-schema.sh` extended to
  cover every new surface above: `SessionStart`'s three `PROGRESS.md`
  states, the new manifest keys' shape, identical `harness-log.jsonl` field
  sets across all eight write sites, and `debug-loop`'s frontmatter.
- `tests/MANUAL-CHECKLIST.md` gained an upgrade-from-0.2.0 scenario (a real
  0.2.0 checkout, `/plugin update`, `/init-harness` in upgrade mode), a
  `maxFixAttempts`-exhaustion scenario, and a blocking-pre-push-audit
  scenario.
- README brought current with this release end to end: the new "Upgrading
  from 0.2.0" section, a corrected skill count, `init-harness`'s full file
  inventory, the `debug-loop` row, and `reviewConfidence`.

## 0.2.0

The plugin's first working release. 0.1.0 shipped several defects that made
it not do what its own README described; a nine-session audit found and
fixed them. Anyone still on 0.1.0 should update.

### Fixed — gates that silently did nothing

- **Gate 3 ran without a browser.** `web-qa-manual-tester` listed its
  Playwright tools as `mcp__playwright__*`, but a plugin-bundled MCP server
  exposes `mcp__plugin_<plugin>_<server>__<tool>`. No name matched, so the
  agent launched with `Read`/`Grep`/`Glob` only and reported on the source
  instead of the running UI — with no error.
- **Every agent loaded with empty metadata.** An unquoted `description`
  containing `<example>Context: ...` broke the YAML frontmatter, so `name`,
  `description`, `tools` and `model` were all dropped. `tools:` is what
  makes these agents read-only.
- **The hook layer never loaded** (`hooks/hooks.json` was missing its
  top-level `hooks` wrapper), and **`spec-reviewer` had no `Edit` tool**, so
  the isolated/judgement-heavy classification never reached `tasks.md`.
- **OpenSpec was installed from the wrong package** — `openspec` on npm is
  an empty squatter; the real CLI is `@fission-ai/openspec`.

### Fixed — hooks

- The typecheck `Stop` hook ignored `stop_hook_active` and re-blocked every
  stop, up to Claude Code's 8-block cap, on any type error the model
  couldn't fix.
- Its `npx tsc` fallback ran npm's deprecated `tsc` stub package rather than
  the compiler, then reported that stub's output as a type error. The hook
  now resolves the manifest command, then `node_modules/.bin/tsc`, then
  skips.
- Both project-file hooks resolved paths relative to the session's working
  directory, so a session opened in a subdirectory silently disabled
  `.claudeignore` enforcement and the typecheck. They anchor to
  `${CLAUDE_PROJECT_DIR}` now.
- The push guard read `$ARGUMENTS`, which is empty in a command hook, so its
  force-push check never fired. Guards also stopped assuming `main`/`master`
  and now read `origin/HEAD`, and handle detached HEAD.
- The agentic commit gate became a deterministic shell hook: no model call
  per commit.

### Fixed — permissions

- The install-command deny list missed `npm add`, `pnpm install`, `pnpm i`
  and every `bun` spelling, so a block on `yarn add` was routable.
- `Write(path)` rules are accepted by Claude Code but never consulted; the
  template now writes `Edit(path)`, which covers every file-editing tool.
- Dropped an unprompted write grant to `./.claude/skills/**` — a leftover
  from the pre-plugin layout, and a silent channel into files loaded as
  instructions in later sessions.
- Removed `node -e` / `node -p` / `cat` / bare `Write`/`Edit` from the allow
  list, added the git subcommands the workflow actually needs.

### Changed

- Gate 4 and Gate 5 merged into one `code-review` delegation over the same
  diff; review depth follows the isolated/judgement-heavy classification;
  Gate 6 and the whole review pass are skipped for trivial diffs by 0-token
  shell pre-filters. Roughly a 70% cut in agent spawns per change.
- Per-gate model tiers, configured in `.claude/harness.json` rather than
  agent frontmatter.
- `init-harness` writes `.claude/harness.json` as the single stack manifest
  every skill and hook reads, plus a pointer block in `CLAUDE.md`/`AGENTS.md`
  so the harness docs are discoverable at all.
- `init-harness` now gates on OpenSpec's *workflow list* (`new`, `continue`,
  `verify`), not its `profile` string: a `custom` profile can be missing
  exactly those.
- Husky split into a fast `pre-commit` (typecheck + lint + lint-staged) and
  a full `pre-push` (coverage).
- Removed the `sequential-thinking` MCP server; pinned
  `@playwright/mcp@0.0.78`.

### Added

- `tests/smoke-json-schema.sh` — manifest shapes, frontmatter parseability,
  and `claude plugin validate --strict` when the CLI is available.
- `tests/hook-behaviour.sh` — 23 checks driving every hook against a
  throwaway git repo.
- `tests/fixtures/` — vite-vitest-yarn and next-jest-pnpm regression
  fixtures, and `tests/MANUAL-CHECKLIST.md`.

## 0.1.0

Initial extraction of the harness into plugin form. See 0.2.0 for the
defects this release shipped with.
