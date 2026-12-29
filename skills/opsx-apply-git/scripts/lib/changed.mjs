// changed.mjs -- what a changed path, or a changed package.json, can affect.
// Pure functions, shared by depth.mjs and affected-scenarios.mjs, so the two
// never disagree about what counts as a small version update.

export const LOCKFILE = /^(?:package-lock\.json|npm-shrinkwrap\.json|pnpm-lock\.yaml|yarn\.lock|bun\.lockb?)$/;

// Never decides which recorded scenarios run: documentation, type
// declarations, and the harness, git hooks, CI and specs around the app.
const BESIDE_THE_APP = /\.md$|\.d\.[cm]?ts$|^(?:\.claude|\.husky|\.github|openspec)\//i;
export const isBesideTheApp = (file) => BESIDE_THE_APP.test(file);

const GROUPS = ['dependencies', 'devDependencies', 'optionalDependencies', 'peerDependencies'];
// These describe the project and run nothing.
const DESCRIPTIVE = ['version', 'description', 'keywords', 'author', 'contributors', 'license', 'homepage', 'repository', 'bugs', 'funding'];

// The part of a version that may not move without breaking something: 1 of
// 1.2.3, 0.2 of 0.2.3, 0.0.3 of 0.0.3. null for a tag, a range, a URL or a
// pre-release: those promise nothing.
function compatibleWith(version) {
  const parts = String(version).match(/^[\^~]?(\d+)(?:\.(\d+))?(?:\.(\d+))?$/);
  if (!parts) return null;
  const [, major, minor = '0', patch = '0'] = parts;
  if (major !== '0') return major;
  return minor !== '0' ? `0.${minor}` : `0.0.${patch}`;
}

function isBreaking(from, to) {
  const before = compatibleWith(from);
  return before === null || before !== compatibleWith(to);
}

const packagesOf = (pkg) => new Map(GROUPS.flatMap((group) =>
  Object.entries(pkg[group] ?? {}).map(([name, version]) => [`${group} ${name}`, { group, name, version }])));

// Two texts of package.json -> {updated, added, removed, otherKeys}, or null
// when one of them can't be read.
export function comparePackageJson(before, after) {
  let old;
  let now;
  try {
    old = JSON.parse(before);
    now = JSON.parse(after);
  } catch {
    return null;
  }
  const had = packagesOf(old);
  const has = packagesOf(now);
  const skip = new Set([...GROUPS, ...DESCRIPTIVE]);
  return {
    updated: [...has].filter(([key, p]) => had.has(key) && had.get(key).version !== p.version)
      .map(([key, p]) => ({ name: p.name, from: had.get(key).version, to: p.version, breaking: isBreaking(had.get(key).version, p.version) })),
    added: [...has].filter(([key]) => !had.has(key)).map(([, p]) => p),
    removed: [...had].filter(([key]) => !has.has(key)).map(([, p]) => p),
    otherKeys: [...new Set([...Object.keys(old), ...Object.keys(now)])]
      .filter((key) => !skip.has(key) && JSON.stringify(old[key]) !== JSON.stringify(now[key])),
  };
}
