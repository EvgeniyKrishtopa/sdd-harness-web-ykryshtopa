# Step 2c — setting the OpenSpec workflow list

Read this only when Step 2c found a `workflows` list other than `propose`
and `explore`.

## Why two workflows

`propose` drafts a change's artifacts; `explore` is for thinking a problem
through before there is a change. Implementing, revising and archiving are
this plugin's `opsx-*` skills, so OpenSpec's `apply` and `update` would
compete with them, and every extra skill description takes up context.
OpenSpec also installs its `openspec` router skill; the workflow list cannot
switch it off.

## This setting is global — never change it silently

It lives in `~/.config/openspec/config.json` (or
`$XDG_CONFIG_HOME/openspec/config.json`), not in this repo. A teammate or a
CI runner does not get it from a clone, and changing it affects **every
other OpenSpec project** on the machine: the next `openspec update` there
removes the deselected skills.

## The procedure

Say which workflows are extra or missing and that the setting is global, then
ask with `AskUserQuestion`:

- **They run it** — `npx --no-install openspec config profile` in their own terminal (an
  interactive multi-select), selecting `propose` and `explore`.
- **You write it** — only with their explicit go-ahead, set `profile` to
  `"custom"` and `workflows` to `["propose", "explore"]` in that file,
  keeping its other keys.
- **Leave it as is** — a valid answer. Go on; extra skills only cost
  context. If `propose` is missing, `opsx-propose-review` uses the CLI.

After a change, run `npx --no-install openspec update` in the repo root if `openspec/`
already exists, then go back to Step 2d.
