<div align="center">

<img src="https://raw.githubusercontent.com/alvis/presetter/main/assets/logo.svg" alt="Presetter logo" height="128">

# Presetter

_Template-driven configuration management for TypeScript projects and monorepos_

[![npm](https://img.shields.io/npm/v/presetter?style=flat-square)](https://github.com/alvis/presetter/releases)
[![build](https://img.shields.io/github/actions/workflow/status/alvis/presetter/test.yaml?branch=main&style=flat-square)](https://github.com/alvis/presetter/actions)
[![dependencies](https://img.shields.io/librariesio/release/npm/presetter?style=flat-square)](https://libraries.io/npm/presetter)
[![docs](https://img.shields.io/badge/docs-presetter.dev-blue?style=flat-square)](https://presetter.dev/docs/)

•   [Quick Start](#-quick-start)   •   [Monorepo Structure](#monorepo-structure)   •   [Official Presets](#-official-presets)   •   [Usage](#usage)   •   [Continuous Integration](#-continuous-integration)   •

</div>

**Presetter** helps maintainers ship shared TypeScript toolchain configuration across many repos and monorepo packages. Instead of hand-copying ESLint, Vitest, TypeScript, build, and script setup into every project, you describe the stack in `presetter.config.ts`, compose official presets, and regenerate the output files your toolchain expects.

[![Watch the Presetter product demo: stop haunting your configs](assets/product-demo.jpg)](https://github.com/user-attachments/assets/7b99e737-8759-42c7-9085-285d94ef4cfd)

This monorepo contains the **Presetter engine** and a comprehensive ecosystem of **official presets** for every TypeScript development scenario.

## ⚡ Why Presetter

**Still copying configs between projects?** Every repo starts clean. Then the same `eslint`, `vitest`, `typescript`, build, and lifecycle settings fork in small ways across apps, packages, services, and CLIs.

Presetter moves that intent into `presetter.config.ts`: compose official presets for the shared baseline, keep local overrides visible, and regenerate the config files your toolchain still expects.

```diff
# Before: copied config across repos and packages
workspace/
├── apps/web/eslint.config.ts       ← React-specific edits
├── apps/api/eslint.config.ts       ← Similar, but not quite the same
├── packages/ui/vitest.config.ts    ← Local test tweaks
├── packages/core/tsconfig.json     ← Shared intent copied by hand
└── packages/runtime/package.json   ← Scripts slowly drift

# After: explicit preset stack plus generated outputs
workspace/
+├── presetter.config.ts            ← Compose the maintained baseline
├── package.json                    ← Scripts merge with preset scripts
└── generated config files          ← Output files can stay out of Git
```

## 🚀 Quick Start

Requires Node.js 22.13+ (22.x), 24.x, or 26+. Presetter's own CI runs on the current Node.js LTS.

1. **Add Presetter and a preset to your project.** In a folder with a `package.json`, run:

   ```bash
   npx presetter use @presetter/preset-esm --package-manager=npm
   ```

   It installs the packages, writes `presetter.config.ts`, adds the package scripts, and generates your project configs. It works with pnpm and Bun too, and takes any preset from [the list below](#-choose-your-stack).

2. **Start developing.**

   ```bash
   npm run test      # Run through the maintained toolchain
   npm run build     # Build your project, once src/ has a file
   ```

![Terminal recording of presetter use setting up a project, followed by its first test run and build](assets/demo.gif)

### 🔧 Or Set It Up Manually

1. **Add Presetter, a preset, and the tools it sets up to your `package.json`:**

   ```json5
   {
     scripts: {
       bootstrap: 'presetter bootstrap',
       test: 'run test --',
     },
     devDependencies: {
       'presetter': 'latest',
       '@presetter/preset-esm': 'latest',
       '@types/node': 'latest',
       '@typescript/native': 'npm:typescript@^7.1.2',
       'typescript': 'npm:@typescript/typescript6@^6.0.0',
       'vitest': 'latest',
     },
   }
   ```

2. **Create the preset configuration:**

   ```typescript
   // presetter.config.ts
   export { default } from '@presetter/preset-esm';
   ```

3. **Install and start developing:**

   ```bash
   npm install
   npm run bootstrap # Generate project configs from your preset stack
   npm run test      # Run through the maintained toolchain
   ```

### 🎯 Choose Your Stack

Pass these presets to `presetter use`, or install them yourself for a manual setup:

| You are building                            | Install command                                                                       |
| ------------------------------------------- | ------------------------------------------------------------------------------------- |
| Modern ESM development                      | `npm install --save-dev presetter @presetter/preset-esm`                              |
| Legacy CommonJS compatibility               | `npm install --save-dev presetter @presetter/preset-cjs`                              |
| Dual-module library publishing              | `npm install --save-dev presetter @presetter/preset-hybrid`                           |
| Node.js runtime                             | `npm install --save-dev presetter @presetter/preset-esm @presetter/preset-node`       |
| Bun runtime                                 | `npm install --save-dev presetter @presetter/preset-bun`                              |
| Modern web development (TailwindCSS)        | `npm install --save-dev presetter @presetter/preset-esm @presetter/preset-web`        |
| Storybook for Next.js development           | `npm install --save-dev presetter @presetter/preset-next @presetter/preset-storybook` |
| React application with optimized toolchain  | `npm install --save-dev presetter @presetter/preset-esm @presetter/preset-react`      |
| Production-grade (security + 100% coverage) | `npm install --save-dev presetter @presetter/preset-esm @presetter/preset-strict`     |
| Next.js application with full-stack support | `npm install --save-dev presetter @presetter/preset-next`                             |

### 🧪 Pre-release Builds

Preview builds of unreleased commits are shared as tarballs on [GitHub prereleases](https://github.com/alvis/presetter/releases), not on npm. To install one with npm, pnpm or Bun, follow the website's [pre-release guide](https://presetter.dev/docs/introduction/pre-releases).

### 🟦 TypeScript 7 Compiler

TypeScript 7.0 launched without a stable compiler API. To use its `tsc` binary while keeping imports from `typescript` on the TypeScript 6 API, follow the website's [TypeScript 7 installation instructions](https://presetter.dev/docs/introduction/installation#using-typescript-7-with-the-typescript-6-api).

## 📦 Official Presets

### 🏗️ Foundation

The base TypeScript development toolkit.

| Preset                                                 | Purpose                                 | Dependencies                                | Best For                               |
| ------------------------------------------------------ | --------------------------------------- | ------------------------------------------- | -------------------------------------- |
| **[@presetter/preset-essentials](presets/essentials)** | Complete TypeScript development toolkit | TypeScript, ESLint, Vitest, Prettier, Husky | Foundation for all TypeScript projects |
| **[@presetter/preset-monorepo](presets/monorepo)**     | Monorepo project management             | Workspace tools, cross-package scripts      | Multi-package repositories             |

### 🚀 Module Systems and Runtimes

JavaScript module format specializations, plus runtime-specific TypeScript and build settings.

| Preset                                         | Purpose                    | Extends    | Best For                                  |
| ---------------------------------------------- | -------------------------- | ---------- | ----------------------------------------- |
| **[@presetter/preset-esm](presets/esm)**       | ESM-first development      | essentials | Modern Node.js projects, libraries        |
| **[@presetter/preset-cjs](presets/cjs)**       | CommonJS compatibility     | essentials | Legacy environments, enterprise           |
| **[@presetter/preset-hybrid](presets/hybrid)** | Dual CommonJS/ESM packages | essentials | npm libraries needing broad compatibility |
| **[@presetter/preset-bun](presets/bun)**       | Bun runtime and build flow | none       | Bun applications, CLIs, services          |
| **[@presetter/preset-node](presets/node)**     | Node.js runtime types      | none       | Node.js apps, CLIs, services              |

### 🎨 Extensions and Frameworks

Specialized development environments, plus framework-specific preset composition.

| Preset                                               | Purpose                              | Extends                           | Best For                                        |
| ---------------------------------------------------- | ------------------------------------ | --------------------------------- | ----------------------------------------------- |
| **[@presetter/preset-strict](presets/strict)**       | Production-grade quality enforcement | Any base preset                   | Enterprise applications, critical systems       |
| **[@presetter/preset-web](presets/web)**             | Browser globals and Tailwind linting | Any base preset                   | Web applications, SPAs                          |
| **[@presetter/preset-storybook](presets/storybook)** | Storybook component workflow         | Any UI preset                     | Component development and interaction tests     |
| **[@presetter/preset-react](presets/react)**         | React and TSX tooling                | none                              | React applications, component libraries         |
| **[@presetter/preset-next](presets/next)**           | Next.js full-stack development       | esm + node + strict + web + react | Next.js apps with App Router, Server Components |
| **[@presetter/preset-rollup](presets/rollup)**       | Professional library bundling        | none                              | npm packages, open-source libraries             |

### 🎯 Common Combinations

| Project                                   | `presetter.config.ts`                               |
| ----------------------------------------- | --------------------------------------------------- |
| Modern web application                    | `extends: [esm, web]`                               |
| Next.js with Storybook                    | `extends: [next, storybook]`                        |
| Bun application                           | `extends: [esm, bun]`                               |
| Node.js service                           | `extends: [esm, node]`                              |
| React component library                   | `extends: [react, rollup]`                          |
| Legacy Node.js service                    | `extends: [cjs]`                                    |
| Full-stack TypeScript monorepo            | `extends: [monorepo]`                               |
| Next.js application (includes everything) | `export { default } from '@presetter/preset-next';` |

<a id="usage"></a>

## 🛠️ Usage

### 📝 Basic Configuration

```typescript
// presetter.config.ts - Use a preset as-is
export { default } from '@presetter/preset-esm';
```

### 🎨 Advanced Customization

```typescript
// presetter.config.ts - Customize and extend presets
import { preset } from 'presetter';
import esm from '@presetter/preset-esm';
import strict from '@presetter/preset-strict';

export default preset('my-project', {
  extends: [esm, strict],
  override: {
    variables: {
      target: 'ES2023', // Modern compilation target
      source: 'source', // Custom source directory
    },
    assets: {
      'tsconfig.json': {
        compilerOptions: {
          allowImportingTsExtensions: true,
        },
      },
    },
  },
});
```

<a id="cli-reference"></a>

### ⚡ CLI Reference

```bash
# Project setup
npx presetter use @presetter/preset-esm      # Install presets, write the config and scripts, then bootstrap

# Configuration generation
presetter bootstrap                        # Apply configurations
presetter bootstrap "packages/*"           # Bootstrap project path globs
presetter bootstrap --package "@scope/*"   # Bootstrap package-name globs

# Development workflows
run build                    # Build your project
run test                     # Run tests with coverage
run lint                     # Lint and fix code
run watch                    # Development mode

# Advanced execution
run-s clean build test       # Sequential execution
run-p lint test              # Parallel execution
```

## 🔍 How Presetter Works

**Presetter** transforms configuration management through intelligent template processing. For the full diagrammed walkthrough, see **[ARCHITECTURE.md](ARCHITECTURE.md)**.

### 🎛️ The Core Engine

The configuration management infrastructure lives in [`presetter`](packages/presetter), with its type definitions in [`@presetter/types`](packages/types). The engine handles two main responsibilities:

1. **Environment Setup**
   - Resolves the configured preset graph
   - Generates configuration files using sophisticated templates
   - Relies on package managers to install preset peer dependencies

2. **Script Management**
   - Merges preset scripts with local `package.json` scripts
   - Provides intelligent script composition and execution
   - Enables `run`, `run-s`, and `run-p` commands for enhanced workflows
   - **Binary Path Resolution**: Discovers executables in each preset's `node_modules/.bin` and prepends them to PATH, allowing preset tools to take priority without requiring `shamefullyHoist` or `public-hoist-pattern` configuration

> **Note**: Libraries loaded via dynamic import (like `@vitest/coverage-v8`) may still need to be installed at root or hoisted. See the [presetter package docs](packages/presetter) for details.

### 📋 Preset Architecture

Each preset is a reusable configuration bundle containing:

- **Dependencies**: Defined as `peerDependencies` and installed during bootstrap
- **Configuration Templates**: Dynamic files that adapt to your project structure
- **Scripts**: Lifecycle commands that integrate with your local workflows
- **Variables**: Customizable parameters for flexible configuration

### 🧠 Two-Pass Resolution System

Presetter uses a sophisticated resolution process:

1. **Dependency Resolution**: Build preset inheritance tree and merge configurations
2. **Asset Generation**: Process templates with context-aware variable substitution
3. **Override Application**: Apply customizations while preserving preset benefits

## 🚦 Continuous Integration

Presetter also shares the CI it runs on. Call its reusable workflows from your own repository for a quality gate on every pull request and a publish on every merged Release PR:

```yaml
# .github/workflows/ci.yaml
name: CI

on:
  pull_request:
    types: [opened, reopened, synchronize, ready_for_review]
  push:
    branches: [main]

jobs:
  quality:
    permissions:
      contents: read
      pull-requests: read
    uses: alvis/presetter/.github/workflows/quality.yaml@v10.0.0

  publish:
    needs: quality
    if: ${{ github.event_name == 'push' }}
    permissions:
      contents: write
      pull-requests: read
      id-token: write
    uses: alvis/presetter/.github/workflows/publish.yaml@v10.0.0
    secrets:
      registry-tokens: https://registry.npmjs.org=${{ secrets.NPM_TOKEN }}
```

The publish job runs only for a merged Release PR. [ACTIONS.md](ACTIONS.md) covers every input, the permissions each call needs, and setups for monorepos, private registries, GitHub releases and previews.

### 🚢 Releasing with a Release PR

A release goes through a pull request, so the version bump and the changelog are reviewed before anything is published:

```mermaid
flowchart LR
  A["npx presetter run release:pr"] --> B["Release PR<br/>chore(release): publish v2.1.0"]
  B --> C["quality checks"]
  C --> D["squash-merge"]
  D --> E["publish job:<br/>tag, publish, GitHub release"]
```

1. **Open the Release PR.** From a clean working tree at the repository root, run `release:pr`, which comes with [`@presetter/preset-essentials`](presets/essentials/README.md#release-pr) and [`@presetter/preset-monorepo`](presets/monorepo/README.md#release-pr). It resets `releases/next` to the default branch, computes the next version from your Conventional Commits with git-cliff, writes `CHANGELOG.md`, commits `chore(release): publish v<version>`, and opens the Release PR with the [GitHub CLI](https://cli.github.com).

   ```bash
   npx presetter run release:pr                 # next version, e.g. v2.1.0
   npx presetter run release:pr -- beta.0       # prerelease, e.g. v2.1.0-beta.0
   npx presetter run release:pr -- 3.0.0        # exactly v3.0.0
   ```

2. **Review it.** The quality gate checks it like any other pull request. If the default branch moves on, run `release:pr` again to refresh the same PR.
3. **Squash-merge it, keeping its title.** The publish job tags `v<version>`, publishes every public package and writes the GitHub release.

Add `"release:pr": "run release:pr --"` to your `package.json` scripts to run it as `npm run release:pr`, and a `release:prepare` script to stamp the version anywhere else before the commit. The [Releasing with a Release PR](https://presetter.dev/docs/tutorials/releasing) tutorial walks through the setup, prereleases, monorepos and troubleshooting.

## 🏢 Monorepo Development

This monorepo uses **Presetter itself** for development! Each package has its own preset configuration.

<a id="monorepo-structure"></a>

### 🏗️ Monorepo Structure

```
presetter/
├── packages/
│   ├── presetter/          Core engine
│   └── types/              TypeScript definitions (@presetter/types)
│
├── presets/
│   ├── essentials/         Foundation toolkit
│   ├── monorepo/           Monorepo management
│   │
│   ├── esm/                ESM-first
│   ├── cjs/                CommonJS
│   ├── hybrid/             Dual CJS/ESM
│   ├── bun/                Bun runtime
│   ├── node/               Node.js runtime
│   │
│   ├── strict/             Production-grade quality
│   ├── web/                Web dev stack
│   ├── storybook/          Storybook
│   ├── react/              React
│   ├── next/               Next.js
│   └── rollup/             Library bundling
│
├── website/                Docusaurus documentation site
├── e2e/                    End-to-end integration tests
├── examples/               Example consumer projects
└── assets/                 Logos and demo assets
```

### 🎯 Workspace Scripts

Run `npm install` first, then use the workspace-wide commands:

| Command             | Purpose                                |
| ------------------- | -------------------------------------- |
| `npm run bootstrap` | Bootstrap all preset configurations    |
| `npm run build`     | Build all packages in dependency order |
| `npm run test`      | Run tests across all packages          |
| `npm run lint`      | Lint all packages with auto-fix        |
| `npm run clean`     | Clean build artifacts                  |

<details>
<summary><strong>📊 Package dependency graph</strong></summary>

```mermaid
graph TD
  T[types]
  P[presetter]
  E[preset-essentials]
  S[preset-strict]
  M[preset-esm]
  C[preset-cjs]
  H[preset-hybrid]
  B[preset-bun]
  N[preset-node]
  W[preset-web]
  R[preset-react]
  X[preset-next]
  U[preset-rollup]
  O[preset-monorepo]

  P --> T
  E --> T
  M --> E
  C --> E
  H --> E
  S --> T
  W --> T
  R --> W
  X --> M
  X --> S
  X --> R
  U --> T
  O --> M
  O --> S
```

</details>

## 📖 Documentation

Each package contains comprehensive documentation, and each preset guide has detailed feature explanations and usage examples.

| Topic               | Resource                                                                                     |
| ------------------- | -------------------------------------------------------------------------------------------- |
| **Getting Started** | [Core Engine Quick Start](packages/presetter#-quick-start)                                   |
| **Core Engine**     | [Core Engine Documentation](packages/presetter): CLI usage, configuration, advanced features |
| **Preset Creation** | [Preset Development Guide](packages/types): TypeScript definitions and preset creation       |
| **Advanced Usage**  | [Configuration Customization](#-advanced-customization)                                      |
| **Monorepo Setup**  | [Monorepo Preset Guide](presets/monorepo)                                                    |

<a id="faq"></a>

## ❓ FAQ

<details>
<summary><strong>How do I create a custom preset?</strong></summary>

Create a TypeScript file that exports a preset configuration:

```typescript
import { preset } from 'presetter';

export default preset('my-preset', {
  variables: {
    source: 'src',
    output: 'dist',
  },
  scripts: {
    build: 'tsc',
    test: 'vitest',
  },
  assets: {
    'tsconfig.json': {
      compilerOptions: {
        target: 'ES2024',
        module: 'ESNext',
      },
    },
  },
});
```

</details>

<details>
<summary><strong>How do I customize an existing preset?</strong></summary>

Use the `override` field to modify preset configurations:

```typescript
import { preset } from 'presetter';
import esm from '@presetter/preset-esm';

export default preset('custom', {
  extends: [esm],
  override: {
    assets: {
      'tsconfig.json': {
        compilerOptions: {
          strict: false, // Relax TypeScript strictness
        },
      },
    },
  },
});
```

</details>

<details>
<summary><strong>Can I combine multiple presets?</strong></summary>

Yes! Presets are designed to be composable:

```typescript
import { preset } from 'presetter';
import essentials from '@presetter/preset-essentials';
import web from '@presetter/preset-web';
import react from '@presetter/preset-react';
import strict from '@presetter/preset-strict';

export default preset('ultimate-react', {
  extends: [essentials, web, react, strict],
});
```

</details>

<details>
<summary><strong>How do I ignore files from a preset?</strong></summary>

Override the asset with `null`:

```typescript
export default preset('custom', {
  extends: [somePreset],
  override: {
    assets: {
      '.gitignore': null, // Don't generate .gitignore
    },
  },
});
```

</details>

<details>
<summary><strong>How do I customize Storybook?</strong></summary>

Override the generated `.storybook/main.ts` asset with a local file. Storybook uses the `addons` field for addon changes and `framework` for renderer changes:

```typescript
// presetter.config.ts
import { resolve } from 'node:path';

import next from '@presetter/preset-next';
import storybook from '@presetter/preset-storybook';
import { preset } from 'presetter';

export default preset('custom-next-storybook', {
  extends: [next, storybook],
  override: {
    assets: {
      '.storybook/main.ts': resolve(import.meta.dirname, '.storybook/main.ts'),
    },
  },
});
```

```typescript
// .storybook/main.ts
import type { StorybookConfig } from 'storybook/internal/types';

const config = {
  stories: ['../src/**/*.stories.@(ts|tsx|js|jsx|mdx)'],
  addons: ['@storybook/addon-a11y', '@storybook/addon-vitest'],
  framework: {
    name: '@storybook/nextjs-vite',
    options: {},
  },
} satisfies StorybookConfig;

export default config;
```

</details>

## 🌟 Philosophy

Presetter was born from the frustration of maintaining identical configurations across multiple TypeScript projects. The core principles:

- **Simplicity**: One command should set up a complete development environment
- **Maintainability**: Updates should propagate across projects through shared preset versions
- **Composability**: Presets should work together seamlessly
- **Flexibility**: Local customizations should always be respected
- **Scalability**: Should work for individual projects and large monorepos

## 🤝 Contributing

We'd love your ideas and contributions! Submit issues or suggestions via [GitHub Issues](https://github.com/alvis/presetter/issues), and see the [Contribution Guide](https://github.com/alvis/presetter/blob/main/CONTRIBUTING.md) for more details.

## 📄 License

[![License](https://img.shields.io/github/license/alvis/presetter.svg?style=flat-square)](https://github.com/alvis/presetter/blob/main/LICENSE)

Released under the [MIT License](https://github.com/alvis/presetter/blob/main/LICENSE).
© 2020, [Alvis Tang](https://github.com/alvis).
