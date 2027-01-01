/*
 *                            *** MIT LICENSE ***
 * -------------------------------------------------------------------------
 * This code may be modified and distributed under the MIT license.
 * See the LICENSE file for details.
 * -------------------------------------------------------------------------
 *
 * @summary   E2E tests for adopting presets in an empty project
 * @author    Alvis HT Tang <alvis@hilbert.space>
 * @license   MIT
 * @copyright Copyright (c) 2024 - All Rights Reserved.
 * -------------------------------------------------------------------------
 */

import { copyFile, mkdir, readFile, rm, writeFile } from 'node:fs/promises';
import { delimiter, join } from 'node:path';

import { beforeAll, describe, expect, it } from 'vitest';

import {
  ADOPTION_MANAGERS,
  FIXTURES_DIR,
  MANAGER_ENV,
  REGISTRY_URL,
  TEMP_DIR,
} from '#config';
import { exec, runScript } from '#helpers/exec';
import { log } from '#log';

import type { PackageJson } from 'type-fest';

import type { PackageManager } from '#types';

/** how a package manager runs presetter use against the local registry */
interface Adoption {
  /** command and leading arguments that fetch and run presetter */
  runner: [string, ...string[]];
  /** whether corepack provides the manager, pinned through packageManager instead of --package-manager */
  corepack: boolean;
}

// NOTE: no dependency adopted with preset-esm runs an install script, so no manager records build approvals
const ADOPTIONS: Record<PackageManager, Adoption> = {
  npm: { runner: ['npx', '--yes', 'presetter'], corepack: false },
  pnpm: {
    runner: ['npx', '--yes', 'corepack', 'pnpm', 'dlx', 'presetter'],
    corepack: true,
  },
  bun: { runner: ['bunx', 'presetter'], corepack: false },
};

/** points every package manager at the local registry */
const REGISTRY_ENV = {
  NPM_CONFIG_REGISTRY: REGISTRY_URL,
  PNPM_CONFIG_REGISTRY: REGISTRY_URL,
  BUN_CONFIG_REGISTRY: REGISTRY_URL,
};

describe.each(ADOPTION_MANAGERS)('cmd:presetter use (%s)', (manager) => {
  const { runner, corepack } = ADOPTIONS[manager];
  const destination = join(TEMP_DIR, `use-${manager}`);
  // corepack shims here let presetter run the version pinned by packageManager
  const managerBin = join(TEMP_DIR, `use-${manager}-bin`);
  const env = {
    ...MANAGER_ENV[manager],
    ...REGISTRY_ENV,
    PATH: [
      ...(corepack ? [managerBin] : []),
      ...(process.env.PATH ?? '')
        .split(delimiter)
        .filter((path) => !path.includes('node_modules')),
    ].join(delimiter),
  };
  const [command, ...runnerArgs] = runner;
  const args = [
    ...runnerArgs,
    'use',
    '@presetter/preset-esm',
    ...(corepack ? [] : [`--package-manager=${manager}`]),
  ];

  /**
   * installs corepack shims for the manager and resolves its latest version
   * @returns the packageManager field pinning that version
   */
  async function pinManager(): Promise<string> {
    await mkdir(managerBin, { recursive: true });
    await exec('npx', {
      args: [
        '--yes',
        'corepack',
        'enable',
        '--install-directory',
        managerBin,
        manager,
      ],
      cwd: TEMP_DIR,
      env,
      silent: true,
    });
    const version = /^(\d+\.\d+\.\d+)$/m.exec(
      await exec('npx', {
        args: ['--yes', 'corepack', `${manager}@latest`, '--version'],
        cwd: TEMP_DIR,
        env,
        silent: true,
      }),
    )?.[1];
    expect(version).toBeDefined();

    return `${manager}@${version!}`;
  }

  beforeAll(async () => {
    const packageManager = corepack ? await pinManager() : undefined;
    const packageJson = JSON.stringify(
      { name: `use-${manager}`, private: true, type: 'module', packageManager },
      null,
      2,
    );
    log(`scaffolding empty project at ${destination}`);
    await rm(destination, { recursive: true, force: true });
    await mkdir(join(destination, 'src'), { recursive: true });
    await mkdir(join(destination, 'spec'), { recursive: true });
    await writeFile(join(destination, 'package.json'), `${packageJson}\n`);
    await writeFile(
      join(destination, 'src/index.ts'),
      'export const greeting: string = "hello";\n',
    );
    await writeFile(
      join(destination, 'spec/index.spec.ts'),
      `import { expect, it } from 'vitest';
import { greeting } from '../src/index';

it('should greet', () => {
  expect(greeting).toBe('hello');
});
`,
    );
    if (packageManager) {
      const nestedVersion = await exec(manager, {
        args: ['--version'],
        cwd: destination,
        env,
        silent: true,
      });
      expect(nestedVersion).toContain(
        `\n${packageManager.slice(manager.length + 1)}\n`,
      );
    }
    await exec(command, {
      args,
      cwd: destination,
      env,
      // NOTE: a spare answer covers a manager that asks again once trusting one package drops its default trust in another
      input: 'y\ny\n',
      silent: true,
    });
  }, 300_000);

  it('should install the preset and presetter and declare usable scripts', async () => {
    const json = JSON.parse(
      await readFile(join(destination, 'package.json'), 'utf8'),
    ) as PackageJson;

    expect(json).toMatchObject({
      devDependencies: {
        'presetter': expect.any(String),
        '@presetter/preset-esm': expect.any(String),
        '@typescript/native': expect.any(String),
        'typescript': expect.any(String),
        '@types/node': expect.any(String),
        'vitest': expect.any(String),
        '@vitest/coverage-v8': expect.any(String),
      },
      scripts: {
        'prepare': 'run prepare',
        'build': 'run build',
        'lint': 'run lint --',
        'test': 'run test --',
        'test:coverage': 'run test:coverage --',
        'test:watch': 'run test:watch --',
        'typecheck': 'run typecheck --',
      },
    });
    const compiler = await exec(join(destination, 'node_modules/.bin/tsc'), {
      args: ['--version'],
      cwd: destination,
      env,
      silent: true,
    });
    const api = await exec('node', {
      args: [
        '--input-type=module',
        '--eval',
        "import ts from 'typescript'; console.log(ts.version)",
      ],
      cwd: destination,
      env,
      silent: true,
    });
    expect(compiler).toMatch(/Version 7\./);
    expect(api).toMatch(/^6\.\d+\.\d+$/m);
    log(`adopted ${manager} project compiler and API:\n${compiler}\n${api}`);
    expect(
      await readFile(join(destination, 'presetter.config.ts'), 'utf8'),
    ).toContain("from '@presetter/preset-esm'");
    for (const file of [
      'eslint.config.ts',
      'tsconfig.json',
      'tsconfig.build.json',
      'vitest.config.ts',
      '.gitignore',
    ]) {
      expect(await readFile(join(destination, file), 'utf8')).not.toBe('');
    }
  });

  for (const script of ['build', 'lint', 'typecheck', 'test']) {
    it(`should run ${script} successfully`, async () => {
      await runScript(script, destination, manager);
    });
  }

  it('should run the git-cliff the preset brings through the changelog script in a repository with no tag', async () => {
    const json = JSON.parse(
      await readFile(join(destination, 'package.json'), 'utf8'),
    ) as PackageJson;
    const version = join(destination, 'bumped-version');

    expect(json.devDependencies).not.toHaveProperty('git-cliff');

    try {
      await exec('git', {
        args: ['init', '--quiet'],
        cwd: destination,
        env,
        silent: true,
      });
      await exec('git', {
        args: [
          '-c',
          'user.name=e2e',
          '-c',
          'user.email=e2e@example.com',
          '-c',
          'commit.gpgsign=false',
          'commit',
          '--quiet',
          '--allow-empty',
          '--message',
          'feat: start',
        ],
        cwd: destination,
        env,
        silent: true,
      });
      // NOTE: run prints its progress on stdout, so git-cliff writes the version to a file
      await exec(join(destination, 'node_modules/.bin/presetter'), {
        args: [
          'run',
          '--template',
          'changelog',
          '--',
          '--bumped-version',
          '--output',
          version,
        ],
        cwd: destination,
        env,
        silent: true,
      });

      expect(await readFile(version, 'utf8')).toBe('v0.1.0\n');
    } finally {
      await rm(join(destination, '.git'), { recursive: true, force: true });
      await rm(version, { force: true });
    }
  });

  it('should succeed again without changing the config or package manifest', async () => {
    const paths = ['presetter.config.ts', 'package.json'].map((file) =>
      join(destination, file),
    );
    const before = await Promise.all(
      paths.map(async (path) => readFile(path, 'utf8')),
    );

    const rerun = await exec(command, {
      args,
      cwd: destination,
      env,
      input: '',
      silent: true,
    });

    expect(rerun).not.toMatch(/Builds deferred|Allow\? \(y\/N\)/);
    expect(
      await Promise.all(paths.map(async (path) => readFile(path, 'utf8'))),
    ).toEqual(before);
  }, 300_000);

  describe('with pretest steps contributed by presetter.config.ts', () => {
    const journal = join(destination, 'steps.log');
    const fixtures = join(FIXTURES_DIR, 'journal');

    /**
     * declares the given package scripts and contributes journaling pretest steps and an e2e spec
     * @param scripts the only scripts package.json declares
     */
    async function prepareJournalProject(
      scripts: Record<string, string>,
    ): Promise<void> {
      const path = join(destination, 'package.json');
      const json = JSON.parse(await readFile(path, 'utf8')) as PackageJson;

      await writeFile(
        path,
        `${JSON.stringify({ ...json, scripts }, null, 2)}\n`,
      );
      await copyFile(
        join(fixtures, 'presetter.config.ts'),
        join(destination, 'presetter.config.ts'),
      );
      // NOTE: the fixture takes its e2e name only once copied, so this package's own E2E run never collects it
      await copyFile(
        join(fixtures, 'record.ts'),
        join(destination, 'spec/index.spec.e2e.ts'),
      );
      await rm(journal, { force: true });
    }

    /**
     * runs a script through the package manager and reads the steps it records
     * @param script script to run
     * @returns the steps recorded during the run, in order
     */
    async function recordSteps(script: string): Promise<string[]> {
      await runScript(script, destination, manager);
      const steps = await readFile(journal, 'utf8');

      // NOTE: cmd.exe echoes the space before a redirection too, so each line is trimmed
      return steps
        .trim()
        .split('\n')
        .map((step) => step.trim());
    }

    it('should run the e2e steps once before the e2e tests and no unit steps', async () => {
      await prepareJournalProject({ 'test:e2e': 'run test:e2e --' });

      expect(await recordSteps('test:e2e')).toEqual(['pretest:e2e', 'E2E']);
    });

    it.each([
      ['test', ['pretest:unit']],
      ['test:unit', ['pretest:unit']],
      ['test:int', ['pretest:int']],
      ['test:coverage', ['pretest:unit']],
    ])('should run only its own steps once for %s', async (script, steps) => {
      await prepareJournalProject({ [script]: `run ${script} --` });

      expect(await recordSteps(script)).toEqual(steps);
    });

    it('should run a package.json pretest once in place of the preset one', async () => {
      await prepareJournalProject({
        pretest: 'echo package.json >> steps.log',
        test: 'run test --',
      });

      expect(await recordSteps('test')).toEqual(['package.json']);
    });
  });
});
