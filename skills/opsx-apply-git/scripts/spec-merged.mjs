#!/usr/bin/env node
// Has this change's spec reached the parent branch? Run it on the parent.
// Exit 0: yes. Exit 1: no, one line says why. Exit 2: bad usage.
// Ticked boxes, blocked and deferred markers in tasks.md are progress, not spec.
import { execFileSync } from "node:child_process";
import { existsSync, readFileSync } from "node:fs";

const change = process.argv[2];
if (!change) {
  console.error("usage: spec-merged.mjs <change>");
  process.exit(2);
}

const git = (...args) =>
  execFileSync("git", args, { encoding: "utf8", stdio: ["ignore", "pipe", "ignore"] });
const tryGit = (...args) => {
  try {
    return git(...args);
  } catch {
    return null;
  }
};
const no = (reason) => {
  console.log(`spec not merged: ${reason}`);
  process.exit(1);
};

const dir = `openspec/changes/${change}`;
const branch = git("branch", "--show-current").trim();
if (!branch) no("no branch is checked out, switch to the parent first");

// Without an origin there is no PR to wait for: a committed spec is enough.
const hasOrigin = tryGit("remote", "get-url", "origin") !== null;
const ref = hasOrigin ? `origin/${branch}` : "HEAD";
if (hasOrigin) {
  const fetched = tryGit("fetch", "--quiet", "origin", branch) !== null;
  if (tryGit("rev-parse", "--verify", "--quiet", ref) === null) {
    no(`${branch} is not on origin, so no spec PR has merged into it`);
  }
  if (!fetched) console.log(`note: could not fetch ${branch}, comparing with the last known ${ref}`);
}

if (tryGit("merge-base", "--is-ancestor", ref, "HEAD") === null) {
  no(`${branch} is behind ${ref}, sync it first`);
}
if (tryGit("cat-file", "-e", `${ref}:${dir}/proposal.md`) === null) {
  no(`${dir}/proposal.md is not on ${ref}`);
}

const progressFree = (text) =>
  text
    .replace(/^(\s*- )\[[ xX]\]/gm, "$1[ ]")
    .replace(/[ \t]*<!-- (?:blocked|deferred):.*?-->/g, "");

const lines = (out) => out.split("\n").filter(Boolean);
const differing = [
  ...lines(git("diff", "--name-only", ref, "--", dir)),
  ...lines(git("ls-files", "--others", "--exclude-standard", "--", dir)),
].filter((file) => {
  if (file !== `${dir}/tasks.md` || !existsSync(file)) return true;
  const merged = tryGit("show", `${ref}:${file}`);
  return merged === null || progressFree(merged) !== progressFree(readFileSync(file, "utf8"));
});

if (differing.length > 0) no(`differs from ${ref}: ${differing.join(", ")}`);
console.log(`spec merged: ${dir} matches ${ref}`);
