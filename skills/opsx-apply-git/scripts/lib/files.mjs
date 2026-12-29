// files.mjs -- the project's files on disk, and globs over them.

import { readdirSync, statSync } from 'node:fs';
import { join } from 'node:path';

const SKIP_DIRS = new Set(['node_modules', '.git', '.next', 'dist', 'build', 'out', 'coverage', 'storybook-static', 'playwright-report', 'test-results']);

export function isDir(p) {
  try { return statSync(p).isDirectory(); } catch { return false; }
}

export function walk(dir) {
  const out = [];
  for (const entry of readdirSync(dir, { withFileTypes: true })) {
    if (entry.isDirectory()) {
      if (!SKIP_DIRS.has(entry.name)) out.push(...walk(join(dir, entry.name)));
    } else if (entry.isFile()) out.push(join(dir, entry.name));
  }
  return out;
}

// ** crosses folders, * and ? don't, {a,b} is a choice.
export function globToRegExp(glob) {
  const plain = (text) => text.replace(/[.+^$()|[\]\\*?{}]/g, '\\$&');
  const body = glob.replace(/\*\*\/|\*\*|\*|\?|\{[^{}]*\}|[.+^$()|[\]\\]/g, (token) => {
    if (token === '**/') return '(?:.*/)?';
    if (token === '**') return '.*';
    if (token === '*') return '[^/]*';
    if (token === '?') return '[^/]';
    return token[0] === '{' ? `(?:${token.slice(1, -1).split(',').map(plain).join('|')})` : plain(token);
  });
  return new RegExp(`^${body}$`);
}
