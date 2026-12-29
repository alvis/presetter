---
sidebar_position: 2
title: '@presetter/preset-essentials'
---

# @presetter/preset-essentials

🏄🏻 _A collection of opinionated configurations for a TypeScript project_

The **essentials preset** is the foundation of the Presetter ecosystem, providing all the core development tools and configurations you need to build modern TypeScript projects. It's designed to get you from zero to productive development in seconds.

## 🎯 Purpose

**@presetter/preset-essentials** eliminates the tedious setup of TypeScript development environments by providing:

- **Instant productivity**: Start coding immediately without configuration overhead
- **Best practices**: Pre-configured tools following community standards
- **Type safety**: Strict TypeScript configuration for robust development
- **Quality assurance**: Automated linting, formatting, and testing
- **Developer experience**: Git hooks, hot reloading, and helpful scripts

## 🚀 Features

### Core Development Tools
- **🛠️ TypeScript 7 CLI + TypeScript 6 API** - Type-safe JavaScript with a strict configuration targeting **ES2024**, including `noUncheckedIndexedAccess` for safer indexed access
- **🚨 ESLint 10** - Code quality enforcement with TypeScript support
- **💅 Prettier 3** - Consistent code formatting
- **🧪 Vitest 5** - Fast unit testing with coverage reporting
- **💰 git-cliff** - Automated semantic versioning and changelogs
- **🔧 zx** - Cross-platform shell scripting

### Quality Assurance
- **Git hooks** with Husky for pre-commit quality checks
- **Lint-staged** for efficient linting of changed files
- **Coverage reporting** with comprehensive test metrics
- **Automatic .gitignore** integration with ESLint
- **Nearest ESLint config** lookup for package-level overrides

### Developer Experience
- **Hot reloading** for development workflow
- **Watch mode** for continuous testing
- **Cross-platform** script compatibility
- **Path mapping** support for clean imports

## 💫 Installation

### Quick Start

```bash
# In a project with a package.json
npx presetter use @presetter/preset-essentials
```

### Package.json Setup

`use` adds the script delegates below through `setup.scripts`. For manual installation, add the delegates yourself; package metadata such as `type`, `main`, and `types` remains yours to maintain:

```json
{
  "type": "module",
  "main": "lib/index.js",
  "types": "lib/index.d.ts",
  "scripts": {
    "prepare": "run prepare",
    "build": "run build",
    "lint": "run lint --",
    "test": "run test --",
    "test:coverage": "run test:coverage --",
    "test:watch": "run test:watch --",
    "typecheck": "run typecheck --"
  }
}
```

## 📋 Configuration Files Generated

After bootstrapping, your project will include:

- **`tsconfig.json`** - TypeScript compiler configuration
- **`tsconfig.build.json`** - Production build configuration
- **`eslint.config.ts`** - ESLint rules and plugins
- **`.prettierrc.json`** - Code formatting preferences
- **`vitest.config.ts`** - Test runner configuration
- **`.lintstagedrc.json`** - Pre-commit hook configuration
- **`.npmignore`** - NPM packaging exclusions
- **`.husky/`** - Git hook scripts

## 📁 Project Structure

The preset expects this project structure:

```
(root)
 ├─ .git
 ├─ .husky/
 ├─ .lintstagedrc.json
 ├─ .npmignore
 ├─ .prettierrc.json
 ├─ presetter.config.ts
 ├─ node_modules/
 ├─ src/
 │   ├─ index.ts          # Main entry point
 │   └─ (other files)
 ├─ spec/
 │   └─ *.spec.ts         # Test files
 ├─ package.json
 ├─ eslint.config.ts
 ├─ tsconfig.json
 ├─ tsconfig.build.json
 └─ vitest.config.ts
```

## 📋 Available Scripts

### Build & Development

#### `run build`
Transpile TypeScript source code and replace any mapped paths.

```bash
npm run build
# or
run build
```

**Build pipeline:** `tsrs` compiles the code, then `tsc-alias` rewrites the emitted imports.

```yaml
build:typescript:tsc: tsrs -p tsconfig.build.json
build:typescript:alias: tsc-alias --resolve-full-paths --resolve-package-subpaths --dir {output}
```

- `tsc-alias --resolve-full-paths` is sufficient: it rewrites extensionless relative specifiers to the emitted file (`./foo` → `./foo.js`) and directory specifiers to their index file (`./services` → `./services/index.js`), across static imports, re-exports, side-effect imports, literal dynamic `import()`, `require()` and `.d.ts` files. `--resolve-package-subpaths` adds an extension to deep imports into packages without an `exports` field. Packages with an `exports` field and native `#` subpath imports are never rewritten. Your source needs neither `.js` extensions nor NodeNext.
- **Breaking change:** the build no longer rewrites `__dirname` / `__filename` in emitted ESM. ESM source must use `import.meta.dirname` / `import.meta.filename`, which every supported Node.js version (22.13 or later) provides.
- **Source map limit:** the templates use `inlineSourceMap`. Line mappings stay exact, but when one statement contains a rewritten import followed by more code, columns after the specifier shift by the number of characters added. The former pipeline had the same limit.

#### `run clean`
Clean up any previously transpiled code.

```bash
run clean
```

#### `run start`
Watch source files and rebuild on change (development service).

```bash
run start
```

### Testing

#### `run test`
Run unit tests with Vitest by default, after the `pretest:unit:*` steps that its `pretest` hook runs. The script runs bare Vitest, which registers only `UNIT` (`*(UNIT)` in monorepos); other presets may add always-on projects, such as Storybook's `STO`.

```bash
run test

# With options
run test -- --watch
run test -- --ui
```

Bare `vitest` registers only `UNIT`. Passing `--project` (or `-p`) registers every project for Vitest to filter, so `run test:vitest -- --project='*'` runs them all. Files with an `.int`, `.integration`, or `.e2e` suffix belong to INT or E2E even when they also end in `.spec.*`. Each project typechecks its own files; UNIT also typechecks Vitest's default `*.{test,spec}-d.*` type-test files. Every project collects its test files from the package directory, replacing any root-level `test.dir`, so its patterns and exclusions hold when Vitest runs from another directory; coverage paths still resolve from Vitest's root.

#### `run test:unit`
Run unit projects only (named `UNIT` or matching `*(UNIT)`), after the `pretest:unit:*` steps that its `pretest:unit` hook runs.

```bash
run test:unit
```

#### `run test:int`
Run integration projects only (named `INT` or matching `*(INT)`), after the `pretest:int:*` steps that its `pretest:int` hook runs.

```bash
run test:int
```

#### `run test:e2e`
Run end-to-end projects only (named `E2E` or matching `*(E2E)`), after the `pretest:e2e:*` steps that its `pretest:e2e` hook runs. Add a step such as `'pretest:e2e:build': 'run build'` through `scripts` in `presetter.config.ts`; `"test:e2e": "run test:e2e --"` in `package.json` is enough to run it.

```bash
run test:e2e
```

#### `run typecheck`
Run TypeScript type checking without emitting files.

```bash
run typecheck
```

#### `run test:watch`
Continuously run unit tests whenever source code changes. It runs `test`, so the `pretest:unit:*` steps run once before watching starts.

```bash
run test:watch
```

#### `run test:coverage`
Run unit tests with coverage reporting. It runs `test`, so the `pretest:unit:*` steps run first.

```bash
run test:coverage
```

#### Automatic setup files

Vitest detects conventional setup files when its configuration loads. `<test>`
is the `test` variable (default `spec`):

| Project | Suffixes, in order     |
| ------- | ---------------------- |
| UNIT    | empty, `.unit`         |
| INT     | `.int`, `.integration` |
| E2E     | `.e2e`                 |

`setupFiles` searches `vitest.setup`, `<test>/setup`, then `<test>/vitest.setup`;
`globalSetup` searches `vitest.global-setup`, `<test>/global-setup`, then
`<test>/vitest.global-setup`. Each base uses the suffixes above, then extensions
`ts`, `mts`, `cts`, `js`, `mjs`, `cjs`. All matches load in that order.

For example:

- `vitest.setup.ts` — UNIT
- `spec/setup.unit.ts` — UNIT
- `spec/vitest.global-setup.int.ts` — INT

Unsuffixed files belong only to UNIT. User-configured setup files are kept.
Detected setup modules are excluded from test collection.

##### Folder-scoped setup files

A nested folder of `<test>` can hold its own setup files. A `setup<suffix>`,
`global-setup<suffix>`, `vitest.setup<suffix>` or `vitest.global-setup<suffix>`
file there applies only to the specs in that folder's subtree. The suffix still
selects the project, and the fixed names at the root and directly in `<test>`
behave as above.

| File                              | Applies to                     |
| --------------------------------- | ------------------------------ |
| `spec/setup.unit.ts`              | every UNIT spec                |
| `spec/api/setup.unit.ts`          | UNIT specs under `spec/api/`   |
| `spec/api/db/global-setup.int.ts` | INT specs under `spec/api/db/` |

- Within a folder the base, suffix and extension order above applies, with
  `setup` before `vitest.setup`.
- The fixed files load first, then outer folders before inner ones. Sibling
  folders run in plain string order of their names, so `B` comes before `a`.
- Dot-folders, `node_modules` and symlinked folders are not scanned.
- Only the names above are detected; `docker-setup.ts` or
  `docker-global-setup.ts` is not.
- Detected files are never collected as tests.

##### Scoping setup files by hand

`@presetter/preset-essentials/vitest` exports two helpers for setup files whose
specs are not one folder. A setup that serves one folder needs no helper: put it
in that folder as `global-setup.int.ts` or `setup.int.ts`, and it is detected
and scoped to the folder. Use the helpers when several folders share one
resource, which a setup file in each folder would start once per folder, or when
specs are picked by name rather than by folder.

Call them inside a project's `globalSetup` or `setupFiles` in a
`presetter.config.ts` override. Essentials keys its projects by `test.name`, so
wrap the entry in `mergeIfExists`: it merges into INT when INT is registered and
is dropped otherwise, since a bare run registers only UNIT:

| Helper                          | List it in    | Effect                                                                                             |
| ------------------------------- | ------------- | -------------------------------------------------------------------------------------------------- |
| `scopeGlobalSetup(globs, file)` | `globalSetup` | imports `file`, then runs its setup and teardown, only when a selected spec of the project matches |
| `scopeSetup(globs, file)`       | `setupFiles`  | imports `file` only before the spec files that match                                               |

```typescript
// presetter.config.ts
import essentials from '@presetter/preset-essentials';
import {
  scopeGlobalSetup,
  scopeSetup,
} from '@presetter/preset-essentials/vitest';
import { asset, mergeIfExists, preset } from 'presetter';

import type { ViteUserConfig } from 'vitest/config';

export default preset('my-package', {
  extends: [essentials],
  override: {
    assets: {
      'vitest.config.ts': asset<{ default: ViteUserConfig }>({
        default: {
          test: {
            // merge into INT, and add nothing when a bare run registers only UNIT
            projects: mergeIfExists('test.name', [
              {
                test: {
                  name: 'INT',
                  globalSetup: [
                    // one registry for both folders, started once when either is selected
                    scopeGlobalSetup(
                      ['spec/registry/**', 'spec/deploy/**'],
                      'setup/docker.ts',
                    ),
                    // specs named after the resource they need, wherever they live
                    scopeGlobalSetup(
                      ['spec/**/*.ecr.int.spec.ts'],
                      'setup/ecr.ts',
                    ),
                  ],
                  setupFiles: [
                    scopeSetup(
                      ['spec/**/*.ecr.int.spec.ts'],
                      'setup/ecr-each.ts',
                    ),
                  ],
                },
              },
            ]),
          },
        },
      }),
    },
  },
});
```

- A relative `file` and every glob are relative to the directory of the
  project's `vitest.config.ts`; an absolute `file` is used as is. Globs use `/`
  separators and match dot-folders.
- A global setup file follows Vitest's contract: a default export, or `setup`
  and `teardown` exports. It is imported only when a selected spec of that
  project matches. A run with no file filter selects every spec, so it runs
  whenever one of the project's specs matches.
- A per-file setup is imported only before matching spec files.
- Files scoped by hand are not excluded from test collection, so keep them
  outside the project's test patterns.

##### Limits of scoped setup files

- In watch mode, whether a scoped global setup runs is decided once per
  session.
- With `isolate: false`, a scoped per-file setup loads once per worker.
- Outside a project built by the essentials template, `scopeGlobalSetup` falls
  back to Vitest's root and `scopeSetup` to the working directory.
- Each scoped setup gets its own folder under `.cache/presetter/vitest` in the
  working directory: unchanged copies of the wrapper files shipped with this
  preset, and a `scope.json` naming the setup file and its globs. No code is
  generated.
- When a scoped setup file, or anything it imports, changes, `vitest --changed`
  and `vitest related` select every spec of the project that lists it, not only
  the ones in the folder. The essentials template makes this link, so a project
  built without it has none.
- Keep `.cache` in `.gitignore`, as the generated one does: Vitest counts an
  untracked wrapper as a change, which selects the whole project every time.

### Release Management

#### `run release`
Bump the version and generate the changelog with [git-cliff](https://git-cliff.org), then commit and tag the release.

```bash
run release

# With a prerelease tag
PRERELEASE=alpha run release
```

#### `run release:pr`
Prepare the release as a pull request instead of a local commit and tag. It resets `releases/next` to the default branch and regenerates the configuration there with `presetter bootstrap`, so the version and changelog follow the current `cliff.yaml` rather than the one last bootstrapped. It computes the next version with git-cliff unless you name one, and runs `release:changelog` with `VERSION` exported. It then runs `release:prepare` if you define one, commits `chore(release): publish v<version>`, force-pushes the branch and opens or updates the Release PR. Its description says how to publish and carries the version's git-cliff section, which the GitHub release note is built from. Squash-merge it to release.

Add a delegate to `package.json` so `npm run release:pr` reaches the preset's script, and put anything else that must carry the new version in `release:prepare`:

```json title="package.json"
{
  "scripts": {
    "release:pr": "run release:pr --",
    "release:prepare": "node scripts/stamp-version.js"
  }
}
```

```bash
npm run release:pr                 # next version, e.g. v2.1.0
npm run release:pr -- beta.0       # prerelease, e.g. v2.1.0-beta.0
npm run release:pr -- 3.0.0        # exactly v3.0.0
npm run release:pr -- v3.0.0-rc.0  # exactly v3.0.0-rc.0
```

`release:prepare` reads the version from `VERSION`, and a failing hook stops the release before anything is pushed. `release:pr` must run from the repository root on a clean working tree, with the regenerated output committed on the default branch: it stops when `presetter bootstrap` changes a file the default branch tracks or doesn't ignore. It needs a signed-in [`gh`](https://cli.github.com) and a POSIX shell. The [README](https://github.com/alvis/presetter/blob/main/presets/essentials/README.md#release-pr) lists every step, and [Continuous Integration](../../advanced/continuous-integration.md#release-flow) shows how the merge publishes.

#### `run changelog`
Run git-cliff with the repository root's `cliff.yaml`, passing on the arguments after `--`. git-cliff comes with this preset, so your project doesn't need to declare it.

```bash
npx presetter run changelog -- --unreleased --strip all
```

## 🔩 Customization

### Basic Customization

```typescript
// presetter.config.ts
import { preset } from 'presetter';
import essentials from '@presetter/preset-essentials';

export default preset('my-project', {
  extends: [essentials],
  variables: {
    source: 'lib',        // Change from default 'src'
    output: 'dist',       // Change from default 'lib'
    test: 'tests',        // Change from default 'spec'
    target: 'ES2020'      // Change TypeScript target
  }
});
```

### Advanced Configuration Override

```typescript
// presetter.config.ts
import { preset } from 'presetter';
import essentials from '@presetter/preset-essentials';

export default preset('custom-project', {
  extends: [essentials],
  override: {
    assets: {
      'tsconfig.json': {
        compilerOptions: {
          strict: false,           // Relax TypeScript strictness
          experimentalDecorators: true  // Enable decorators
        }
      },
      'eslint.config.ts': (current) => ({
        ...current,
        rules: {
          ...current.rules,
          'no-console': 'warn',    // Allow console with warning
          '@typescript-eslint/no-explicit-any': 'off'  // Allow any type
        }
      }),
      'vitest.config.ts': {
        test: {
          globals: true,           // Enable global test functions
          environment: 'jsdom'     // Use jsdom for DOM testing
        }
      }
    }
  }
});
```

### Combining with Other Presets

```typescript
// presetter.config.ts
import { preset } from 'presetter';
import essentials from '@presetter/preset-essentials';
import strict from '@presetter/preset-strict';

export default preset('production-ready', {
  extends: [essentials, strict],  // Add strict quality rules
  variables: {
    target: 'ES2022'
  }
});
```

## 💻 Included Dependencies

### Core Tools
- `@typescript/native` (`npm:typescript@^7.1.2`) - TypeScript 7 CLI
- `typescript` (`npm:@typescript/typescript6@^6.0.0`) - TypeScript 6 API, [temporary](../../introduction/installation.md#using-typescript-7-with-the-typescript-6-api) until every tool the presets and website use runs without it
- `eslint` (^10.12.0) - Linting utility
- `prettier` (^3.0.0) - Code formatter
- `vitest` (^5.0.0) - Test framework

### TypeScript Compiler Setup

TypeScript 7.0 launched without a stable compiler API. `presetter use` installs TypeScript 7 under the `@typescript/native` alias and aliases `typescript` to `@typescript/typescript6`, keeping TypeScript 6 API imports available for tools such as `typescript-eslint`. The compatibility package also provides `tsc6` for the TypeScript 6 compiler.

See [Using TypeScript 7 with the TypeScript 6 API](../../introduction/installation.md#using-typescript-7-with-the-typescript-6-api) for the installation command and dependency example.

### ESLint Plugins
- `typescript-eslint` (^8.78.0) - TypeScript parser and rules
- `eslint-plugin-import-x` (^4.17.0) - Import/export syntax checking
- `eslint-plugin-jsdoc` - JSDoc comment validation
- `@eslint-community/eslint-plugin-eslint-comments` - ESLint directive validation

### Build & Development
- `tsrs` (^7.1.0) - Rust port of the TypeScript 7 compiler, a drop-in `tsc` CLI
- `tsc-alias` (^1.9.0) - Path mapping and import path resolution
- `cross-env` (^10.0.0) - Cross-platform environment variables
- `jiti` (^2.4.0) - Runtime TypeScript and ESM support

### Quality & Tooling
- `husky` (^9.0.0) - Git hook management
- `lint-staged` (^16.0.0) - Run linters on staged files
- `git-cliff` (^2.12.0) - Version calculation and changelog generation
- `@vitest/coverage-v8` (^5.0.0) - Test coverage reporting
- `zx` (^8.0.0) - Shell scripting utilities

## 🔧 Common Use Cases

### Node.js Application

```typescript
// presetter.config.ts
export { default } from '@presetter/preset-essentials';

// package.json
{
  "type": "module",
  "main": "lib/index.js",
  "bin": {
    "my-cli": "lib/cli.js"
  }
}
```

### NPM Library

```typescript
// presetter.config.ts
import { preset } from 'presetter';
import essentials from '@presetter/preset-essentials';

export default preset('my-library', {
  extends: [essentials],
  variables: {
    target: 'ES2018'  // Broader compatibility for libraries
  },
  override: {
    assets: {
      'package.json': {
        files: ['lib'],
        exports: {
          '.': {
            types: './lib/index.d.ts',
            import: './lib/index.js'
          }
        }
      }
    }
  }
});
```

### Workspace Package

```typescript
// presetter.config.ts
import { preset } from 'presetter';
import essentials from '@presetter/preset-essentials';

export default preset('workspace-package', {
  extends: [essentials],
  variables: {
    source: 'src',
    output: 'dist'
  }
});
```

## ⚡ Performance Tips

### Faster Builds
- Use `--skipLibCheck` in TypeScript for faster compilation
- Enable `incremental` compilation for large projects
- Consider `--transpileOnly` for development builds

### Efficient Testing
- Use test patterns to run specific test suites
- Enable coverage only when needed
- Utilize watch mode for development

### Optimized Linting
- Use lint-staged to lint only changed files
- Configure ESLint cache for faster subsequent runs
- Set appropriate ignore patterns

## 🐛 Troubleshooting

### Common Issues

**TypeScript compilation errors:**
```bash
# Check TypeScript configuration
cat tsconfig.json

# Verify target compatibility
npx tsc --showConfig
```

**ESLint configuration conflicts:**
```bash
# Test ESLint configuration
npx eslint --print-config src/index.ts

# Debug rules
npx eslint src/index.ts --debug
```

**Test failures:**
```bash
# Run tests with verbose output
run test -- --reporter=verbose

# Check Vitest configuration
cat vitest.config.ts
```

### Performance Issues

**Slow builds:**
- Enable TypeScript incremental compilation
- Use `--skipLibCheck` for faster compilation
- Consider excluding large dependencies from type checking

**Slow tests:**
- Use test patterns to run specific suites
- Enable test parallelization
- Mock expensive operations

## 🔗 Integration Examples

### CI/CD Pipeline

Presetter's shared quality workflow runs this preset's `typecheck`, `test` and `lint` scripts on pnpm projects, scoping tests and lint to the changed files on pull requests:

```yaml title=".github/workflows/quality.yaml"
name: Quality

on:
  pull_request:
    types: [opened, reopened, synchronize, ready_for_review]
  push:
    branches: [main]

permissions:
  contents: read
  # the conflict gate reads pull requests
  pull-requests: read

jobs:
  quality:
    # replace v10.0.0 with the latest Presetter release
    uses: alvis/presetter/.github/workflows/quality.yaml@v10.0.0
```

See [Continuous Integration](../../advanced/continuous-integration.md) for inputs, private registries, coverage and monorepos.

### VS Code Integration

```json
// .vscode/settings.json
{
  "typescript.preferences.includePackageJsonAutoImports": "on",
  "eslint.format.enable": true,
  "editor.defaultFormatter": "esbenp.prettier-vscode",
  "editor.formatOnSave": true,
  "editor.codeActionsOnSave": {
    "source.fixAll.eslint": true
  }
}
```

## 🔄 Migration Guide

For existing `import/*` customizations, follow the [import-x migration guide](../../tutorials/migration-guides/eslint-import-to-import-x.md).

### From Manual Setup

```bash
# 1. Remove existing tool configurations
rm .eslintrc.* prettier.config.* jest.config.* tsconfig.json

# 2. Install, configure, and bootstrap
npx presetter use @presetter/preset-essentials
```

### From Create React App

```bash
# 1. Eject first (if needed)
npm run eject

# 2. Install, configure, and bootstrap
npx presetter use @presetter/preset-essentials
rm -rf config/ scripts/  # Remove CRA configs
```

## 🕰️ Next Steps

After setting up the essentials preset:

1. **Choose module system**: Add [ESM](../module-systems/esm), [CJS](../module-systems/cjs), or [Hybrid](../module-systems/hybrid)
2. **Enhance quality**: Consider [Strict preset](../quality/strict) for additional rules
3. **Add framework support**: Integrate [React](../frameworks/react) or [Web](../frameworks/web) tools
4. **Bundle for distribution**: Use [Rollup preset](../bundling/rollup) for libraries

## 📚 Related Resources

- [Configuration Guide](/docs/introduction/configuration) - Deep dive into customization
- [CLI Reference](/docs/cli-reference) - Command usage and options
- [Module System Presets](../module-systems) - ESM, CJS, and Hybrid configurations
- [GitHub Repository](https://github.com/alvis/presetter) - Source code and issues
