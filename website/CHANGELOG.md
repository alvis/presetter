# Changelog

All notable changes to this project will be documented in this file.
# 10.0.0 (2026-12-03)


### 💥 Breaking Changes

* **preset/essentials:** Rename consumer import/* rules, settings and ESLint directives to import-x/*. Map import/enforce-node-protocol-usage to unicorn/prefer-node-protocol and remove its always/never option. (#11) (4f3b0ae)
* **preset/react:** React overrides and suppressions must use supported @eslint-react rule names. JSX prop sorting, boolean prop naming and other unmapped conventions are dropped. New recommended diagnostics remain enabled. React/Next presets require Node 20.19 or newer, and the React preset requires ESLint 9.36 or newer within major version 9. (#14) (2c2ae0b)
* Node.js 20 is no longer supported. (#16) (595f324)
* **preset/essentials:** ESLint 10 is required. React 5 renames namespaces and removes JSX tracking, duplicate-props, string-ref and destructuring checks; recommended additions can report new diagnostics. (#17) (d83dcd6)
* Use Node.js ^22.13.0 || ^24.0.0 || >=26.0.0. Node 23 and 25 are no longer accepted. (#23) (76b6cab)
* **preset/essentials:** Upgrade Vitest, its coverage and browser packages to version 5, use the updated Storybook dependency ranges, and regenerate configuration with Presetter. Replace removed Vitest APIs in consumer tests. (#22) (436e587)
* **preset:** emitted ESM no longer has __dirname and __filename rewritten. Use import.meta.dirname and import.meta.filename, which every supported Node.js version provides. (#32) (5036b1e)
* **presetter:** `presetter bootstrap --projects` is now `--project` (`-p`) and `--packages` is now `--package` (`-P`); each takes one value per occurrence, so repeat the flag, use commas, or pass project globs as arguments (`presetter bootstrap . packages/*`). Unknown flags and commands, and a bare `presetter`, now fail with a non-zero exit code; put task arguments after `--`. (#38) (1f0eb9a)
* **presetter:** `run` now fires `pre<task>` and `post<task>` defined by presets and presetter.config.ts, including for tasks nested in `run-s` and `run-p`. Steps that were silently skipped, such as `pretest:unit:*` before `test:coverage` or `pretest:e2e:*` before `test:e2e`, now run. A package.json delegate such as `"pretest": "run pretest"` is redundant; remove it. (#44) (ecdaea6)


### ⚙️ Continuous Integrations

* measure pull request coverage and fix workflow drift (#75) (de003cc)


### ✨ Features

* **preset:** auto-detect vitest setup and global-setup files (#25) (18d2dc1)
* **essentials:** scope setup files to their folders (#50) (d482ae6)
* **essentials:** skip files prettier cannot parse in lint:prettier (#62) (ad0a1ac)
* **essentials:** let release:pr take an explicit version (#79) (f423e84)


### 🐞 Bug Fixes

* **website:** use package subpath imports for typechecking (#21) (1007d54)
* **essentials:** run lint-staged through presetter (#28) (54d954d)
* **essentials:** regenerate the changelog config and fill the PR body in release:pr (#83) (c47623a)


### 📚 Documentation

* explain TypeScript 7 compiler and v6 API aliases (#20) (0226f72)
* swap in mascot demo and add homepage explainer (#24) (f517de4)
* **website:** rebuild the homepage and site footer (#26) (12071cc)
* explain how to install pre-release builds (#46) (d61c0f1)
* document the shared quality workflow (#65) (ec6df67)
* document the shared publish workflow (#71) (30c8b67)


### 🛠 Builds

* replace tsx with jiti (#34) (32607e2)
* **deps:** upgrade dependencies (#36) (39e26cf)
# 9.1.0 (2026-07-26)


### ✨ Features

* **presetter:** bootstrap past failing projects (89b4dc1)
* **presetter:** exclude projects with a ! pattern (a66147e)


### 📚 Documentation

* fix cmd+k key on website (6fe873b)
# 9.0.0 (2026-06-27)


### 🐞 Bug Fixes

* remove build artifacts (c64846f)


### 📚 Documentation

* introduce a documentation site for presetter (223e0db)
# 8.1.0 (2025-10-16)
