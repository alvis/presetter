import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

import { deferAsset, preset } from '@presetter/types';

import manifest from '../package.json' with { type: 'json' };

import eslintOverride from './eslint/override';
import tsconfigOverride from './tsconfig/override';

const DIR = dirname(fileURLToPath(import.meta.url));

// paths to the template directory
const TEMPLATES = resolve(DIR, '..', 'templates');

/** list of configurable variables */
export interface Variables {
  /** the directory containing the whole repository (default: .) */
  root: string;
  /** the directory containing all source code (default: generated) */
  generated: string;
  /** the directory containing all source code (default: src) */
  source: string;
  /** the directory containing all extra typing files (default: types) */
  types: string;
  /** the directory containing all the compiled files (default: lib) */
  output: string;
  /** the directory containing all test files (default: spec) */
  test: string;
  /** the typescript build target */
  target: string;
}

export const DEFAULT_VARIABLES = {
  root: '.',
  generated: 'generated',
  source: 'src',
  types: 'types',
  output: 'lib',
  test: 'spec',
  target: 'ES2024',
} satisfies Variables;

/**
 * get the list of templates provided by this preset
 * @returns list of preset templates
 */
export default preset(manifest.name, (context) => ({
  root: resolve(import.meta.dirname, '..'),
  variables: {
    ...DEFAULT_VARIABLES,
    // compute the repository root relative to the project root
    root: context.relativeRepoRoot,
  },
  scripts: resolve(TEMPLATES, 'scripts.yaml'),
  setup: {
    devDependencies: {
      '@typescript/native': 'npm:typescript@^7.1.2',
      // temporary: TypeScript 6 stays only until every tool the presets and website use runs without its JavaScript API;
      // known so far: typescript-eslint, @eslint-react/eslint-plugin, typedoc, @rollup/plugin-typescript and rollup-plugin-tsconfig-paths
      // (https://github.com/typescript-eslint/typescript-eslint/issues/13496)
      'typescript': 'npm:@typescript/typescript6@^6.0.0',
      '@types/node': '^24.0.0',
      'vitest': '^5.0.0',
      '@vitest/coverage-v8': '^5.0.0',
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
  },
  assets: {
    ...(context.isRepoRoot && {
      '.husky/pre-commit': resolve(TEMPLATES, 'pre-commit'),
      '.husky/pre-push': resolve(TEMPLATES, 'pre-push'),
      'cliff.yaml': resolve(TEMPLATES, 'cliff.yaml'),
    }),
    '.gitignore': resolve(TEMPLATES, 'gitignore'),
    '.lintstagedrc.json': resolve(TEMPLATES, 'lintstagedrc.yaml'),
    '.npmignore': resolve(TEMPLATES, 'npmignore'),
    '.prettierrc.json': resolve(TEMPLATES, 'prettierrc.yaml'),
    // NOTE: only a dynamic import keeps ESLint and Vitest
    // out of runs that never generate their configs; deferAsset confines it to assets
    'eslint.config.ts': deferAsset(async () => import('./eslint/template')),
    'tsconfig.json': resolve(TEMPLATES, 'tsconfig.yaml'),
    'tsconfig.build.json': resolve(TEMPLATES, 'tsconfig.build.yaml'),
    'vitest.config.ts': deferAsset(async () => import('./vitest/template')),
  },
  override: {
    assets: {
      'eslint.config.ts': eslintOverride,
      'tsconfig.json': tsconfigOverride,
    },
  },
}));
