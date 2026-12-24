# 🚦 Presetter GitHub Actions

<div align="center">

_Reusable quality and publish workflows for pnpm repositories on GitHub Actions_

•   [What You Can Call](#-what-you-can-call)   •   [Pin a Release](#-pin-a-release)   •   [Quality Gate](#-quality-gate)   •   [Publish](#-publish)   •   [Permissions](#-permissions)   •   [Composite Actions](#-composite-actions)   •

</div>

Presetter ships the CI it runs on, so other repositories can call it instead of copying it. One call runs a full quality gate on a pull request, and another publishes your packages from a Release PR, a GitHub release or a dated preview. Both work for a single package and for a pnpm monorepo, on public npm or on a private registry.

This page is the caller's reference: what you can call, every setting, the permissions each call needs, and examples for the setups repositories actually use. The [continuous integration guide](https://presetter.dev/docs/advanced/continuous-integration) explains the release flow, registry resolution and the conflict gate in depth.

---

## 🧭 What You Can Call

| Reference                                              | Kind              | Use it when                                                                      |
| ------------------------------------------------------ | ----------------- | -------------------------------------------------------------------------------- |
| `alvis/presetter/.github/workflows/quality.yaml@<tag>` | reusable workflow | the quality gate is the whole job                                                |
| `alvis/presetter/.github/workflows/publish.yaml@<tag>` | reusable workflow | publishing is the whole job                                                      |
| `alvis/presetter/.github/actions/quality@<tag>`        | composite action  | you need steps of your own before install or after lint, or the action's outputs |
| `alvis/presetter/.github/actions/publish@<tag>`        | composite action  | you need steps of your own around the publish, such as system packages before it |

Each workflow is a thin wrapper around its action. The quality workflow adds the runner, a timeout, a draft pull request skip and cancellation of superseded runs. The publish workflow adds the runner, a timeout, a release gate and a queue that never cancels a running publish.

Presetter's own [`release.yaml`](.github/workflows/release.yaml) and [`preview.yaml`](.github/workflows/preview.yaml) accept `workflow_call` from any repository as well, with `publish.yaml`'s runner and registry inputs; see [Presetter's Own Workflows](#-presetters-own-workflows).

## 📌 Pin a Release

Reference a workflow or action at a Presetter release tag, `@vX.Y.Z`. They are available from v10.0.0, which the examples below use; replace it with the [latest release](https://github.com/alvis/presetter/releases/latest).

The ref you call is the code you run. A workflow pins no action of its own: it checks out the commit your ref resolved to, sparsely, into a hidden `.presetter` folder beside your checkout, and runs its action from there. So `publish.yaml@v10.0.0` runs the action of `v10.0.0`, and a branch such as `@main`, a commit SHA or a [pre-release or preview build](https://presetter.dev/docs/introduction/pre-releases) tag runs the action of that same commit. Pin a release tag all the same: a branch moves with every merge.

The folder holds only `.github/actions`, with no `package.json`, and git ignores it through `.git/info/exclude`, so pnpm, your tests and a lint of changed files never pick it up. A tool that walks the whole tree by its own ignore files still reaches it: `prettier --check .` reads `.gitignore` and `.prettierignore`, not `.git/info/exclude`, so it checks `.presetter/**` too. If your lint or format runs over `.`, add `.presetter` to `.prettierignore`, and to your ESLint ignores when ESLint lints YAML or Markdown.

The workflows find their own commit through the `job.workflow_repository` and `job.workflow_sha` contexts, which github.com provides and GitHub Enterprise Server does not, so they run on github.com only. The composite actions need neither.

## ✅ Quality Gate

The gate runs, in order: the pull request conflict gate, checkout, pnpm and Node.js setup, registry authentication and `pnpm install`, change-scope detection, a tool cache restore, type check, unit, integration and end-to-end tests, lint with a check that it rewrote nothing, and a tool cache save. When lint rewrites a tracked file, the drift check fails and logs the changed-file summary and up to 500 lines of the patch, so the fix can be applied by hand. On a pull request, tests and lint cover only what changed, and in a stack of pull requests integration and end-to-end tests run only on the tip; every other event runs in full. The workflow checks out before the gate, as its action runs from the checkout, so a pull request that conflicts with its base fails at the checkout, which finds no merge commit, rather than at the gate.

### Quality Inputs

| Input                       | Type    | Default                                 | What it does                                                                                          |
| --------------------------- | ------- | --------------------------------------- | ----------------------------------------------------------------------------------------------------- |
| `runner`                    | string  | `ubuntu-latest`                         | runner label, or a JSON `runs-on` value such as `{"group":"small"}`                                   |
| `timeout-minutes`           | number  | `30`                                    | minutes the job may run                                                                               |
| `node-version`              | string  | `lts`                                   | pnpm runtime selector, such as `lts` or `24`                                                          |
| `registries`                | string  | `''`                                    | registries to authenticate, one per line as `<origin> [oidc-path=<path>] [audience=<aud>] [oidc=off]` |
| `registry-oidc-path`        | string  | `''`                                    | path on each registry that trades a GitHub OIDC token for a token, such as `/-/oidc/token`            |
| `registry-oidc-audience`    | string  | `{origin}`                              | audience of the GitHub OIDC token; `{origin}` and `{host}` are filled in per registry                 |
| `install-args`              | string  | `''`                                    | extra `pnpm install` arguments                                                                        |
| `conflict-gate`             | boolean | `true`                                  | refuse a pull request when it or any layer of its stack conflicts with its base                       |
| `stack-stop-branches`       | string  | `''`                                    | long-lived branches, one per line, where the stack walk stops besides the default branch              |
| `changed-only`              | boolean | `true`                                  | on pull requests, test and lint only what changed                                                     |
| `full-run-paths`            | string  | `pnpm-lock.yaml`, `pnpm-workspace.yaml` | patterns, one per line, whose change forces a full run                                                |
| `cache-paths`               | string  | `''`                                    | incremental tool caches, such as `.eslintcache`, one per line; never saved on `pull_request_target`   |
| `typecheck-script`          | string  | `typecheck`                             | package script for type checking                                                                      |
| `typecheck-args`            | string  | `''`                                    | arguments after `--`                                                                                  |
| `unit-test-script`          | string  | `test`                                  | package script for unit tests                                                                         |
| `unit-test-args`            | string  | `''`                                    | arguments after `--`                                                                                  |
| `integration-test-script`   | string  | `''`                                    | package script for integration tests, such as `test:int`                                              |
| `integration-test-args`     | string  | `''`                                    | arguments after `--`                                                                                  |
| `integration-test-tip-only` | boolean | `true`                                  | in a stack, run integration tests only on its tip; `conflict-gate: false` runs them on every layer    |
| `end-to-end-test-script`    | string  | `''`                                    | package script for end-to-end tests, such as `test:e2e`                                               |
| `end-to-end-test-args`      | string  | `''`                                    | arguments after `--`                                                                                  |
| `end-to-end-test-tip-only`  | boolean | `true`                                  | in a stack, run end-to-end tests only on its tip; `conflict-gate: false` runs them on every layer     |
| `coverage-test-by`          | string  | `unit`                                  | `unit`, `integration` or `end-to-end`: the run that also collects coverage                            |
| `coverage-test-args`        | string  | `--coverage`                            | arguments added to that run                                                                           |
| `lint-test-script`          | string  | `lint`                                  | package script for linting                                                                            |
| `lint-test-args`            | string  | `''`                                    | arguments after `--`                                                                                  |
| `lint-changed-files-args`   | string  | `''`                                    | word placed before the changed paths on the lint run                                                  |
| `fail-on-lint-changes`      | boolean | `true`                                  | fail when lint rewrites tracked files                                                                 |

Workflow inputs reject `null`, so pass `''` to skip a script or the coverage run. `runner`, `node-version` and `registry-oidc-audience` take their defaults for `''`, so a workflow of your own can pass its inputs straight through; on any other input, `''` means none.

| Secret            | Required | What it holds                                                                         |
| ----------------- | -------- | ------------------------------------------------------------------------------------- |
| `registry-tokens` | no       | fallback tokens, one `<key>=<token>` per line, the key an origin or a URL with a path |
| `test-env`        | no       | `KEY=VALUE` lines, masked and exported only to the test runs                          |

A `registry-tokens` key covers every registry under it, compared without case, default port or trailing slash, and the longest matching key wins: with keys for `https://npm.example.com` and `https://npm.example.com/team`, a registry at `https://npm.example.com/team/npm` takes the second token and any other on that host the first.

### Single Package on Pull Requests

With the default scripts, `typecheck`, `test` and `lint`, a project needs only its triggers and the call:

```yaml
# .github/workflows/quality.yaml
name: Quality

on:
  pull_request:
    types: [opened, reopened, synchronize, ready_for_review]
  workflow_dispatch:

permissions:
  contents: read
  # the conflict gate reads pull requests
  pull-requests: read

jobs:
  quality:
    uses: alvis/presetter/.github/workflows/quality.yaml@v10.0.0
```

The workflow skips draft pull requests, so `ready_for_review` runs the gate when a draft is promoted. A manual dispatch runs everything in full.

### pnpm Monorepo on a Private Registry

A workspace that installs from a private registry, keeps unit and integration tests apart, and runs on a self-hosted runner group:

```yaml
# .github/workflows/quality.yaml
name: Quality

on:
  pull_request:
    types: [opened, reopened, synchronize, ready_for_review]
  push:
    branches: [main]
  workflow_dispatch:

permissions:
  contents: read
  pull-requests: read
  # OIDC registry authentication
  id-token: write

jobs:
  quality:
    uses: alvis/presetter/.github/workflows/quality.yaml@v10.0.0
    with:
      # a runner label from a repository variable, with a hosted fallback
      runner: ${{ vars.CI_RUNNER || 'ubuntu-latest' }}
      timeout-minutes: 60
      # the private registry tries OIDC first; a second one takes its token only
      registries: |
        https://npm.example.com oidc-path=/-/oidc/token
        https://npm.vendor.example oidc=off
      install-args: --child-concurrency 4
      # run only the unit project of the root vitest config
      unit-test-args: --project=*:UNIT
      integration-test-script: test:int
      coverage-test-by: ''
      cache-paths: |
        .eslintcache
        */*/.eslintcache
      # a long-lived branch that release pull requests come from
      stack-stop-branches: develop
    secrets:
      registry-tokens: |
        https://npm.example.com=${{ secrets.PRIVATE_NPM_TOKEN }}
        https://npm.vendor.example=${{ secrets.VENDOR_NPM_TOKEN }}
      # only the test runs see these
      test-env: |
        TEST_API_KEY=${{ secrets.TEST_API_KEY }}
```

Run the test and lint scripts from the repository root, as a root vitest config with projects does: lint receives changed paths relative to the root. A repository with no lockfile passes `install-args: --no-frozen-lockfile`.

### Several Node.js Versions

Matrix legs with different `runner` or `node-version` values have their own concurrency groups, so they never cancel each other:

```yaml
jobs:
  quality:
    strategy:
      fail-fast: false
      matrix:
        node: [lts, '24']
    uses: alvis/presetter/.github/workflows/quality.yaml@v10.0.0
    with:
      node-version: ${{ matrix.node }}
```

## 📦 Publish

The publish workflow checks out, sets up pnpm and Node.js, authenticates your registries, installs, runs your `build` and `test` scripts, then publishes every public package in one of three modes:

| Mode        | What it publishes                                                                                                                                                                    |
| ----------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `release`   | the version of a squash-merged Release PR: it tags the commit, publishes and writes the GitHub release; with `release-tag`, a GitHub release you published                           |
| `preview`   | a dated build, `<next>[-<phase>]-<date>-<sha>`, as tarballs on a GitHub prerelease or on each package's registry; with `release-tag`, tarballs on a GitHub pre-release you published |
| `republish` | every public package again under its current version, in place, for registries that keep mutable snapshots; it refuses registry.npmjs.org                                            |

A preview, and tag mode in either mode, take the version and release notes from git-cliff, which the action runs through the `changelog` script of `@presetter/preset-essentials` 10.0.0 or later, with the `cliff.yaml` that preset generates at the root. Your root project therefore needs a Presetter preset that extends essentials, such as `@presetter/preset-esm` or `@presetter/preset-monorepo`, but no `git-cliff` dependency of its own, though a git-cliff it declares takes precedence over the preset's. The action runs the preset's script as your `presetter.config.ts` resolves it, never a `changelog` script in your `package.json`.

The publish action restores no cache, in any mode, not even the pnpm store, so a cache entry another run wrote never reaches a job that holds `id-token: write` or `contents: write`.

### Publish Inputs

| Input                    | Type   | Default          | What it does                                                                                                            |
| ------------------------ | ------ | ---------------- | ----------------------------------------------------------------------------------------------------------------------- |
| `runner`                 | string | `ubuntu-latest`  | runner label, or a JSON `runs-on` value such as `{"group":"small"}`                                                     |
| `timeout-minutes`        | number | `30`             | minutes the job may run                                                                                                 |
| `mode`                   | string | `release`        | `release`, `preview` or `republish`                                                                                     |
| `phase`                  | string | `none`           | `none`, `alpha`, `beta`, `rc` or `next`: the phase and dist-tag of a preview, or the dist-tag of a release or republish |
| `preview-target`         | string | `github-release` | `github-release` for tarballs on a GitHub prerelease, `registry` for each package's registry                            |
| `publish-registry`       | string | `''`             | one registry for every package; empty resolves it per package                                                           |
| `github-release`         | string | `'true'`         | `'false'` skips writing the GitHub release in release mode                                                              |
| `release-tag`            | string | `''`             | the `v*` tag of a GitHub release you published, which switches on tag mode                                              |
| `dry-run`                | string | `'false'`        | `'true'` prints what would happen and publishes with `pnpm publish --dry-run`                                           |
| `checkout`               | string | `'true'`         | check out the repository first, with its full history                                                                   |
| `ref`                    | string | `''`             | ref to check out; empty takes the commit of the triggering event                                                        |
| `node-version`           | string | `lts`            | pnpm runtime selector, such as `lts` or `24`                                                                            |
| `registries`             | string | `''`             | registries to authenticate, one per line as `<origin> [oidc-path=<path>] [audience=<aud>] [oidc=off]`                   |
| `registry-oidc-path`     | string | `''`             | path on each registry that trades a GitHub OIDC token for a token                                                       |
| `registry-oidc-audience` | string | `{origin}`       | audience of the GitHub OIDC token                                                                                       |
| `install-args`           | string | `''`             | extra `pnpm install` arguments                                                                                          |
| `build-script`           | string | `build`          | package script that builds before publishing                                                                            |
| `test-script`            | string | `test`           | package script that tests before publishing                                                                             |

Unlike the quality workflow's booleans, `github-release`, `dry-run` and `checkout` are strings: pass `'true'` or `'false'`, and convert a boolean dispatch input with `${{ inputs.dry-run && 'true' || 'false' }}`. Every input takes its default for `''`, so a workflow of your own can pass its inputs straight through, apart from three where `''` has a meaning of its own: it skips `build-script` and `test-script`, and makes `publish-registry` resolve the registry per package.

| Secret            | Required | What it holds                                                                                                                                         |
| ----------------- | -------- | ----------------------------------------------------------------------------------------------------------------------------------------------------- |
| `registry-tokens` | no       | fallback tokens, one `<key>=<token>` per line, the key an origin or a URL with a path as for quality; install sees them only when `registries` is set |

In release mode, the job runs only when the pushed commit's title starts with `chore(release): publish v`, the squash title of a Release PR, so you can trigger on every push to your default branch and ordinary pushes show the job as skipped. A dry run, an event other than `push`, preview, republish and tag mode are never gated.

### Release PR Flow on npm

`npm run release:pr` from the [essentials preset](presets/essentials/README.md#release-pr) opens a Release PR with the next version and changelog. Squash-merging it publishes every public package to npm, with provenance when the repository is public:

```yaml
# .github/workflows/release.yaml
name: Release

on:
  push:
    branches: [main]

jobs:
  release:
    permissions:
      # push the tag and write the GitHub release
      contents: write
      # find the Release PR the commit was merged from
      pull-requests: read
      # npm trusted publishing and provenance
      id-token: write
    uses: alvis/presetter/.github/workflows/publish.yaml@v10.0.0
    secrets:
      # trusted publishing goes first; the token covers a package's first version
      registry-tokens: https://registry.npmjs.org=${{ secrets.NPM_TOKEN }}
```

The same call publishes a single package or every public package of a monorepo; set `"private": true` on a monorepo root you don't want published. A repository without a `pnpm-workspace.yaml` is one package: only its root publishes, and a nested `package.json`, such as a test fixture's, is never published. Register this file, `release.yaml`, as each package's npm trusted publisher, never `publish.yaml`: npm checks the calling workflow's file name.

### Release from a GitHub Release

To decide at publish time whether a version goes to npm, publish from a GitHub release in **tag mode**. Merging the Release PR then publishes nothing; publishing a GitHub release on a new `v<version>` tag does, and its pre-release checkbox picks the mode:

```yaml
# .github/workflows/release.yaml
name: Release

on:
  release:
    types: [published]

jobs:
  release:
    if: ${{ startsWith(github.event.release.tag_name, 'v') }}
    permissions:
      # upload tarballs, rewrite the release note, prune pre-releases
      contents: write
      id-token: write
    uses: alvis/presetter/.github/workflows/publish.yaml@v10.0.0
    with:
      # a full release goes to npm, a pre-release gets tarballs on itself
      mode: ${{ github.event.release.prerelease && 'preview' || 'release' }}
      release-tag: ${{ github.event.release.tag_name }}
    secrets:
      registry-tokens: https://registry.npmjs.org=${{ secrets.NPM_TOKEN }}
```

Subscribe to `published` only: a `push: tags` trigger would publish twice, and `released` fires when a pre-release is promoted. The guide's [tag mode section](https://presetter.dev/docs/advanced/continuous-integration#release-from-a-github-release) lists what each release and tag combination does.

### GitHub Packages

A scoped package on GitHub Packages installs and publishes with the job's own token:

```yaml
# .github/workflows/release.yaml
name: Release

on:
  push:
    branches: [main]

jobs:
  release:
    permissions:
      contents: write
      pull-requests: read
      # publish to GitHub Packages
      packages: write
    uses: alvis/presetter/.github/workflows/publish.yaml@v10.0.0
    with:
      publish-registry: https://npm.pkg.github.com
      # GitHub Packages takes no OIDC token, so go straight to the token
      registries: |
        https://npm.pkg.github.com oidc=off
    secrets:
      registry-tokens: https://npm.pkg.github.com=${{ secrets.GITHUB_TOKEN }}
```

Name the packages under your scope, such as `@your-scope/your-package`, and grant `packages: write` as above. Provenance applies only to registry.npmjs.org, so packages published elsewhere publish without it. `republish` is not supported on GitHub Packages: it relies on `pnpm unpublish`, which GitHub Packages does not offer for this.

### Private Registry with OIDC

A monorepo on a private registry authenticates by OIDC, with a token as fallback. Set `publish-registry` whenever `registries` lists a registry only so install can reach it, or the public packages would publish there:

```yaml
# .github/workflows/release.yaml
name: Release

on:
  push:
    branches: [main]

jobs:
  release:
    permissions:
      contents: write
      pull-requests: read
      id-token: write
    uses: alvis/presetter/.github/workflows/publish.yaml@v10.0.0
    with:
      runner: ${{ vars.CI_RUNNER || 'ubuntu-latest' }}
      timeout-minutes: 60
      publish-registry: https://npm.example.com
      registries: |
        https://npm.example.com oidc-path=/-/oidc/token
      install-args: --child-concurrency 4
    secrets:
      registry-tokens: https://npm.example.com=${{ secrets.PRIVATE_NPM_TOKEN }}
```

### Dated Previews

A preview publishes the chosen commit as `<next version>[-<phase>]-<commit date>-<short sha>`, such as `10.0.0-alpha-2026-11-11-711b49b`. By default its tarballs go onto a GitHub prerelease, with internal dependencies pointing at the sibling tarballs, and nothing goes to a registry:

```yaml
# .github/workflows/preview.yaml
name: Preview

on:
  workflow_dispatch:
    inputs:
      phase:
        description: phase added to the version
        type: choice
        options: [none, alpha, beta, rc, next]
        default: none
      dry-run:
        description: build, test and pack, but create and upload nothing
        type: boolean
        default: false

jobs:
  preview:
    permissions:
      # create the GitHub prerelease
      contents: write
    uses: alvis/presetter/.github/workflows/publish.yaml@v10.0.0
    with:
      mode: preview
      phase: ${{ inputs.phase }}
      dry-run: ${{ inputs.dry-run && 'true' || 'false' }}
```

A preview needs the [essentials `changelog` script](#-publish) and the full history and tags; a repository with no `v*` tag yet previews from `0.1.0`. With `preview-target: registry`, each package publishes to its registry under the phase's dist-tag, `next` for `none`; grant `contents: read`, plus `id-token: write` for OIDC.

### Dry Run and Republish

A private registry that keeps mutable snapshots can republish a branch in place, on demand. A dry run of any mode installs, builds and tests as a real run does, then prints what it would publish:

```yaml
# .github/workflows/snapshot.yaml
name: Snapshot

on:
  workflow_dispatch:
    inputs:
      branch:
        description: branch to publish; empty takes the dispatched ref
        type: string
        required: false
      dry-run:
        description: print what would be published
        type: boolean
        default: false

jobs:
  snapshot:
    permissions:
      contents: read
      id-token: write
    uses: alvis/presetter/.github/workflows/publish.yaml@v10.0.0
    with:
      mode: republish
      ref: ${{ inputs.branch }}
      dry-run: ${{ inputs.dry-run && 'true' || 'false' }}
      publish-registry: https://npm.example.com
      registries: |
        https://npm.example.com oidc-path=/-/oidc/token
      # the snapshot ships what the branch builds; skip the test run
      test-script: ''
    secrets:
      registry-tokens: https://npm.example.com=${{ secrets.PRIVATE_NPM_TOKEN }}
```

`republish` unpublishes and republishes each package under its current version, under `latest` unless `phase` names a dist-tag. It refuses to run when any package resolves to registry.npmjs.org, which never lets a version be reused.

## 🔐 Permissions

Neither workflow sets `permissions`: a called workflow can only narrow what its caller grants, so grant them on the calling job or workflow.

| Call                                                    | Grant                                                                                          |
| ------------------------------------------------------- | ---------------------------------------------------------------------------------------------- |
| `quality.yaml`                                          | `contents: read`, `pull-requests: read` for the conflict gate, plus `id-token: write` for OIDC |
| `publish.yaml`, `release`                               | `contents: write`, `pull-requests: read`, and `id-token: write` for trusted publishing or OIDC |
| `publish.yaml`, `release` with `release-tag`            | `contents: write`, and `id-token: write` for trusted publishing or OIDC                        |
| `publish.yaml`, `preview` to `github-release`           | `contents: write`                                                                              |
| `publish.yaml`, `preview` to `registry`, or `republish` | `contents: read`, plus `id-token: write` for OIDC                                              |

Add `packages: write` to publish to GitHub Packages. Both workflows set their own concurrency: the quality job cancels superseded runs, and the publish job queues runs on one ref and never cancels one in progress. A workflow-level `concurrency` with `cancel-in-progress: true` in your caller still cancels a whole run, so leave it off for publishing.

## 🧩 Composite Actions

Call an action when the job needs steps of its own. The actions take the same settings as their workflows, with these differences:

| Setting                               | Workflow          | Action                                     |
| ------------------------------------- | ----------------- | ------------------------------------------ |
| `runner`, `timeout-minutes`           | inputs            | your job's `runs-on` and `timeout-minutes` |
| `checkout` (quality)                  | always checks out | input, `'true'` by default                 |
| `registry-tokens`, `test-env`         | secrets           | inputs, passed from secrets                |
| skipping a script                     | `''`              | `''` or `null`                             |
| draft skip, release gate, concurrency | built in          | yours to set on the job                    |

The quality action also has two outputs: `changed-files`, the files lint was scoped to, and `stack-target`, the branch a pull request stack finally merges into. A release job that installs system packages first sets the release gate and concurrency itself:

```yaml
jobs:
  release:
    if: "${{ startsWith(github.event.head_commit.message, 'chore(release): publish v') }}"
    runs-on: ubuntu-latest
    concurrency:
      group: release-${{ github.ref }}
      cancel-in-progress: false
    permissions:
      contents: write
      pull-requests: read
      id-token: write
    steps:
      - name: Code Checkout
        uses: actions/checkout@v7
        with:
          # release mode reads the tags, and authenticates the tag push itself with the job's token
          fetch-depth: 0
          # install and build run dependency scripts, which must not read a stored token
          persist-credentials: false
      - name: Native Build Dependencies
        run: sudo apt-get update && sudo apt-get install -y --no-install-recommends libcairo2-dev
      - name: Publish
        uses: alvis/presetter/.github/actions/publish@v10.0.0
        with:
          checkout: 'false'
          registry-tokens: https://registry.npmjs.org=${{ secrets.NPM_TOKEN }}
```

The [action](.github/actions/publish/action.yaml) and [quality action](.github/actions/quality/action.yaml) files describe every input.

## 🏠 Presetter's Own Workflows

`release.yaml` and `preview.yaml` publish Presetter itself, with the `build` and `test` scripts and tarballs on a GitHub prerelease for a preview. Like the other workflows, they run the action of the ref you call them at, so another repository can call them as its own release and preview, and they take `publish.yaml`'s runner and registry inputs for one that installs from, or publishes to, its own registry. Call `publish.yaml` instead for a Release PR flow, other scripts, or a preview to a registry.

| Workflow       | `workflow_call` inputs                                                                                                                               | Secrets                                       | Job grants                           |
| -------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------- | ------------------------------------ |
| `release.yaml` | `tag`, `runner`, `timeout-minutes`, `publish-registry`, `node-version`, `registries`, `registry-oidc-path`, `registry-oidc-audience`, `install-args` | `NPM_AUTH_TOKEN`, `registry-tokens`, optional | `contents: write`, `id-token: write` |
| `preview.yaml` | `phase` (default `none`), `dry-run` (boolean, default `false`), `runner`, `timeout-minutes`, `node-version`, `registries`, `install-args`            | `registry-tokens`, optional                   | `contents: write`                    |

`tag` defaults to `''`. The other inputs mean what they mean for [`publish.yaml`](#publish-inputs), and each one's empty value keeps the workflow's own settings: `ubuntu-latest`, 360 minutes, the LTS runtime, each package's [resolved registry](https://presetter.dev/docs/advanced/continuous-integration#registry-resolution) and no registry authentication for install. As with `publish.yaml`, set `publish-registry` when `registries` lists a private registry only for installs, or the public packages would publish there. The job grants are what the job requests, so the calling job or workflow must grant at least those, or the call fails to start. A self-hosted `runner` works only for a repository under the same owner as Presetter, as a called workflow from another owner can't reach the caller's self-hosted runners; GitHub-hosted runners, larger runners included, work for any caller.

`release.yaml` resolves the named release, or the release of a `release` event when `tag` is empty, and runs tag mode in your repository: its concurrency group, the release lookup and every `gh` and `git` call act on the calling repository's releases and tags. A pre-release gets tarballs on itself, and a full release goes to each package's registry, npm unless `publish-registry`, the package's own configuration or a single origin in `registries` names another, with provenance on npm only. The job's concurrency group is `release-<tag>`, never cancelling a run in progress; give your own workflow's group another name, as a group of the same name deadlocks with it. Register your own calling workflow as each package's npm trusted publisher, never `release.yaml`, as npm checks the calling workflow's file name.

`NPM_AUTH_TOKEN` is the npm token: `release.yaml` appends it to `registry-tokens` as the `https://registry.npmjs.org` line, so a line of your own for npm in `registry-tokens` overrides it, and an unset `NPM_AUTH_TOKEN` leaves npm to trusted publishing. The job holds `id-token: write`, so every registry in `registries` tries OIDC first and falls back to its token when the registry refuses it; add `oidc=off` to a registry that has no OIDC, and it goes straight to its token.

`preview.yaml` packs a dated preview onto a GitHub prerelease. It holds no `id-token: write`, so a registry in `registries` authenticates by its `registry-tokens` token alone, and it takes no OIDC inputs or `publish-registry`, as nothing goes to a registry.

A monorepo that installs from a private registry and publishes every package there, on a runner from a repository variable:

```yaml
# .github/workflows/release.yaml
name: Release

on:
  release:
    types: [published]

jobs:
  release:
    permissions:
      contents: write
      id-token: write
    uses: alvis/presetter/.github/workflows/release.yaml@v10.0.0
    with:
      runner: ${{ vars.CI_RUNNER || 'ubuntu-latest' }}
      publish-registry: https://npm.example.com
      registries: |
        https://npm.example.com oidc=off
    secrets:
      registry-tokens: https://npm.example.com=${{ secrets.PRIVATE_NPM_TOKEN }}
```

```yaml
# .github/workflows/preview.yaml
name: Preview

on:
  workflow_dispatch:
    inputs:
      phase:
        description: phase added to the version
        type: choice
        options: [none, alpha, beta, rc, next]
        default: none

jobs:
  preview:
    permissions:
      contents: write
    uses: alvis/presetter/.github/workflows/preview.yaml@v10.0.0
    with:
      phase: ${{ inputs.phase }}
      runner: ${{ vars.CI_RUNNER || 'ubuntu-latest' }}
      registries: |
        https://npm.example.com
    secrets:
      registry-tokens: https://npm.example.com=${{ secrets.PRIVATE_NPM_TOKEN }}
```

## 📖 Further Reading

- [Continuous integration guide](https://presetter.dev/docs/advanced/continuous-integration): the release flow, registry resolution and authentication, the conflict gate and changed-only runs
- [Release PR](presets/essentials/README.md#release-pr): what `release:pr` does, step by step
- [Pre-release builds](https://presetter.dev/docs/introduction/pre-releases): installing preview tarballs
- [ARCHITECTURE.md](ARCHITECTURE.md): how the actions and workflows are built
