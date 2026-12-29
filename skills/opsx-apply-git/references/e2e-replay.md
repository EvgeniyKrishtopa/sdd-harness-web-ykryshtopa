# Replaying recorded scenarios before push — step 3a

Referenced from `SKILL.md` §4 step 3a.

Recorded scenarios used to run only inside the next `web-qa`, which runs
once per change, on its last group, and only when the change touched the
interface. A change with no interface, or any middle group, never ran them,
so a broken flow could sit in `main` for weeks. This step runs them before
every push of a run, at 0 model tokens on the green path — the model only
comes in through `debug-loop`.

It runs after `code-review` and `harness-review` on purpose: their fixes are
new commits, and the replay must see the code that is about to be pushed.

`<skill folder>` below is the folder above the one you read this file from;
write its full path, without `..`. Before anything else, remember where this
step began; item 6 of "The replay" reviews only what the step itself commits:

```bash
node "<skill folder>/scripts/harness.mjs" mark --name pre-replay
```

## Settings it reads

From `.claude/harness.json`: `tests.e2e.command` (default
`npx playwright test`), `tests.e2e.dir` (then the pre-0.11.0
`webQaScenariosDir`, then `tests/web-qa-scenarios` — call it `<dir>`),
`tests.e2e.externalTag` (default `@external`), `tests.e2e.replayBeforePush`,
`tests.e2e.preflight`, `tests.integration.healthCheck`, and `framework` for
the script below.

## Two sizes of run

- **This change's scenarios** — an ordinary run. Only scenarios tagged
  `@<change-slug>` (`web-qa` sets the tag when recording,
  `../../web-qa/references/recording-rules.md` rule 5).
- **Affected scenarios** — the change's last run: after it, `tasks.md` has
  no unchecked task left, and the next stop is the merge into `main`. This
  change's scenarios plus every older one whose pages the change touched.
  Pick them with the plugin's script, over the **whole change's** diff, not
  this run's: earlier runs could have touched an old flow too. `<base>` is the
  commit before `..` in the range `harness.mjs task-base` printed
  (`SKILL.md` §2 step 1), `<framework>` comes from the manifest:
  ```bash
  node "<skill folder>/scripts/affected-scenarios.mjs" --base <base> --dir '<dir>' --change '<change-slug>' --framework '<framework>'
  ```
  It prints `{scope, scopeReason, trigger, files}`. `scope` `affected` →
  run `files`. `scope` `full` → run the whole `<dir>`; the report names
  `scopeReason` and `trigger`, the changed file that decided it
  (`<file> -> <the file it reaches>` when that is an import away). When a
  guess would be needed, the script runs everything:
  - `no route structure` — not Next.js and no `tests.e2e.pageFiles` in
    `.claude/harness.json` (a Vite app keeps its routes in code, even with a
    `src/pages/` or `app/` folder), or Next.js with no `app/`/`pages/`;
  - `shared file changed` — a file every page depends on (root layout,
    middleware, `next.config.*`, a global stylesheet, `package.json`, a
    lockfile), or a file one of them imports;
  - `route handler changed` — a `route.*` handler or `pages/api/**`, or a
    file one imports: pages call it by URL, which no import shows;
  - `unmapped file changed` — a changed file that reaches no page
    (`tailwind.config.*`, a `public/` asset, a file nothing imports);
  - `import map failed` — no `typescript` package, or version 7.0, which has
    no API to read code with (6 and 7.1 do). The safe direction, not an error;
  - with `pageFiles` also `no app entry found` (no `index.html` with a script,
    no `react-router.config.*`), `unreadable file imported` (`.vue`, `.svelte`,
    `.astro`, `.mdx`) and `unresolved import`: the app loads something the
    script can't follow. Mostly an alias written in `vite.config` alone: tell
    the human once that `paths` in `tsconfig.json` fixes it.

  **With `pageFiles`** the script goes from a changed file up to the first page
  file and picks the scenarios whose `// pageFiles:` line names it. What gets
  past the pages, to the router or the layout, is on every page: `shared file
  changed`. `pagesWithoutScenario` in its answer goes into the report: changed
  pages no scenario opens. Something a page file exports besides the page isn't
  followed.

  A change that leaves the app alone (tests, documents, CI) is `affected`
  whatever the framework. Docs, `*.d.ts`, tests and files only tests import, and `.claude/`,
  `.husky/`, `.github/`, `openspec/` decide nothing. A scenario without a
  `// pages:` list (with `pageFiles`: a `// pageFiles:` list of files that are
  still pages), or with an empty one, is always in `files`; so is one
  that imports a changed file, such as a shared helper.

On early runs this change has no scenarios of its own yet (`web-qa` records
on the last group), so the ordinary run is skipped; old flows those runs
touched are caught by the last run's affected set, which sees the whole
change.

## A quick change

The `quick-change` skill replays once, before its push. Its own `harness depth`
printed which scenarios:

- `scenarios=affected` → as on a last run, with `--base <main>` and one flag
  more:
  ```bash
  node "<skill folder>/scripts/affected-scenarios.mjs" --base <main> --dir '<dir>' --change '<slug>' --package-updates --framework '<framework>'
  ```
  The flag lets a minor or patch update count as an edit of the files that
  import the package; a linter or another developer's tool touches no page.
  Still `full` when that would be a guess: `shared package updated` (`next`,
  `react`), `unmapped package updated` (no file imports it).
- `scenarios=full` → the whole `<dir>`, without the script. In the log:
  `--scope full --scope-reason 'code of the app changed'`.

Everything below holds for it as for a last run: `<parent>` is `<main>`, and
"the group's commit" in rule 5 is the commit `web-qa` ran on.

## When to skip (closed list, first match wins)

1. No `tests.e2e` block, or `replayBeforePush` is `false` →
   `e2e not configured`.
2. `<dir>` missing or holds no scenario file → `no recorded scenarios`.
3. An ordinary run and no file in `<dir>` carries `@<change-slug>` →
   `no scenarios for this change`. Never on the last run.
4. Every path in the diff ends in `.md` → `docs only`. The diff is the
   run's own, `git diff --name-only <parent>..HEAD`, except on the last run:
   there it is the whole change's, the range `task-base` printed. Do **not**
   use step 1's `trivialDiffPaths`: it holds `*.css`, `*.svg` and `public/**`,
   and a style change breaks flows. No line-count threshold either.
5. `web-qa` ran in this run with verdict `clean`, and every path in
   `git diff --name-only <the group commit web-qa's pass went into>..HEAD`
   ends in `.md` (or there is none) → `replayed by web-qa`. Only `clean`:
   `web-qa` replays the scenarios before its manual pass, so a fix from its
   own `debug-loop` lands after that replay — a `confirmed` pass means code
   the older scenarios never ran against. Compare from the group's commit,
   not from `web-qa` itself: a `clean` `web-qa` runs before that commit, on
   the very code it then holds. A `code-review` fix after it is code
   `web-qa` never saw, so the replay runs.
6. Last run, and the script's `files` is empty → `no affected scenarios`.

Each skip writes one log line, `verdict` `skipped` (below), and goes on to
push.

## The replay

1. **Environment check.** `tests.e2e.preflight` set → `<runCmd> <preflight>`
   first. Non-zero → an environment failure, not an app one: tell the human
   in one line what is wrong with the environment, log `confirmed` with
   `failureKind` `environment`, do not push, do **not** start `debug-loop`.
2. **Run.** Always name `<dir>` or the script's files on the command line:
   without it Playwright takes `testDir` from its config and can run the
   project's other e2e tests, or miss the recorded ones. Both a path and
   `--grep` are regular expressions matched as substrings, so the tag needs
   a boundary — `@add-login` must not match `@add-login-v2`:
   ```bash
   # ordinary run
   <command> <dir> --grep "@<change-slug>(?![\w-])" --grep-invert "<exclude>"
   # last run, scope "affected"
   <command> <file-1> <file-2> … --grep-invert "<exclude>"
   # last run, scope "full"
   <command> <dir> --grep-invert "<exclude>"
   ```
   `<exclude>` is `(<externalTag>)(?![\w-])` from the settings — never type
   `@external` in yourself. When `tests.integration.healthCheck` is missing
   or fails (run it with its output to `/dev/null`: a stack's status command
   can print its keys), it is `(<externalTag>|@local-stack)(?![\w-])`, and the report
   says how many scenarios were left out, with the reason
   `local services down`. This step never starts a server: the config's
   `webServer` does, or reuses a running one.
3. **Tell the environment apart from the app** before calling anything a
   failure:
   - Output says `No tests found` → run `<command> <dir> --list`. It finds
     nothing either → `testDir` doesn't cover `<dir>`: an environment
     failure, one line — "testDir in playwright.config doesn't cover
     `<dir>` — fix the config". It does find tests → the filter left none
     (every matching one is external or local-stack): skip with
     `no scenarios for this change` (ordinary run) or
     `no affected scenarios` (last run).
   - `ECONNREFUSED` on the first navigation → an environment failure:
     "playwright.config has no webServer — start the app or add webServer".

   Either way: `failureKind` `environment`, no push, no `debug-loop` —
   there is nothing wrong in the code to fix.
4. **All passed** → log `clean`, go to push.
5. **Something failed** → the same as a `web-qa` failure: `debug-loop`,
   bounded by `maxFixAttempts`; each fix its own commit on the run's
   branch; after it, the project's typecheck/lint/tests again, then this
   replay again. A stale scenario (a renamed button, a changed flow) is the
   same kind of failure — never delete a scenario to turn it green.
   `maxFixAttempts` exhausted → report-only, as for `code-review`: every
   group is already committed, so there is no task line for a `blocked`
   marker. Do not push; report each attempt's hypothesis.
6. **Green after `debug-loop` fixes** → nobody has reviewed those commits:
   step 2's `code-review` ran before them. Run
   `sdd-harness-web-ykryshtopa:code-review` again on the range this prints, and
   handle its findings as in step 2:
   ```bash
   node "<skill folder>/scripts/harness.mjs" marked --name pre-replay
   ```
   If that fixes something in a new commit, replay once more (0 tokens);
   red → report-only, no push, no second round of `debug-loop`. Green →
   push. Green on the first replay → no commits, no second `code-review`.

## The log line

One line per step 3a, written once its outcome is final. The three usual ones:

```bash
node "<skill folder>/scripts/harness.mjs" log --change '<change-slug>' --group '<groups>' --gate e2e-replay --verdict skipped --skip-reason '<reason>'
node "<skill folder>/scripts/harness.mjs" log --change '<change-slug>' --group '<groups>' --gate e2e-replay --verdict clean --tokens 0 --since-mark pre-replay --scope change --scenarios <files run>
node "<skill folder>/scripts/harness.mjs" log --change '<change-slug>' --group '<groups>' --gate e2e-replay --verdict confirmed --tokens null --tokens-note 'debug-loop ran in this session' --since-mark pre-replay --scope affected --scenarios <files run> --failure-kind app --fix-iterations <n>
```

`--scope` is `change`, `affected` or `full`; `full` also takes
`--scope-reason`. `confirmed` whenever a failure was found along the way, even
if `debug-loop` fixed it. Tokens are `0` when `debug-loop` never ran, since a
replay is a shell command, and `null` with a note after it. Add `--escalated`
when it ran out of attempts.
