# context7 lookup — trigger, order of operations, and the mark

Read this from `opsx-apply-git` §3, in both cases, before writing any code for
a task, and from `code-review/SKILL.md` before delegating to
`code-reviewer`, when its own 0-token diff scan (below) fires. One trigger
list, one mark format, two readers: kept in this one file so the
two readers can't drift apart.

## The trigger

The task's own text or acceptance criteria (`opsx-apply-git`), or the diff
itself (`code-review`), names a specific library or a framework-specific
API — not a generic description of behavior ("fix the save button"). The
trigger stays narrow on purpose: the
list names the React, Next.js and Node-server APIs that change between
versions, not everything a project imports. `@nestjs/common` and `express`
are left out, since every server file imports them:

```
next/navigation, next/router, next/image, next/font, next/headers,
"use server" / Server Actions, "use client", useTransition, useOptimistic,
useFormState, useActionState, generateMetadata, generateStaticParams,
revalidatePath, revalidateTag, middleware.ts, React Suspense, the use()
hook, ValidationPipe, helmet(), express-rate-limit, and Nest's jwt, passport,
throttler, graphql and microservices packages
```

For `opsx-apply-git`, recognizing the trigger is a plain reading of text
already being read to implement the task. For `code-review` the script finds
the names in the diff, at 0 tokens (`<skill folder>` is the folder above the
one you read this file from; write its full path, without `..`):

```bash
node "<skill folder>/scripts/harness.mjs" context7 --range <range>
```

`<range>` is this run's own commits: the parent branch's name, two dots, `HEAD`.

`context7=none` → no trigger. `context7=<names>` → look at its `already
checked:` line (below) before calling context7. Markdown files, comment lines
and Express's `app.use(` don't count.

## Looking it up

Two MCP calls, in order:
`mcp__plugin_sdd-harness-web-ykryshtopa_context7__resolve-library-id` with
the matched name, to get its context7-compatible ID; then
`mcp__plugin_sdd-harness-web-ykryshtopa_context7__query-docs` with that ID
and the matched API/topic, read before writing (or, at review time, before
judging) the code that uses it.

Those are the plugin's own server, pinned to `@upstash/context7-mcp@4.0.0`
in `mcp-config.json`. The bare `mcp__context7__*` spelling is a *different*
server — one the user or the project configured, commonly at `@latest` — and
naming it here would quietly undo the pin, the same way the bare Playwright
names once did in `../../../agents/web-qa-manual-tester.md`. If only the bare pair
resolves, this plugin's server is disabled: say so in the output and
continue without the lookup, exactly as for any other context7 failure.

## The mark

One line in the group's own commit message, one per distinct name looked
up: `context7: <name> checked` (e.g. `context7: next/navigation checked`).
More than one in the same group → comma-separate them on one line:
`context7: next/navigation, useTransition checked`.

## code-review reads the mark before asking again

The script's `already checked:` line lists the names this run's commits carry
the mark for. A name listed there → don't call context7 for it again; tell
`code-reviewer` the lookup happened when the code was written. Not listed →
call context7 now, and pass the result to `code-reviewer`.

## When it's unavailable

Network unreachable, rate limit hit, or any other MCP error, at either
point, never stops the run or the review. At generation, implement the task
from the model's own knowledge and say so plainly in the report — name what
failed and why. At review, review the diff without the context7 result and
say so plainly in `code-reviewer`'s output — name what failed and why.
Silent skip is not allowed at either point.
