# §1 — which branch is the parent

Read this when §1 step 1 starts on the main branch or on a branch that
looks like a leftover group branch, for §1 step 3 and §2 step 1 on every run,
and when a sync of the parent fails. All of them decide where the next group is cut and where its PR goes, so they act
on facts git or the forge can show, never on a guess.

## On the main branch (§1 step 1)

`PROGRESS.md`'s `## PR target` points to it → it is the parent, go on.
Otherwise select the change first (§2 step 1), then look for its branch:

```bash
git fetch origin
git branch -a --format='%(refname:short)' --list '*/<change>'
```

- One branch (`<type>/<change>` and its `origin/` copy are one) →
  `git switch <type>/<change>`.
- None → `git pull --ff-only origin <main>`, then
  `git checkout -b <type>/<change>` and `git push -u origin <type>/<change>`.
- Two different branches → ask which one is the parent.

The first two need no question: say in one line which branch you switched to
or created, and go on.

## A leftover group branch (§1 step 1)

A batch, group or archive branch this skill cut earlier, or a
`chore/spec-*` branch. Check its PR before asking anything. Read `forge` from `.claude/harness.json`; if the
file is missing, stop the way §1 step 2 says.

`forge` is `"github"` or absent → `gh pr view --json state,baseRefName`
on the branch:

- `MERGED` → `git switch <baseRefName>` — that is the parent — and say so
  in one line: `Branch <group> is merged into <baseRefName>; switched to
  <baseRefName>.` Then go on. A change with no pending tasks left goes
  to §5 with this PR as the run's PR — unless it was a `chore/spec-*` PR,
  which is no run: go on to §2.
- `OPEN` on a `chore/spec-*` branch → its `<baseRefName>` is the parent.
  Switch to it and go on: an open spec PR stops nothing.
- `OPEN` on a run's branch → that run waits for its review. Look for comments
  on the PR, `pr-comments.md`. None → say the PR waits for a merge and stop;
  the user wants the next run now → its `<baseRefName>` is the parent.
- `CLOSED`, no PR for the branch, or `forge` `"other"` → stop and ask which
  branch is the real parent.

Switch only on `MERGED`: the PR's own base is the one fact that says where
the group's work went, and a wrong guess sends the next run to the wrong
branch.

## The parent can't be fast-forwarded (§3, "Syncing the parent")

The local parent has commits `origin/<parent>` lacks. A run's PR merged with
squash or rebase doesn't cause this: the local parent never held that run's
commits. Find out whether they are upstream in another form:

1. `git log --oneline origin/<parent>..<parent>` lists them;
   `git cherry origin/<parent> <parent>` marks each one: `-` the same change
   is upstream, `+` it isn't. A merge commit isn't listed by the second.
2. Every commit of the log has a `-` → nothing would be lost. Show the list
   and ask the human to type `! git reset --keep origin/<parent>` in the
   prompt. They ran it → pull again, go on.
3. Anything else (a `+`, a commit missing from the second list, a pull that
   failed for another reason) → show what you found, stop and ask.

## A parent already in the main branch (§1 step 3)

A parent merged into main and left behind keeps old code: a group cut from
it builds on that. Skip this when the parent is the main branch itself.

In one call, since a variable doesn't survive to the next one:

```bash
git fetch origin
main=$(git symbolic-ref --short refs/remotes/origin/HEAD 2>/dev/null \
  || git ls-remote --symref origin HEAD | awk '/^ref:/{sub("refs/heads/","",$2); print "origin/"$2; exit}')
echo "main: $main"
git merge-base --is-ancestor <parent> "$main" \
  && { ! git rev-parse -q --verify "origin/<parent>" >/dev/null \
       || git merge-base --is-ancestor "origin/<parent>" "$main"; } \
  && git rev-list --count "<parent>..$main"
```

No main branch printed (no `origin`), or nothing or `0` after it → nothing to
do; go on. A number above 0 → the parent, local and on `origin`, is all in
main, and main has moved on. That is true of a merged parent, but
also of a fresh one with no commits of its own yet: cut from main, nothing
committed, and something else merged into main since. So:

- `PROGRESS.md`'s `## PR target` has a line for this parent → follow it,
  no question.
- Otherwise find out whether a PR from the parent was ever merged into
  main. `.claude/harness.json`'s `forge` is `"github"` or missing →
  ```bash
  gh pr list --head "<parent>" --base "<main, without origin/>" --state merged --json number --jq length
  ```
  Above 0 → merged: recommend "main". `0` → never merged, only behind:
  recommend "catch up". `forge` is `"other"`, or `gh` fails → recommend
  nothing.
- Ask (`AskUserQuestion`), the recommended option first:
  - **Send PRs into main** — this change's PRs go into the main branch;
  - **Catch the parent up to main** — on the parent,
    `git pull --ff-only origin <main, without origin/>`, then
    `git push origin <parent>` if `origin/<parent>` exists. Always a
    fast-forward: the check above already proved the parent is an
    ancestor of main;
  - **Keep the parent as it is.**

  Record "main" and "keep" with the script, never by hand. `<skill folder>`
  is the folder above the one you read this file from — write its full path,
  without `..`; a reference file gets no `${...}` substitution, so a
  plugin-root variable would run `node "/skills/..."` and record nothing:
  ```bash
  node "<skill folder>/scripts/progress.mjs" pr-target --parent '<parent>' --target '<chosen branch>'
  ```
  "Catch up" records nothing: run the check again afterwards — it prints
  `0`, and the flow goes on from the parent.
- No answer → stop. Never cut a group from this parent without one.

Main chosen → `git switch <main, without origin/>`. From here it is the
parent for the rest of this flow: syncing, the group branch, the run's PR.

The check sees a parent merged with a merge commit or fast-forward. A parent
squash- or rebase-merged into main has new commit hashes there, so git
cannot tell it is merged and the check stays silent: the run goes on from
the parent, as before 0.12.0.

## Where the spec is (§2 step 1)

The spec and the code go in separate PRs, both into the parent. The code
never waits for the spec's merge, either PR may merge first, and the code PR
never carries the spec's files. On the synced parent, look for a spec PR of
this change that is still open:

```bash
gh pr list --state open --limit 200 --json number,headRefName \
  --jq '.[] | select(.headRefName | test("^chore/spec-<change>(--[0-9]+)?$")) | "\(.number) \(.headRefName)"'
```

- **None** → the spec is on the parent. Ticks in `tasks.md` are committed
  with the code, as `SKILL.md` says.
- **One** (several → the highest revision) → take the spec from its branch,
  before anything reads it; see below.
- **None, but the spec isn't on the parent or has uncommitted edits** (ticks
  and `blocked`/`deferred` markers don't count) → open the spec PR first, per
  `../../opsx-propose-review/references/spec-pr.md`, then take it.

`forge` `"other"`, or `gh` fails → the spec is on the parent → as with none;
it isn't → take it from the change's `chore/spec-*` branch.

### A run with the spec taken from its branch

`<skill folder>` as in "A parent already in the main branch" above; each call
on one line:

```bash
node "<skill folder>/scripts/spec-files.mjs" take --change '<change>' --branch '<spec branch>'
node "<skill folder>/scripts/spec-files.mjs" save --change '<change>' --message '<commit message>'
node "<skill folder>/scripts/spec-files.mjs" drop --change '<change>'
```

1. `take` puts `openspec/changes/<change>/` on disk, uncommitted. Then go on
   as usual: cut the run's branch from the parent, read, implement.
2. Never stage that folder on the run's branch. Wherever a skill commits a
   file in it (a group's ticks, a `blocked` marker, a debug record, a
   scaffold map), commit the other files as usual and run `save` for the
   folder: it commits on the spec branch, and you stay where you are.
3. Before the run's PR opens, run the `gh pr list` above again:
   - still open → `git push origin <spec branch>`;
   - merged meanwhile → `drop --change '<change>' --unsaved`,
     `git fetch origin`, `git merge --no-edit origin/<parent>`, then make this
     run's edits again (its ticks and markers) and commit them with the code.
4. `drop` is the run's last step, also when it stops early (`save` and the
   push first): files left behind would block the next sync of the parent.

Exit 1 → the printed line says why; fix that, never copy the files by hand.
