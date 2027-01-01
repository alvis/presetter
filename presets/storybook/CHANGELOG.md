# Changelog

All notable changes to this project will be documented in this file.

# 10.1.0 (2027-01-01)

### 🛠 Builds

- **deps:** upgrade unicorn to 81 and other safe majors (#96) (e3c13f3)

# 10.0.0 (2026-12-03)

### 💥 Breaking Changes

- Node.js 20 is no longer supported. (#16) (595f324)
- Use Node.js ^22.13.0 || ^24.0.0 || >=26.0.0. Node 23 and 25 are no longer accepted. (#23) (76b6cab)
- **preset/essentials:** Upgrade Vitest, its coverage and browser packages to version 5, use the updated Storybook dependency ranges, and regenerate configuration with Presetter. Replace removed Vitest APIs in consumer tests. (#22) (436e587)
- **presetter:** preset-essentials now sets `compilerOptions.types` from the project's `@types/*` devDependencies. On TypeScript 5, type packages the project does not list there itself, such as ones hoisted from a workspace root or listed under `dependencies`, are no longer included automatically; add them to `devDependencies` or import them explicitly. Projects without any `@types/*` devDependency are unaffected. preset-hybrid's CommonJS build now resolves with `bundler`, which TypeScript 5 rejects alongside `module: commonjs`, so it needs TypeScript 6 or later, like preset-cjs. preset-next now defines its own `build`, `dev` and `start` tasks, so `run build` in a preset-next project runs `next build` instead of essentials' TypeScript build. (#27) (ec8dac8)
- **presetter:** `run` now fires `pre<task>` and `post<task>` defined by presets and presetter.config.ts, including for tasks nested in `run-s` and `run-p`. Steps that were silently skipped, such as `pretest:unit:*` before `test:coverage` or `pretest:e2e:*` before `test:e2e`, now run. A package.json delegate such as `"pretest": "run pretest"` is redundant; remove it. (#44) (ecdaea6)
- **storybook:** @presetter/preset-storybook now requires storybook, @storybook/addon-a11y, @storybook/addon-vitest and eslint-plugin-storybook ^11.0.0. Upgrade them with the preset, then fix any story the new storybook/static-csf-properties lint rule reports. The Vitest Storybook plugin now starts Storybook with `npx storybook dev --ci`. (#74) (602fb6c)

### ✨ Features

- **preset-strict:** adopt Unicorn recommended checks (#19) (6b38104)
- **preset:** auto-detect vitest setup and global-setup files (#25) (18d2dc1)
- **storybook:** allow longer story and story-helper files (#31) (9b46318)

### 🐞 Bug Fixes

- **preset:** read preset names from package.json natively (#33) (d176dc0)

### 🚨 Tests

- cover quoted run arguments and storybook setup detection (#57) (7f832a0)

# 9.1.0 (2026-07-26)

### 🐞 Bug Fixes

- **preset/storybook:** use relative project root (2feb455)
- **preset/storybook:** handle Playwright flag (086c4fb)

# 9.0.0 (2026-06-27)

### ♻️ Chores

- remove unnecessary dependencies (be28581)
- simplify package.json imports and exports (255cf2d)

### ✨ Features

- **preset/storybook:** add storybook preset (3aaafe4)

### 📦 Code Refactoring

- **preset:** relocate typescript templates (1714a5a)
