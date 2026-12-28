# Which requirements have a test (0 tokens)

The `## Requirements` section of `harness.mjs review-context`: the script takes
the `FR-`/`NFR-` identifiers from the change's `proposal.md` and looks for
`implements <ID> of <change>` markers in the repository, so the reviewer
doesn't have to work coverage out from a spec it reads cold.

- One marker may name several identifiers: `implements FR-4, NFR-3 of
  <change>`, `implements FR-4 and NFR-3 of <change>`.
- `FR-1` is never found inside `FR-10`, nor the change `add-auth` inside
  `add-auth-v2`.
- Markers are written in test files only. The search still covers the whole
  repository, for changes started under an older rule.

## Three answers, never interchangeable

- **`uncovered requirement IDs: …`**: each one is a finding.
- **`all requirement IDs covered`**.
- **`traceability unavailable`**: the proposal has no identifiers at all.

Reporting the third as the second is the failure this check exists to avoid:
nothing to look for would read as everything covered.
