// finds the workspace packages that a change to the pnpm lockfile or workspace file reaches
//
// pnpm records everything it resolved in pnpm-lock.yaml: what each workspace package (an importer) installs, what each
// installed package (a snapshot) depends on, and which workspace packages link to each other. So catalogs, overrides,
// patches and workspace membership need no reading of their own: when one of them changes what is installed, the
// importers or snapshots change with it.
//
// usage: node dependency-scope.mjs <base commit>, from the repository root; compares the commit with HEAD
// output: the directory of each reached package, one per line; nothing when the change reaches none
// exit: 0 on success; 1 with the reason on stderr when the change cannot be scoped, and everything must run
import { execFileSync } from 'node:child_process';
import { posix } from 'node:path';
import process from 'node:process';

const LOCKFILE = 'pnpm-lock.yaml';
const WORKSPACE = 'pnpm-workspace.yaml';

/** leading lockfile document in which pnpm 12 records its own version and the config dependencies */
const LEADING_DOCUMENT = /^---\r?\n(?:(?!---).*\r?\n)*---\r?\n/;

/** lockfile sections that are compared per package, or whose effect shows in those that are */
const SCOPED_LOCKFILE_SECTIONS = new Set([
  'importers',
  'packages',
  'snapshots',
  'catalogs',
  'overrides',
  'patchedDependencies',
  'time',
]);

/** workspace settings whose effect on the installed packages shows in the lockfile, or that only pick versions */
const SCOPED_WORKSPACE_SECTIONS = new Set([
  'packages',
  'catalog',
  'catalogs',
  'overrides',
  'patchedDependencies',
  'minimumReleaseAge',
  'minimumReleaseAgeExclude',
]);

/**
 * finds the workspace packages that the change between two commits reaches
 * @param base commit before the change
 * @param head commit after the change
 * @returns directories of the reached packages
 * @throws {Error} when the change cannot be scoped, and everything must run
 */
function scopeDependencies(base, head) {
  assertScoped({
    file: WORKSPACE,
    before: readSections(base, WORKSPACE),
    after: readSections(head, WORKSPACE),
    scoped: SCOPED_WORKSPACE_SECTIONS,
  });
  const before = readLockfile(base);
  const after = readLockfile(head);
  assertScoped({
    file: LOCKFILE,
    before: before.sections,
    after: after.sections,
    scoped: SCOPED_LOCKFILE_SECTIONS,
  });

  const changed = findChangedSnapshots(before, after);
  const affected = new Set();
  const dependents = new Map();
  for (const lockfile of [before, after]) {
    for (const [directory, lines] of lockfile.importers) {
      const { reached, links } = traceReach({ lockfile, directory, lines });
      const entry = (importers) => importers.get(directory)?.join('\n');
      if (
        entry(before.importers) !== entry(after.importers) ||
        [...reached].some((key) => changed.has(key))
      ) {
        affected.add(directory);
      }
      for (const link of links) {
        dependents.set(
          link,
          (dependents.get(link) ?? new Set()).add(directory),
        );
      }
    }
  }

  // every package can use what the root installs
  if (affected.has('.')) {
    throw new Error(`${LOCKFILE}: the root package's dependencies changed`);
  }
  // and every test runs on vitest, even in a package that gets it through another one and never names it
  if (isRunnerChanged({ before, after, changed })) {
    throw new Error(`${LOCKFILE}: the test runner changed`);
  }
  // a package added to the set while it is walked is walked too
  for (const directory of affected) {
    for (const dependent of dependents.get(directory) ?? []) {
      // the root only links the packages; it is no package that tests cover
      if (dependent !== '.') {
        affected.add(dependent);
      }
    }
  }

  const present = [...after.importers.keys()].filter((key) => key !== '.');
  const directories = present.filter((directory) => affected.has(directory));
  if (directories.length > 0 && directories.length === present.length) {
    throw new Error(`${LOCKFILE}: the change reaches every package`);
  }

  return directories;
}

/**
 * reads the importers, snapshots and packages of a commit's lockfile
 * @param commit commit to read from
 * @returns sections of the lockfile, with the owner of each directory that a link can name
 * @throws {Error} when the lockfile has another version than 9.0
 */
function readLockfile(commit) {
  const sections = readSections(commit, LOCKFILE);
  const version = sections.get('lockfileVersion')?.[0];
  if (!version || unquote(version) !== '9.0') {
    throw new Error(`${LOCKFILE}: unsupported lockfileVersion ${version}`);
  }

  const read = (key) => splitBlocks(sections.get(key) ?? [], 2);
  const importers = read('importers');

  return {
    sections,
    importers,
    owners: mapOwners(importers),
    packages: read('packages'),
    snapshots: read('snapshots'),
  };
}

/**
 * reads the top-level sections of a file, naming the file when it cannot be read
 * @param commit commit to read from
 * @param file path of the file from the repository root
 * @returns lines under each top-level key
 * @throws {Error} when the file is missing or cannot be read
 */
function readSections(commit, file) {
  let lines;
  try {
    lines = readLines(commit, file);
  } catch (error) {
    throw new Error(`${file} is missing on one side`, { cause: error });
  }

  try {
    return splitBlocks(lines, 0);
  } catch (error) {
    throw new Error(`${file}: ${error.message}`, { cause: error });
  }
}

/**
 * reads a file without pnpm's own lockfile document, comments of their own line, list indentation and blank lines
 * @param commit commit to read from
 * @param file path of the file from the repository root
 * @returns remaining lines
 */
function readLines(commit, file) {
  const text = execFileSync('git', ['show', `${commit}:${file}`], {
    encoding: 'utf8',
    maxBuffer: 256 * 1024 * 1024,
    stdio: ['ignore', 'pipe', 'ignore'],
  });

  return text
    .replace(LEADING_DOCUMENT, (document) =>
      recordsOnlyPnpm(document) ? '' : document,
    )
    .split(/\r?\n/)
    .filter((line) => line.trim() && !/^\s*#/.test(line))
    .map((line) => (line.startsWith('- ') ? `  ${line}` : line));
}

/**
 * checks whether a leading lockfile document records pnpm's own version and nothing that it installs for the project
 * @param document document as written
 * @returns true when the document has no effect on the installed packages
 */
function recordsOnlyPnpm(document) {
  return (
    /^ {4}packageManagerDependencies:/m.test(document) &&
    // with none, pnpm writes `{}` on the same line
    !/^ {4}configDependencies:\r?$/m.test(document)
  );
}

/**
 * asserts that only sections which can be scoped differ
 * @param options files to compare
 * @param options.file path of the file, for the error
 * @param options.before sections before the change
 * @param options.after sections after the change
 * @param options.scoped names of the sections that may differ
 * @throws {Error} when any other section differs
 */
function assertScoped({ file, before, after, scoped }) {
  for (const key of new Set([...before.keys(), ...after.keys()])) {
    if (
      !scoped.has(key) &&
      before.get(key)?.join('\n') !== after.get(key)?.join('\n')
    ) {
      throw new Error(`${file}: ${key} changed`);
    }
  }
}

/**
 * finds the snapshots whose dependencies or package details differ between two lockfiles
 * @param before lockfile before the change
 * @param after lockfile after the change
 * @returns keys of the changed snapshots
 */
function findChangedSnapshots(before, after) {
  // the package details are recorded once per version, without the peers a snapshot adds in brackets
  const describe = ({ packages, snapshots }, key) =>
    snapshots.has(key) &&
    JSON.stringify([snapshots.get(key), packages.get(key.split('(')[0])]);

  return new Set(
    [...before.snapshots.keys(), ...after.snapshots.keys()].filter(
      (key) => describe(before, key) !== describe(after, key),
    ),
  );
}

/**
 * checks whether a package reaches another vitest than before, or one whose own dependencies changed
 * @param options lockfiles to compare
 * @param options.before lockfile before the change
 * @param options.after lockfile after the change
 * @param options.changed keys of the changed snapshots
 * @returns true when the tests of a package may run on another vitest
 */
function isRunnerChanged({ before, after, changed }) {
  const isSwitched = [...after.importers.keys()].some((directory) => {
    const runners = collectRunners(after, directory);

    return [...collectRunners(before, directory)].some(
      (key) => !runners.has(key),
    );
  });

  return (
    isSwitched ||
    [before, after].some((lockfile) =>
      [...lockfile.importers.keys()]
        .flatMap((directory) => [...collectRunners(lockfile, directory)])
        .filter((key, index, keys) => keys.indexOf(key) === index)
        .some(
          (key) =>
            changed.has(key) ||
            [
              ...traceReach({
                lockfile,
                directory: '.',
                lines: lockfile.snapshots.get(key),
              }).reached,
            ].some((one) => changed.has(one)),
        ),
    )
  );
}

/**
 * collects the vitest packages that an importer reaches; the root's include those of the packages it links, at any depth
 * @param lockfile lockfile to search
 * @param directory directory of the importer
 * @returns snapshot keys of the vitest packages
 */
function collectRunners(lockfile, directory) {
  const runners = new Set();
  const visited = new Set([directory]);
  // a directory added to the set while it is walked is walked too
  for (const from of visited) {
    if (lockfile.importers.has(from)) {
      const reach = traceReach({
        lockfile,
        directory: from,
        lines: lockfile.importers.get(from),
      });
      reach.runners.forEach((key) => runners.add(key));
      // a package that links a changed one is reached through that link, but the root is not
      if (directory === '.') {
        reach.links.forEach((link) => visited.add(link));
      }
    }
  }

  return runners;
}

/**
 * traces what an importer's or a snapshot's lines install, directly or through other packages
 * @param options where to start
 * @param options.lockfile lockfile to search
 * @param options.directory directory that links in the lines are relative to
 * @param options.lines lines of the importer or the snapshot
 * @returns installed packages reached, which of them are vitest, and the workspace packages linked
 * @throws {Error} when a link inside the repository names no workspace package
 */
function traceReach({ lockfile, directory, lines }) {
  const { owners, snapshots } = lockfile;
  const reached = new Set();
  const links = new Set();
  const runners = new Set();
  const queue = [[directory, lines]];
  for (const [from, lines] of queue) {
    for (const [name, version] of listDependencies(lines)) {
      if (version.startsWith('link:')) {
        const target = posix.normalize(posix.join(from, version.slice(5)));
        const owner = owners.get(target.replace(/(?<=.)\/$/, ''));
        // the lockfile says nothing about what a directory outside the repository installs
        if (!owner && !target.startsWith('../')) {
          throw new Error(`${LOCKFILE}: no workspace package at ${target}`);
        }
        if (owner) {
          links.add(owner);
        }
        continue;
      }
      const key = resolveSnapshot({ snapshots, name, version });
      // by the name it is installed under, so a fork installed as vitest counts
      if (/^(?:vitest$|@vitest\/)/.test(name)) {
        runners.add(key);
      }
      if (!reached.has(key)) {
        reached.add(key);
        // an injected workspace package is installed as a copy of its directory; a tarball has no owner
        const copied = /@file:([^()]+)/.exec(key)?.[1];
        const owner = copied && owners.get(posix.normalize(copied));
        if (owner) {
          links.add(owner);
        }
        // a link inside a snapshot is relative to the repository root
        queue.push(['.', snapshots.get(key)]);
      }
    }
  }

  return { reached, links, runners };
}

/**
 * resolves the snapshot key of a dependency; an alias or a tarball records the full key as its version
 * @param options dependency to resolve
 * @param options.snapshots snapshots of the lockfile
 * @param options.name name the dependency is installed under
 * @param options.version version the lockfile records for it
 * @returns key of the snapshot
 * @throws {Error} when the lockfile has no such snapshot
 */
function resolveSnapshot({ snapshots, name, version }) {
  const key = [`${name}@${version}`, version].find((key) => snapshots.has(key));
  if (!key) {
    throw new Error(`${LOCKFILE}: no snapshot for ${name}@${version}`);
  }

  return key;
}

/**
 * maps each directory that a link can name to its importer: its own, and the one it publishes from
 * @param importers lines of each importer by its directory
 * @returns importer directory by linkable directory
 */
function mapOwners(importers) {
  const owners = new Map();
  for (const [directory, lines] of importers) {
    const published = lines.find((line) =>
      line.startsWith('    publishDirectory: '),
    );
    if (published) {
      const path = unquote(published.slice(22));
      owners.set(posix.normalize(posix.join(directory, path)), directory);
    }
  }
  for (const directory of importers.keys()) {
    owners.set(directory, directory);
  }

  return owners;
}

/**
 * lists the dependencies under the `*dependencies` fields of an importer or a snapshot
 * @param lines lines of the importer or the snapshot
 * @returns name and version of each dependency
 * @throws {Error} when a dependency has no readable version
 */
function listDependencies(lines) {
  // an entry with nothing under it is written as `{}`
  if (lines.length === 1 && lines[0] === '{}') {
    return [];
  }

  return [...splitBlocks(lines, 4)]
    .filter(([field]) => /^(?:d|devD|optionalD)ependencies$/.test(field))
    .flatMap(([, entries]) => [...splitBlocks(entries, 6)])
    .map(([name, value]) => {
      const nested = value.find((line) => line.startsWith('        version: '));
      const version = nested ? nested.slice(17) : value[0];
      if (!version) {
        throw new Error(`cannot read the version of ${name}`);
      }

      return [name, unquote(version)];
    });
}

/**
 * splits lines into the blocks that start with a key at the given indentation
 * @param lines lines to split
 * @param indent number of spaces before each key
 * @returns lines under each key
 * @throws {Error} when a key repeats or a line belongs to no block
 */
function splitBlocks(lines, indent) {
  const start = new RegExp(
    `^ {${indent}}('(?:[^']|'')+'|"(?:[^"\\\\]|\\\\.)+"|[^\\s'"#?-][^\\s]*?):(?: (.*))?$`,
  );
  const blocks = new Map();
  let block;
  for (const line of lines) {
    const match = start.exec(line);
    if (match) {
      block = match[2] ? [match[2]] : [];
      const key = unquote(match[1]);
      if (blocks.has(key)) {
        throw new Error(`cannot read a repeated key ${key}`);
      }
      blocks.set(key, block);
    } else if (block && (line.startsWith(' '.repeat(indent + 1)) || !line)) {
      block.push(line);
    } else if (line) {
      throw new Error(`cannot read the line ${line.trim().slice(0, 80)}`);
    }
  }

  return blocks;
}

/**
 * strips the quotes of a YAML scalar
 * @param text scalar as written
 * @returns its value
 */
function unquote(text) {
  if (/^'.*'$/.test(text)) {
    return text.slice(1, -1).replaceAll("''", "'");
  }

  return /^".*"$/.test(text) ? JSON.parse(text) : text;
}

try {
  const directories = scopeDependencies(process.argv[2], 'HEAD');
  process.stdout.write(directories.map((path) => `${path}\n`).join(''));
} catch (error) {
  process.stderr.write(`${error.message}\n`);
  process.exitCode = 1;
}
