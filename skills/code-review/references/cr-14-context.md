# The input for rule CR-14 (0 tokens)

The `## Test gaps` section of `harness.mjs review-context`. `code-reviewer`'s
CR-14 (a new flow or service boundary with no test) judges only what this
section says. Pass it on whole.

**Flows** are `not applicable`, with the reason, when recorded scenarios are
off in the manifest, or when this isn't the change's final run: scenarios are
recorded on the last group, so an earlier gap is normal. Otherwise the section
names the scenarios' folder, the flows `web-qa` recorded for this change, the
ones the user declined, and whether `web-qa` ran at all.

**Boundaries** are `not applicable` without `tests.integration`. Otherwise add
the full paths of two files, built from the folder you read this file from,
since the agent works in the project and not here:
`../../opsx-apply-git/references/integration-tests.md` (what a boundary is) and
`../../init-harness/references/local-stack-profile.md` (section 2, the test's
template). Boundaries count on every run: the group that adds one writes its
test.
