#!/usr/bin/env node
// api-request.mjs -- one HTTP request to a server on this machine.
//
// web-qa's API pass (references/api-pass.md) runs it instead of curl, so the
// permissions can allow it without a prompt per request: it reaches localhost
// only, never follows a redirect (one could lead to another host), and reads
// no file.
//
// Usage: node api-request.mjs --url <http://localhost:PORT/path> [--method GET]
//          [--json '<body>' | --body '<text>'] [--header 'Name: value']... [--timeout 10000]
// Prints the status line, the response headers and up to 4000 characters of
// the body. Exit 0 whenever the server answered, whatever the status; 1 when
// it didn't answer; 2 on a wrong call.
import { parseArgs } from 'node:util';

const LOCAL_HOSTS = new Set(['localhost', '127.0.0.1', '[::1]']);
const BODY_LIMIT = 4000;

function fail(message, code = 2) {
  console.error(`api-request.mjs: ${message}`);
  process.exit(code);
}

function readArgs() {
  try {
    return parseArgs({
      options: {
        url: { type: 'string' },
        method: { type: 'string' },
        json: { type: 'string' },
        body: { type: 'string' },
        header: { type: 'string', multiple: true, default: [] },
        timeout: { type: 'string', default: '10000' },
      },
      strict: true,
    }).values;
  } catch (err) {
    return fail(err.message.split('\n')[0]);
  }
}

function localUrl(value) {
  if (!value) fail('--url is required');
  if (!URL.canParse(value)) fail(`not a URL: ${value}`);
  const url = new URL(value);
  if (!/^https?:$/.test(url.protocol)) fail(`only http and https, got ${url.protocol}`);
  if (!LOCAL_HOSTS.has(url.hostname)) fail(`only localhost is allowed, got ${url.hostname}`);
  return url;
}

function readHeaders(lines) {
  const headers = new Headers();
  for (const line of lines) {
    const colon = line.indexOf(':');
    if (colon < 1) fail(`a header is 'Name: value', got: ${line}`);
    try {
      headers.append(line.slice(0, colon).trim(), line.slice(colon + 1).trim());
    } catch {
      fail(`not a valid header: ${line}`);
    }
  }
  return headers;
}

const args = readArgs();
const url = localUrl(args.url);
const headers = readHeaders(args.header);
if (args.json !== undefined && args.body !== undefined) fail('--json and --body exclude each other');
// Sent exactly as given, broken JSON included: that is a case worth testing.
if (args.json !== undefined && !headers.has('content-type')) headers.set('content-type', 'application/json');
const body = args.json ?? args.body;
const method = (args.method ?? (body === undefined ? 'GET' : 'POST')).toUpperCase();
const timeout = Number(args.timeout);
if (!Number.isInteger(timeout) || timeout < 1) fail(`--timeout is milliseconds, got: ${args.timeout}`);

let response;
let text;
const started = Date.now();
try {
  response = await fetch(url, { method, headers, body, redirect: 'manual', signal: AbortSignal.timeout(timeout) });
  text = await response.text();
} catch (err) {
  if (err.name === 'TypeError' && !err.cause) fail(err.message);
  const reason = err.name === 'TimeoutError' ? `no answer within ${timeout} ms` : err.cause?.code ?? err.message;
  fail(`${method} ${url.href}: ${reason}`, 1);
}

console.log(`${method} ${url.href}`);
console.log(`${response.status} ${response.statusText} (${Date.now() - started} ms)`);
for (const [name, value] of response.headers) console.log(`${name}: ${value}`);
console.log('');
console.log(text.length > BODY_LIMIT ? `${text.slice(0, BODY_LIMIT)}\n… cut, ${text.length} characters in all` : text);
