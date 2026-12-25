# Permissions template (merge into `.claude/settings.json`)

`init-harness` merges this into the target repo's `.claude/settings.json`
under the top-level `"permissions"` key, as a **sibling** of `"hooks"` — not
inside it. Never overwrite an existing `permissions` block wholesale; merge
array entries, de-duplicating.

Substitute `{{PACKAGE_MANAGER}}` with the detected command (`yarn`/`npm run`/
`pnpm`), `{{BUILD_DIR}}` with `dist` (Vite) or `.next` (Next.js),
`{{SERVE_SCRIPT}}` with the framework's serve-the-build script (`preview` for
Vite, `start` for Next.js), `{{LOCKFILE}}` with the detected lockfile
(`yarn.lock`/`package-lock.json`/`pnpm-lock.yaml`), `{{DEV_SERVER_URL}}`
with the manifest's `devServerUrl`, and `{{TEST_RUNNER_CMD}}`
with the detected `testRunner`'s single-run command (`vitest run` for vitest,
`jest` for jest). For any other runner, drop that line rather than guessing a
command. Write the `npx playwright test` line only when `@playwright/test` is
in `devDependencies`; otherwise drop it. Do not leave literal placeholders in the written file.

```json
{
  "permissions": {
    "allow": [
      "Bash({{PACKAGE_MANAGER}} typecheck:*)",
      "Bash({{PACKAGE_MANAGER}} lint:*)",
      "Bash({{PACKAGE_MANAGER}} dev:*)",
      "Bash({{PACKAGE_MANAGER}} build:*)",
      "Bash({{PACKAGE_MANAGER}} {{SERVE_SCRIPT}}:*)",
      "Bash({{PACKAGE_MANAGER}} test:*)",
      "Bash({{PACKAGE_MANAGER}} test:run:*)",
      "Bash({{PACKAGE_MANAGER}} test:coverage:*)",
      "Bash(npx {{TEST_RUNNER_CMD}}:*)",
      "Bash(npx playwright test:*)",
      "Bash(npm info *)",
      "Bash(npx --no-install openspec:*)",
      "Bash(openspec:*)",
      "Bash(cd:*)",
      "Bash(curl -s {{DEV_SERVER_URL}})",
      "Bash(which:*)",
      "Bash(mkdir:*)",
      "Bash(echo:*)",
      "Bash(sleep:*)",
      "Bash(kill:*)",
      "Bash(git commit:*)",
      "Bash(git merge:*)",
      "Bash(git checkout *)",
      "Bash(git switch:*)",
      "Bash(git status:*)",
      "Bash(git diff:*)",
      "Bash(git fetch:*)",
      "Bash(git pull --ff-only:*)",
      "Bash(git ls-remote:*)",
      "Bash(git add:*)",
      "Bash(git push:*)",
      "Bash(git branch:*)",
      "Bash(git rev-parse:*)",
      "Bash(git log:*)",
      "Bash(gh pr create:*)",
      "Bash(gh pr view:*)",
      "Bash(gh pr list:*)",
      "Bash(node \"/*/opsx-apply-git/scripts/progress.mjs\" *)",
      "Bash(node \"/*/opsx-apply-git/scripts/spec-files.mjs\" *)",
      "Edit(./.claude/docs/**)",
      "Edit(./.claude/harness.json)"
    ],
    "deny": [
      "Read(**/.env)",
      "Read(**/.env.*)",
      "Edit(**/.env)",
      "Edit(**/.env.*)",
      "Read(**/*.pem)",
      "Read(**/*.key)",
      "Read(**/id_rsa)",
      "Read(**/id_ed25519)",
      "Read(~/.ssh/**)",
      "Read(~/.aws/**)",
      "Bash(cat .env:*)",
      "Bash(rm -rf:*)",
      "Bash(rm -fr:*)",
      "Bash(rm -r -f:*)",
      "Bash(rm -f -r:*)",
      "Bash(rm --recursive:*)",
      "Bash(find . -delete:*)",
      "Bash(git clean:*)",
      "Bash(git reset --hard:*)",
      "Bash(npm install:*)",
      "Bash(npm i:*)",
      "Bash(npm add:*)",
      "Bash(pnpm add:*)",
      "Bash(pnpm install:*)",
      "Bash(pnpm i:*)",
      "Bash(yarn add:*)",
      "Bash(bun add:*)",
      "Bash(bun install:*)",
      "Bash(bun i:*)",
      "Bash(screencapture:*)",
      "Read(./node_modules/**)",
      "Read(./{{BUILD_DIR}}/**)",
      "Read(./coverage/**)",
      "Read(./{{LOCKFILE}})"
    ]
  }
}
```

## Notes on generalization from the original project

- The source repo (Vite, yarn-only) denied `Read(./yarn.lock)` specifically.
  Here it's whichever lockfile `init-harness` detected — always deny reading
  the lockfile, not just the yarn one, since it's large and rarely relevant
  to a task.
- Every package manager's dependency-adding command stays in `deny`
  **regardless of which one this project actually uses** (defense in depth —
  an agent can't route around the install-command block by invoking a
  different package manager than the one detected). "Every" has to mean
  every *spelling*, not one entry per tool: `npm add` is an alias of
  `npm install`, `pnpm install <pkg>` and `pnpm i <pkg>` add a package just
  like `pnpm add` does, and `bun` is a fourth package manager an agent can
  reach for even in a repo that has never used it. A list that blocks
  `npm install` but not `npm add` isn't defense in depth; it's a speed bump
  with a marked detour.
- One asymmetry is deliberate and worth knowing about: `yarn install`
  (restore from lockfile) stays allowed because yarn can't add a package
  that way, while `npm install` / `pnpm install` are denied even though
  they're also the restore spelling for those tools — there, the same
  command does both jobs, and blocking dependency changes wins over
  convenience. If a restore is genuinely needed, run it yourself in a
  terminal.
- The OpenSpec entry is spelled `npx --no-install openspec` on purpose. The
  package this harness installs is `@fission-ai/openspec`; the bare
  `openspec` name on npm belongs to somebody else. Where the devDependency
  is missing (a fresh clone, a branch from before it), plain `npx openspec`
  would download and run that other package, without a prompt.
  `--no-install` fails instead, which is the right answer: install the
  project's dependencies first. Every skill here spells it this way.
- `{{BUILD_DIR}}` is `dist` for Vite, `.next` for Next.js — read the detected
  framework from Step 1, don't hardcode one.
- `{{SERVE_SCRIPT}}` is the same story one level less obvious: the script
  that serves an already-built app is `preview` on Vite and `start` on
  Next.js. This entry used to say `preview` outright, which on a Next.js
  project left a dead allow rule for a script that doesn't exist while the
  one that does prompted every time. Nothing in this harness *runs* either —
  no gate needs them, and the manifest tracks only `dev`/`typecheck`/`lint`/
  `testCoverage` plus the optional integration script — so this is
  convenience, not correctness. Substitute it
  from the detected framework anyway: a template that claims to detect the
  stack shouldn't ship one framework's script name to the other.
  If the project's script is named something else entirely, use its real
  key — the same "never invent a script name" rule as everywhere else. If
  the project has no such script (a library, an app that's never served from
  its own build), drop the line rather than writing a name that resolves to
  nothing.
- `{{TEST_RUNNER_CMD}}` exists because agents run a single test file
  directly (`npx vitest run src/foo.test.ts`) far more often than the whole
  suite, and the `test:*` script entries above don't match that spelling, so
  every such run used to prompt. It is written with `npx` whatever the
  package manager: `npx` runs the locally installed binary the same way under
  yarn, npm and pnpm, and one spelling keeps the list narrow. Only the
  runner's own single-run form is allowed, never `npx:*`, which would allow
  any package on the registry. An unknown runner gets no line, by the same
  "never invent a script name" rule as `{{SERVE_SCRIPT}}`.
- `Bash(npx playwright test:*)` (0.11.0) lets the scenario replay run
  without a prompt on every push. It is `test` only, never
  `npx playwright:*`: `npx playwright install` downloads browsers onto the
  user's machine, and that stays the user's call.
- `Bash(cd:*)` does not make `cd <repo> && <write>` run without a prompt.
  Claude Code checks a compound command that combines `cd` with a write
  operation itself, before any allow rule, and always asks ("Compound command
  contains cd with write operation - manual approval required to prevent path
  resolution bypass"). No allow entry changes that. The fix is not to write
  the `cd` at all: the session already starts in the repo root, which the
  pointer block's Shell line (Step 9) tells the agent. Don't respond to these
  prompts with broader allows such as `Bash(printf:*)`, `Bash(tee:*)`,
  `Bash(sh -c:*)` or `Bash(python3:*)`. Each one can write any file, so each
  one routes around the `deny` list below.
- `deny` always wins: Claude Code checks deny rules first, then ask, then
  allow, so an `allow` entry never lifts a matching `deny`. What a broad
  `allow` does is open a way around: `Bash(node -e:*)` reads `.env` without
  matching any `Read(...)` rule. That is why `allow` stays narrow. This list
  is not the same thing as the `.claudeignore` file from Step 7 below — see
  that step's notes for why both exist.
- `Bash(git commit:*)`, `Bash(git merge:*)` and `Bash(git push:*)` (0.13.1)
  are what lets a run commit and push without a prompt. The plugin's git
  hooks only add questions on top (main branch, force-push, secrets, a very
  large commit, a skipped git hook); they never approve a command. Claude
  Code checks each part of a chained command on its own, so
  `git commit … && <something else>` still prompts for the something else.
- `Bash(node "/*/opsx-apply-git/scripts/progress.mjs" *)` and the same line
  for `spec-files.mjs` (0.13.2) are the plugin's own scripts: one writes
  `PROGRESS.md`, the other keeps the spec out of the code PR and never pushes.
  The first `*` stands for the install path, which differs per machine and
  version. The rule matches one line only, and the leading `"/` keeps
  `node -e` out. Write it as it is, quotes included.
- `Bash(git switch:*)` (0.13.2) sits next to `Bash(git checkout *)` because
  both spellings create a branch; with only one allowed, the other prompted.
- **Path rules are written as `Edit(...)`, never `Write(...)`.** Claude Code
  checks file permissions against `Edit(path)` and `Read(path)` rules only:
  a `Write(path)` rule is accepted, never consulted, and produces a startup
  warning in every session ("is not matched by file permission checks — only
  Edit(path) rules are"). `Edit(path)` covers every file-editing tool,
  `Write` included, so one entry per path is both correct and sufficient.
- The scoped `Edit` entries cover the two things this harness
  actually rewrites in a target repo: `.claude/docs/**` (written by
  `init-harness`, kept current by Gate 6) and `.claude/harness.json` (the
  stack manifest, same). They used to grant `.claude/skills/**` instead —
  a leftover from the original project, where the harness's skills were
  vendored into the repo. In this plugin they live inside the plugin, so a
  target repo has no `.claude/skills/` the harness owns; granting unprompted
  writes there only handed the agent a way to author skill files that steer
  every later session in that repo. Everything else `init-harness` writes
  once (`.claude/settings.json`, `.claudeignore`, `CLAUDE.md`, `.husky/**`)
  is deliberately left to prompt — a scaffolder that runs a handful of times
  over a repo's life asking before it edits your instruction file is the
  correct amount of friction.
- `allow` deliberately excludes `Bash(node -e:*)`, `Bash(node -p:*)`,
  `Bash(cat:*)`, `Bash(for *)`, and bare `Write`/`Edit`: each is a generic
  enough primitive to read or overwrite any file in the repo — including
  `.env`, `.git/hooks/*`, and `.claude/settings.json` itself — which routes
  straight around the `deny` list above and the scoped `Edit(...)` entries. If an agent needs to read a file, it has the `Read`
  tool (subject to `deny`); it doesn't need `cat` or `node -e` as well.
- `curl` is allowed for one exact command, `curl -s {{DEV_SERVER_URL}}`,
  the one `web-qa` polls the dev server with. No `*` at the end: anything
  after the address could be a second address or `-d @file`, which sends a
  file to any host. A dev server that moved to another port prompts once.
- `Bash(pkill -f:*)` is gone (0.13.1): nothing here uses it, and a loose
  pattern stops programs the agent never started. `web-qa` stops its own dev
  server with `kill <pid>`.
- `Bash(rm -rf:*)` alone doesn't catch `rm -fr`, `rm -r -f`, `find . -delete`,
  or `git clean`/`git reset --hard` — added as explicit entries. This is
  still prefix matching, not semantic analysis: `Bash` deny rules match the
  start of the command string, so e.g. `find . -type f -delete` (flag before
  `-delete`) or `rm -v -rf` slip past the literal forms above.
  Treat this whole `Bash` deny list as a speed bump that catches the common
  spellings, not a sandbox that catches every equivalent invocation — a
  determined or careless agent can still construct a destructive command
  these entries don't match.
