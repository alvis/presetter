import { asset } from 'presetter';

import type { Linter } from 'eslint';

const NAMING_CONVENTION = '@typescript-eslint/naming-convention';

/** the part of a naming-convention option used to locate the variable selector */
interface NamingOption {
  selector: string | string[];
  format: string[] | null;
  filter?: unknown;
}

/**
 * allows PascalCase variables ending in Context (e.g. React contexts) in a config's naming convention
 * @param config an ESLint config that may define the naming convention
 * @returns the config with a context-name allowance added to its variable selector
 */
function allowPascalCaseContexts(config: Linter.Config): Linter.Config {
  const entry = config.rules?.[NAMING_CONVENTION];

  // only extend a config applying to all files, leaving file-scoped overrides as they are
  if (config.files || !Array.isArray(entry)) {
    return config;
  }

  const [severity, ...options] = entry as [
    Linter.RuleSeverity,
    ...NamingOption[],
  ];
  const variable = options.find(
    ({ filter, selector }) => !filter && [selector].flat().includes('variable'),
  );

  if (!variable?.format) {
    return config;
  }

  return {
    ...config,
    rules: {
      ...config.rules,
      [NAMING_CONVENTION]: [
        severity,
        ...options,
        {
          ...variable,
          selector: 'variable',
          // a filtered selector takes precedence over the plain variable selector
          filter: { regex: 'Context$', match: true },
          format: ['PascalCase', ...variable.format], // for react contexts
        },
      ],
    },
  };
}

export default asset<{ default: Linter.Config[] }>((current, { variables }) => {
  const configs = (current?.default ?? []).map(allowPascalCaseContexts);

  const hasTypescriptEslint = configs.some(
    (config) => !!config.plugins?.['@typescript-eslint'],
  );

  const hasJsDoc = configs.some((config) => !!config.plugins?.jsdoc);

  return {
    default: [
      ...configs,
      {
        name: '@presetter/preset-react:override:react-files',
        files: ['**/*.[jt]sx'],
        rules: {
          'max-lines-per-function': [
            'warn',
            {
              max: 120, // extend the default to 120 lines for functional components
              skipBlankLines: true,
              skipComments: true,
              IIFEs: true,
            },
          ],
          ...(hasTypescriptEslint && {
            [NAMING_CONVENTION]: [
              'error', // add PascalCase to the list for functional components
              {
                selector: 'default',
                format: [
                  'camelCase', // default
                ],
                leadingUnderscore: 'allow', // default
                trailingUnderscore: 'allow', // default
              },
              {
                selector: 'import',
                format: [
                  'camelCase', // default, for functions and variables
                  'PascalCase', // default, for classes
                ],
              },
              {
                selector: 'function',
                format: [
                  'camelCase', // default
                  'PascalCase', // for react components
                ],
              },
              {
                selector: 'objectLiteralMethod',
                format: null, // disable as an object literal is likely used for assigning parameters to a third-party library
              },
              {
                selector: 'objectLiteralProperty',
                format: null, // disable as an object literal is likely used for assigning parameters to a third-party library
              },
              {
                selector: 'parameter',
                format: [
                  'camelCase', // default
                  'PascalCase', // for react components
                ],
                leadingUnderscore: 'allow', // default
                trailingUnderscore: 'allow', // default
              },
              {
                selector: 'variable',
                format: [
                  'PascalCase', // for react functional components
                  'camelCase', // default, for variables
                  'UPPER_CASE', // default, for constants
                ],
                leadingUnderscore: 'allow', // add _prefix to ignore the rule
                trailingUnderscore: 'allow', // add _suffix to ignore the rule
              },
              {
                selector: 'typeLike',
                format: [
                  'PascalCase', // default
                ],
              },
            ],
          }),
          ...(hasJsDoc && {
            'jsdoc/require-returns': [
              'error', // tell us what the function is expected to return unless it's a JSX element
              {
                checkGetters: false,
                contexts: [
                  "FunctionDeclaration:has(BlockStatement > ReturnStatement:not([argument.type='JSXElement']))",
                  "ArrowFunctionExpression:has(BlockStatement > ReturnStatement:not([argument.type='JSXElement']))",
                ],
              },
            ],
          }),
        },
      },
      {
        name: '@presetter/preset-react:override:test-files',
        files: [`${variables.test!}/**/*.[jt]sx`],
        // disable rules that are not suitable for test files
        rules: {
          'max-lines-per-function': 'off', // allows longer functions in tests, especially when handling complex expected values
          ...(hasTypescriptEslint && {
            [NAMING_CONVENTION]: 'off', // ignores strict naming conventions in tests for flexibility with expected values
          }),
          ...(hasTypescriptEslint && {
            'jsdoc/require-returns': 'off', // does not require return documentation for test functions
          }),
        },
      },
    ] as Linter.Config[],
  };
});
