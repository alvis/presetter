# Changelog

All notable changes to this project will be documented in this file.

# 10.1.0 (2027-01-01)

### 🚀 Performance Improvements

- **presets:** load ESLint and Vitest templates on demand (#95) (f0619b1)

### 🛠 Builds

- **deps:** upgrade unicorn to 81 and other safe majors (#96) (e3c13f3)

# 10.0.0 (2026-12-03)

### 💥 Breaking Changes

- Node.js 20 is no longer supported. (#16) (595f324)
- Use Node.js ^22.13.0 || ^24.0.0 || >=26.0.0. Node 23 and 25 are no longer accepted. (#23) (76b6cab)
- **preset/essentials:** Upgrade Vitest, its coverage and browser packages to version 5, use the updated Storybook dependency ranges, and regenerate configuration with Presetter. Replace removed Vitest APIs in consumer tests. (#22) (436e587)
- **presetter:** preset-essentials now sets `compilerOptions.types` from the project's `@types/*` devDependencies. On TypeScript 5, type packages the project does not list there itself, such as ones hoisted from a workspace root or listed under `dependencies`, are no longer included automatically; add them to `devDependencies` or import them explicitly. Projects without any `@types/*` devDependency are unaffected. preset-hybrid's CommonJS build now resolves with `bundler`, which TypeScript 5 rejects alongside `module: commonjs`, so it needs TypeScript 6 or later, like preset-cjs. preset-next now defines its own `build`, `dev` and `start` tasks, so `run build` in a preset-next project runs `next build` instead of essentials' TypeScript build. (#27) (ec8dac8)
- **preset:** emitted ESM no longer has __dirname and __filename rewritten. Use import.meta.dirname and import.meta.filename, which every supported Node.js version provides. (#32) (5036b1e)

### ⚙️ Continuous Integrations

- measure pull request coverage and fix workflow drift (#75) (de003cc)

# 9.1.0 (2026-07-26)

### 📚 Documentation

- restore missing package release history (c14323f)

# 9.0.0 (2026-06-27)

### ♻️ Chores

- migrate all presetter-* to @presetter/* (b4b0b43)
- change default branch to main (938973a)
- update presetter logo (7025962)
- simplify package.json imports and exports (255cf2d)

### ✨ Features

- **preset-essentials:** update scripts naming (7dda54d)
- **preset:** update typescript to v6 (cf186c2)
- **preset:** update default standard to ES2024 (517a5a1)

# 8.3.0 (2025-12-22)

### ♻️ Chores

- add typecheck script to package.json files (ffddd81)

### ✨ Features

- **presetter:** attach preset binary paths (ade7445)

# 8.2.0 (2025-11-14)

### ♻️ Chores

- **release:** publish v8.2.0 ([53cc981](https://github.com/alvis/presetter/commit/53cc9815b0bc47282469e77fd15edaf9465d708a))

# 8.1.0 (2025-10-16)

### 📦 Code Refactoring

- centralize dependencies in pnpm workspace catalogs (4bb0ef7)

## 8.0.12 (2025-09-14)

### ♻️ Chores

- **release:** publish v8.0.12 ([ee057ed](https://github.com/alvis/presetter/commit/ee057ed35f7f6a7fb563a004d29e53f54c59df12))

## 8.0.11 (2025-08-04)

### ♻️ Chores

- **release:** publish v8.0.11 ([a3f45aa](https://github.com/alvis/presetter/commit/a3f45aae60b2e571c01f36fcaa73f93b81e01f57))

## 8.0.10 (2025-08-03)

### ♻️ Chores

- **release:** publish v8.0.10 ([d3bfd8d](https://github.com/alvis/presetter/commit/d3bfd8d6c6739a7e875dc10841088bad449cfc5f))

## 8.0.9 (2025-08-03)

### ♻️ Chores

- **release:** publish v8.0.9 ([192bac6](https://github.com/alvis/presetter/commit/192bac6756a512a215213d3cbe1275521a8c3719))

## 8.0.8 (2025-07-30)

### ♻️ Chores

- **release:** publish v8.0.8 ([83a149b](https://github.com/alvis/presetter/commit/83a149b44fc962f3dfd1a74c69cc80d2fecc48b9))

## 8.0.7 (2025-07-30)

### ♻️ Chores

- **release:** publish v8.0.7 ([f6dd8e1](https://github.com/alvis/presetter/commit/f6dd8e175824fc4dd98c715a0a4c368250fa646f))

## 8.0.6 (2025-07-30)

### ♻️ Chores

- **release:** publish v8.0.6 ([de97a72](https://github.com/alvis/presetter/commit/de97a7215a2a9955c750404f1ba75908492299e3))

## 8.0.5 (2025-07-30)

### ♻️ Chores

- **release:** publish v8.0.5 ([04edde7](https://github.com/alvis/presetter/commit/04edde7f36e9275115a484aed94eee9b96547e6a))

## 8.0.4 (2025-07-30)

### ♻️ Chores

- **release:** publish v8.0.4 ([827fd65](https://github.com/alvis/presetter/commit/827fd651873c42089cc48ccada6ec79be36880fa))

## 8.0.3 (2025-07-20)

### ♻️ Chores

- **release:** publish v8.0.3 ([f926256](https://github.com/alvis/presetter/commit/f926256f0685e73ed5fb0cea916f9b6bc30edb4e))

# 8.0.2 (2025-07-20)

### ✨ Features

- **preset-strict:** warn for node import without engine declaration (0d6a6f5)

## 8.0.1 (2025-06-27)

### ♻️ Chores

- **release:** publish v8.0.1 ([e9be80d](https://github.com/alvis/presetter/commit/e9be80d020026abd3b3b86b77c1c2d4b6210ea55))

# 8.0.0 (2025-06-27)

### ✨ Features

- replace path aliases with subpath imports (9cbb00d)
- standardize source directories to src (7815add)

### 🐞 Bug Fixes

- **preset-strict:** add sort-package-json (593d1ef)

### 📚 Documentation

- update README files (6f38a03)

### 📦 Code Refactoring

- **presetter:** consolidate and enhance project context API (4db436a)

# 7.3.0 (2025-04-21)

### ♻️ Chores

- **release:** publish v7.3.0 ([22f79f3](https://github.com/alvis/presetter/commit/22f79f3418f5ac2b44ba04b69ef32f475f954699))

# 7.2.0 (2025-04-17)

### ♻️ Chores

- **release:** publish v7.2.0 ([e61558d](https://github.com/alvis/presetter/commit/e61558d849b1154594dd4e37ac9f700b34d8ab4e))

# 7.1.0 (2025-01-28)

### ♻️ Chores

- **release:** publish v7.1.0 ([1fb2c7a](https://github.com/alvis/presetter/commit/1fb2c7a8db4880379f0522f6aeab8cc966bbc31b))

# 7.0.2 (2025-01-24)

### 🐞 Bug Fixes

- resolve incorrect publishConfig (9348b0f)

# 7.0.1 (2025-01-24)

### 🐞 Bug Fixes

- remove development export upon publication (f6c1d12)

# 7.0.0 (2025-01-23)

### ♻️ Chores

- **release:** publish v7.0.0 ([1bf4cf9](https://github.com/alvis/presetter/commit/1bf4cf996ff1af7591f8f49a662a038ee248ec0a))

# 6.2.0 (2025-01-10)

### ♻️ Chores

- **release:** publish v6.2.0 ([5ca15d8](https://github.com/alvis/presetter/commit/5ca15d88a8c5dd4db5767e19051af15f2dadb647))

# 6.1.0 (2024-12-24)

### ♻️ Chores

- **release:** publish v6.1.0 ([0f64b05](https://github.com/alvis/presetter/commit/0f64b0511487e274fadce0ca651e21bd467545bf))

# 6.0.0 (2024-11-27)

### ♻️ Chores

- remove all file headers (ea62451)

### ✨ Features

- **preset-esm:** update eslint to v9 (73d0c14)
- introduce presetter.config.ts (74e2326)

### 🐞 Bug Fixes

- **types:** remove usage of erroneous types (c73ad23)

### 📦 Code Refactoring

- **presetter-types:** split types into files (3819692)

# 5.0.0 (2024-07-31)

### ♻️ Chores

- update pnpm to v9.6 to use catalog (607fc68)

### ✨ Features

- **preset-esm:** drop jest in favor of vitest (330d9fe)

### 🐞 Bug Fixes

- update type-fest to avoid infinite recursion (1af2e5e)

## 4.7.2 (2024-03-07)

### ♻️ Chores

- **release:** publish v4.7.2 ([7d8fe75](https://github.com/alvis/presetter/commit/7d8fe75c0944e0bbd9311fd6082956da0d1b5b9c))

## 4.7.1 (2024-03-06)

### ♻️ Chores

- **release:** publish v4.7.1 ([b8f09a2](https://github.com/alvis/presetter/commit/b8f09a2f081a87c382fd825d74b4a318112aedba))

# 4.7.0 (2024-02-27)

### ♻️ Chores

- **release:** publish v4.7.0 ([8548e01](https://github.com/alvis/presetter/commit/8548e017290d36016cc3d3482ae2e78d2251e873))

# 4.6.0 (2024-01-22)

### ♻️ Chores

- **release:** publish v4.6.0 ([099e453](https://github.com/alvis/presetter/commit/099e453fd53b7b21130af1db2cca417780611b16))

# 4.5.0 (2024-01-04)

### ♻️ Chores

- **release:** publish v4.5.0 ([a1cf12f](https://github.com/alvis/presetter/commit/a1cf12f025d8d1b2b98804e8e861804261878954))

## 4.4.2 (2023-10-27)

### ♻️ Chores

- **release:** publish v4.4.2 ([b380a99](https://github.com/alvis/presetter/commit/b380a990b235102ce988b59237dd00a138602d71))

## 4.4.1 (2023-10-06)

### ♻️ Chores

- **release:** publish v4.4.1 ([b383245](https://github.com/alvis/presetter/commit/b3832456a2aec9cd2c55240007d490e3b8c00090))

# 4.4.0 (2023-10-03)

### ♻️ Chores

- **release:** publish v4.4.0 ([227ede5](https://github.com/alvis/presetter/commit/227ede5ca13bc496b5cbae1631697fdfee3c5149))

## 4.3.1 (2023-10-03)

### ♻️ Chores

- **release:** publish v4.3.1 ([c73fa5a](https://github.com/alvis/presetter/commit/c73fa5a21570a39c4ecfb942e79ebaab4f7916d0))

# 4.3.0 (2023-09-20)

### ♻️ Chores

- **release:** publish v4.3.0 ([f088932](https://github.com/alvis/presetter/commit/f088932473eaeec728f37a09997d2a1d47931164))

# 4.2.0 (2023-09-13)

### ♻️ Chores

- **release:** publish v4.2.0 ([a0fa974](https://github.com/alvis/presetter/commit/a0fa974b115d7fe00b607486f570813e2d1b29b9))

## 4.1.2 (2023-07-26)

### ♻️ Chores

- **release:** publish v4.1.2 ([d678f42](https://github.com/alvis/presetter/commit/d678f4222630fcbb471ce2d1515e1c41b799db93))

## 4.1.1 (2023-07-14)

### ♻️ Chores

- **release:** publish v4.1.1 ([3e3ae47](https://github.com/alvis/presetter/commit/3e3ae473b5e2ce99edb8f7f4f339ced297ffe1d5))

# 4.1.0 (2023-07-13)

### ♻️ Chores

- **release:** publish v4.1.0 ([4ea80b1](https://github.com/alvis/presetter/commit/4ea80b13ff3d3d2671a0670dc1e5e6f7ded674ff))

## 4.0.1 (2023-06-21)

### ♻️ Chores

- **release:** publish v4.0.1 ([b6c7dcf](https://github.com/alvis/presetter/commit/b6c7dcf6314692a81cd0a858d36596fc68656eaf))

# 4.0.0 (2023-06-19)

### ♻️ Chores

- use pnpm for workspace management (358d0d7)

### ✨ Features

- **types:** separate types from presetter (4ff3626)
- convert the whole project into ESM (381c84f)

### 🐞 Bug Fixes

- **presetter:** add primitive types that allow undefined values (915cf07)
- update outdated packages (bbaf33f)
