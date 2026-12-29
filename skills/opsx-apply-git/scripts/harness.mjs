#!/usr/bin/env node
// harness.mjs -- the one script behind the harness's routine steps: the log,
// the free checks before a review, values kept between two shell calls, the
// dev server, statistics. Every call is one line, so one permission rule
// covers it. No model is involved anywhere here.
//
// Run from the repo root:
//   log            --change <slug> --gate <check>[,<check>] --verdict clean|plausible|confirmed|skipped
//                  [--group <g>] [--skip-reason '<r>'] [--duration-ms <n> | --since-mark <name>]
//                  [--tokens <n> | --tokens null --tokens-note '<why>'] [--model <m>] [--confidence high|low]
//                  [--fix-iterations <n>] [--escalated] [--context7-lookups <n>]
//                  [--scope <s>] [--scope-reason '<r>'] [--scenarios <n>] [--failure-kind app|environment|unrelated]
//   log-finding    --change <slug> --gate <check> --finding '<text>' --outcome fixed|rejected|deferred [--rule CR-01]
//   log-flows      --change <slug> [--recorded '<json array>'] [--declined '<json array>'] [--failure-kind environment]
//   log-last       --change <slug> --gate <check>[,<check>]
//   review-context --range <a>..<b> [--change <slug>] [--final]
//   trivial | risk | context7 | harness-touched | depth   --range <a>..<b>
//   traceability   --change <slug>
//   task-base      --change <slug> [--main <ref>]
//   mark | marked  --name <name>
//   server         start | stop | output
//   stats          [--digest]
// Exit 0: done. Exit 1: refused, one line says why. Exit 2: bad usage.

import { context7, harnessTouched, reviewContext, risk, traceability, trivial } from './lib/checks.mjs';
import { depth } from './lib/depth.mjs';
import { logFinding, logFlows, logLast, logVerdict } from './lib/log.mjs';
import { mark, marked, taskBase } from './lib/marks.mjs';
import { server } from './lib/server.mjs';
import { stats } from './lib/stats.mjs';

const commands = {
  log: logVerdict, 'log-finding': logFinding, 'log-flows': logFlows, 'log-last': logLast,
  'review-context': reviewContext, trivial, risk, context7, 'harness-touched': harnessTouched, depth, traceability,
  'task-base': taskBase, mark, marked, server, stats,
};

const [name, ...rest] = process.argv.slice(2);
try {
  if (!Object.hasOwn(commands, name ?? '')) {
    console.error(`harness.mjs: usage: harness.mjs ${Object.keys(commands).join('|')} (see the header of this file)`);
    process.exit(2);
  }
  await commands[name](rest);
  process.exit(0);
} catch (err) {
  if (err.code !== 1 && err.code !== 2) throw err;
  console.error(`harness.mjs ${name}: ${err.message}`);
  process.exit(err.code);
}
