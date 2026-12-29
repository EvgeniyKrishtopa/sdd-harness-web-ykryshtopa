# Permissions template

Two blocks, for two files of the target repo. Both go under the top-level
`"permissions"` key, as a **sibling** of `"hooks"`. Never overwrite an
existing `permissions` block; merge array entries, de-duplicating.

## 1. `.claude/settings.json`: shared by the team

Substitute `{{PACKAGE_MANAGER}}` with the detected command (`yarn`/`npm run`/
`pnpm`), `{{BUILD_DIR}}` with the manifest's `buildDir` (none → drop the line),
`{{SERVE_SCRIPT}}` with the project's serve-the-build script (`preview` for
Vite, `start` for Next.js, `start:prod` for Nest), `{{LOCKFILE}}` with the
detected lockfile (`yarn.lock`/`package-lock.json`/`pnpm-lock.yaml`), and
`{{TEST_RUNNER_CMD}}` with the detected `testRunner`'s single-run command
(`vitest run` for vitest, `jest` for jest). For any other runner, drop that
line rather than guessing a command. Write the `npx playwright test` line only
when `@playwright/test` is in `devDependencies`. Do not leave literal
placeholders in the written file.

`typecheck`, `lint`, `dev` and `test:coverage` below stand for the four roles
in the manifest's `scripts`: write the keys this project really has
(`start:dev`, `test:cov`), and drop a line whose script doesn't exist.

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
      "Bash(mkdir -p *)",
      "Bash(git add:*)",
      "Bash(git commit:*)",
      "Bash(git merge:*)",
      "Bash(git switch:*)",
      "Bash(git checkout -b *)",
      "Bash(git checkout --no-track -b *)",
      "Bash(git fetch:*)",
      "Bash(git pull --ff-only:*)",
      "Bash(git push:*)",
      "Bash(gh pr create:*)",
      "Bash(gh pr view:*)",
      "Bash(gh pr list:*)",
      "Bash(gh pr checks:*)",
      "Bash(gh run view:*)"
    ],
    "ask": [
      "Bash(gh pr merge:*)",
      "Bash(git push *--force*)",
      "Bash(git push -f*)",
      "Bash(git push * -f*)",
      "Bash(git push *--delete*)",
      "Bash(git push -d *)",
      "Bash(git push * -d *)",
      "Bash(git push * :*)",
      "Bash(git branch -d *)",
      "Bash(git branch -D *)",
      "Bash(git branch *--delete*)",
      "Bash(git switch -f*)",
      "Bash(git switch *--force*)",
      "Bash(git switch *--discard-changes*)",
      "Bash(git switch -C *)",
      "Bash(git fetch *--upload-pack*)"
    ],
    "deny": [
      "Read(**/.env)",
      "Read(**/.env.*)",
      "Edit(**/.env)",
      "Edit(**/.env.*)",
      "Read(**/*.pem)",
      "Read(**/*.key)",
      "Read(**/*.p12)",
      "Read(**/id_rsa)",
      "Read(**/id_ed25519)",
      "Read(~/.ssh/**)",
      "Read(~/.aws/**)",
      "Read(~/.gnupg/**)",
      "Read(~/.config/gh/**)",
      "Read(~/.npmrc)",
      "Read(~/.netrc)",
      "Edit(~/.ssh/**)",
      "Edit(~/.aws/**)",
      "Edit(~/.gnupg/**)",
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
      "Bash(npx -y:*)",
      "Bash(npx --yes:*)",
      "Bash(npx -p:*)",
      "Bash(npx --package*)",
      "Bash(npm exec:*)",
      "Bash(npm x:*)",
      "Bash(pnpm dlx:*)",
      "Bash(yarn dlx:*)",
      "Bash(bunx:*)",
      "Bash(bun x:*)",
      "Bash(screencapture:*)",
      "Read(./node_modules/**)",
      "Read(./{{BUILD_DIR}}/**)",
      "Read(./coverage/**)",
      "Read(./{{LOCKFILE}})"
    ]
  }
}
```

## 2. `.claude/settings.local.json`: this machine only

These rules let the plugin's own scripts run without a prompt. They name the
plugin's exact folder, which differs per user and per plugin version, so they
don't belong in the shared file. Substitute `{{PLUGIN_ROOT}}` with the path
`init-harness/SKILL.md` Step 6 gives.

```json
{
  "permissions": {
    "allow": [
      "Bash(node \"{{PLUGIN_ROOT}}/skills/opsx-apply-git/scripts/harness.mjs\" *)",
      "Bash(node \"{{PLUGIN_ROOT}}/skills/opsx-apply-git/scripts/progress.mjs\" *)",
      "Bash(node \"{{PLUGIN_ROOT}}/skills/opsx-apply-git/scripts/changes.mjs\" *)",
      "Bash(node \"{{PLUGIN_ROOT}}/skills/opsx-apply-git/scripts/spec-files.mjs\" *)",
      "Bash(node \"{{PLUGIN_ROOT}}/skills/opsx-apply-git/scripts/affected-scenarios.mjs\" *)",
      "Bash(node \"{{PLUGIN_ROOT}}/skills/web-qa/scripts/api-request.mjs\" *)"
    ]
  }
}
```

1. First remove every `allow` rule in either file that names one of these
   scripts under another folder: an earlier version of the plugin wrote it.
2. Add `.claude/settings.local.json` to `.gitignore` if no line ignores it.
3. Every other person on the project gets the same rules by running
   `init-harness` once: with the repository already up to date, it writes this
   block and nothing else.

Never write a wildcard in place of the folder. `/*/harness.mjs` would match a
file of that name anywhere, the project's own folder included.

## What these rules do and don't do

- **Order**: deny first, then ask, then allow. An `allow` entry never lifts a
  matching `deny` or `ask`.
- **They compare the text of a command.** `rm -v -rf` or
  `find . -type f -delete` gets past the lines above, and so does a script
  that does the same thing. This catches the usual spellings and honest
  mistakes. The limit the operating system enforces is the sandbox: recommend
  `/sandbox` in the report to anyone who lets Claude work unattended.
- **Auto mode** is what new sessions start in since Claude Code 2.1.283: a
  classifier decides about commands no rule covers. `ask` and `deny` hold there
  too, so everything that needs a person's answer has to be in one of them.
- **Not in `allow`, on purpose**: `node -e`, `cat`, `sh -c`, `python3`, `tee`,
  `npx *`, `curl`, `kill`. Each one can read or write any file, send it
  somewhere, or stop a program Claude didn't start. The development server is
  started, polled and stopped by `harness.mjs server`, which touches only the
  process it started; API requests go through `api-request.mjs`, which sends
  to localhost only.
- **Also not there**: `cd`, `echo`, `which`, and the git commands that only
  read. Claude Code runs those without a rule.
- **`git checkout`** is allowed only to create a branch: `git checkout <file>`
  throws uncommitted work away. To move between branches the skills use
  `git switch`, which refuses to lose changes.
- **`Edit(./.claude/…)` rules have no effect**: Claude Code treats `.claude/`
  as protected and doesn't consult `allow` for it. For other paths write
  `Edit(path)`, never `Write(path)`, which is accepted and never matched.
- **Every package manager's add command is denied**, whichever one the project
  uses, in every spelling, together with the commands that download a package
  and run it (`npx -y`, `dlx`). `npm install` and `pnpm install` also restore
  from the lockfile; they stay denied because the same command changes
  dependencies. Plain `npx <tool>` stays usable, and this plugin's hook asks
  when the tool isn't installed in the project.
- **`npx playwright test`** is `test` only: `npx playwright install` downloads
  browsers, and that is the user's call.
- **A prompt for `cd <repo> && <write>`** comes from Claude Code itself and no
  rule removes it. The fix is not to write the `cd`; the session already
  starts in the repo root.
- **The lockfile and `node_modules`** are denied because they are large and
  rarely needed, not because they are secret.
