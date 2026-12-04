---
sidebar_position: 3
title: Presetter v9 to v10 Migration
description: Complete guide for upgrading your Presetter setup from v9 to v10
---

# Migrating from Presetter v9 to v10 🚀

Presetter v10 moves the toolchain up a generation and tightens the CLI. This guide gives one step for each breaking change: **Node.js support**, the **Stricli CLI**, **pre and post hooks**, **ESLint 10 rule and plugin renames**, **Vitest 5**, **tsrs builds**, **Storybook 11** and the **release scripts**. It also lists the new features you get along the way.

## Overview of Changes

### 🎯 **Breaking Changes**

- **Node.js**: every package requires Node.js `^22.13.0 || ^24.0.0 || >=26.0.0`. Node.js 20 is no longer supported.
- **CLI**: `presetter` runs on Stricli. Unknown flags and commands fail, `bootstrap --projects`/`--packages` become `--project`/`--package` or plain arguments, and `--version` works only at the top level.
- **Hooks**: `presetter run` fires `pre<task>` and `post<task>` from presets and `presetter.config.ts` around every task, so steps that were silently skipped now run.
- **ESLint 10**: `import/*` becomes `import-x/*`, the Node-protocol rule becomes `unicorn/prefer-node-protocol`, strict enables Unicorn's recommended checks, and React rules move from `react/*` to `@eslint-react/*`.
- **Vitest 5**: inline `UNIT`, `INT` and `E2E` projects replace auxiliary config files, and project selectors change.
- **tsrs**: builds compile with tsrs and one `tsc-alias` pass; `tsc-esm-fix` and its `__dirname` rewrite are gone.
- **Storybook 11**: the Storybook preset requires Storybook 11.
- **Release scripts**: `release:pr` comes from the essentials preset, with a `release:prepare` hook for repository-specific steps.

### ✨ **New Features**

- **`presetter use`** adopts presets in a project with only a `package.json`, on npm, pnpm or Bun.
- **Vitest setup detection**: conventional and folder-scoped setup files join their project automatically, and `scopeSetup`/`scopeGlobalSetup` scope any setup file by glob.
- **`mergeIfExists`** merges override items only into list entries that exist.
- **Shared CI**: a reusable quality workflow and a publish action. See [Continuous Integration](../../advanced/continuous-integration.md).
- **`changelog` script**: runs the git-cliff that essentials brings.
- **Prettier** skips files it can't parse when linting a list of files.
- **Signals**: `presetter run` passes SIGINT, SIGTERM and SIGHUP on to the running script and exits with its status.

## Prerequisites

Before starting the migration:

- **Node.js 22.13+ (22.x), 24.x, or 26+**
- A working Presetter v9 project
- A Git repository with a clean working tree, so you can roll back

## Migration Steps

### Step 1: Upgrade Node.js

v9 packages accepted Node.js 20 and later. v10 packages declare `^22.13.0 || ^24.0.0 || >=26.0.0`, so a package manager that enforces engines rejects anything else.

**Before** (`package.json`):

```json title="package.json"
{
  "engines": {
    "node": ">=20.0.0"
  }
}
```

**After** (`package.json`):

```json title="package.json"
{
  "engines": {
    "node": "^22.13.0 || ^24.0.0 || >=26.0.0"
  }
}
```

Update your CI matrices and `.nvmrc` the same way, for example to `lts/*` and `latest`.

### Step 2: Bump Presetter to v10

```bash
npm install --save-dev presetter@^10.0.0 \
  @presetter/preset-essentials@^10.0.0 \
  @presetter/preset-esm@^10.0.0
# add every other @presetter/* package your project uses
```

The presets declare their tools as peers, so your package manager installs ESLint 10, Vitest 5 and the other new versions with them. If your `package.json` pins any of these tools itself, raise those pins too (see the steps below).

### Step 3: Update CLI Calls for Stricli

The CLI rejects anything it doesn't recognise, where v9 ignored it silently.

**Bootstrap flags.** `--projects` and `--packages` are gone. Pass project globs as arguments, or repeat the singular `--project` (`-p`) and `--package` (`-P`). Comma-separated values and `!` exclusions still work.

**Before**:

```bash
presetter bootstrap --projects . --projects packages/*/
presetter bootstrap --packages @my-scope/web @my-scope/shared
```

**After**:

```bash
presetter bootstrap . packages/*/
presetter bootstrap --package @my-scope/web --package @my-scope/shared
```

The old flags fail with `No flag registered for --projects, did you mean --project?`.

**Task arguments.** Everything a task should receive goes after `--`. v9 dropped an unknown flag such as `--watch` and exited 0; v10 fails with `No flag registered for --watch`.

**Before**:

```bash
presetter run build --watch
```

**After**:

```bash
presetter run build -- --watch
```

Keep `--` at the end of `package.json` delegates that take arguments, such as `"test": "run test --"`, so `npm run test -- --coverage` passes `--coverage` through. When pnpm forwards its own `--` as well, `presetter run` drops that one extra separator.

**Version.** `presetter --version` works; `presetter run --version` now fails. A bare `presetter` with no command, or an unknown command, exits non-zero.

### Step 4: Rely on Preset Hooks

`presetter run` now fires `pre<task>` and `post<task>` defined by presets and `presetter.config.ts` for every task it runs, including tasks nested in `run-s` and `run-p`. `post<task>` runs only after the task succeeds, and arguments reach the task, never its hooks. As a result:

- the essentials `pretest:unit:*` steps run before `test`, `test:coverage` and `test:watch`, and `pretest:int:*` and `pretest:e2e:*` before `test:int` and `test:e2e`;
- the Storybook preset's Playwright install runs before `test:unit` and `test:sto`. Set `PLAYWRIGHT_READY=1` to skip it when Chromium is already installed.

Remove the `pretest` delegate that earlier versions of `use` wrote. It is redundant, because `run test` fires the preset's `pretest` itself.

**Before** (`package.json`):

```json title="package.json"
{
  "scripts": {
    "pretest": "run pretest",
    "test": "run test --"
  }
}
```

**After** (`package.json`):

```json title="package.json"
{
  "scripts": {
    "test": "run test --"
  }
}
```

If you override `test` to change the Vitest command, override `test:vitest` instead. `test:unit`, `test:int` and `test:e2e` call `test:vitest` directly, so each fires only its own hook.

**Before** (`presetter.config.ts`):

```typescript title="presetter.config.ts"
export default preset('my-project', {
  extends: [esm],
  scripts: {
    test: 'vitest --passWithNoTests --configLoader runner --silent',
  },
});
```

**After** (`presetter.config.ts`):

```typescript title="presetter.config.ts"
export default preset('my-project', {
  extends: [esm],
  scripts: {
    'test:vitest': 'vitest --passWithNoTests --configLoader runner --silent',
  },
});
```

### Step 5: Rename ESLint Rules and Plugins

Essentials now requires ESLint `^10.12.0`.

**import-x.** Rename `import/*` rules, settings, plugin registrations and ESLint directives to `import-x/*`. Options stay the same. The [import-x migration guide](./eslint-import-to-import-x.md) covers the settings and resolver details.

**Before**:

```typescript title="presetter.config.ts"
'eslint.config.ts': [
  {
    rules: {
      'import/no-default-export': 'off',
    },
  },
],
```

```typescript
// eslint-disable-next-line import/no-deprecated -- kept for compatibility
```

**After**:

```typescript title="presetter.config.ts"
'eslint.config.ts': [
  {
    rules: {
      'import-x/no-default-export': 'off',
    },
  },
],
```

```typescript
// eslint-disable-next-line import-x/no-deprecated -- kept for compatibility
```

**Node protocol.** Strict replaces `import/enforce-node-protocol-usage` with `unicorn/prefer-node-protocol` at warning severity. Rename its overrides and directives, and drop the old `always`/`never` option, which Unicorn doesn't take.

**Before**:

```typescript
rules: { 'import/enforce-node-protocol-usage': ['warn', 'always'] }
```

**After**:

```typescript
rules: { 'unicorn/prefer-node-protocol': 'warn' }
```

**Unicorn recommended.** Strict now enables `eslint-plugin-unicorn`'s recommended checks, with a set of rules turned off where they clash with strict's own policies or misfire. Expect new reports in strict projects. Fix them, or turn off a rule in your `presetter.config.ts` override as you would any other.

**Retired flag.** ESLint 10 drops the `v10_config_lookup_from_file` flag. If a script of your own passes it, remove it.

**Before**:

```json
"lint:eslint": "eslint --flag v10_config_lookup_from_file --fix ."
```

**After**:

```json
"lint:eslint": "eslint --fix ."
```

### Step 6: Migrate React Lint Rules

The React preset replaces `eslint-plugin-react` with `@eslint-react/eslint-plugin` and its complete recommended configuration. Rename `react/*` overrides and directives to the `@eslint-react/*` rules, and remove entries for rules that no longer exist. The [React rule migration table](https://github.com/alvis/presetter/blob/main/presets/react/README.md#react-eslint-rules) maps each rule.

**Before**:

```typescript
rules: {
  'react/no-children-prop': 'error',
  'react/button-has-type': 'warn',
}
```

**After**:

```typescript
rules: {
  '@eslint-react/jsx-no-children-prop': 'error',
  '@eslint-react/dom-no-missing-button-type': 'warn',
}
```

The recommended configuration adds Hooks and React Compiler checks, such as `rules-of-hooks`, `exhaustive-deps` and `use-memo`, which can report new issues.

### Step 7: Upgrade to Vitest 5

Install Vitest 5 and its companion packages if your project declares them itself:

```bash
npm install --save-dev vitest@^5.0.0 @vitest/coverage-v8@^5.0.0
# with the Storybook preset, also @vitest/browser-playwright@^5.0.0
```

Replace any Vitest APIs that version 5 removes in your tests. Then update how you select and configure projects.

**Project selectors.** Essentials defines inline `UNIT`, `INT` and `E2E` projects. In a monorepo, each package's project is named `<package name> (UNIT)` and so on. A bare `vitest` or `run test` registers only `UNIT`, plus `STO` with the Storybook preset. Use the scoped scripts rather than hand-written selectors:

**Before**:

```bash
vitest --project='*:INT'
```

**After**:

```bash
npx presetter run test:int
# or by hand: vitest --project=INT --project='*(INT)'
```

**Auxiliary configs.** Files such as `vitest.config.int.ts` and `vitest.config.e2e.ts` are no longer discovered. Move their settings into the inline project in your `presetter.config.ts`, and use `mergeIfExists` so a bare run, which registers only `UNIT`, doesn't get an incomplete `INT` project:

**Before** (`vitest.config.int.ts`):

```typescript title="vitest.config.int.ts"
export default {
  test: {
    testTimeout: 120_000,
  },
};
```

**After** (`presetter.config.ts`):

```typescript title="presetter.config.ts"
import { asset, mergeIfExists, preset } from 'presetter';
import esm from '@presetter/preset-esm';

import type { ViteUserConfig } from 'vitest/config';

export default preset('my-project', {
  extends: [esm],
  override: {
    assets: {
      'vitest.config.ts': asset<{ default: ViteUserConfig }>({
        default: {
          test: {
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

**File ownership.** The file name decides the project: `*.int.*` and `*.integration.*` belong to `INT`, `*.e2e.*` to `E2E`, and other `*.spec.*` and `*.unit.*` files to `UNIT`. A helper named like `fixtures.e2e.ts` is now collected by `E2E`, so rename or move it.

**Setup files.** Hand-written `setupFiles` and `globalSetup` overrides keep working. You can also delete them and rely on detection: `spec/setup.ts`, `vitest.global-setup.int.ts` and similar names join the matching project, and a setup file in a folder under `spec/` applies only to that folder's specs. See [Automatic setup files](../../presets/foundation/essentials.md#automatic-setup-files).

### Step 8: Build with tsrs

`build:typescript` compiles with `tsrs` and then runs one `tsc-alias` pass over the output directory. `tsc-esm-fix` is removed.

**`__dirname` and `__filename`.** tsc-esm-fix rewrote them in emitted ESM; nothing does now. Use the `import.meta` equivalents, which every supported Node.js version provides.

**Before**:

```typescript
const templates = resolve(__dirname, '../templates');
```

**After**:

```typescript
const templates = resolve(import.meta.dirname, '../templates');
```

**Removed script keys.** `build:typescript:alias:lib` and `build:typescript:alias:root` are gone. Point overrides of either at `build:typescript:alias`.

**Before** (`presetter.config.ts`):

```typescript title="presetter.config.ts"
scripts: {
  'build:typescript:alias:lib': 'tsc-alias --resolve-full-paths --dir dist',
},
```

**After** (`presetter.config.ts`):

```typescript title="presetter.config.ts"
scripts: {
  'build:typescript:alias':
    'tsc-alias --resolve-full-paths --resolve-package-subpaths --dir dist',
},
```

**Hand-written JavaScript.** The old root pass rewrote files outside the output directory, such as `bin` launchers. Spell out `.js` extensions in those files yourself.

**Before** (`bin/cli.js`):

```javascript title="bin/cli.js"
import '../lib/index';
```

**After** (`bin/cli.js`):

```javascript title="bin/cli.js"
import '../lib/index.js';
```

**tsc-alias version.** The generated scripts pass `--resolve-package-subpaths`, which needs tsc-alias 1.9.10 or later. If your lockfile pins an older 1.9.x, update it with `npm update tsc-alias`.

### Step 9: Upgrade to Storybook 11

`@presetter/preset-storybook` now requires `storybook`, `@storybook/addon-a11y`, `@storybook/addon-vitest` and `eslint-plugin-storybook` at `^11.0.0`.

**Before** (`package.json`):

```json title="package.json"
{
  "devDependencies": {
    "storybook": "^10.0.0",
    "@storybook/addon-a11y": "^10.0.0",
    "@storybook/addon-vitest": "^10.0.0",
    "eslint-plugin-storybook": "^10.0.0"
  }
}
```

**After** (`package.json`):

```json title="package.json"
{
  "devDependencies": {
    "storybook": "^11.0.0",
    "@storybook/addon-a11y": "^11.0.0",
    "@storybook/addon-vitest": "^11.0.0",
    "eslint-plugin-storybook": "^11.0.0"
  }
}
```

Follow the [Storybook 11 migration guide](https://storybook.js.org/docs/releases/migration-guide), for example with `npx storybook@11 upgrade`, and upgrade your framework package, such as `@storybook/nextjs-vite`, to 11 as well. Fix any story that the new `storybook/static-csf-properties` lint rule reports.

### Step 10: Move to the Preset's Release Scripts

The essentials preset now provides `release:pr`, which prepares a release as a pull request. If you copied a `release:pr` script into your own `package.json`, replace it with a delegate, and move your repository-specific steps into `release:prepare`.

**Before** (`package.json`):

```json title="package.json"
{
  "scripts": {
    "release:pr": "sh scripts/release-pr.sh"
  }
}
```

```bash title="scripts/release-pr.sh (excerpt)"
VERSION="$(git-cliff --bumped-version | sed 's/^v//')"
npm run release:changelog
node scripts/stamp-version.js "$VERSION"
git commit -am "chore(release): publish v$VERSION"
git push -f origin releases/next
gh pr create --head releases/next --title "chore(release): publish v$VERSION"
```

**After** (`package.json`):

```json title="package.json"
{
  "scripts": {
    "release:pr": "run release:pr --",
    "release:prepare": "node scripts/stamp-version.js"
  }
}
```

`release:pr` regenerates the configuration on `releases/next` with `presetter bootstrap`, computes the version with git-cliff unless you name one, runs `release:changelog` with `VERSION` exported, then runs `release:prepare` if you define one, which reads the new version from `VERSION`. It commits every change, force-pushes `releases/next` and opens or updates the Release PR. A failing `release:prepare` stops the release before anything is pushed. In a monorepo, the monorepo preset moves every tracked package to the one version.

```bash
npm run release:pr                 # next version, e.g. v2.1.0
npm run release:pr -- beta.0       # prerelease, e.g. v2.1.0-beta.0
npm run release:pr -- 3.0.0        # exactly v3.0.0
npm run release:pr -- v3.0.0-rc.0  # exactly v3.0.0-rc.0
```

It needs `git`, a signed-in [`gh`](https://cli.github.com) and a POSIX shell, and must run from the repository root on a clean working tree. The new `changelog` script runs the git-cliff that essentials brings, so you can drop a `git-cliff` dependency you declared only to run it:

```bash
npx presetter run changelog -- --unreleased --strip all
```

To publish the Release PR from CI, see [Publish](../../advanced/continuous-integration.md#publish).

### Step 11: Re-bootstrap and Verify

Regenerate the configuration files with the v10 templates, then run your checks:

```bash
npx presetter bootstrap

npm run typecheck
npm run lint
npm run test
npm run build
```

## Preset-Specific Updates

### Next.js

`@presetter/preset-next` now defines its own `build`, `dev` and `start` tasks, which run `next build`, `next dev` and `next start`. In an existing Next.js project, `run build` switches from the essentials TypeScript build to `next build`. Its naming rules also accept route-handler method exports such as `GET` and `POST`.

### tsx

`@presetter/preset-essentials` no longer declares `tsx`, so your package manager stops installing it with the preset. If a script or tool of your own runs `tsx`, add it to your `devDependencies`:

```bash
npm install --save-dev tsx
```

### TypeScript ambient types

With any `@types/*` devDependency, essentials now sets `compilerOptions.types` to those packages. On TypeScript 6 and later nothing changes, because `types` already defaults to none. On TypeScript 5, other installed type packages are no longer included automatically, so list them in `devDependencies` or import them.

## Troubleshooting

### Issue: `No flag registered for --projects` or `--watch`

**Problem:** The Stricli CLI rejects flags it doesn't know.

**Solution:** Use `bootstrap` arguments or `--project`/`--package`, and put task arguments after `--` (see [Step 3](#step-3-update-cli-calls-for-stricli)).

### Issue: `__dirname is not defined in ES module scope`

**Problem:** The build no longer rewrites `__dirname` and `__filename`.

**Solution:** Use `import.meta.dirname` and `import.meta.filename` (see [Step 8](#step-8-build-with-tsrs)).

### Issue: A step runs that never ran before

**Problem:** `presetter run` now fires preset and `presetter.config.ts` hooks, such as `pretest:e2e:*` before `test:e2e`.

**Solution:** That step was meant to run. If it shouldn't, remove or override the hook (see [Step 4](#step-4-rely-on-preset-hooks)).

### Issue: Tests are collected by the wrong project, or `INT` runs every spec

**Problem:** File suffixes decide the project, and a plain override list appends an `INT` entry to runs that don't register `INT`.

**Solution:** Rename files to their project's suffix, and wrap project overrides in `mergeIfExists` (see [Step 7](#step-7-upgrade-to-vitest-5)).

### Issue: `ERESOLVE` on Storybook packages

**Problem:** Storybook 10 packages conflict with the preset's Storybook 11 peers.

**Solution:** Upgrade every Storybook package to `^11.0.0` (see [Step 9](#step-9-upgrade-to-storybook-11)).

### Issue: tsc-alias rejects `--resolve-package-subpaths`

**Problem:** The lockfile pins a tsc-alias older than 1.9.10, which doesn't know the flag.

**Solution:** Update tsc-alias (see [Step 8](#step-8-build-with-tsrs)).

## Rollback Plan

If you need to revert:

```bash
# restore v9 dependencies and configuration
git checkout HEAD~1 -- package.json package-lock.json presetter.config.ts
npm install

# regenerate configs with v9
npx presetter bootstrap
```

Node.js versions that v10 supports also run v9, so you don't need to change Node.js to roll back.

## Post-Migration Checklist

- [ ] ✅ Node.js is 22.13+ (22.x), 24.x, or 26+, locally and in CI
- [ ] ✅ All Presetter dependencies bumped to `^10.0.0`
- [ ] ✅ `bootstrap` calls use arguments or `--project`/`--package`
- [ ] ✅ Task arguments passed after `--`
- [ ] ✅ `"pretest": "run pretest"` removed, and `test` overrides moved to `test:vitest`
- [ ] ✅ `import/*` renamed to `import-x/*`, and `react/*` to `@eslint-react/*`
- [ ] ✅ Vitest 5 installed, auxiliary Vitest configs moved into inline projects
- [ ] ✅ `__dirname` and `__filename` replaced in ESM source
- [ ] ✅ Storybook packages on `^11.0.0`, if you use the Storybook preset
- [ ] ✅ `release:pr` delegates to the preset, with repository steps in `release:prepare`
- [ ] ✅ Typecheck, lint, test, and build all pass

## Getting Help

- 📚 [GitHub Issues](https://github.com/alvis/presetter/issues) - Report bugs or ask questions
- 💬 [GitHub Discussions](https://github.com/alvis/presetter/discussions) - Community support
- 🔧 [Advanced Topics](/docs/advanced) - Troubleshooting guides

---

**Migration Time:** 30-90 minutes for most projects
**Difficulty:** Moderate
**Breaking Changes:** Node.js support, CLI, hooks, ESLint 10 rule renames, Vitest 5, tsrs builds, Storybook 11, and release scripts
