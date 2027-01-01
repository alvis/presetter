# Changelog

All notable changes to this project will be documented in this file.

# 10.1.0 (2027-01-01)

### 🐞 Bug Fixes

- **essentials:** format the files release:pr stages with lint:prettier (#84) (b4c6801)

# 10.0.0 (2026-12-03)

### 💥 Breaking Changes

- **preset/react:** React overrides and suppressions must use supported @eslint-react rule names. JSX prop sorting, boolean prop naming and other unmapped conventions are dropped. New recommended diagnostics remain enabled. React/Next presets require Node 20.19 or newer, and the React preset requires ESLint 9.36 or newer within major version 9. (#14) (2c2ae0b)
- Node.js 20 is no longer supported. (#16) (595f324)
- **preset/essentials:** ESLint 10 is required. React 5 renames namespaces and removes JSX tracking, duplicate-props, string-ref and destructuring checks; recommended additions can report new diagnostics. (#17) (d83dcd6)
- Use Node.js ^22.13.0 || ^24.0.0 || >=26.0.0. Node 23 and 25 are no longer accepted. (#23) (76b6cab)
- **preset/essentials:** Upgrade Vitest, its coverage and browser packages to version 5, use the updated Storybook dependency ranges, and regenerate configuration with Presetter. Replace removed Vitest APIs in consumer tests. (#22) (436e587)
- **preset:** emitted ESM no longer has __dirname and __filename rewritten. Use import.meta.dirname and import.meta.filename, which every supported Node.js version provides. (#32) (5036b1e)
- **presetter:** `presetter bootstrap --projects` is now `--project` (`-p`) and `--packages` is now `--package` (`-P`); each takes one value per occurrence, so repeat the flag, use commas, or pass project globs as arguments (`presetter bootstrap . packages/*`). Unknown flags and commands, and a bare `presetter`, now fail with a non-zero exit code; put task arguments after `--`. (#38) (1f0eb9a)

### ⚙️ Continuous Integrations

- release through a Release PR and share previews as tarballs (#39) (df765b5)
- measure pull request coverage and fix workflow drift (#75) (de003cc)

### ✨ Features

- **preset-strict:** adopt Unicorn recommended checks (#19) (6b38104)
- **essentials:** provide release:pr with a release:prepare hook (#70) (99cff77)

### 🐞 Bug Fixes

- **preset:** read preset names from package.json natively (#33) (d176dc0)
- **monorepo:** run lint-staged per package from the root pre-commit hook (#40) (41e55bf)
- **presetter:** relay SIGINT, SIGTERM and SIGHUP to the running script (#59) (12e1284)
- **essentials:** keep VERSION out of release:pr's push hooks (#78) (9bb163c)
- **essentials:** regenerate the changelog config and fill the PR body in release:pr (#83) (c47623a)

# 9.1.0 (2026-07-26)

### 🐞 Bug Fixes

- **preset/monorepo:** render changelogs for unchanged packages (bce9de7)

### 📚 Documentation

- restore missing package release history (c14323f)

# 9.0.0 (2026-06-27)

### ♻️ Chores

- migrate all presetter-* to @presetter/* (b4b0b43)
- change default branch to main (938973a)
- update presetter logo (7025962)
- simplify package.json imports and exports (255cf2d)

### ✨ Features

- **preset:** update typescript to v6 (cf186c2)
- **preset/essentials:** release with git-cliff (fdf0ed5)
- **preset/monorepo:** support sub test configs (1b588c0)
- **preset:** update default standard to ES2024 (517a5a1)

### 🐞 Bug Fixes

- **preset/monorepo:** ignore type check on libaries (668a23d)
- **preset/monorepo:** remove coverage thresholds (af8f860)
- **preset/monorepo:** support multi-level vitest (d79b401)
- **preset/monorepo:** remove esm from monorepo (502cac6)
- **preset/monorepo:** prioritize monorepo release script (c26e467)

### 💎 Styles

- clean up stylistic issues on documentations (24834e4)

### 📦 Code Refactoring

- **preset:** relocate typescript templates (1714a5a)

# 8.3.0 (2025-12-22)

### ✨ Features

- **presetter:** attach preset binary paths ([ade7445](https://github.com/alvis/presetter/commit/ade744501b41176bdd91764644b408fb856fb4c9))

### 🐛 Bug Fixes

- correct presetter-preset-essentials dependency ([7d73f5e](https://github.com/alvis/presetter/commit/7d73f5e905c9309dcb4d195654891c1215a764a3))
- **preset-monorepo:** include more test config files ([add7d63](https://github.com/alvis/presetter/commit/add7d637cf7ab7cc1dcbef3c93585202d5eafec2))
- **preset-monorepo:** lint all source & test files ([79970cf](https://github.com/alvis/presetter/commit/79970cf8d01c1be04b6d16fbedd27669b787d012))

### 📦 Code Refactoring

- **preset-monorepo:** simplify project config pattern ([29c2452](https://github.com/alvis/presetter/commit/29c2452858b2a2e9ec31c1ca49b4f15d7eb4c050))

### ♻️ Chores

- add typecheck script to package.json files ([ffddd81](https://github.com/alvis/presetter/commit/ffddd815cfb22d5f0c4d14e961bb0bfe52cda3ef))

# 8.2.0 (2025-11-14)

### ✨ Features

- **preset-essentials:** update vitest to v4 ([39696d2](https://github.com/alvis/presetter/commit/39696d2b4a77596dbed79695d15c477daa12f523))

### ♻️ Chores

- **release:** publish v8.2.0 ([53cc981](https://github.com/alvis/presetter/commit/53cc9815b0bc47282469e77fd15edaf9465d708a))

# 8.1.0 (2025-10-16)

### ♻️ Chores

- **release:** publish v8.1.0 ([6b36568](https://github.com/alvis/presetter/commit/6b36568107b3c20f7627f4af823767aab8df3d69))

## 8.0.12 (2025-09-14)

### 🐛 Bug Fixes

- **preset-monorepo:** add .prettierrc.json for project-level overrides ([adbf8f0](https://github.com/alvis/presetter/commit/adbf8f00024880f78f9fb7ce5f735182000777ce))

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

## 8.0.2 (2025-07-20)

### ✨ Features

- **preset-strict:** warn for node import without engine declaration ([0d6a6f5](https://github.com/alvis/presetter/commit/0d6a6f564afc42d7f626f67b84d5d769f307c01f))

### ♻️ Chores

- **release:** publish v8.0.2 ([b07ed63](https://github.com/alvis/presetter/commit/b07ed6354cd3abb496633d395e1f8f49ed1bbf84))

## 8.0.1 (2025-06-27)

### ♻️ Chores

- **release:** publish v8.0.1 ([e9be80d](https://github.com/alvis/presetter/commit/e9be80d020026abd3b3b86b77c1c2d4b6210ea55))

# 8.0.0 (2025-06-27)

### ✨ Features

- **preset-monorepo:** introduce a monorepo preset ([d2e5607](https://github.com/alvis/presetter/commit/d2e5607902252daf19659fa865d171749074db21))

### ♻️ Chores

- **release:** publish v8.0.0 ([3fb7b25](https://github.com/alvis/presetter/commit/3fb7b25edf5e1c46129b06393b97ae0c024df1dc))
