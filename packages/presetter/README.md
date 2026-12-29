<div align="center">

<img src="https://raw.githubusercontent.com/alvis/presetter/main/assets/logo.svg" alt="Presetter logo" height="128">

# 🚀 Presetter

_Template-driven configuration management for TypeScript projects and monorepos_ ⚡

[![npm](https://img.shields.io/npm/v/presetter?style=flat-square)](https://github.com/alvis/presetter/releases)
[![build](https://img.shields.io/github/actions/workflow/status/alvis/presetter/test.yaml?branch=main&style=flat-square)](https://github.com/alvis/presetter/actions)
[![dependencies](https://img.shields.io/librariesio/release/npm/presetter?style=flat-square)](https://libraries.io/npm/presetter)

•   [Quick Start](#-quick-start)   •   [CLI Reference](#cli-reference)   •   [Presets](#-official-presets)   •   [Architecture](#how-it-works)   •

</div>

**Presetter is the configuration management tool that turns an explicit preset stack into the files and scripts your TypeScript projects need.**

[![Watch the Presetter product demo: stop haunting your configs](https://raw.githubusercontent.com/alvis/presetter/main/assets/product-demo.jpg)](https://github.com/user-attachments/assets/7b99e737-8759-42c7-9085-285d94ef4cfd)

## ⚡ The Development Setup Revolution

**Still copying configs between projects?** 😤 Every repo starts clean. Then the same `eslint`, `vitest`, `typescript`, build, and lifecycle settings fork in small ways across apps, packages, services, and CLIs.

Presetter moves that intent into `presetter.config.ts`: compose official presets for the shared baseline, keep local overrides visible, and regenerate the config files your toolchain still expects.

### 🔁 The Config Drift Loop vs. Presetter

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

| Common Setup Pain                   | With Presetter                         | Result                          |
| ----------------------------------- | -------------------------------------- | ------------------------------- |
| Rebuilding the same toolchain setup | Compose a preset stack once            | Faster project starts           |
| Repeating config updates by hand    | Update preset versions and bootstrap   | Fewer risky edits               |
| Copy-paste errors across projects   | Keep shared intent in one config model | Less drift, clearer differences |

### 🔍 Presetter vs Presets

| Component                       | Role                               | What it does                                                             | Think of it as                                           |
| ------------------------------- | ---------------------------------- | ------------------------------------------------------------------------ | -------------------------------------------------------- |
| **Presetter** (this package)    | 🎛️ Configuration management engine | CLI tool that processes presets, generates configs, manages dependencies | The powerful engine that builds development environments |
| **Presets** (template packages) | 📋 Configuration templates         | Define what configs to generate, how tools should be configured          | The blueprints that define what to build                 |

## 🚀 Quick Start

### 🎬 Project Setup

In a project with a `package.json`:

```bash
# Install and configure the preset stack
npx presetter use @presetter/preset-esm

# Start developing immediately
npm run build      # ✅ TypeScript compilation, once src/ has a file
npm run test       # ✅ Vitest testing
npm run lint       # ✅ ESLint checking
npm run test:watch # ✅ Test watch mode
```

`use` finds the nearest `package.json`, installs Presetter and the requested presets as devDependencies, creates `presetter.config.ts`, adds the presets' declared package scripts, and bootstraps the tool configs. No separate install step is needed.

For a fresh project without a lockfile or `packageManager`, name the package manager:

| Package manager | Command                                                               |
| --------------- | --------------------------------------------------------------------- |
| npm             | `npx presetter use @presetter/preset-esm --package-manager=npm`       |
| pnpm            | `pnpm dlx presetter use @presetter/preset-esm --package-manager=pnpm` |
| Bun             | `bunx presetter use @presetter/preset-esm --package-manager=bun`      |

Without the flag, interactive use asks you to choose; non-interactive use fails with instructions to pass it. See [how the package manager is chosen](#package-manager) for the full order. Preset arguments accept package names and versions or tags, such as `@presetter/preset-esm@^10`.

### 🎯 Compose the Toolchain You Need

```bash
# 🟢 Modern ESM development
npx presetter use @presetter/preset-esm

# 🔗 Legacy CommonJS compatibility
npx presetter use @presetter/preset-cjs

# 🌐 Dual-module library publishing
npx presetter use @presetter/preset-hybrid

# 🎨 Modern web development with TailwindCSS
npx presetter use @presetter/preset-esm @presetter/preset-web

# 📚 Next.js development with Storybook
npx presetter use @presetter/preset-next @presetter/preset-storybook

# ⚛️ React application with optimized toolchain
npx presetter use @presetter/preset-esm @presetter/preset-react

# 🏢 Production-grade with security hardening + 100% coverage
npx presetter use @presetter/preset-esm @presetter/preset-strict
```

TypeScript, ESLint, Vitest, build scripts, git hooks, formatter, linter, bundler — the same maintained baseline can travel across repos while each project keeps the differences that matter.

### 🔧 Converting Existing Projects

```bash
# 1. Review current setup (decide what to keep/replace)
ls -la *.config.* .*rc.* tsconfig*.json

# 2. Remove local config files you want presets to own
rm eslint.config.ts vitest.config.ts

# 3. Adopt presetter
npx presetter use @presetter/preset-esm

# 4. Keep only the local overrides that matter
```

> **Note**: Adopting presets overwrites any config file they also generate. Save the settings you need first, then add them back as [overrides](#custom-preset-configuration), or [keep your own file](#local-configuration-override).

## 📦 Official Presets

### 🏗️ Core Development Presets

| Preset                                                                                              | Purpose                        | Best For                                  |
| --------------------------------------------------------------------------------------------------- | ------------------------------ | ----------------------------------------- |
| **[@presetter/preset-essentials](https://github.com/alvis/presetter/blob/main/presets/essentials)** | 🏗️ Complete TypeScript toolkit | Foundation for all TypeScript projects    |
| **[@presetter/preset-esm](https://github.com/alvis/presetter/blob/main/presets/esm)**               | 🚀 ESM-first development       | Modern Node.js projects, libraries        |
| **[@presetter/preset-cjs](https://github.com/alvis/presetter/blob/main/presets/cjs)**               | 🔗 CommonJS compatibility      | Legacy environments, enterprise           |
| **[@presetter/preset-hybrid](https://github.com/alvis/presetter/blob/main/presets/hybrid)**         | 🌐 Dual-module packages        | npm libraries needing broad compatibility |
| **[@presetter/preset-monorepo](https://github.com/alvis/presetter/blob/main/presets/monorepo)**     | 🏢 Monorepo project management | Multi-package repositories                |

### 🎨 Specialized Extension Presets

| Preset                                                                                            | Purpose                          | Extends                           |
| ------------------------------------------------------------------------------------------------- | -------------------------------- | --------------------------------- |
| **[@presetter/preset-strict](https://github.com/alvis/presetter/blob/main/presets/strict)**       | 🏢 Production-grade quality      | Any base preset                   |
| **[@presetter/preset-web](https://github.com/alvis/presetter/blob/main/presets/web)**             | 🎨 Modern web development        | Any base preset                   |
| **[@presetter/preset-react](https://github.com/alvis/presetter/blob/main/presets/react)**         | ⚛️ React development             | Any base preset                   |
| **[@presetter/preset-rollup](https://github.com/alvis/presetter/blob/main/presets/rollup)**       | 📦 Library bundling              | Any base preset                   |
| **[@presetter/preset-node](https://github.com/alvis/presetter/blob/main/presets/node)**           | 🟩 Node.js runtime types         | Any base preset                   |
| **[@presetter/preset-bun](https://github.com/alvis/presetter/blob/main/presets/bun)**             | 🥟 Bun runtime and build flow    | Any base preset                   |
| **[@presetter/preset-storybook](https://github.com/alvis/presetter/blob/main/presets/storybook)** | 📚 Storybook component workflow  | Any UI preset                     |
| **[@presetter/preset-next](https://github.com/alvis/presetter/blob/main/presets/next)**           | ▲ Next.js full-stack development | esm + node + strict + web + react |

### 🎯 Preset Combination Examples

```typescript
// Modern web application
extends: [essentials, esm, web, strict]

// React component library
extends: [essentials, hybrid, react, rollup]

// Enterprise Node.js service
extends: [essentials, cjs, strict]

// Full-stack TypeScript monorepo
extends: [monorepo, essentials, web, react]
```

<a id="cli-reference"></a>

## 🛠️ CLI Reference

```text
USAGE
  presetter use [--package-manager npm|pnpm|bun] [--force] <preset>...
  presetter bootstrap [--only file] [--project glob]... [--package glob]... <project>...
  presetter run [--template] <task>
  presetter run-s <task>...
  presetter run-p <task>...
  presetter --help
  presetter --version

COMMANDS
  use        install presets and configure the project
  bootstrap  setup the project according to the specified preset
  run        run a template script
  run-s      run scripts in sequence
  run-p      run scripts in parallel
```

`run`, `run-s` and `run-p` are also installed as commands of their own, as shortcuts for `presetter run`, `presetter run-s` and `presetter run-p`.

### 🎯 Common Commands

```bash
# Adopt presets and run bootstrap
presetter use @presetter/preset-esm @presetter/preset-strict

# Manually bootstrap (if needed)
presetter bootstrap

# Bootstrap specific projects by path glob
presetter bootstrap packages/*

# Bootstrap by package name (e.g. every preset package in a monorepo)
presetter bootstrap --package "@presetter/preset-*"

# Mix path and name globs; both accept comma-separated values
presetter bootstrap .,e2e,packages/* --package "@presetter/preset-*"

# Run development tasks
run build                 # Build your project
run test                  # Run tests
run lint                  # Lint your code
run test:watch            # Test watch mode

# Run multiple tasks
run-s clean build test    # Sequential execution
run-p lint test           # Parallel execution
```

### 📥 `use`: Adopt Presets

<a id="package-manager"></a>

#### Choosing the package manager

`use` takes the first of these that gives an answer:

1. **`package.json#packageManager`**. Only the manager name is used; an unsupported name fails before the flag is consulted, asking you to fix or remove the field.
2. **Exactly one lockfile family in the project root**: `package-lock.json` or `npm-shrinkwrap.json` for npm, `pnpm-lock.yaml` for pnpm, and `bun.lock` or `bun.lockb` for Bun. Missing or conflicting lockfiles fall through to the next step.
3. **`--package-manager=<npm|pnpm|bun>`**. A conflicting flag is ignored and logged with the detected manager and its source; a matching flag adds no message.
4. **An interactive choice** of npm, pnpm or bun. Invalid choices prompt again; empty input or EOF fails. Non-interactive use without a selection fails with instructions to pass the flag.

The manager binary runs on PATH without version enforcement; enabled corepack shims already honor the pin.

Yarn is not supported, because it installs no peer dependencies and presets declare their tools as peers: a `packageManager` naming yarn fails, and `yarn.lock` selects nothing, so choosing another manager leaves its lockfile next to yarn's.

#### What it keeps in your project

- **Installed packages**: When Presetter and every requested preset are already listed in `dependencies` or `devDependencies`, installation is skipped. A preset requested without a version accepts any declared version; a requested version or range that differs from the declared one counts as a conflict.
- **Package scripts**: Existing scripts are preserved and logged as skipped when they differ; identical commands count as success.
- **Presetter config**: Re-running `use` with an identical generated `presetter.config.ts` succeeds. Any existing non-`.ts` config (`.mts`, `.mjs`, or `.js`), or a differing `.ts` config, stops adoption before installation or file writes; edit that config and run `bootstrap`, or move it before adopting a new stack.
- **Conflicting dependencies**: When package.json already declares a package with a different specification, `use` keeps the existing entry and logs a warning, so dependency conflicts stay with the project and its presets; pass `--force` to replace the entry with the requested specification instead. Matching entries keep their sections and versions.

#### Approving install scripts

When the package manager blocks dependency install scripts, `use` lists the pending builds in the project with their dependency paths and asks for approval, including when reading from piped stdin.

- npm and pnpm report blocked builds as install errors.
- Bun blocks them silently, so `use` checks `bun pm untrusted` after each bun install and approves with `bun pm trust`. The first trusted package replaces bun's default allowlist, so bun can ask again for packages such as esbuild that it previously trusted by default.
- Declining (or empty input or EOF) still writes the config and scripts, skips bootstrap, and prints the manager's approval command to run before `presetter bootstrap`.

#### Setup declared by preset authors

Preset authors declare what `use` adds to a project under `setup`:

```typescript
setup: {
  // literal package script commands
  scripts: { lint: 'run lint --' },
  // flat maps, like package.json; also `dependencies` and `peerDependencies`
  devDependencies: { vitest: '^5.0.0' },
}
```

- **Placeholders**: `{variable}` placeholders in inline or generator-returned setup commands are not substituted; JSON/YAML file templates use the normal loader substitution.
- **Merging**: All setup fields merge across `extends`, with `override.setup` applied in a final pass.
- **Order**: Presetter and the requested presets install first as development dependencies, so their setup can be resolved. Only `use` writes these scripts and then installs missing setup packages with the matching save flag. `bootstrap` continues to generate assets only.
- **Already declared packages**: Runtime installs skip names already in any dependency section; development installs skip names already in `dependencies` or `devDependencies`.
- **Peers**: Peer declarations skip existing peers and runtime dependencies, and are added directly to package.json when the package is already a development dependency; otherwise the manager installs the peer.
- **TypeScript**: Essentials pairs `@typescript/native` (TypeScript 7 `tsc`) with `typescript` aliased to `@typescript/typescript6` for the TypeScript 6 API.

### 🔄 `bootstrap`: Generate Configs

| Flag               | Alias | Default | Purpose                                                                                           |
| ------------------ | ----- | ------- | ------------------------------------------------------------------------------------------------- |
| `--project <glob>` | `-p`  | `.`     | Path globs to project directories containing a `package.json` (e.g. `packages/*`, `presets/next`) |
| `--package <glob>` | `-P`  | _none_  | Package-name globs matching `package.json#name` across the workspace (e.g. `@presetter/preset-*`) |
| `--only <file>`    |       | _none_  | Only proceed when the specified file exists                                                       |

- Project path globs can also be given as plain arguments, so `presetter bootstrap . packages/*` is the same as `presetter bootstrap --project . --project packages/*`.
- Repeat a flag to give it several values. Both `--project` and `--package` accept comma-separated values and `!` prefixes to exclude matches.
- The wildcard `*` in `--package` does not cross the npm-scope boundary (so `@presetter/preset-*` will not match `@other/foo`).
- `--package` adds to the default `.` rather than replacing it; pass an explicit project, or `'!.'`, to leave the current directory out.

### 🏃 `run`, `run-s`, `run-p`: Run Tasks

**Flags and arguments**: `presetter run <task> --template` selects the preset task without merging a local package script. Put task arguments after `--`, for example `run test -- --watch`.

**Hooks**: Like `npm run`, `run` executes `pre<task>` before and `post<task>` after each task it runs, including tasks reached through `run-s` and `run-p`, when the merged scripts define them.

- Hooks get no arguments, `post<task>` runs only after the task succeeds, and a hook fires no hooks of its own.
- When the package manager runs the task as a `package.json` script, `run` skips the hooks that `package.json` defines, because the package manager has already run them.
- Delegates such as `"pretest": "run pretest"` are redundant; remove them.

**Signals**: `run`, `run-s` and `run-p` pass `SIGINT`, `SIGTERM` and `SIGHUP` on to the scripts they are running, stay alive until those scripts have exited, and then exit with the status of the script, or `128` plus the signal number when the script was killed by a signal.

- Once a signal has arrived, no further task, including the `post<task>` hook, starts. This lets a CI runner that cancels a step with `SIGINT` give the test runner under it time to clean up.
- When used as a library, `run` rejects with `InterruptedError`, whose `exitCode` is that status.

<a id="advanced-usage"></a>

## 🎨 Advanced Usage

### 🧩 Composing Presets

Mix and match presets like building blocks:

```typescript
// presetter.config.ts - Build the stack this project needs
import { preset } from 'presetter';
import essentials from '@presetter/preset-essentials';
import web from '@presetter/preset-web';
import react from '@presetter/preset-react';
import strict from '@presetter/preset-strict';

export default preset('my-app', {
  extends: [essentials, web, react, strict], // 🚀 Ultimate React stack
  override: {
    variables: {
      target: 'ES2023', // 🎯 Cutting-edge compilation target
    },
  },
});
```

<a id="custom-preset-configuration"></a>

### 🎨 Custom Preset Configuration

```typescript
// presetter.config.ts
import { preset } from 'presetter';
import esm from '@presetter/preset-esm';

export default preset('my-project', {
  extends: [esm],
  override: {
    variables: {
      target: 'ES2023', // Modern compilation target
      source: 'source', // Custom source directory
      output: 'dist', // Custom output directory
    },
    assets: {
      'tsconfig.json': {
        compilerOptions: {
          allowImportingTsExtensions: true, // Enable experimental features
        },
      },
    },
    scripts: {
      'custom:task': 'echo "My custom script"', // Run it with `run custom:task`
    },
  },
});
```

### 🔀 Merging Lists by Key

An override merges lists by joining them, so an object in an override list is added beside the preset's objects rather than merged into one. Wrap the list to match objects by a key path instead:

- `mergeByKey(key, items)` deep merges each item into the object with the same value at `key`, and appends items that match none.
- `mergeIfExists(key, items)` deep merges the same way, but drops items that match none, and adds nothing where the preset has no such list.

```typescript
// presetter.config.ts
import { asset, mergeIfExists, preset } from 'presetter';
import essentials from '@presetter/preset-essentials';

import type { ViteUserConfig } from 'vitest/config';

export default preset('my-project', {
  extends: [essentials],
  override: {
    assets: {
      'vitest.config.ts': asset<{ default: ViteUserConfig }>({
        default: {
          test: {
            // extends INT when this run registers it, and adds no project otherwise
            projects: mergeIfExists('test.name', [
              { test: { name: 'INT', testTimeout: 120_000 } },
            ]),
          },
        },
      }),
    },
  },
});
```

A list a preset already wraps keeps its key, so a plain override list merges by that key too, appending items that match none.

<a id="local-configuration-override"></a>

### 🔧 Local Configuration Override

`bootstrap` overwrites the files it generates. To use your own version of one, set it to `null` in the override, and Presetter leaves that file alone:

```typescript
// presetter.config.ts
import { preset } from 'presetter';
import esm from '@presetter/preset-esm';

export default preset('my-project', {
  extends: [esm],
  override: {
    assets: {
      'eslint.config.ts': null, // Use your custom ESLint config
      'vitest.config.ts': null, // Use your custom Vitest config
    },
  },
});
```

### 🧵 Script Composition

Combine preset scripts with your local scripts in `package.json`:

```json5
{
  scripts: {
    'build': 'run build', // Use preset's build script
    'build:custom': 'run build && echo done', // Extend preset's build
    'test': 'run test --', // Preset test + pass arguments
    'custom': "echo 'My script'", // Pure local script
  },
}
```

<a id="how-it-works"></a>

## 🏗️ How It Works

Presetter doesn't copy static files. It **generates** configurations from templates that adapt to your project, using a **two-pass resolution system** that makes configuration management both powerful and flexible.

### 🔍 Phase 1: Dependency Resolution

```
📋 Preset Chain: [base] → [extensions] → [customizations]
    ↓
🧩 Build dependency tree and merge configurations
    ↓
🔄 Resolve variables with substitution support
```

### 🏭 Phase 2: Asset Generation

```
📝 Template Processing: YAML/JSON/TS → Generated Configs
    ↓
🎯 Context-aware generation (project structure, dependencies)
    ↓
✨ Smart merging of presets and overrides
```

### 🧠 Intelligent Features

- **Variable system**: Templates use dynamic values (`{source}`, `{output}`, `{target}`)
- **Context awareness**: Presets adapt to your project's structure, location, dependencies, and requirements
- **Smart merging**: Deep merge algorithms handle complex configuration inheritance
- **Two-pass resolution**: Initial setup + override pass for controlled customization
- **Script composition**: Local scripts merge with preset scripts intelligently

### 🔧 Binary Path Resolution

When running tasks via `run`, `run-s`, or `run-p`, Presetter prepends binary paths from preset packages to the PATH environment variable. This makes tools in each preset's `node_modules/.bin` directory available without additional configuration.

**How it works:**

1. Direct preset binaries are checked first
2. Extended preset binaries are checked next
3. Finally, the existing PATH is checked

**Benefits:**

- No need to install shared dev tools at the repository root
- No need for pnpm's `shamefullyHoist: true` or `publicHoistPattern` for every tool
- Preset dependencies are available to templated scripts through the resolved PATH

<a id="dynamic-imports"></a>

**Limitation - Dynamic Imports:**

Libraries loaded via dynamic `import()` may fail because dynamic imports are resolved from the project root, not the preset. This affects libraries that are loaded at runtime rather than through direct imports.

**Notable example:** `@vitest/coverage-v8` - required by vitest when using v8 as the coverage engine.

**Workarounds:**

1. **Install directly:** Add the library to your project's `package.json` (or monorepo root):

   ```bash
   npm install -D @vitest/coverage-v8
   ```

2. **Use pnpm hoisting:** Add the library to `publicHoistPattern` in `pnpm-workspace.yaml`:

   ```yaml
   packages:
     - 'packages/*'
   publicHoistPattern:
     - '@vitest/coverage-v8'
   ```

## 🌟 Benefits & Features

### ✅ Developer Experience

- **⚡ Repeatable setup**: Adopt a preset stack and generate the expected tool configs
- **🔄 Consistent updates**: Update projects by updating preset versions
- **🎯 Recommended baselines**: Configurations follow maintained TypeScript tooling patterns
- **🚀 Composable architecture**: Mix and match presets to fit each project shape

### ✅ Project Management

- **📦 Config drift reduction**: Keep shared toolchain intent in `presetter.config.ts`
- **🔧 Maintenance simplification**: Single source of truth for generated configurations
- **🌐 Team consistency**: Same baseline across team members and projects
- **📈 Scalability**: Manage configurations across many repos and monorepo packages
- **🎛️ Fine-grained control**: Override anything while maintaining preset benefits

### 🆚 Alternatives Comparison

| Solution            | Setup Model                  | Maintenance       | Consistency         | Flexibility |
| ------------------- | ---------------------------- | ----------------- | ------------------- | ----------- |
| **Manual Setup**    | Hand-copy each config        | Repeated by hand  | Drifts easily       | Full        |
| **Boilerplate/CRA** | Copy a starter project once  | Template ages     | Medium              | Limited     |
| **Presetter**       | Compose presets and generate | Versioned presets | Maintained baseline | Full        |

<a id="troubleshooting"></a>

## 🛠️ Troubleshooting

### 🩺 Common Issues

| Issue                    | Symptoms                                | Solution                                                                                                                |
| ------------------------ | --------------------------------------- | ----------------------------------------------------------------------------------------------------------------------- |
| **Missing dependencies** | Package import errors                   | Install the project's dependencies, then run `presetter bootstrap`                                                      |
| **Config conflicts**     | Unexpected tool behavior                | Check the overrides in `presetter.config.ts` and any file it sets to `null`                                             |
| **Lost local edits**     | A config file reverts after bootstrap   | Move the edits into an [override](#custom-preset-configuration), or [keep your own file](#local-configuration-override) |
| **Script not found**     | `run` finishes without running anything | Ensure script exists in preset or package.json                                                                          |
| **Preset not found**     | Bootstrap fails                         | Check preset package name and installation                                                                              |

### 🐛 Debug Mode

```bash
# Enable detailed logging for troubleshooting
DEBUG='presetter*' presetter bootstrap
DEBUG='presetter*' run build
```

<a id="faq"></a>

## ❓ FAQ

### How is this different from boilerplates?

Boilerplates copy static files once. Presetter **generates** configurations dynamically and **maintains** them through preset updates. When you update a preset and run `bootstrap`, projects using it can pick up the same improvements.

### Can I customize generated configurations?

Yes! Presetter offers multiple customization levels:

- **Variable overrides**: Change compilation targets, directories, etc.
- **Asset overrides**: Modify specific configuration properties
- **Local files**: Replace preset configs entirely with [your own files](#local-configuration-override)

### How do I update configurations across projects?

Simply update the preset package version in your projects. Presetter will regenerate configurations with the latest improvements when you run `bootstrap`.

### Can I create my own presets?

Absolutely! Presets are just npm packages that export configuration templates. See [@presetter/types](https://github.com/alvis/presetter/blob/main/packages/types) for TypeScript definitions.

### Does this work with monorepos?

Yes! Presetter supports monorepo setups and can bootstrap multiple projects with glob patterns. Use [@presetter/preset-monorepo](https://github.com/alvis/presetter/blob/main/presets/monorepo) for monorepo-specific configurations.

### Why do some dynamically imported libraries fail to resolve?

While Presetter makes preset tools available via PATH, libraries loaded through dynamic `import()` (like `@vitest/coverage-v8`) resolve from your project root, not the preset. See [the two workarounds](#dynamic-imports).

## 🤝 Contributing

We'd love your ideas and contributions! Submit issues or suggestions via [GitHub Issues](https://github.com/alvis/presetter/issues), and see the [Contribution Guide](https://github.com/alvis/presetter/blob/main/CONTRIBUTING.md) for more details.

## 📄 License

[![License](https://img.shields.io/github/license/alvis/presetter.svg?style=flat-square)](https://github.com/alvis/presetter/blob/main/LICENSE)

Released under the [MIT License](https://github.com/alvis/presetter/blob/main/LICENSE).
© 2020, [Alvis Tang](https://github.com/alvis).
