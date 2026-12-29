import type { ViteUserConfig } from 'vitest/config';

export default {
  test: {
    coverage: {
      provider: 'v8',
      thresholds: {
        branches: 100,
        functions: 100,
        lines: 100,
        statements: 100,
      },
    },
  },
} satisfies ViteUserConfig;
