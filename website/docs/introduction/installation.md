---
sidebar_position: 3
title: Installation
---

# Installation Guide

## System Requirements

Before installing Presetter, ensure you have:

- **Node.js** 22.13+ (22.x), 24.x, or 26+
- Presetter's own CI runs on the current Node.js LTS. Node.js 20 is no longer supported.
- **npm**, **pnpm**, or **Bun** (npm 7+ when using npm, for preset peer dependencies)
- **Git** (for version control integration)

## Package Manager Support

`presetter use` supports npm, pnpm, and Bun. In a project with a `package.json`:

```bash
# npm
npx presetter use @presetter/preset-esm --package-manager=npm

# pnpm
pnpm dlx presetter use @presetter/preset-esm --package-manager=pnpm

# Bun
bunx presetter use @presetter/preset-esm --package-manager=bun
```

Presetter selects the manager from `package.json#packageManager`, then a single lockfile family, then `--package-manager`, then an interactive prompt. The flag is a fallback; it does not override the project's detected manager. Non-interactive adoption without a selection fails and asks for the flag. Yarn is unsupported by `use`.

## Installation Methods

### Method 1: Quick Setup (Recommended)

```bash
mkdir my-awesome-project
cd my-awesome-project
npm init -y
npx presetter use @presetter/preset-esm --package-manager=npm
npm run build
```

`use` installs Presetter and the requested presets as devDependencies, writes `presetter.config.ts`, resolves the stack's declared setup packages and package scripts, and runs bootstrap. No separate config creation or install step is needed.

Setup can declare `dependencies`, `devDependencies`, and `peerDependencies`. Existing package declarations are preserved, with a warning when their specifications differ; `--force` replaces conflicting specifications. Existing script commands are preserved too. See [`presetter use`](../cli-reference/use) for reruns, conflicts, and dependency build approval.

### Method 2: Manual Setup

For an existing custom config, install the preset packages and maintain the config and package script delegates yourself:

```bash
npm install --save-dev presetter @presetter/preset-esm
```

```typescript title="presetter.config.ts"
export { default } from '@presetter/preset-esm';
```

```json title="package.json (partial)"
{
  "scripts": {
    "prepare": "run prepare",
    "build": "run build",
    "lint": "run lint --",
    "test": "run test --",
    "typecheck": "run typecheck --"
  }
}
```

Install the stack's setup packages explicitly, including the [TypeScript aliases below](#using-typescript-7-with-the-typescript-6-api), Vitest, and any framework packages declared by your presets. Then run `npx presetter bootstrap`. Bootstrap only generates assets; it does not install setup packages or write package scripts.

### Method 3: Pre-release Builds

To try an unreleased change, install a preview build: the tarballs attached to a [GitHub prerelease](https://github.com/alvis/presetter/releases) instead of the npm packages. The tarballs depend on each other by URL, which npm and Bun follow on their own; pnpm needs a few extra settings. See [Pre-release Builds](./pre-releases) for each package manager, for upgrades, and for switching back to a stable release.

## Preset Selection

Choose the right preset for your project type:

### For Modern ES Modules
```bash
npx presetter use @presetter/preset-esm
```
**Best for**: Libraries, Node.js applications, modern web projects

### For React Applications
```bash
npx presetter use @presetter/preset-esm @presetter/preset-react
```
**Includes**: React-specific linting and TSX support. Add `@presetter/preset-storybook` separately for Storybook.

### For Dual CJS/ESM Libraries
```bash
npx presetter use @presetter/preset-hybrid
```
**Best for**: NPM packages that need to support both module systems

### For Monorepos (v8+)
```bash
npx presetter use @presetter/preset-monorepo
```
**Best for**: Multi-package repositories with shared configurations, TypeScript project references, unified testing

### For Legacy CommonJS
```bash
npx presetter use @presetter/preset-cjs
```
**Best for**: Existing CommonJS projects, legacy Node.js applications

## Using TypeScript 7 with the TypeScript 6 API

TypeScript 7.0 launched without a stable programmatic compiler API. Tools that import from `typescript`, such as `typescript-eslint`, can still use the TypeScript 6 API while you use the native TypeScript 7 compiler.

Essentials declares both aliases in `setup.devDependencies`, so `presetter use` installs them automatically when they are missing. For manual setup, [Microsoft's side-by-side installation guidance](https://devblogs.microsoft.com/typescript/announcing-typescript-7-0/) uses these npm aliases:

```bash
npm install --save-dev '@typescript/native@npm:typescript@^7.1.2' 'typescript@npm:@typescript/typescript6@^6.0.0'
```

This adds the following development dependencies:

```json title="package.json"
{
  "devDependencies": {
    "@typescript/native": "npm:typescript@^7.1.2",
    "typescript": "npm:@typescript/typescript6@^6.0.0"
  }
}
```

- `tsc` runs the TypeScript 7 compiler installed under the `@typescript/native` alias.
- `tsc6` runs the TypeScript 6 compiler, avoiding a conflict with the `tsc` binary.
- Imports such as `import ts from 'typescript'` resolve to the TypeScript 6 API through the `@typescript/typescript6` compatibility package.

TypeScript 6 is a temporary dependency. It will be removed once every tool that the presets and website use runs without its JavaScript API. The tools known to need it are `typescript-eslint`, `@eslint-react/eslint-plugin`, `typedoc`, `@rollup/plugin-typescript` and `rollup-plugin-tsconfig-paths`; [typescript-eslint#13496](https://github.com/typescript-eslint/typescript-eslint/issues/13496) tracks `typescript-eslint`.

Verify the compiler versions after installation:

```bash
npx tsc --version
npx tsc6 --version
```

If your project already declares `typescript`, use preserves that specification and reports a conflict. Review it before choosing `--force` to adopt the aliases. Keep the TypeScript 6 API available for tools that depend on it.

## Verification

After installation, verify everything is working:

```bash
# Check Presetter CLI is available
npx presetter --help

# Verify configuration files were generated
ls -la tsconfig.json eslint.config.ts vitest.config.ts

# Run a test command
npm run test
```

## Troubleshooting Installation

### Common Issues

**Node.js version too old**:
```bash
# Check your Node.js version
node --version
# Upgrade if needed
nvm install --lts  # or use your preferred Node version manager
```

**Permission errors**:
```bash
# Use npx instead of global installation
npx presetter bootstrap
```

**Peer dependency warnings**:
Review version conflicts rather than ignoring them. Package managers handle the presets’ own peers; `use` also applies explicit setup declarations to your project. Existing conflicting declarations are preserved unless you pass `--force`.

**TypeScript errors in config files**:
Verify the CLI and API versions using the commands above. For manual setup, install both aliases rather than replacing the TypeScript 6 API package with TypeScript 7.

### Getting Help

- 📚 Check [Advanced Topics](/docs/advanced) for frequently asked questions
- 🐛 [Report issues on GitHub](https://github.com/alvis/presetter/issues)
- 💬 Ask questions in [GitHub Discussions](https://github.com/alvis/presetter/discussions)

## Current Baseline

Presetter v10 packages are on the scoped `@presetter/*` preset namespace, with this toolchain:

### 🧭 Runtime
- **Node.js** `^22.13.0 || ^24.0.0 || >=26.0.0`. Node.js 20 is no longer supported.

### 🧰 TypeScript
- Essentials installs the **TypeScript 7 CLI** and **TypeScript 6 API** aliases through `use`.
- Builds compile with **tsrs**, a Rust port of the TypeScript 7 compiler, followed by one `tsc-alias` pass.
- The default compile target is **ES2024**, and **`noUncheckedIndexedAccess`** is enabled in the essentials preset.

### 🚨 Lint and test
- **ESLint 10** with `eslint-plugin-import-x`, and Unicorn's recommended checks in the strict preset.
- **`@eslint-react/eslint-plugin`** for React linting.
- **Vitest 5** with inline `UNIT`, `INT` and `E2E` projects that detect their own setup files.
- **Storybook 11** in the Storybook preset.

### ✨ CLI and releases
- **`presetter use`** adopts presets in a project with only a `package.json`.
- **`presetter bootstrap`** targets project-folder globs given as arguments or with **`--project`**, and **`--package`** targets package-name globs.
- **`presetter run`** fires `pre<task>` and `post<task>` hooks around every task, and rejects unknown flags; task arguments go after `--`.
- **`release:pr`** opens a Release PR, with a `release:prepare` hook for repository-specific steps, and the [shared CI workflows](../advanced/continuous-integration.md) check and publish your packages.

Read the [v10 release post](/blog/presetter-v10-release) for the full release notes, and the [v9 to v10 Migration Guide](/docs/tutorials/migration-guides/v9-to-v10) to upgrade.

## Next Steps

Once installation is complete:

1. **Understand the concepts**: Read [Core Concepts](./concepts)
2. **Learn configuration**: See [Configuration Guide](./configuration)
3. **Start coding**: Your development environment is ready!
4. **Explore presets**: Browse the [Preset Ecosystem](/docs/presets)
5. **Upgrading from v9?**: Check out the [v9 to v10 Migration Guide](/docs/tutorials/migration-guides/v9-to-v10)
