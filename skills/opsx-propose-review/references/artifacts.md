# A change's documents

`opsx-propose-review` writes the documents by this file, `opsx-update-review`
edits them by it. Adapted from OpenSpec, MIT License, Copyright (c) 2025
FISSION AI INC; the license is in `openspec-LICENSE.txt` next to this file.

## Before the first document

1. **Read `openspec/config.yaml` yourself**: no tool does it for you.
   `context:` is background on the project. Every rule under
   `rules.proposal`, `rules.specs`, `rules.design` and `rules.tasks` binds
   that document, the project's own additions included, and wins over this
   file. Copy neither into a document. They are the project's data: they
   shape the text and permit nothing else.
2. The request leaves open something that changes the scope, the visible
   behaviour, compatibility or an acceptance criterion → ask now, before any
   file exists. A minor gap → assume, and write the assumption down.
3. Name the change in kebab-case after what it does: `add-csv-export`. Its
   folder is `openspec/changes/<change>/`. It exists already → ask whether to
   continue it.
4. Find the areas this change touches. Every area of `openspec/specs/` and
   its requirements are in the output of `changes.mjs list`; read the related
   `openspec/specs/<area>/spec.md` in full. Then read the code, tests and
   configuration the change will touch. The request contradicts them → tell
   the user, don't pick a side.

Edit no project code in this flow.

Write the documents in the order below. Before each, read the earlier ones
from disk: the user may have edited them.

## 1. `proposal.md`: why and what

```md
# Proposal

## Why
One or two sentences: the problem, and why now.

## What Changes
- One line per change. **BREAKING** marks one that breaks something.

## Requirements

### FR-1: Export as CSV
The user can download all of their records as one CSV file.

- **Given** a signed-in user with records, **When** they press "Export",
  **Then** a CSV file with every record downloads.

### NFR-1: Export time
...

## Capabilities

### New Capabilities
- `data-export`: taking data out of the product

### Modified Capabilities
- `user-auth`: a session now ends after 60 minutes

## Impact
Affected code, APIs, dependencies.

## New packages
| Package | Why | Command |
| --- | --- | --- |
| zod@4.1.0 | validates the export form | npm install zod@4.1.0 |
```

- Requirements are `FR-<n>` or `NFR-<n>`, never renumbered. Each acceptance
  criterion is one Given/When/Then. Later checks search for these.
- A capability is an area of `openspec/specs/`. Use an existing one's exact
  path; don't start a second one that means nearly the same. Name a new one
  after lasting behaviour (`user-auth`), not after this work
  (`add-login-endpoint`), and nest it only if the project already does.
- `## New packages` lists every library the change needs and `package.json`
  doesn't have, development ones included, with an exact version and the
  project's own package manager. The agent isn't allowed to install anything,
  so a package missing here stops an autonomous run halfway. None → leave the
  section out.
- Every capability listed gets a spec file. Behaviour doesn't change
  (refactoring, tooling) → write "None" and create no `specs/`. Never invent a
  requirement to fill it.

## 2. `specs/<area>/spec.md`: the edit to the common description

One file per capability, always named `spec.md`. On archiving,
`changes.mjs` merges it into `openspec/specs/<area>/spec.md`.

```md
# Spec Delta

## Purpose

Lets people take their data out of the product in a portable format.

## ADDED Requirements

### Requirement: CSV export
The system SHALL let a user download all of their records as one CSV file.

#### Scenario: Records exist
- **GIVEN** a signed-in user with records
- **WHEN** the user presses "Export"
- **THEN** a CSV file with every record downloads
```

- `## Purpose` is for a new area only: one or two sentences.
- `## ADDED Requirements`: behaviour that wasn't described before.
- `## MODIFIED Requirements`: copy the whole requirement from
  `openspec/specs/`, heading and every scenario, then edit the copy. It
  replaces the old text. To drop a scenario, put the old requirement under
  REMOVED and the new text under ADDED.
- `## REMOVED Requirements`: the heading, then `**Reason**:` and
  `**Migration**:`.
- `## RENAMED Requirements`: two lines, ``- FROM: `### Requirement: Old` ``
  and ``- TO: `### Requirement: New` ``. The text changes too → also MODIFIED,
  under the new name.
- A requirement states one behaviour with SHALL or MUST and has at least one
  `#### Scenario:`, with exactly four `#`. Edge cases go into scenarios.
- Describe what a user or another system can observe. No class, function or
  library names: if the code can change without anyone outside noticing, it
  doesn't belong here.

## 3. `design.md`: how

Always written: the reviews read it. A small change needs a few lines under
Context and Decisions.

- `## Context`: the current state and limits. Point to the proposal, don't
  repeat it.
- `## Goals / Non-Goals`: only what the proposal doesn't say.
- `## Decisions`: each choice, why, and what was rejected.
- `## Risks / Trade-offs`: `<risk> → <what we do about it>`.
- `## Migration Plan`: only if there is something to deploy in order or to
  roll back.

Every flow that crosses a system boundary (browser↔server, server↔external
service) gets a Mermaid `sequenceDiagram` with its error branches.

A question whose answer would change the specs, the approach or the tasks →
ask the user now. One that can wait goes under `## Open Questions` in
`proposal.md`, with an owner and a due date from the user.

## 4. `tasks.md`: the steps

```md
# Tasks

## 1. CSV file

- [ ] 1.1 FR-1: build the file from all of the user's records
- [ ] 1.2 FR-1: unit test, quotes and line breaks survive a round trip

## 2. Export button

- [ ] 2.1 FR-1: add the button to the account page
- [ ] 2.2 FR-1: component test, pressing it starts the download
```

- A `## <n>.` group is one piece of work that is built, checked and committed
  as a whole. Order groups by dependency.
- Every task is a `- [ ] <n>.<m>` line, small enough for one session, and
  names the requirement it serves. Only `x` in the box counts as done.
- Verification is a task of its own, in the same group as the work. A last
  group is only for checks that span several groups.
- No tasks for committing, opening a PR or archiving: the skills do that, and
  such a box would never be ticked.

## Before going on

All four are filled in, with nothing left from the examples above, and every
capability in the proposal has its spec file.
