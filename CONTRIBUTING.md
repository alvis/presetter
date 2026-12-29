# Contributing to Presetter

> Please note that this project is released with a [Contributor Code of Conduct](./CODE_OF_CONDUCT.md).
> By participating in this project you agree to abide by its terms.

- [The Essential](#the-essential)
- [Project Structure](#project-structure)
- [Development](#development)
- [Pull Request Submission](#pull-request-submission)
- [Continuous Integration](#continuous-integration)
- [Useful Commands](#useful-commands)
  - [Getting npm to trust github actions](#getting-npm-to-trust-github-actions)

## The Essential

Presetter relies on typescript and other tools for building and testing too.
Therefore, it's important that you have all the tools installed before making any change to the code.
But setting up the code base is easy, just follow these steps:

1. Clone this repo
2. Run `npm link`

**NOTE**:
By running `npm link`, it makes the presetter CLI available globally,
so you easily run tests and lint your code during development.

---

## Project Structure

This repo is a monorepo. It contains the code for presetter and a simple preset.
Here's a quick guide to the content of the monorepo.

| Package                                                    | Description                                                                    |
| ---------------------------------------------------------- | ------------------------------------------------------------------------------ |
| [presetter](packages/presetter)                            | The core of presetter containing all the logic and the CLI utility             |
| [@presetter/preset-essentials](packages/preset-essentials) | A battery-loaded preset for building presetter, containing typescript and more |
| [@presetter/preset-strict](packages/preset-strict)         | An extension of @presetter/preset-essentials with stricter rules               |
| [@presetter/preset-react](packages/preset-react)           | An opinionated preset for building a React project                             |
| [@presetter/preset-rollup](packages/preset-rollup)         | An advanced preset for setting up rollup for code bundling                     |
| [@presetter/preset-web](packages/preset-web)               | An example pure bundle preset for building a web project                       |

---

## Development

We write code in [test-driven development (TDD)](https://en.wikipedia.org/wiki/test-driven_development) approach.

All tests are hosted under the `spec` folder, with the same structure as the `src` folder so that tests are easy to be located.
In general, each source file should have its own test file.

### Requirement

Since presetter 2.0, we have migrated to npm workspace.
This implies that you would need npm 7.20+ to start development.
If your system doesn't have npm 7.20+, you can achieve it by using [nvm](https://github.com/nvm-sh/nvm) with node 16.6+.

### Code Standard

This project employs code standard rules exported from [@presetter/preset-essentials](presets/essentials/src/eslint/template.ts),
which mostly follow the recommended rules from

- [Eslint](https://eslint.org)
- [TypeScript ESLint](https://typescript-eslint.io).
- [eslint-plugin-import-x](https://github.com/un-ts/eslint-plugin-import-x)
- [Sonar](https://github.com/SonarSource/eslint-plugin-sonarjs)
- [JSDoc](https://www.npmjs.com/package/eslint-plugin-jsdoc)

### Commit

To allow us to release in semantic versioning,
we adopt the [Conventional Commits](https://www.conventionalcommits.org/en/v1.0.0/) standard for commit messages.

A commit message should be structured as follows:

```
<type>(<package>): <subject>
<BLANK LINE>
<body>
```

Example

```
feat(presetter): new awesome feature

BREAKING CHANGE: something will change the behavior
```

List of types:

- feat: A new feature
- fix: A bug fix
- docs: Documentation only changes
- style: Changes that do not affect the meaning of the code (white-space, formatting, missing semi-colons, etc)
- refactor: A code change that neither fixes a bug nor adds a feature
- perf: A code change that improves performance
- test: Adding missing or correcting existing tests
- build: Changes that affect the build system or external dependencies
- ci: Changes to our CI configuration files
- chore: Changes to the build process or auxiliary tools and libraries such as documentation generation
- revert: Reverts a previous commit

---

## Pull Request Submission

This project follows [GitHub's standard forking model](https://guides.github.com/activities/forking/).
Please fork the project in order to submit pull requests.

Obviously, PRs must be mergeable, rebasing first against the latest master.
The number of commits will ideally be limited in number, unless extra commits can better show a progression of features.

**IMPORTANTLY**, make sure the following are achieved:

- commit messages must be worded clearly
- the reason for any PR must be clearly stated by either linking to an issue or giving a full description of what it achieves.
- all commits must follow the conventional commit standard
- a test must shipped with any PR, if possible
- 100% coverage must be maintained

---

## Continuous Integration

Presetter's CI runs on its own quality gate, the composite action in [`.github/actions/quality`](.github/actions/quality/action.yaml).
The test, coverage and style workflows call the local copy, `./.github/actions/quality`, so every push and pull request tests its own commit's copy of the action. Coverage runs on `pull_request` with a read-only token and no secrets, and uploads nothing.

| Workflow                                           | Runs on                                      | What it does                                                                                 |
| -------------------------------------------------- | -------------------------------------------- | -------------------------------------------------------------------------------------------- |
| [`test.yaml`](.github/workflows/test.yaml)         | every push, on Ubuntu, macOS and Windows     | type check, tests and build, without coverage or lint                                        |
| [`coverage.yaml`](.github/workflows/coverage.yaml) | pushes to `main` and pull requests to `main` | unit tests with coverage                                                                     |
| [`style.yaml`](.github/workflows/style.yaml)       | every push                                   | lint, failing if it rewrites a tracked file, then the quality and publish action simulations |

To reproduce them locally from the repository root:

```shell
# test.yaml
$ pnpm run typecheck
$ pnpm run test
$ pnpm run build

# coverage.yaml
$ pnpm run test:coverage

# style.yaml: lint, make sure it left nothing to commit, then run the action simulations
$ pnpm run lint
$ git diff --exit-code
$ bash .github/actions/quality/spec/simulate.sh
$ bash .github/actions/publish/spec/simulate.sh
```

Presetter's own quality CI always runs in full and never runs the conflict gate: its test and style workflows run on `push` only, and its coverage workflow turns both off for pull requests. Both apply to consumers that run the gate on `pull_request`:

- The conflict gate fails the job before install when the pull request, or any layer below it in a pull request stack, conflicts with its base. It reads pull requests through the GitHub API, so those callers grant `pull-requests: read`.
- Unit tests run vitest `--changed` against the merge base with the pull request's base branch (the layer below, for a stacked pull request), and integration tests against the merge base with the stack's final target. Coverage takes the same commit. Lint gets the changed files. A changed lockfile adds every test of the packages it reaches, and lints in full. A `workflow_dispatch` on a branch compares with the default branch.

To mimic a scoped run, pass the commit yourself, e.g. `pnpm run test -- --changed "$(git merge-base HEAD origin/main)"`.
The action's step scripts have a local simulation, with a fake GitHub API, a throwaway pull request stack and a recording `pnpm`.
The publish action has one too, [`.github/actions/publish/spec/simulate.sh`](.github/actions/publish/spec/simulate.sh), which runs its input validation, package list, registry resolver and each mode against throwaway fixtures and stubbed `pnpm`, `gh`, `git` and `curl`, so nothing is published.
`style.yaml` runs both simulations after lint. Run them with shellcheck after changing the action scripts or the registry auth they share:

```shell
$ bash .github/actions/quality/spec/simulate.sh
$ bash .github/actions/publish/spec/simulate.sh
$ shellcheck .github/actions/shared/*.sh .github/actions/quality/*.sh .github/actions/quality/spec/*.sh .github/actions/publish/*.sh .github/actions/publish/spec/*.sh
$ actionlint .github/workflows/quality.yaml .github/workflows/publish.yaml .github/workflows/release.yaml .github/workflows/preview.yaml
```

The repository also ships [`.github/workflows/quality.yaml`](.github/workflows/quality.yaml), a reusable workflow that wraps the action for other repositories and cancels their superseded pull request runs.
Like [`publish.yaml`](.github/workflows/publish.yaml), [`release.yaml`](.github/workflows/release.yaml) and [`preview.yaml`](.github/workflows/preview.yaml), it pins no action: it checks out its own commit into `.presetter` and runs the action from there, so nothing needs rewriting at release time.
actionlint doesn't know the `job.workflow_*` context that checkout reads yet, so [`.github/actionlint.yaml`](.github/actionlint.yaml) lets its two properties through in those four workflows; keep that list in step with them.
When you change an action input, mirror it in the wrapper and in the [continuous integration guide](website/docs/advanced/continuous-integration.md).
[ARCHITECTURE.md](ARCHITECTURE.md#shared-quality-gate) explains the design.

---

## Useful Commands

The following contains some useful commands you would need during development.
**BE AWARE** that some of them are meant to run under individual package folder.

### Running Unit Tests

To reduce computation consumption,
it's recommended to perform unit tests within each package folder by running the following:

#### Run all tests

```shell
# Either under individual package folder or the project root for all packages
$ npm run test
```

#### Run all tests when there is any file changes

```shell
# Run watch only under individual package folder
$ npm run watch
```

#### Watch only some specific test files

```shell
# Run watch only under individual package folder
$ npm run watch -- spec/<file.spec.ts>
```

#### Coverage

Run the coverage script to make sure the coverage is 100% before committing,
then open `coverage/lcov-report/index.html` located in each individual package folder in your browser.

```shell
# Either under individual package folder or the project root for all packages
$ npm run coverage
```

### Building

To transpile typescript to javascript, run the following:

```shell
# Either under individual package folder or the project root for all packages
$ npm run build
```

### Linting

To check the code standard and fix fixable issues automatically, run the following:

```shell
# You can run lint either under individual package folder or the project root for all packages
$ npm run lint
```

### Local CLI Testing

If you want to test out presetter globally, you can build everything and make the CLI available globally by:

```shell
$ npm link
```

### Release

We follow semantic versioning, and all packages in the monorepo are released in lock-step at one version per cycle.
Releases are published from CI only, when a maintainer publishes a GitHub release.

```shell
# open or refresh the Release PR for the next stable version, computed by git-cliff
$ npm run release:pr

# or for a version with a phase, e.g. v10.0.0-rc.1
$ npm run release:pr -- rc.1
```

The script rebuilds the `releases/next` branch as `main` plus one release commit (versions and changelogs), then opens or updates its pull request, whose description carries the release note.
It regenerates the configuration on that branch first and stops if `main` lacks the regenerated output, so commit that on `main` and run it again.
Merging the pull request prepares the release; it publishes nothing.

To publish, create a GitHub release with a new tag `v<version>` on the merged commit, and publish it.
That starts the `Release` workflow, which reads the release's pre-release checkbox and its tag:

| GitHub release | Tag            | Result                                                                                    |
| -------------- | -------------- | ----------------------------------------------------------------------------------------- |
| Full release   | `v10.0.0`      | publishes every package to npm under `latest`                                             |
| Full release   | `v10.0.0-rc.1` | publishes to npm under its phase dist-tag, `rc` here (`next` for a numeric suffix)        |
| Pre-release    | `v10.0.0-rc.1` | attaches every package as a tarball to the release; nothing goes to npm                   |
| Pre-release    | `v10.0.0`      | refused before the build: untick pre-release to publish to npm, or tag a suffixed version |

Each run rewrites the release notes from the changelog and keeps your title, unless git-cliff finds no commits for the version, as for a suffixed version rerun after a later stable release; then its notes are kept.
A full release fails when a public package's version differs from the tag, so tag the merged Release PR commit.
A pre-release needs no Release PR: tag any commit with a suffixed version at or above the current one, and the tarballs, named `<package>-<version>.tgz`, carry that version.
A stable release also deletes every published pre-release up to its version, dated previews included, keeping their tags and any draft.
A full release deletes `releases/next` only while that branch carries its version; once it holds the next Release PR, it is kept with a notice.

If a run fails partway, such as a partial npm publish, rerun the job, or dispatch the workflow for the release (`gh workflow run release.yaml -f tag=v10.0.0`): versions already on npm are skipped and the tarballs are replaced.
Promoting a pre-release by ticking its checkbox off starts no run; publish a new release with a stable tag instead.
Keep immutable releases off in the repository settings: the workflow uploads the tarballs and rewrites the notes after the release is published, which an immutable release refuses.

To share a build without making a release, run the `Preview` workflow from the Actions tab (or `gh workflow run preview.yaml -f phase=next`). Add `-f dry-run=true` to build, test and pack without creating or uploading anything.
It attaches each package as a tarball to a GitHub prerelease versioned `<next version>[-<phase>]-<commit date>-<short sha>`, with internal dependencies pointing at the sibling tarballs.
That prerelease is created with the workflow's own token, so it never starts the `Release` workflow, which also skips dated tags.

### Getting npm to trust github actions

Trusted publishing is configured through npm's GitHub Actions OIDC support.
Run the trust script from the repository root when the package set changes, the release workflow changes, or npm trusted publishing needs to be repaired.

```shell
$ npm run trust
```

The script requires `jq` and `npm` 11.16.0 or newer.
It signs in to npm if needed, opens the system browser for npm's web authentication flow, and then configures every package under `packages/**` and `presets/**` to trust the `alvis/presetter` GitHub repository with the `release.yaml` workflow.
When npm prompts for authentication, press Enter to open the browser and enable the 5-minute 2FA skip window so the bulk update can finish.

The script revokes any existing trusted publisher configuration for each package before creating the GitHub Actions trusted publisher with publish permission.
Because this mutates npm registry settings, only run it from an npm account that has write access to all published packages.

#### Flags

| Flag       | Purpose                                                                                      | Example                               |
| ---------- | -------------------------------------------------------------------------------------------- | ------------------------------------- |
| `--ignore` | Skip matching sub-packages by repo-relative path glob or package-name glob. Can be repeated. | `npm run release -- --ignore ./e2e/*` |

#### Environment variables

| Variable       | Purpose                                                                                                             | Example                                       |
| -------------- | ------------------------------------------------------------------------------------------------------------------- | --------------------------------------------- |
| `VERSION`      | Force a specific version instead of letting `git-cliff` compute the next one from commits.                          | `VERSION=9.1.0 npm run release`               |
| `PRERELEASE`   | Append a prerelease identifier (e.g. `next`, `beta`).                                                               | `PRERELEASE=beta npm run release`             |
| `IGNORE_PATHS` | Comma-delimited list of path prefixes to exclude from lock-step version bumping in environment-driven release jobs. | `IGNORE_PATHS=examples,tools npm run release` |

`--ignore` can match any discovered sub-package by directory or `package.json` path (`./e2e/*`) or by package name (`@acme/e2e-*`). `IGNORE_PATHS` preserves the older path-prefix behavior (`examples` also skips `examples/monorepo/packages/core`). Paths are repo-relative, with no spaces.

**NOTE**:
Upon releasing, automatically a versioning tag is issued and the change logs got updated.
When the commit is pushed to the origin, the automated CI/CD system will then
publish the package to npm automatically without any manual intervention.
