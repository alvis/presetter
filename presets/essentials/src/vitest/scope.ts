import { createHash } from 'node:crypto';
import {
  copyFileSync,
  existsSync,
  mkdirSync,
  readFileSync,
  renameSync,
  rmSync,
  writeFileSync,
} from 'node:fs';
import { basename, dirname, extname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

import { PROVIDE_KEY } from './provide';

import type { Plugin } from 'vitest/config';

import type { ScopeTarget } from './runner';

/** what a wrapper reads from the data file beside it */
interface Scope {
  /** location of the runner that applies the scope */
  runner: string;
  /** provided context key holding the directory of `vitest.config.ts` */
  key: typeof PROVIDE_KEY;
  /** setup file and the globs scoping it */
  target: ScopeTarget;
}

/**
 * name of the empty module beside a wrapper, which the wrapper imports to stand for its setup file;
 * it exists so that the import also resolves in a config without {@link linkScopedSetups}
 */
const LINK_FILE = 'scoped-setup.mjs';

/** name of the data file beside a wrapper */
const SCOPE_FILE = 'scope.json';

/** name of a wrapper in its own directory */
const WRAPPER_FILE = 'wrapper.mjs';

/** directory of the wrapper modules shipped with this package */
const TEMPLATES = fileURLToPath(
  new URL('../../templates/vitest/', import.meta.url),
);

/**
 * location of the runner that wrappers import, a sibling with this module's extension;
 * it is addressed rather than imported, as the runner loads Vitest's runtime, which fails outside a Vitest run
 */
const RUNNER_URL = new URL(
  `runner${extname(fileURLToPath(import.meta.url))}`,
  import.meta.url,
).href;

/**
 * where wrappers are placed, relative to the working directory; it is outside `node_modules`,
 * as `vitest --changed` and `vitest related` follow no import of a file under it
 */
const CACHE_SEGMENTS = ['.cache', 'presetter', 'vitest'];

/** length of the content hash in the name of a wrapper's directory, in characters */
const HASH_CHARACTERS = 16;

/**
 * scopes a global setup file to the specs that match any of the globs, so the
 * file is only imported, and its setup and teardown only run, when a selected
 * spec matches, or when no file filter narrows the run
 * @param globs patterns relative to the directory of `vitest.config.ts`, in POSIX form
 * @param file module path, relative to the directory of `vitest.config.ts` unless absolute
 * @returns absolute path of a module to list in `globalSetup`
 */
export function scopeGlobalSetup(globs: string[], file: string): string {
  return placeWrapper('global-setup', { globs, file });
}

/**
 * scopes a setup file to the specs that match any of the globs, so the file is
 * only imported before a spec that matches
 * @param globs patterns relative to the directory of `vitest.config.ts`, in POSIX form
 * @param file module path, relative to the directory of `vitest.config.ts` unless absolute
 * @returns absolute path of a module to list in `setupFiles`
 */
export function scopeSetup(globs: string[], file: string): string {
  return placeWrapper('setup', { globs, file });
}

/**
 * links every wrapper to its setup file, so a change to that file, or to anything it imports, selects
 * the specs of the projects that list the wrapper; the runner loads the file by a path that Vitest cannot see
 * @param directory directory of `vitest.config.ts`, which a relative setup file is resolved against
 * @returns Vite plugin that redirects the empty module a wrapper imports to the setup file named beside it
 */
export function linkScopedSetups(directory: string): Plugin {
  return {
    name: 'presetter:link-scoped-setups',
    // ahead of Vite's own resolver, which would settle for the empty module
    enforce: 'pre',
    resolveId: (source, importer) => {
      if (
        source !== `./${LINK_FILE}` ||
        importer === undefined ||
        basename(importer) !== WRAPPER_FILE
      ) {
        return undefined;
      }

      const { target } = JSON.parse(
        readFileSync(join(dirname(importer), SCOPE_FILE), 'utf8'),
      ) as Scope;

      return resolve(directory, target.file);
    },
  };
}

/**
 * places a copy of a shipped wrapper beside the data that scopes it, unless it is already there;
 * the wrapper is never composed from the data, so no path or glob can become code
 * @param kind shipped wrapper to copy, telling which Vitest hook loads it
 * @param target setup file and the globs scoping it
 * @returns absolute path of the wrapper
 */
function placeWrapper(
  kind: 'global-setup' | 'setup',
  target: ScopeTarget,
): string {
  const template = join(TEMPLATES, `${kind}.mjs`);
  const scope = JSON.stringify({
    runner: RUNNER_URL,
    key: PROVIDE_KEY,
    target,
  } satisfies Scope);
  const hash = createHash('sha256')
    .update(readFileSync(template))
    .update(scope)
    .digest('hex')
    .slice(0, HASH_CHARACTERS);
  const directory = join(process.cwd(), ...CACHE_SEGMENTS, `${kind}-${hash}`);

  // the name holds the hash of the content, so an existing directory is already current
  if (!existsSync(directory)) {
    const temporary = `${directory}.${process.pid}.tmp`;

    mkdirSync(temporary, { recursive: true });
    copyFileSync(template, join(temporary, WRAPPER_FILE));
    copyFileSync(join(TEMPLATES, LINK_FILE), join(temporary, LINK_FILE));
    writeFileSync(join(temporary, SCOPE_FILE), scope);

    try {
      // rename is atomic, so a reader never sees a wrapper without its data
      renameSync(temporary, directory);
    } catch (error) {
      rmSync(temporary, { recursive: true, force: true });

      // another process may have put the same content in place first
      if (!existsSync(directory)) {
        throw error;
      }
    }
  }

  return join(directory, WRAPPER_FILE);
}
