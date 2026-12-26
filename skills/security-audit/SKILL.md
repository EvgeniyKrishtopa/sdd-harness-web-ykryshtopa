---
name: security-audit
description: Deep security audit of the whole project, one area, or the current branch, on demand — maps every entry point, traces each from the caller to the data, and reports holes with the attack, the damage and the fix; changes nothing. Slow and expensive (Opus at xhigh effort), so use it only when the user explicitly asks for a security audit, never as a step of implementing a change and never for an ordinary look at a diff before a push — that is code-review. Use for "проверь безопасность проекта", "глубокий аудит безопасности", "найди уязвимости", or in English "security audit", "deep security check", "find vulnerabilities in this project".
argument-hint: "[path | branch]"
---

Audit the project's security with the `security-auditor` subagent and show
the user what it found.

## Not a step of the change process

This is **not** one of this project's review gates. No other skill or hook
calls it, it blocks no commit, push or PR, and it writes nothing to the
harness log. A change is finished without it; its own security check is
`deep-reviewer`, inside `code-review`. If you got here while implementing a
change and the user did not ask for an audit, stop and go back.

## Step 1 — Scope

- **A path or an area** ("the payments part") → those files, plus whatever
  they call.
- **`branch`, or "my changes"** → the files changed since the branch left
  its parent, committed or not, plus whatever they call. The parent is the
  one `.claude/docs/git-conventions.md` describes; no such file → the
  repository's default branch.
- **Nothing named** → the whole repository.

Don't ask which: name the scope you took in one line, say the audit is slow
and runs on Opus, and start.

## Step 2 — Facts a tool can give

Collect these first and hand them to the agent:

1. **Known vulnerable dependencies** — the audit command from
   `.husky/pre-push`. No hook → the package manager's own: `npm audit`,
   `pnpm audit`, `yarn audit` (1.x) or `yarn npm audit` (2.x or higher). It
   exits non-zero when it finds something; that is a result, not a failure.
   It couldn't run (no network, no lockfile) → go on, and say so in the
   report.
2. **Secret files ever committed** — names only, never contents:

   ```bash
   git log --all --diff-filter=A --name-only --format= -- \
     '*.env' '*.env.*' '*.pem' '*.key' '*.p12' '*id_rsa' '*id_ed25519' | sort -u
   ```

   Deleting such a file later doesn't take it out of the history. A shallow
   clone (`git rev-parse --is-shallow-repository` prints `true`) shows only
   part of it: say so.

## Step 3 — Delegate

One `security-auditor` run (`Agent` tool). **Pass no `model`**: the agent's
own frontmatter sets Opus at `xhigh` effort, and `.claude/harness.json` has
no key for it on purpose. Give it:

- the scope from step 1 and the facts from step 2;
- `framework` and `disabledRules` from `.claude/harness.json` — no manifest
  → none, the audit works in a project that was never set up;
- the folder with the project's decisions (`docs/decisions/` or
  `docs/adr/`), if there is one, so a risk the team accepted in writing is
  listed as accepted.

## Step 4 — Check and show

Open the cited lines of every CONFIRMED finding before showing it. The code
doesn't say what the finding claims → show it as PLAUSIBLE, with the reason.

Then show the whole report at once, worst first, without shortening it to
a summary: every finding keeps its `SA-` code (the user disputes it or
switches it off by that code) and what was checked to disprove it, and the
**Entry points** table, **Not covered** and `reviewConfidence` stay in full —
what wasn't read is not clean. A leaked secret goes on top: it has to be replaced at the provider, because removing it from
the code or the history doesn't make it safe again.

Keep the report in the chat. It is a list of open holes: write it to a file,
an issue or a PR only when the user asks, and then say who will be able to
read it.

## Step 5 — Fixing is the user's choice

Fix nothing on your own. Ask which findings to fix, then:

- a small fix in one place → a chore run of `opsx-apply-git`;
- a fix that changes behaviour, data or several layers → a change through
  `opsx-propose-review`, with the finding's **Test** as an acceptance
  criterion;
- a finding the user disputes → drop it; a risk they accept →
  `record-decision`, so the next audit lists it as accepted.

A project without this harness set up → fix directly, one finding at a time,
each with its test. Afterwards offer to audit the fixed files again, not the
whole project.
