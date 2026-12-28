// server.mjs -- the project's dev server for web-qa: started from the
// manifest, never from an argument, and stopped by the process that was
// started here, so nothing else on the machine can be killed.

import { spawn, spawnSync } from 'node:child_process';
import { closeSync, openSync, readFileSync } from 'node:fs';
import { setTimeout as sleep } from 'node:timers/promises';
import { badUsage, git, manifest, options, readState, refuse, updateState } from './base.mjs';

const WAIT_MS = 60_000;
const LOCAL_URL = /https?:\/\/(?:localhost|127\.0\.0\.1|0\.0\.0\.0|\[::1?\]):\d+/;
const outputFile = () => git('rev-parse', '--git-path', 'harness-server-output').trim();
const output = () => readFileSync(outputFile(), 'utf8').replace(/\x1b\[[0-9;]*[A-Za-z]/g, '');

// A process number is reused; together with its start time it is not.
const startedAt = (pid) => spawnSync('ps', ['-o', 'lstart=', '-p', String(pid)], { encoding: 'utf8' }).stdout.trim();
const alive = (server) => Boolean(server) && startedAt(server.pid) === server.startedAt;

async function answers(url) {
  try {
    await fetch(url, { signal: AbortSignal.timeout(2000), redirect: 'manual' });
    return true;
  } catch {
    return false;
  }
}

function devCommand({ runCmd, scripts }) {
  const [program, ...args] = (runCmd ?? '').split(/\s+/);
  if (!['npm', 'pnpm', 'yarn', 'bun'].includes(program)) refuse('.claude/harness.json has no usable runCmd; run init-harness');
  const known = JSON.parse(readFileSync('package.json', 'utf8')).scripts ?? {};
  if (!scripts?.dev || !(scripts.dev in known)) refuse('scripts.dev in .claude/harness.json is not a script of package.json');
  return [program, [...args, scripts.dev]];
}

async function start() {
  if (alive(readState().server)) refuse('the server is already running; stop it first');
  const config = manifest();
  const url = config.devServerUrl;
  if (url && await answers(url)) refuse(`another program already answers at ${url}; its answers would pass for this change's`);
  const [program, args] = devCommand(config);
  const out = openSync(outputFile(), 'w');
  const child = spawn(program, args, { detached: true, stdio: ['ignore', out, out] });
  closeSync(out);
  let failed = '';
  child.on('error', (err) => { failed = err.message; });
  child.on('exit', (code) => { failed ||= `it exited with code ${code}`; });
  await sleep(100);
  if (!failed) updateState((state) => { state.server = { pid: child.pid, startedAt: startedAt(child.pid), read: 0 }; });
  const deadline = Date.now() + WAIT_MS;
  while (!failed && Date.now() < deadline) {
    // The printed address first: a busy port moves the server to the next one.
    const printed = output().match(LOCAL_URL)?.[0].replace('0.0.0.0', 'localhost');
    const live = printed && await answers(printed) ? printed : url && await answers(url) ? url : undefined;
    if (live) {
      console.log(`url=${live}`);
      child.unref();
      return;
    }
    await sleep(1000);
  }
  await stop();
  refuse(`the dev server did not start: ${failed || `no answer in ${WAIT_MS / 1000} seconds`}\n${output().slice(-3000)}`);
}

const signal = (pid, name) => { try { process.kill(-pid, name); } catch { /* already gone */ } };

async function stop() {
  const { server } = readState();
  if (alive(server)) {
    signal(server.pid, 'SIGTERM');
    for (let i = 0; i < 20 && alive(server); i++) await sleep(250);
    if (alive(server)) signal(server.pid, 'SIGKILL');
  }
  updateState((state) => { delete state.server; });
}

// What the server printed since the last call.
function printOutput() {
  const { server } = readState();
  if (!server) refuse('no server was started here');
  const text = output();
  console.log(text.slice(server.read).trim() || '(nothing new)');
  updateState((state) => { state.server.read = text.length; });
}

export async function server([action, ...rest]) {
  options(rest, {});
  if (action === 'start') await start();
  else if (action === 'stop') { await stop(); console.log('stopped'); }
  else if (action === 'output') printOutput();
  else badUsage('server start|stop|output');
}
