#!/usr/bin/env node
// changes.mjs -- the spec changes under openspec/changes/, and the one place
// that writes openspec/specs/, the description of how the system behaves now.
//
// A change carries its spec edits in specs/<area>/spec.md, under
// "## ADDED|MODIFIED|REMOVED|RENAMED Requirements". Archiving a change merges
// them into openspec/specs/<area>/spec.md and moves the change's folder away.
//
// Usage (run from the repo root):
//   node changes.mjs list
//   node changes.mjs check   --change <slug>
//   node changes.mjs archive --change <slug> [--with-open-tasks]
//
// list     prints the changes not archived yet with their task counts, then
//          each area of openspec/specs/ with its requirements.
// check    says what archiving would do to openspec/specs/. Writes nothing.
// archive  merges, then moves the folder to
//          openspec/changes/archive/<date>-<slug>/. It stops on an unticked
//          task; --with-open-tasks is for tasks a human called obsolete.
// Every area is merged in memory first: a refusal leaves all files as they were.
// Exit 0: done. Exit 1: refused, each line says one reason. Exit 2: bad usage.
//
// The file format is OpenSpec's (MIT, https://github.com/Fission-AI/OpenSpec).
// tests/changes.sh names the four cases where the result differs from
// OpenSpec 2.4.2 on purpose.

import { existsSync, mkdirSync, readFileSync, readdirSync, renameSync, rmSync, writeFileSync } from 'node:fs';
import { dirname, join, sep } from 'node:path';
import { parseArgs } from 'node:util';

const CHANGES = 'openspec/changes';
const SPECS = 'openspec/specs';
const KINDS = ['ADDED', 'MODIFIED', 'REMOVED', 'RENAMED'];

function stop(code, ...reasons) {
  for (const reason of reasons) console.error(`changes.mjs: ${reason}`);
  process.exit(code);
}

function parse() {
  try {
    return parseArgs({
      allowPositionals: true,
      options: { change: { type: 'string' }, 'with-open-tasks': { type: 'boolean', default: false } },
    });
  } catch (err) {
    return stop(2, err.message.split('\n')[0]);
  }
}

// --- Markdown -------------------------------------------------------------

// Which lines sit inside a ``` or ~~~ block: a heading there is an example.
function fencedLines(lines) {
  let open = null;
  return lines.map((line) => {
    const mark = line.match(/^ {0,3}(`{3,}|~{3,})(.*)$/);
    if (open) {
      if (mark && mark[1][0] === open[0] && mark[1].length >= open.length && !mark[2].trim()) open = null;
      return true;
    }
    if (mark && !(mark[1][0] === '`' && mark[2].includes('`'))) open = mark[1];
    return open !== null;
  });
}

// Cuts the text before every heading of the given level or higher. The parts
// joined back together are the same text.
function cut(text, level) {
  const lines = text.split('\n');
  const fenced = fencedLines(lines);
  const parts = [{ title: null, lines: [] }];
  lines.forEach((line, i) => {
    const heading = fenced[i] ? null : line.match(/^(#{1,6})\s+(.*?)(?:\s+#+)?\s*$/);
    if (heading && heading[1].length <= level) parts.push({ title: heading[2], lines: [] });
    parts.at(-1).lines.push(line);
  });
  return parts
    .filter((part) => part.lines.length > 0)
    .map((part, i, all) => ({ title: part.title, text: part.lines.join('\n') + (i < all.length - 1 ? '\n' : '') }));
}

function requirementName(title) {
  return title?.match(/^Requirement:\s*(.+)$/i)?.[1] ?? null;
}

// A section's text before its first "###" heading, then one block per heading.
// A heading that is no requirement (a group title) is a block with no name.
function requirementBlocks(section) {
  const parts = cut(section, 3);
  const intro = /^###\s/.test(parts[0].text) ? '' : parts.shift().text;
  return { intro, blocks: parts.map(({ title, text }) => ({ name: requirementName(title), title, text })) };
}

function scenarioNames(block) {
  return cut(block, 4)
    .filter((part) => /^####\s/.test(part.text))
    .map((part) => part.title.replace(/^Scenario:\s*/i, ''));
}

// --- A change's spec edits ------------------------------------------------

function readRenames(section, problems) {
  const pairs = [];
  let from = null;
  for (const line of section.split('\n')) {
    const entry = line.match(/^\s*[-*+]?\s*(FROM|TO):\s*`?###\s*Requirement:\s*(.+?)`?\s*$/);
    if (!entry) continue;
    if (entry[1] === 'FROM' && from === null) from = entry[2];
    else if (entry[1] === 'TO' && from !== null) {
      pairs.push({ from, to: entry[2] });
      from = null;
    } else problems.push(`RENAMED: "${entry[2]}" is not in a FROM line followed by its TO line`);
  }
  if (from !== null) problems.push(`RENAMED: "${from}" has a FROM line and no TO line`);
  return pairs;
}

function readRemoved(section, blocks) {
  const bullets = [...section.matchAll(/^\s*[-*+]\s*`?###\s*Requirement:\s*(.+?)`?\s*$/gm)];
  return [...blocks.map(({ name }) => ({ name })), ...bullets.map(([, name]) => ({ name }))];
}

function readEdits(text) {
  const edits = { purpose: null, ADDED: [], MODIFIED: [], REMOVED: [], RENAMED: [] };
  const problems = [];
  for (const { title, text: section } of cut(text, 2)) {
    const kind = KINDS.find((k) => title?.toUpperCase() === `${k} REQUIREMENTS`);
    const headings = requirementBlocks(section).blocks;
    const blocks = headings.filter((block) => block.name);
    if (!kind) {
      if (title?.toLowerCase() === 'purpose') edits.purpose = section.split('\n').slice(1).join('\n').trim() || null;
      for (const { name } of blocks) problems.push(`"${name}" is not under "## ADDED|MODIFIED|REMOVED|RENAMED Requirements"`);
      continue;
    }
    const known = problems.length;
    for (const { name, title: other } of headings) {
      if (!name) problems.push(`${kind}: "### ${other}" would be lost, a requirement starts with "### Requirement:"`);
    }
    const found =
      kind === 'RENAMED' ? readRenames(section, problems) : kind === 'REMOVED' ? readRemoved(section, blocks) : blocks;
    if (found.length === 0 && problems.length === known) problems.push(`"## ${kind} Requirements" names no requirement`);
    edits[kind].push(...found);
  }
  for (const kind of ['ADDED', 'MODIFIED']) {
    edits[kind].forEach(({ name, text: block }, i) => {
      if (edits[kind].findIndex((other) => other.name === name) < i) problems.push(`${kind}: "${name}" is there twice`);
      if (scenarioNames(block).length === 0) problems.push(`${kind}: "${name}" has no "#### Scenario:"`);
    });
  }
  if (problems.length === 0 && KINDS.every((kind) => edits[kind].length === 0)) problems.push('it changes no requirement');
  return { edits, problems };
}

// --- Merging --------------------------------------------------------------

const fold = (name) => name.toLowerCase().replace(/\s+/g, ' ');

function emptySpec(area, change, purpose) {
  return `# ${area} Specification\n\n## Purpose\n\n${purpose ?? `TBD - created by archiving change ${change}. Update Purpose after archive.`}\n\n## Requirements\n`;
}

// current is null for an area openspec/specs/ doesn't have yet. The returned
// text is null when the area should have no file.
function merge({ area, change, current, edits }) {
  const windows = current?.includes('\r\n') ?? false;
  let base = (current ?? emptySpec(area, change, edits.purpose)).replaceAll('\r\n', '\n');
  const isRequirements = (part) => part.title?.toLowerCase() === 'requirements';
  if (!cut(base, 2).some(isRequirements)) base = `${base.trimEnd()}\n\n## Requirements\n`;
  const parts = cut(base, 2);
  const at = parts.findIndex(isRequirements);
  let { intro, blocks } = requirementBlocks(parts[at].text);

  const done = [];
  const notes = [];
  const problems = [];
  const find = (name) => blocks.find((block) => block.name === name);
  const similar = (name) => blocks.find((block) => block.name && fold(block.name) === fold(name));
  const missing = (kind, name) => {
    const near = similar(name)?.name ?? edits.RENAMED.find(({ from }) => from === name)?.to;
    problems.push(`${kind}: there is no "${name}"${near ? `, only "${near}"` : ''}${current === null ? ': the area is new' : ''}`);
  };

  for (const { from, to } of edits.RENAMED) {
    const block = find(from);
    const taken = similar(to);
    if (!block) missing('RENAMED', from);
    else if (taken && taken !== block) problems.push(`RENAMED: "${taken.name}" already exists`);
    else {
      block.name = to;
      block.text = block.text.replace(/^.*/, () => `### Requirement: ${to}`);
      done.push(`renamed "${from}" to "${to}"`);
    }
  }
  for (const { name } of edits.REMOVED) {
    if (find(name)) {
      blocks = blocks.filter((block) => block.name !== name);
      done.push(`removed "${name}"`);
    } else if (similar(name)) missing('REMOVED', name);
    else notes.push(`REMOVED: there is no "${name}", nothing to remove`);
  }
  for (const { name, text } of edits.MODIFIED) {
    const block = find(name);
    if (!block) {
      missing('MODIFIED', name);
      continue;
    }
    const kept = scenarioNames(text);
    const lost = scenarioNames(block.text).filter((scenario) => !kept.includes(scenario));
    if (lost.length > 0) {
      problems.push(
        `MODIFIED: "${name}" loses the scenario ${lost.map((s) => `"${s}"`).join(', ')}. ` +
          'Copy it in, or, to drop it, put the requirement under both REMOVED and ADDED',
      );
      continue;
    }
    block.text = text.trimEnd() + block.text.match(/\s*$/)[0];
    done.push(`modified "${name}"`);
  }
  for (const { name, text } of edits.ADDED) {
    const taken = similar(name);
    if (taken) {
      if (taken.text.trimEnd() === text.trimEnd()) notes.push(`ADDED: "${name}" is already there, word for word`);
      else problems.push(`ADDED: "${taken.name}" already exists`);
      continue;
    }
    if (blocks.length > 0) blocks.at(-1).text = `${blocks.at(-1).text.trimEnd()}\n\n`;
    else intro = `${intro.trimEnd()}\n\n`;
    blocks.push({ name, text: `${text.trimEnd()}\n\n` });
    done.push(`added "${name}"`);
  }

  if (edits.purpose && current !== null) notes.push('the area already has a Purpose, the one in the change is not used');
  if (!edits.purpose && current === null) notes.push('the area is new and has no "## Purpose": it will say TBD');
  if (!blocks.some((block) => block.name)) {
    if (current !== null && done.length > 0) notes.push('no requirement is left, the file is deleted');
    return { text: done.length > 0 ? null : current, done, notes, problems };
  }
  if (done.length === 0) return { text: current, done, notes, problems };
  parts[at].text = intro + blocks.map((block) => block.text).join('');
  const merged = `${parts.map((part) => part.text).join('').trimEnd()}\n`;
  return { text: windows ? merged.replaceAll('\n', '\r\n') : merged, done, notes, problems };
}

// --- Files ----------------------------------------------------------------

function filesUnder(dir) {
  if (!existsSync(dir)) return [];
  return readdirSync(dir, { recursive: true, withFileTypes: true })
    .filter((entry) => entry.isFile())
    .map((entry) => join(entry.parentPath ?? entry.path, entry.name).slice(dir.length + 1).split(sep).join('/'))
    .sort();
}

const specOf = (file) => file.match(/^(.+)\/spec\.md$/)?.[1] ?? null;

function openChanges() {
  if (!existsSync(CHANGES)) return [];
  return readdirSync(CHANGES, { withFileTypes: true })
    .filter((entry) => entry.isDirectory() && entry.name !== 'archive' && !entry.name.startsWith('.'))
    .map((entry) => entry.name)
    .sort();
}

// Only "x" is done: "[~]" or "[]" is a task nobody finished. "- [a](link)" is no task.
function tasksOf(change) {
  const file = join(CHANGES, change, 'tasks.md');
  if (!existsSync(file)) return null;
  const tasks = [...readFileSync(file, 'utf8').matchAll(/^[ \t]*(?:[-*+]|\d+[.)])[ \t]*\[[ \t]*([^\]\s]?)[ \t]*\](?![([])[ \t]*(.*)$/gm)];
  return tasks.map(([, mark, text]) => ({ done: mark.toLowerCase() === 'x', text: text.trim() }));
}

function plan(change) {
  const dir = join(CHANGES, change, 'specs');
  const result = { files: [], notes: [], problems: [] };
  for (const file of filesUnder(dir)) {
    const area = specOf(file);
    if (!area) {
      if (file.endsWith('.md')) result.problems.push(`${dir}/${file} would be ignored: an area is a folder with a spec.md`);
      continue;
    }
    const path = join(SPECS, area, 'spec.md');
    const current = existsSync(path) ? readFileSync(path, 'utf8') : null;
    const { edits, problems } = readEdits(readFileSync(join(dir, file), 'utf8').replaceAll('\r\n', '\n'));
    const merged = problems.length > 0 ? { done: [], notes: [], problems } : merge({ area, change, current, edits });
    result.files.push({ area, path, current, text: merged.text, done: merged.done });
    result.notes.push(...merged.notes.map((note) => `${area}: ${note}`));
    result.problems.push(...merged.problems.map((problem) => `${area}: ${problem}`));
  }
  if (result.files.length === 0 && result.problems.length === 0) {
    result.notes.push(`${change} has no spec edits, ${SPECS}/ stays as it is`);
  }
  return result;
}

function report({ files, notes }) {
  for (const { area, done } of files) if (done.length > 0) console.log(`${area}: ${done.join(', ')}`);
  for (const note of notes) console.log(`note: ${note}`);
}

// --- Commands -------------------------------------------------------------

function list() {
  const changes = openChanges();
  console.log(changes.length > 0 ? 'Changes:' : 'Changes: none');
  for (const change of changes) {
    const tasks = tasksOf(change);
    console.log(`  ${change}: ${tasks ? `${tasks.filter((task) => task.done).length}/${tasks.length} tasks done` : 'no tasks.md'}`);
  }
  const areas = filesUnder(SPECS).map(specOf).filter(Boolean);
  console.log(areas.length > 0 ? `Areas in ${SPECS}/:` : `Areas in ${SPECS}/: none`);
  for (const area of areas) {
    const text = readFileSync(join(SPECS, area, 'spec.md'), 'utf8').replaceAll('\r\n', '\n');
    const names = cut(text, 3).map((part) => requirementName(part.title)).filter(Boolean);
    console.log(`  ${area}: ${names.join('; ') || 'no requirements'}`);
  }
}

function check(change) {
  const planned = plan(change);
  if (planned.problems.length > 0) stop(1, ...planned.problems);
  report(planned);
  console.log(`changes.mjs: ${change} fits ${SPECS}/`);
}

function archive(change, withOpenTasks) {
  const open = (tasksOf(change) ?? []).filter((task) => !task.done).map((task) => task.text);
  if (open.length > 0 && !withOpenTasks) stop(1, ...open.map((text) => `not done: ${text}`));
  const target = join(CHANGES, 'archive', `${new Date().toISOString().slice(0, 10)}-${change}`);
  if (existsSync(target)) stop(1, `${target} already exists`);
  const planned = plan(change);
  if (planned.problems.length > 0) stop(1, ...planned.problems);

  for (const { path, current, text } of planned.files) {
    if (text === current) continue;
    if (text === null) rmSync(path);
    else {
      mkdirSync(dirname(path), { recursive: true });
      writeFileSync(path, text);
    }
  }
  mkdirSync(dirname(target), { recursive: true });
  renameSync(join(CHANGES, change), target);
  report(planned);
  for (const text of open) console.log(`note: archived with an open task: ${text}`);
  console.log(`changes.mjs: archived at ${target}/`);
}

const { values, positionals } = parse();
const [command] = positionals;
if (!['list', 'check', 'archive'].includes(command) || positionals.length > 1) {
  stop(2, 'usage: changes.mjs list | check --change <slug> | archive --change <slug> [--with-open-tasks]');
}
if (!existsSync('openspec')) stop(1, 'there is no openspec/ here: run from the repo root, after init-harness');
if (command === 'list') list();
else {
  const { change } = values;
  if (!/^[a-z0-9][a-z0-9-]*$/.test(change ?? '')) stop(2, '--change <slug> is required, in kebab-case');
  if (!openChanges().includes(change)) stop(1, `there is no ${CHANGES}/${change}/`);
  if (command === 'check') check(change);
  else archive(change, values['with-open-tasks']);
}
