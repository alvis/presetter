import {
  existsSync,
  mkdtempSync,
  readdirSync,
  readFileSync,
  realpathSync,
  renameSync,
  rmSync,
} from 'node:fs';
import { tmpdir } from 'node:os';
import { basename, dirname, join } from 'node:path';

import { afterAll, beforeEach, describe, expect, it, vi } from 'vitest';

import { PROVIDE_KEY } from '#vitest/provide';
import { linkScopedSetups, scopeGlobalSetup, scopeSetup } from '#vitest/scope';

// the real file system, whose rename can be made to fail
vi.mock('node:fs', async (importOriginal) => {
  const actual = await importOriginal<typeof import('node:fs')>();

  return {
    ...actual,
    renameSync: vi.fn(actual.renameSync),
  } satisfies typeof import('node:fs');
});

/** throwaway directory holding the working directory of each case */
const ROOT = realpathSync(mkdtempSync(join(tmpdir(), 'presetter-wrapper-')));

/** where the wrappers import the runner from */
const RUNNER_URL = new URL('../../src/vitest/runner.ts', import.meta.url).href;

/** the wrappers shipped with the package */
const TEMPLATES = join(import.meta.dirname, '../../templates/vitest');

const GLOBS = ['spec/docker/**'];
const FILE = 'setup/docker.ts';

/** line separator, which ends a line in older script engines */
const LINE_SEPARATOR = '\u{2028}';

/** a glob and a path that would end a string and run a call, were they ever placed in code */
const HOSTILE = `'"\`);${LINE_SEPARATOR}process.exit(1);//\${process.exit(1)}`;

const HELPERS = [
  { name: 'scopeGlobalSetup', helper: scopeGlobalSetup, kind: 'global-setup' },
  { name: 'scopeSetup', helper: scopeSetup, kind: 'setup' },
];

beforeEach(() => {
  // the wrappers go to the cache of the working directory
  vi.spyOn(process, 'cwd').mockReturnValue(mkdtempSync(join(ROOT, 'cwd-')));
});

afterAll(() => {
  rmSync(ROOT, { recursive: true, force: true });
});

/**
 * locates the cache of the current case
 * @returns absolute path of the directory that holds the wrappers
 */
function cacheOf(): string {
  return join(process.cwd(), '.cache', 'presetter', 'vitest');
}

/**
 * reads the data beside a wrapper
 * @param wrapper absolute path of the wrapper
 * @returns the parsed data
 */
function scopeOf(wrapper: string): unknown {
  return JSON.parse(readFileSync(join(dirname(wrapper), 'scope.json'), 'utf8'));
}

describe.each(HELPERS)('fn:$name', ({ helper, kind }) => {
  it('should place the wrapper in its own hash-named directory of the cache', () => {
    const wrapper = helper(GLOBS, FILE);

    expect(basename(dirname(wrapper))).toMatch(
      new RegExp(`^${kind}-[0-9a-f]{16}$`),
    );
    expect(dirname(dirname(wrapper))).toEqual(cacheOf());
    expect(readdirSync(cacheOf())).toEqual([basename(dirname(wrapper))]);
  });

  it.each([
    { title: 'a plain scope', globs: GLOBS, file: FILE },
    { title: 'a hostile scope', globs: [HOSTILE], file: HOSTILE },
  ])(
    'should copy the shipped wrapper unchanged and keep $title as data beside it',
    ({ globs, file }) => {
      const wrapper = helper(globs, file);

      expect(readFileSync(wrapper)).toEqual(
        readFileSync(join(TEMPLATES, `${kind}.mjs`)),
      );
      expect(scopeOf(wrapper)).toEqual({
        runner: RUNNER_URL,
        key: PROVIDE_KEY,
        target: { globs, file },
      });
    },
  );

  it('should reuse the wrapper of an identical call', () => {
    const wrapper = helper(GLOBS, FILE);

    expect(helper([...GLOBS], FILE)).toEqual(wrapper);
    expect(renameSync).toHaveBeenCalledTimes(1);
  });

  it('should return a different path when the globs or the file differ', () => {
    const wrappers = [
      helper(GLOBS, FILE),
      helper(['spec/ecr/**'], FILE),
      helper(GLOBS, 'setup/ecr.ts'),
    ];

    expect(new Set(wrappers).size).toEqual(wrappers.length);
  });
});

describe('fn:scopeGlobalSetup', () => {
  it('should use the wrapper that another process put in place first', () => {
    const place = vi.mocked(renameSync).getMockImplementation()!;
    vi.mocked(renameSync).mockImplementationOnce((from, to) => {
      place(from, to);
      throw new Error('EPERM: operation not permitted');
    });

    const wrapper = scopeGlobalSetup(GLOBS, FILE);

    expect(existsSync(wrapper)).toEqual(true);
    expect(readdirSync(cacheOf())).toEqual([basename(dirname(wrapper))]);
  });

  it('should rethrow a failed rename and leave nothing behind when no wrapper was put in place', () => {
    vi.mocked(renameSync).mockImplementationOnce(() => {
      throw new Error('ENOSPC: no space left on device');
    });

    expect(() => scopeGlobalSetup(GLOBS, FILE)).toThrow(
      'ENOSPC: no space left on device',
    );
    expect(readdirSync(cacheOf())).toEqual([]);
  });
});

describe('fn:scopeSetup', () => {
  it('should load without the runner, so a preset can be resolved outside a Vitest run', async () => {
    vi.resetModules();
    vi.doMock('#vitest/runner', () => {
      throw new Error('the runner was loaded');
    });

    await expect(import('#vitest/scope')).resolves.toEqual(
      expect.objectContaining({ scopeSetup: expect.any(Function) }),
    );

    vi.doUnmock('#vitest/runner');
  });
});

describe('fn:linkScopedSetups', () => {
  const directory = join(ROOT, 'app');
  const absolute = join(ROOT, 'elsewhere/setup.ts');

  /**
   * resolves an import as Vite would
   * @param source specifier of the import
   * @param importer module holding the import
   * @returns what the plugin resolves the import to
   */
  const resolveImport = (source: string, importer?: string): unknown => {
    const { resolveId } = linkScopedSetups(directory);

    return (resolveId as (source: string, importer?: string) => unknown)(
      source,
      importer,
    );
  };

  it.each([
    { title: 'a relative file', file: FILE, expected: join(directory, FILE) },
    { title: 'an absolute file', file: absolute, expected: absolute },
  ])(
    'should resolve the import of a wrapper to $title',
    ({ file, expected }) => {
      const wrapper = scopeSetup(GLOBS, file);

      expect(resolveImport('./scoped-setup.mjs', wrapper)).toEqual(expected);
    },
  );

  it('should leave every other import to Vite', () => {
    expect(resolveImport('./log', join(directory, FILE))).toBeUndefined();
    expect(
      resolveImport('./scoped-setup.mjs', join(directory, FILE)),
    ).toBeUndefined();
    expect(resolveImport('./scoped-setup.mjs')).toBeUndefined();
  });
});
