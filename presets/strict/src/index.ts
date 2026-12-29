import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

import { deferAsset, preset } from '@presetter/types';

import manifest from '../package.json' with { type: 'json' };

import * as eslintOverride from './eslint/override';
import * as vitestOverride from './vitest/override';

/** list of configurable variables */
export interface Variables {}

export const DEFAULT_VARIABLES = {} satisfies Variables;

const DIR = dirname(fileURLToPath(import.meta.url));

// paths to the template directory
const OVERRIDES = resolve(DIR, '..', 'overrides');

export default preset(manifest.name, {
  root: resolve(import.meta.dirname, '..'),
  assets: {
    // NOTE: only a dynamic import keeps the ESLint plugins
    // out of runs that never generate the config; deferAsset confines it to assets
    'eslint.config.ts': deferAsset(async () => import('./eslint/template')),
  },
  override: {
    scripts: resolve(OVERRIDES, 'scripts.yaml'),
    assets: {
      'eslint.config.ts': eslintOverride,
      'vitest.config.ts': vitestOverride,
    },
  },
});
