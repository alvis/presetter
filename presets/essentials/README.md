# 🚀 @presetter/preset-essentials

<p align="center">
  <img src="https://raw.githubusercontent.com/alvis/presetter/master/assets/logo.svg" alt="Presetter logo" height="128">
</p>

<div align="center">

[![npm](https://img.shields.io/npm/v/@presetter/preset-essentials?style=flat-square)](https://github.com/alvis/presetter/releases)
[![build](https://img.shields.io/github/actions/workflow/status/alvis/presetter/test.yaml?branch=main&style=flat-square)](https://github.com/alvis/presetter/actions)
[![vulnerabilities](https://img.shields.io/sonar/vulnerabilities/presetter/main?server=https%3A%2F%2Fsonarcloud.io&style=flat-square)](https://sonarcloud.io/summary/new_code?id=presetter)
[![dependencies](https://img.shields.io/librariesio/release/npm/@presetter/preset-essentials?style=flat-square)](https://libraries.io/npm/@presetter/preset-essentials)

Essential development toolkit for TypeScript projects — zero setup, maximum productivity

•   [Usage](#-usage)   •   [Configuration](#-configuration-details)   •   [Comparison](#-comparison)   •   [FAQ](#-faq)   •

</div>

---

**This is a configuration template that works with [Presetter](https://github.com/alvis/presetter/blob/main/packages/presetter), the configuration management tool.**

## ⚡ TL;DR / Quick Start

```bash
# Install essentials preset
npm i -D presetter @presetter/preset-essentials

# Create presetter.config.ts
echo "export { default } from '@presetter/preset-essentials';" > presetter.config.ts

# Bootstrap your project
npx presetter bootstrap
```

Your TypeScript project is now configured with ESLint, Prettier, Vitest, Husky, and more — **ready to code!**

---

## ✨ Stop the Setup Madness

### How many hours have you spent configuring projects?

Setting up a new TypeScript project is painful. Install TypeScript, configure ESLint, set up Prettier, add Vitest, configure Husky, set up lint-staged, configure TypeScript paths, resolve tool conflicts...

**And that's just to write your first line of code.**

### The modern development setup nightmare

| Pain Point                | Traditional Approach                             | With preset-essentials            |
| ------------------------- | ------------------------------------------------ | --------------------------------- |
| **Initial Setup**         | 2-4 hours configuring 10+ tools                  | ✅ 2 minutes, fully configured    |
| **Tool Conflicts**        | Hours debugging ESLint + Prettier + TS conflicts | ✅ Pre-resolved configurations    |
| **Dependency Management** | Track 15+ dev dependencies manually              | ✅ Just 2 packages                |
| **Team Onboarding**       | "Good luck setting up your environment"          | ✅ `npm install` and you're ready |
| **Updates & Security**    | Update tools individually, fix breaking changes  | ✅ One command updates all        |

### What you get instead

**@presetter/preset-essentials is a configuration template that provides a complete TypeScript development environment.**

When used with [Presetter](https://github.com/alvis/presetter/blob/main/packages/presetter) (the configuration management tool), this preset automatically configures all essential development tools with battle-tested settings that work perfectly together.

- 🔧 **Complete Toolkit**: ESLint, Prettier, Vitest, Husky, TypeScript — everything configured
- ⚡ **Instant Setup**: From zero to fully configured in under 2 minutes
- 🎯 **Intelligent Defaults**: Opinionated settings that work for 90% of projects
- 🛡️ **Type-Safe**: Comprehensive TypeScript integration with strict settings
- 🚀 **Modern Tools**: Latest versions with best practices built-in
- 🔄 **Zero Conflicts**: Pre-tested tool combinations that work together

---

## 🎯 One Preset to Rule Them All

### The 15-tool configuration problem

Every TypeScript project needs the same core tools, but configuring them consistently is a nightmare:

- **TypeScript**: Compiler options, path mapping, incremental builds
- **ESLint**: 100+ rules, TypeScript integration, import resolution
- **Prettier**: Code formatting that doesn't conflict with ESLint
- **Vitest**: Test runner with TypeScript support and coverage
- **Husky**: Git hooks for code quality
- **Lint-staged**: Pre-commit checks
- **Standard-version**: Automated versioning and changelog

**Each tool has dozens of options. Getting them to work together perfectly? Hours of frustration.**

### From configuration hell to instant productivity

```diff
# Before: Configuration nightmare
my-project/
├── package.json                 ← 15+ devDependencies
├── tsconfig.json               ← Manual TypeScript config
├── eslint.config.js            ← 200+ lines of ESLint rules
├── .prettierrc.json            ← Prettier settings
├── vitest.config.ts            ← Test configuration
├── .lintstagedrc.json          ← Pre-commit setup
├── .husky/
│   └── pre-commit              ← Git hooks
└── src/
    └── index.ts

# After: Generated from template
my-project/
+├── presetter.config.ts        ← References this preset template
├── package.json                ← 2 devDependencies
+├── tsconfig.json              ← Generated by Presetter from template
+├── eslint.config.ts           ← Generated by Presetter from template
+├── .prettierrc.json           ← Generated by Presetter from template
+├── vitest.config.ts           ← Generated by Presetter from template
+├── .lintstagedrc.json         ← Generated by Presetter from template
+├── .husky/                    ← Generated by Presetter from template
└── src/
    └── index.ts
```

### How template-based generation works

1. **Root presetter.config.ts** — References this preset template for complete toolkit
2. **Presetter processes template** — All configurations generated from proven templates
3. **Intelligent defaults** — Settings optimized for modern TypeScript development
4. **Always in sync** — Update preset once, all configurations update automatically

### Why this solves the real problem

- **End setup friction**: New projects start productive immediately
- **Eliminate conflicts**: All tools pre-configured to work together perfectly
- **Consistent quality**: Same high-quality setup across all projects
- **Easy updates**: Update entire toolkit with one command
- **Team alignment**: Everyone uses identical, proven configurations

---

## 🔍 Understanding Presetter vs This Preset

**Important distinction:**

| Component                                                                        | Role                          | What it does                                                         |
| -------------------------------------------------------------------------------- | ----------------------------- | -------------------------------------------------------------------- |
| **[Presetter](https://github.com/alvis/presetter/blob/main/packages/presetter)** | Configuration management tool | CLI that processes presets, generates config files, executes scripts |
| **@presetter/preset-essentials**                                                 | Configuration template        | Defines essential TypeScript development toolkit                     |

**Think of it like:**

- **Presetter** = The engine that builds houses
- **This preset** = The blueprint for a fully-equipped development workshop

This preset is just a template definition. It needs Presetter (the tool) to actually generate your configuration files. For advanced usage, customization, and troubleshooting, **[visit the main Presetter documentation](https://github.com/alvis/presetter/blob/main/packages/presetter)**.

---

## 🚀 Usage

### 🟢 Basic Project Setup

#### Step 1: Install Preset

```jsonc
// package.json
{
  "type": "module",
  "scripts": {
    "build": "run build",
    "test": "run test",
    "lint": "run lint",
    "coverage": "run coverage",
  },
  "devDependencies": {
    "presetter": "latest",
    "@presetter/preset-essentials": "latest",
  },
}
```

```typescript
// presetter.config.ts
export { default } from '@presetter/preset-essentials';
```

#### Step 2: Bootstrap & Develop

```bash
npm install
# Configs are automatically generated from this preset template
# Start coding immediately - everything is configured!
```

That's it! No manual configuration files needed. TypeScript, ESLint, Prettier, Vitest, and Git hooks are all set up.

---

### 🧑‍🔬 Advanced Usage: Custom Template Overrides

```typescript
// presetter.config.ts
import { preset } from 'presetter';
import essentials from '@presetter/preset-essentials';

export default preset('my-project', {
  extends: [essentials],
  override: {
    variables: {
      target: 'ES2020', // Different TypeScript target
      source: 'source', // Use 'source' instead of 'src'
    },
    assets: {
      'eslint.config.ts': {
        default: [
          {
            rules: {
              '@typescript-eslint/no-explicit-any': 'off',
            },
          },
        ],
      },
    },
  },
});
```

> **Need more customization options?** Check the [main Presetter documentation](https://github.com/alvis/presetter/blob/main/packages/presetter) for complete guides on overrides, extensions, and advanced configurations.

---

## 📖 API Reference

### Core Configuration Template

This preset template provides essential development tools:

| Tool            | Purpose                | Key Features                                            |
| --------------- | ---------------------- | ------------------------------------------------------- |
| **TypeScript**  | Type-safe JavaScript   | ES2024 target, incremental builds, path mapping         |
| **ESLint**      | Code linting           | TypeScript integration, import rules, JSDoc enforcement |
| **Prettier**    | Code formatting        | Consistent style, ESLint integration                    |
| **Vitest**      | Testing framework      | Fast tests, TypeScript support, coverage reporting      |
| **Husky**       | Git hooks              | Pre-commit quality checks                               |
| **Lint-staged** | Staged file processing | Format and lint only changed files                      |

### Configuration Variables

Customize your project structure:

| Variable    | Default       | Description                   |
| ----------- | ------------- | ----------------------------- |
| `source`    | `"src"`       | Source code directory         |
| `output`    | `"lib"`       | Build output directory        |
| `test`      | `"spec"`      | Test files directory          |
| `types`     | `"types"`     | TypeScript declarations       |
| `generated` | `"generated"` | Generated files directory     |
| `target`    | `"ES2024"`    | TypeScript compilation target |

---

## 🔧 Configuration Details

### TypeScript Configuration

```typescript
// Generated tsconfig.json
{
  "compilerOptions": {
    "module": "ESNext",
    "moduleResolution": "bundler",
    "target": "ES2024",
    "strict": true,
    "incremental": true,
    "declaration": true,
    "declarationMap": true,
    "sourceMap": true,
  }
}
```

### Build Pipeline

```yaml
# Generated build scripts
build:typescript:tsc: tsrs -p tsconfig.build.json
build:typescript:alias: tsc-alias --resolve-full-paths --resolve-package-subpaths --dir {output}
```

`tsrs` (a Rust port of the TypeScript 7 compiler with a drop-in `tsc` CLI) compiles, then `tsc-alias` rewrites the emitted imports. `@typescript/native` supplies `tsc` for `typecheck`, and `typescript` stays on TypeScript 6 only for tools that need its JavaScript API, such as ESLint.

- **Why `tsc-alias --resolve-full-paths` is enough**: it rewrites extensionless relative specifiers to the emitted file (`./foo` → `./foo.js`) and directory specifiers to their index file (`./services` → `./services/index.js`, `.` → `./index.js`, `..` → `../index.js`). This covers static imports, re-exports, side-effect imports, literal dynamic `import()`, `require()` and `.d.ts` files. `--resolve-package-subpaths` adds an extension to deep imports into packages without an `exports` field (`pkg/deep` → `pkg/deep.js`), matching the behaviour of the previous pipeline. Packages with an `exports` field and native `#` subpath imports are never rewritten. Your source needs neither `.js` extensions nor NodeNext.
- **Breaking change**: the build no longer rewrites `__dirname` / `__filename` in emitted ESM. ESM source must use `import.meta.dirname` / `import.meta.filename`, which every supported Node.js version (22.13 or later) provides.
- **Source map limit**: the templates use `inlineSourceMap`. Line mappings stay exact, but when one statement contains a rewritten import followed by more code, columns after the specifier shift by the number of characters added. The former pipeline had the same limit.

### ESLint Configuration

```typescript
// Generated eslint.config.ts - Key rules
{
  "@typescript-eslint/recommended": "error",
  "@typescript-eslint/recommended-type-checked": "error",
  "import-x/order": "error",
  "jsdoc/require-jsdoc": "error",
  "compat/compat": "error"
}
```

### Vitest Configuration

```typescript
// Generated vitest.config.ts
{
  test: {
    name: 'my-package',
    projects: [
      { extends: true, test: { name: 'UNIT' } },
      // INT and E2E are registered only when --project/-p is passed
      { extends: true, test: { name: 'INT' } },
      { extends: true, test: { name: 'E2E' } },
    ],
    coverage: {
      provider: 'v8',
      reporter: ['text', 'html', 'clover', 'json', 'lcov'],
    }
  }
}
```

The `test` script runs bare Vitest, which registers only `UNIT` (`my-package (UNIT)` in monorepos); other presets may add always-on projects, such as Storybook's `STO`. The preset defines inline `UNIT`, `INT`, and `E2E` projects; it does not discover auxiliary config files. UNIT includes `.spec.*` and `.unit.*` files. INT matches `.int.*` or `.integration.*` suffixes, and E2E matches `.e2e.*` suffixes, including their `.test.*`/`.spec.*` forms; UNIT excludes those suffixed forms, so `foo.int.spec.ts` belongs to INT and `foo.e2e.spec.ts` to E2E. Each project also excludes Vitest’s default ignored paths. Every project collects its test files from the package directory, replacing any root-level `test.dir`, so its patterns and exclusions hold when Vitest runs from another directory; coverage paths still resolve from Vitest's root. E2E allows 10 minutes per test. With `--project`, the shutdown timeout is also 10 minutes, for every selected project because Vitest only supports `teardownTimeout` at the root; bare `vitest` keeps Vitest's default. INT and E2E use Node and run files serially within each project. INT allows 60 seconds per test; both allow 120 seconds per hook. Every project's typecheck include/exclude filters match its runtime filters; UNIT also typechecks Vitest's default `*.{test,spec}-d.*` type-test files. The example omits the projects’ file filters for brevity. Bare `vitest` registers only `UNIT`; passing `--project` (or `-p`) registers every project for Vitest to filter, so use `run test:vitest -- --project='*'` to run all projects.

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

---

## 🏎️ Performance

| Metric               | Manual Setup         | With preset-essentials  |
| -------------------- | -------------------- | ----------------------- |
| Setup time           | 2-4 hours            | **< 2 minutes**         |
| Tools configured     | 8-12 tools           | **All essential tools** |
| Config files created | 6-10 files           | **Auto-generated**      |
| Tool conflicts       | Many hours debugging | **Zero conflicts**      |

---

## 🌐 Compatibility

| Requirement     | Version                     |
| --------------- | --------------------------- |
| Node.js         | 22.13+ (22.x), 24.x, or ≥26 |
| TypeScript      | ≥ 5.0                       |
| Package Manager | npm/yarn/pnpm               |

### TypeScript 7 Compiler with the TypeScript 6 API

TypeScript 7.0 launched without a stable programmatic compiler API. To use its native compiler while keeping the TypeScript 6 API available to tools that import from `typescript`, install both packages using npm aliases:

```bash
npm install --save-dev '@typescript/native@npm:typescript@^7.1.2' 'typescript@npm:@typescript/typescript6@^6.0.2'
```

Your development dependencies will include:

```json
{
  "devDependencies": {
    "@typescript/native": "npm:typescript@^7.1.2",
    "typescript": "npm:@typescript/typescript6@^6.0.2"
  }
}
```

- `tsc` runs TypeScript 7 through the `@typescript/native` alias.
- `tsc6` runs TypeScript 6 without conflicting with the `tsc` binary.
- Imports such as `import ts from 'typescript'` retain the TypeScript 6 API through `@typescript/typescript6`.

TypeScript 6 is a temporary dependency. It will be removed once every tool that the presets and website use runs without its JavaScript API. The tools known to need it are `typescript-eslint`, `@eslint-react/eslint-plugin`, `typedoc`, `@rollup/plugin-typescript` and `rollup-plugin-tsconfig-paths`; [typescript-eslint#13496](https://github.com/typescript-eslint/typescript-eslint/issues/13496) tracks `typescript-eslint`.

See the [website installation guide](https://presetter.dev/docs/introduction/installation#using-typescript-7-with-the-typescript-6-api) and [Microsoft's side-by-side guidance](https://devblogs.microsoft.com/typescript/announcing-typescript-7-0/) for details.

### Extended By

- [`@presetter/preset-esm`](../preset-esm) - ESM module configuration
- [`@presetter/preset-cjs`](../preset-cjs) - CommonJS module configuration
- [`@presetter/preset-hybrid`](../preset-hybrid) - Dual module configuration
- [`@presetter/preset-strict`](../preset-strict) - Stricter linting rules
- [`@presetter/preset-web`](../preset-web) - Web development tools
- [`@presetter/preset-react`](../preset-react) - React development setup
- [`@presetter/preset-monorepo`](../preset-monorepo) - Monorepo management

---

## 🆚 Comparison

| Feature              | preset-essentials | Manual Setup | Other Presets |
| -------------------- | ----------------- | ------------ | ------------- |
| **Complete Toolkit** | ✅                | ❌           | ⚠️            |
| **Zero Config**      | ✅                | ❌           | ⚠️            |
| **Type-Safe**        | ✅                | ⚠️           | ⚠️            |
| **Modern Tools**     | ✅                | ⚠️           | ⚠️            |
| **Team Ready**       | ✅                | ❌           | ⚠️            |

### When to Use

✅ **Use preset-essentials when:**

- Starting new TypeScript projects
- Modernizing existing projects
- Standardizing team development environments
- Building npm packages or libraries
- Want best practices without the research

❌ **Consider alternatives when:**

- Working with non-TypeScript projects
- Need specialized tools not included
- Have very specific configuration requirements

---

## 🛠️ Troubleshooting

> **General Presetter issues?** See the [main troubleshooting guide](https://github.com/alvis/presetter/blob/main/README.md#troubleshooting) for common Presetter problems and solutions.

### Common Issues

| Issue                 | Symptoms                        | Solution                                                            |
| --------------------- | ------------------------------- | ------------------------------------------------------------------- |
| **TypeScript errors** | Module resolution failures      | Check `paths` configuration in generated `tsconfig.json`            |
| **ESLint conflicts**  | Conflicting rules with Prettier | Preset resolves conflicts automatically - check for local overrides |
| **Test failures**     | Vitest not finding tests        | Tests should be in `spec/` directory by default                     |

> **Need help with Presetter CLI commands?** Check the [CLI reference](https://github.com/alvis/presetter/blob/main/README.md#cli-reference) in the main documentation.

---

## ❓ FAQ

> **General Presetter questions?** Check the [main FAQ](https://github.com/alvis/presetter/blob/main/README.md#faq) for general usage, configuration, and customization questions.

### Essentials-Specific FAQs

#### What tools are included?

The preset includes everything needed for modern TypeScript development:

- **TypeScript** compiler with optimal settings
- **ESLint** with TypeScript and import rules
- **Prettier** for consistent formatting
- **Vitest** for fast testing with coverage
- **Husky** for Git hooks
- **Lint-staged** for pre-commit checks
- **Standard-version** for automated releases

#### Can I use a different test framework?

Yes! Override the test configuration:

```typescript
export default preset('my-project', {
  extends: [essentials],
  override: {
    assets: {
      'vitest.config.ts': null, // Remove Vitest
      'jest.config.ts': {
        // Add Jest config
        testEnvironment: 'node',
      },
    },
  },
});
```

#### How do I customize TypeScript settings?

Use the variables system or override the config:

```typescript
export default preset('my-project', {
  extends: [essentials],
  override: {
    variables: {
      target: 'ES2020', // Different compilation target
    },
  },
});
```

#### Can I add additional ESLint rules?

Absolutely! Extend the generated configuration:

```typescript
export default preset('my-project', {
  extends: [essentials],
  override: {
    assets: {
      'eslint.config.ts': {
        default: [
          {
            rules: {
              'no-console': 'error',
              'prefer-const': 'error',
            },
          },
        ],
      },
    },
  },
});
```

---

## 📦 Release

`preset-essentials` provides standalone release scripts for single-package projects: `release:changelog`, `release:notes`, `release:commit`.

### Environment variables

| Variable     | Effect                                                                     |
| ------------ | -------------------------------------------------------------------------- |
| `VERSION`    | Use this version instead of computing via `git-cliff --bumped-version`.    |
| `PRERELEASE` | Inject `--prerelease <value>` into the version bump (e.g. `next`, `beta`). |

```bash
npm run release:changelog                      # auto-bumped version
VERSION=2.1.0 npm run release:changelog        # explicit
PRERELEASE=next npm run release:changelog      # prerelease
```

For monorepos, use [`@presetter/preset-monorepo`](../preset-monorepo) which orchestrates lock-step bumping across all packages.

### Release PR

`release:pr` prepares a release as a pull request instead of a local commit and tag:

1. refuses to run below the repository root, from `releases/next`, on a working tree with any change (untracked files included), with a version that isn't a semantic version without build metadata, with a phase holding anything but letters, digits, dots and hyphens, or without `git-cliff` and a signed-in `gh`;
2. fetches the tags and the default branch, which origin's `HEAD` names (falling back to `origin/HEAD`, then `main`), resets `releases/next` to it and regenerates the configuration there with `presetter bootstrap`, so the version and changelog follow the current `cliff.yaml` rather than the one last bootstrapped. It refuses to go on when that changes a file the default branch tracks or doesn't ignore, so commit the regenerated output on the default branch first;
3. takes the first argument as the version when it starts with `<major>.<minor>.<patch>`, optionally prefixed with `v`, such as `2.1.0` or `v2.1.0-rc.0`; otherwise it computes the version with `git-cliff --bumped-version`, adding `-<phase>` when the first argument is a phase. Either way, it refuses a version already tagged on `origin`;
4. runs the project's own `release:changelog` with `VERSION` set, passing on any further arguments;
5. runs `release:prepare` if the project or a preset defines one, with `VERSION` set, then stages every change, new files included, and formats the staged files with `lint:prettier`, so the changelog git-cliff writes passes the lint check of the Release PR; a failing hook or format run fails the release;
6. commits `chore(release): publish v<version>`, force-pushes `releases/next`, and opens the Release PR against the default branch with `gh`, or retitles the one already open from this repository. Its description says how to publish and carries the version's git-cliff section, which the GitHub release note is built from: the shared publish workflow writes the same note when you publish from a GitHub release, and takes the section from `CHANGELOG.md` when it publishes on push. The description is cut with a pointer to `CHANGELOG.md` when it would exceed GitHub's limit;
7. switches back to where it started, also on failure or interruption. Uncommitted release changes are discarded on the way, while a commit already made stays on the local `releases/next`.

Squash-merge the Release PR to release it. When your publish workflow runs on push, as the shared publish workflow does for Release PRs, the merge publishes the version. If you publish from GitHub releases instead, the merge only lands the version and changelog, and publishing the GitHub release for `v<version>` publishes it.

```bash
npm run release:pr                 # next version, e.g. v2.1.0
npm run release:pr -- beta.0       # prerelease, e.g. v2.1.0-beta.0
npm run release:pr -- 3.0.0        # exactly v3.0.0
npm run release:pr -- v3.0.0-rc.0  # exactly v3.0.0-rc.0
```

Use `release:prepare` for anything else that must carry the new version, such as a version constant or a pinned reference:

```json
{
  "scripts": {
    "release:prepare": "node scripts/stamp-version.js"
  }
}
```

The bootstrap, the hook and `release:changelog` run on `releases/next`, so `package.json` and `presetter.config.ts` are the default branch's, while the preset templates and the `presetter` binary come from the `node_modules` already installed. `release:pr` needs `git`, `git-cliff`, a signed-in [`gh`](https://cli.github.com) and a POSIX shell, so on Windows run it from Git Bash or WSL.

### Changelog

`changelog` runs git-cliff with the repository root's `cliff.yaml` and passes on the arguments after `--`, so a project on this preset runs the git-cliff it brings without declaring git-cliff itself. A git-cliff the project does declare takes precedence.

```bash
npx presetter run changelog -- --unreleased --strip all                  # print the unreleased changes
npx presetter run changelog -- --bumped-version --output next-version    # write the next version, e.g. v2.1.0, to a file
```

Each release in the changelog opens with a `💥 Breaking Changes` section when it has a breaking commit, marked by `!` after the type or scope, as in `feat(api)!:`, or by a `BREAKING CHANGE:` or `BREAKING-CHANGE:` footer. The entry shows the footer's first paragraph, or else the subject, and the commit appears only there, not again under its type. Skip rules, such as the one for `chore(release)` commits, never drop a breaking commit.

`presetter run` prints its own progress on stdout as well, so a script that reads git-cliff's output, such as presetter's shared publish action, passes `--output` and reads that file. A repository with no `v*` tag yet starts at `v0.1.0`.

---

## 🤝 Contributing

We'd love your ideas and contributions!
Submit issues or suggestions via [GitHub Issues](https://github.com/alvis/presetter/issues).
See the [Contribution Guide](https://github.com/alvis/presetter/blob/main/CONTRIBUTING.md) for more details.

---

## 📄 License

Released under the [MIT License](https://github.com/alvis/presetter/blob/main/LICENSE).
© 2020, [Alvis Tang](https://github.com/alvis).

[![License](https://img.shields.io/github/license/alvis/presetter.svg?style=flat-square)](https://github.com/alvis/presetter/blob/main/LICENSE)
