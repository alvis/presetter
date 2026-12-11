import { asset } from '@presetter/types';

import { mergeConfig } from 'vitest/config';

import type { ViteUserConfig } from 'vitest/config';

/** app router special files that only compose route UI and are verified by e2e or stories rather than unit tests */
const ROUTE_ENTRIES = [
  'page',
  'layout',
  'template',
  'loading',
  'error',
  'not-found',
  'global-error',
  'global-not-found',
  'forbidden',
  'unauthorized',
  'default',
].join(',');

/** script extensions next.js accepts for app router special files */
const EXTENSIONS = ['ts', 'tsx', 'js', 'jsx'].join(',');

export default asset<{ default: ViteUserConfig }>((current, context) => {
  const { variables } = context;

  const entries = `{${ROUTE_ENTRIES}}.{${EXTENSIONS}}`;

  return {
    // NOTE: mergeConfig concatenates arrays, so inherited exclusions (barrels, type files) are kept
    default: mergeConfig(current?.default ?? {}, {
      test: {
        coverage: {
          exclude: [
            // app router under the source directory (e.g. src/app)
            `${variables.source!}/app/**/${entries}`,
            // app router at the project root, only reached when coverage include is widened
            `app/**/${entries}`,
          ],
        },
      },
    }),
  };
});
