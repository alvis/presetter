import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

import esm from '@presetter/preset-esm';
import node from '@presetter/preset-node';
import react, {
  DEFAULT_VARIABLES as REACT_DEFAULT_VARIABLES,
} from '@presetter/preset-react';
import strict from '@presetter/preset-strict';
import web from '@presetter/preset-web';

import { preset } from 'presetter';

import manifest from '../package.json' with { type: 'json' };

import * as eslintOverride from './eslint/override';
import * as eslintTemplate from './eslint/template';
import vitestTemplate from './vitest/template';

import type { Variables } from '@presetter/preset-react';

export type { Variables } from '@presetter/preset-react';

export const DEFAULT_VARIABLES = {
  ...REACT_DEFAULT_VARIABLES,
  output: 'dist',
} satisfies Variables;

const DIR = fileURLToPath(dirname(import.meta.url));

// paths to the template directory
const TEMPLATES = resolve(DIR, '..', 'templates');

export default preset(manifest.name, {
  root: resolve(import.meta.dirname, '..'),
  extends: [esm, node, strict, web, react],
  variables: DEFAULT_VARIABLES,
  setup: {
    scripts: {
      build: 'run build',
      dev: 'run dev --',
      start: 'run start --',
    },
  },
  scripts: {
    build: 'next build',
    dev: 'next dev',
    start: 'next start',
  },
  assets: ({ variables }) => ({
    '.gitignore': resolve(TEMPLATES, 'gitignore'),
    '.npmignore': resolve(TEMPLATES, 'npmignore'),
    '.postcssrc.json': resolve(TEMPLATES, 'postcss.yaml'),
    'eslint.config.ts': eslintTemplate,
    'next-env.d.ts': resolve(TEMPLATES, 'next-env.d.ts'),
    'tsconfig.json': resolve(TEMPLATES, 'tsconfig.yaml'),
    'tsconfig.build.json': resolve(TEMPLATES, 'tsconfig.build.yaml'),
    'vitest.config.ts': vitestTemplate,
    [`${variables.types}/image.d.ts` as 'image.d.ts']: null,
    [`${variables.types}/style.d.ts` as 'style.d.ts']: null,
  }),
  override: {
    assets: {
      'eslint.config.ts': eslintOverride,
    },
  },
});
