# Changelog

All notable changes to this project will be documented in this file.
# 10.0.0 (2026-12-03)


### 💥 Breaking Changes

* Node.js 20 is no longer supported. (#16) (595f324)
* Use Node.js ^22.13.0 || ^24.0.0 || >=26.0.0. Node 23 and 25 are no longer accepted. (#23) (76b6cab)
* **preset:** emitted ESM no longer has __dirname and __filename rewritten. Use import.meta.dirname and import.meta.filename, which every supported Node.js version provides. (#32) (5036b1e)


### ⚙️ Continuous Integrations

* measure pull request coverage and fix workflow drift (#75) (de003cc)


### ✨ Features

* **preset-strict:** adopt Unicorn recommended checks (#19) (6b38104)


### 🐞 Bug Fixes

* **preset:** read preset names from package.json natively (#33) (d176dc0)
# 9.0.0 (2026-06-27)


### ♻️ Chores

* change default branch to main (938973a)
* update presetter logo (7025962)
* simplify package.json imports and exports (255cf2d)


### ✨ Features

* **preset/node:** add a node js preset (af776ab)
* **preset:** update typescript to v6 (cf186c2)
* **preset:** update default standard to ES2024 (517a5a1)


### 🐞 Bug Fixes

* **preset/node:** add the missing variables (a5cab27)
