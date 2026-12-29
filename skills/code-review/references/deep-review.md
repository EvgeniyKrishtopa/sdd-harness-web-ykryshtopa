# The deep review: when it runs, and why on that condition

`code-reviewer` has no security rules, and reads architecture only as local
reuse and simplification. On changes that carry real risk a second reviewer,
`deep-reviewer` (rule codes `DR-01`…`DR-12`), runs on top of it.

It is a full extra delegation, usually on a larger model, so a script decides
whether the changes are worth it: the `## Risk` section of
`harness.mjs review-context`. Never ask the model whether something looks
risky: that spends exactly what the check saves.

## Its answers

- **`risk=none`** → don't spawn `deep-reviewer`, log the skip.
- **`risk=path`** or **`risk=content`** with file names → spawn it, and pass on
  the signal and the files.
- **`prefilter unavailable`** → spawn it on the whole range and say in the
  report that the check could not run. A wrong range gives an empty file list,
  which looks the same as "no risk"; treating it as one is how the only
  security review here would disappear unnoticed.

`quick-change` can also ask for it outright, with `depth=max`: no document of
such a change was reviewed before the code, so a new module or package gets its
only architecture review here.

## What counts as a signal

**By path**: sign-in, sessions, tokens, permissions, payments, migrations,
schemas, uploads; workflow and deployment files (`.github/workflows/`,
`Dockerfile`, `vercel.json`); files that answer requests from outside
(middleware, controllers, resolvers, `routes/`, `pages/api/`, `+server.ts`).
Words are matched whole: `design-tokens.ts` and `AuthorCard.tsx` are not
signals.

**By content**, in added lines: browser storage, raw HTML, `eval`, started
processes, cryptography, SQL, workflow permissions and secrets, and every way
of declaring an endpoint in the usual frameworks.

**By removal**: a deleted line with an access check, a validation or a
verification in it. Taking a guard away is riskier than most additions. A line
that only moved within the change doesn't count.

**Not a signal**: documents, tests, `openspec/`. They run nothing in
production.

The lists are wide on purpose. A false alarm costs one delegation, a miss
costs the only security review. On a server project most changes touch such a
file, so there the deep review runs often; that is the intended cost. A rule
that keeps being unhelpful is switched off by its code in `disabledRules`.

## Architecture rides along

`DR-07`…`DR-11` have no signals of their own. Paths such as `components/` or
`services/` match nearly every change, which would turn a rare pass into a
permanent second reviewer. Gate 1 reviews the architecture of every
`design.md`; this is the second look, at the code as built, where a mistake
costs the most.

## Not tied to the change's route

The short route skips documents, never a check of the result. And the route is
an estimate made before any code exists: one low estimate would switch off the
security review silently.

## Why an agent of its own

1. It must be skippable; rules added to `code-reviewer` would run on every
   change of a button's label.
2. It proves findings differently. `code-reviewer` points at broken behaviour;
   a security finding traces an input someone controls to the damage, in code
   that works as written.
3. It is worth a larger model because it runs rarely.
