import { execFile } from 'node:child_process';
import {
  existsSync,
  mkdirSync,
  mkdtempSync,
  readFileSync,
  realpathSync,
  rmSync,
  writeFileSync,
} from 'node:fs';
import { createRequire } from 'node:module';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { promisify } from 'node:util';

import { beforeAll, describe, expect, it, vi } from 'vitest';

import { PROVIDE_KEY } from '#vitest/provide';
import { scopeGlobalSetup, scopeSetup } from '#vitest/scope';

/** what a spec of the nested run saw of its own worker */
interface Seen {
  /** setup files imported before the spec, by their tags */
  imported: string[];
  /** value of the provided config directory key */
  provided: string | undefined;
}

/** what the nested Vitest run left behind */
interface Outcome {
  /** lines the global setups appended, in alphabetical order */
  global: string[];
  /** what each spec saw, keyed by the name of the spec */
  seen: Record<string, Seen>;
  /** the config directory, which the specs are expected to receive as provided */
  directory: string;
  /** names of the specs Vitest relates to a change of each setup file or its import, keyed by the changed file */
  related: Record<string, string[]>;
  /** what each spec saw in a browser-like environment, run by a config without the plugin */
  unlinked: Record<string, Seen>;
}

/** specs of the fixture, keyed by their path relative to the config directory */
const SPECS = {
  'spec/alpha/one.spec.mjs': 'one',
  'spec/plain/two.spec.mjs': 'two',
  'spec/beta/three.spec.mjs': 'three',
} as const;

/** command-line entry of the Vitest this package tests with */
const VITEST_CLI = join(
  dirname(createRequire(import.meta.url).resolve('vitest/package.json')),
  'vitest.mjs',
);

/** location of the module under test, which the config of the nested run takes the plugin from */
const SCOPE_URL = new URL('../../src/vitest/scope.ts', import.meta.url).href;

/**
 * modules of the fixture, keyed by their path relative to the config directory; each is fixed text that reads
 * what varies from `fixture.json` or from its own name, so no path of this machine is placed in code
 */
const MODULES = {
  'vitest.config.mjs': `import fixture from '../fixture.json' with { type: 'json' };

const { linkScopedSetups } = await import(fixture.scope);

export default {
  ...fixture.config,
  plugins: [linkScopedSetups(fixture.app)],
};
`,
  // the runner is a source file outside the fixture here, which Vite would refuse to serve; the published one is not served by Vite
  'unlinked.config.mjs': `import fixture from '../fixture.json' with { type: 'json' };

const { config, environment } = fixture;

export default {
  ...config,
  server: { fs: { strict: false } },
  test: { ...config.test, environment },
};
`,
  // as jsdom and happy-dom do, it resolves imports as for a browser, where Vite rejects one it cannot resolve
  'environment.mjs': `export default {
  name: 'browser-like',
  viteEnvironment: 'client',
  setup: () => ({ teardown: () => undefined }),
};
`,
  'setup/log.mjs': String.raw`import { appendFileSync } from 'node:fs';

import fixture from '../../fixture.json' with { type: 'json' };

export const log = (line) => appendFileSync(fixture.log, line + '\n');
`,
};

/** a global setup of the fixture, which logs when it runs and is torn down */
const GLOBAL_SETUP = String.raw`import { log } from './log.mjs';

const [, tag] = /global-([a-z]+)\.mjs/.exec(import.meta.url);

export default (project) => {
  log([project.name, 'setup', tag].join(':'));

  return () => log([project.name, 'teardown', tag].join(':'));
};
`;

/** a per-file setup of the fixture, which marks its worker */
const EACH_SETUP = String.raw`const [, tag] = /each-([a-z]+)\.mjs/.exec(import.meta.url);

(globalThis.imported ??= []).push(tag);
`;

/** a spec of the fixture, which records what its worker received */
const SPEC = String.raw`import { writeFileSync } from 'node:fs';
import { join } from 'node:path';

import { inject, test } from 'vitest';

import fixture from '../../../fixture.json' with { type: 'json' };

const [, name] = /([a-z]+)\.spec\.mjs/.exec(import.meta.url);

test('records what its worker received', () => {
  writeFileSync(
    join(fixture.markers, name + '.json'),
    JSON.stringify({
      imported: globalThis.imported ?? [],
      provided: inject(fixture.key),
    }),
  );
});
`;

/** how long the nested run may take, as a cold start of Vitest is slow on some runners */
const FIXTURE_TIMEOUT = 60_000;

/** the outcome of the nested run, once it has finished */
const fixture: { outcome?: Outcome } = {};

// run the fixture once, and let each case read its own part of the outcome
beforeAll(async () => {
  fixture.outcome = await runFixture();
}, FIXTURE_TIMEOUT);

describe('fn:scopeGlobalSetup', () => {
  it('should run a scoped global setup only for the project that owns a matching spec', () => {
    const { global } = fixture.outcome!;

    expect(global).toEqual([
      'ALPHA:setup:alpha',
      'ALPHA:teardown:alpha',
      'BETA:setup:beta',
      'BETA:teardown:beta',
    ]);
  });
});

describe('fn:scopeSetup', () => {
  it('should import a scoped setup file only before the specs that match, and not before another project or an unscoped spec', () => {
    const { seen } = fixture.outcome!;

    expect(
      Object.fromEntries(
        Object.entries(seen).map(([name, { imported }]) => [name, imported]),
      ),
    ).toEqual({ one: ['alpha'], two: [], three: ['beta'] });
  });

  it('should import a scoped setup file in a browser-like environment without the plugin', () => {
    const { seen, unlinked } = fixture.outcome!;

    expect(unlinked).toEqual(seen);
  });
});

describe('vitest related', () => {
  it('should select every spec of the projects that list a changed setup file, scoped by an absolute or a relative path, or a module it imports', () => {
    const { related } = fixture.outcome!;

    expect(related).toEqual({
      'setup/global-beta.mjs': ['one', 'two', 'three'],
      'setup/each-beta.mjs': ['one', 'two', 'three'],
      'setup/log.mjs': ['one', 'two', 'three'],
      'setup/global-alpha.mjs': ['one', 'two', 'three'],
    });
  });
});

describe('inline projects', () => {
  it('should hand the provided config directory to the specs of every inline project', () => {
    const { directory, seen } = fixture.outcome!;

    expect(
      Object.fromEntries(
        Object.entries(seen).map(([name, { provided }]) => [name, provided]),
      ),
    ).toEqual({ one: directory, two: directory, three: directory });
  });
});

/**
 * runs real Vitest on a throwaway fixture of two inline projects, which share the same scoped setups
 * @returns the markers that the scoped setups and the specs left behind
 */
async function runFixture(): Promise<Outcome> {
  // the temp dir is both the working directory, which holds the wrappers, and the Vitest root,
  // while the config directory sits below it, so a run that ignores the provided key finds nothing
  const root = realpathSync(mkdtempSync(join(tmpdir(), 'presetter-scope-')));
  const app = join(root, 'app');
  const markers = join(root, 'markers');
  const log = join(markers, 'global.log');

  // the wrappers go to the cache of the working directory, so point it at the fixture only while they are written
  const cwd = vi.spyOn(process, 'cwd').mockReturnValue(root);
  const globalSetups = [
    scopeGlobalSetup(['spec/alpha/**'], 'setup/global-alpha.mjs'),
    scopeGlobalSetup(['spec/beta/**'], join(app, 'setup/global-beta.mjs')),
  ];
  const setupFiles = [
    scopeSetup(['spec/alpha/**'], 'setup/each-alpha.mjs'),
    scopeSetup(['spec/beta/**'], join(app, 'setup/each-beta.mjs')),
  ];

  cwd.mockRestore();
  const project = (name: string, include: string[]): object => ({
    extends: true,
    test: { name, include, globalSetup: globalSetups, setupFiles },
  });
  const config = {
    test: {
      provide: { [PROVIDE_KEY]: app },
      projects: [
        project('ALPHA', ['app/spec/alpha/**', 'app/spec/plain/**']),
        project('BETA', ['app/spec/beta/**']),
      ],
    },
  };

  try {
    mkdirSync(markers);
    write(
      join(root, 'fixture.json'),
      JSON.stringify({
        scope: SCOPE_URL,
        key: PROVIDE_KEY,
        app,
        markers,
        log,
        config,
        environment: join(app, 'environment.mjs'),
      }),
    );

    for (const [path, content] of Object.entries(MODULES)) {
      write(join(app, path), content);
    }

    for (const tag of ['alpha', 'beta']) {
      write(join(app, `setup/global-${tag}.mjs`), GLOBAL_SETUP);
      write(join(app, `setup/each-${tag}.mjs`), EACH_SETUP);
    }

    for (const path of Object.keys(SPECS)) {
      write(join(app, path), SPEC);
    }

    // a child process keeps the nested run's coverage of the helpers out of this run's report
    const vitest = async (
      configFile: string,
      ...args: string[]
    ): Promise<unknown> =>
      promisify(execFile)(
        process.execPath,
        [
          VITEST_CLI,
          ...args,
          '--root',
          root,
          '--config',
          join(app, configFile),
          // the config takes the plugin from a TypeScript module
          '--configLoader=runner',
          '--coverage.enabled=false',
          '--typecheck.enabled=false',
        ],
        { cwd: root, env: outsideVitest(process.env) },
      );

    /**
     * reads the markers of a full run
     * @returns what each spec saw, keyed by the name of the spec
     */
    const readSeen = (): Record<string, Seen> => {
      const missing = Object.values(SPECS).filter(
        (name) => !existsSync(join(markers, `${name}.json`)),
      );

      if (missing.length > 0) {
        throw new Error(`the fixture run skipped: ${missing.join(', ')}`);
      }

      return Object.fromEntries(
        Object.values(SPECS).map((name) => [
          name,
          JSON.parse(readFileSync(join(markers, `${name}.json`), 'utf8')),
        ]),
      );
    };

    /** empties the markers before another run */
    const clearMarkers = (): void => {
      rmSync(markers, { recursive: true });
      mkdirSync(markers);
    };

    await vitest('vitest.config.mjs', 'run');

    const outcome = {
      global: existsSync(log)
        ? readFileSync(log, 'utf8').split('\n').filter(Boolean).sort()
        : [],
      seen: readSeen(),
      directory: app,
    };

    clearMarkers();
    await vitest('unlinked.config.mjs', 'run');
    const unlinked = readSeen();

    // each related run leaves the marker of every spec it selected
    const related: Outcome['related'] = {};

    for (const file of [
      'setup/global-beta.mjs',
      'setup/each-beta.mjs',
      'setup/log.mjs',
      'setup/global-alpha.mjs',
    ]) {
      clearMarkers();
      await vitest(
        'vitest.config.mjs',
        'related',
        '--run',
        '--passWithNoTests',
        join(app, file),
      );
      related[file] = Object.values(SPECS).filter((name) =>
        existsSync(join(markers, `${name}.json`)),
      );
    }

    return { ...outcome, related, unlinked };
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
}

/**
 * drops the variables that tell a process it runs inside a Vitest worker
 * @param env environment of this worker
 * @returns an environment in which a nested Vitest starts afresh
 */
function outsideVitest(env: NodeJS.ProcessEnv): NodeJS.ProcessEnv {
  return Object.fromEntries(
    Object.entries(env).filter(
      ([name]) => !/^(?:VITEST|NODE_V8_COVERAGE)/.test(name),
    ),
  );
}

/**
 * writes a fixture file, creating its directory
 * @param path absolute path of the file
 * @param content content of the file
 */
function write(path: string, content: string): void {
  mkdirSync(dirname(path), { recursive: true });
  writeFileSync(path, content);
}
