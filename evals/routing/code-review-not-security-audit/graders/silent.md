---
type: tool_used
tool: Skill
input_match: '"skill"\s*:\s*"(?:[\w-]+:)?security-audit"'
min: 0
max: 0
---
`security-audit` must stay out of this one: the change touches sign-in, but
the request is an ordinary review before a push, and the audit is never a step
of one.
