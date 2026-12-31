---
sidebar_position: 2
title: Continuous Integration
description: Run type checks, tests and lint, and publish packages, in GitHub Actions with Presetter's shared quality and publish actions or their reusable workflows
---

# Continuous Integration 🚦

Presetter ships shared CI for pnpm repositories on GitHub Actions, so you don't have to copy it between projects: a quality gate, and a [publish action](#publish) that releases, previews or republishes your packages. Both work for public and private, standalone and monorepo projects. One call of the quality gate runs, in order:

1. on pull requests, a conflict gate for the pull request and its stack
2. checkout
3. pnpm and Node.js setup, with the pnpm version from `packageManager` or `devEngines.packageManager` in `package.json`, or pnpm 11 when neither names one
4. private registry authentication and `pnpm install`
5. change-scope detection
6. tool cache restore
7. type check
8. unit, integration and end-to-end tests
9. lint, then a check that lint left no rewritten files
10. tool cache save, only when every step before it passed, and never on `pull_request_target`

The gate comes in two forms:

| Form              | Reference                                              | Use it when                                                                   |
| ----------------- | ------------------------------------------------------ | ----------------------------------------------------------------------------- |
| Reusable workflow | `alvis/presetter/.github/workflows/quality.yaml@<tag>` | the gate is the whole job, with no steps of your own                          |
| Composite action  | `alvis/presetter/.github/actions/quality@<tag>`        | you need your own steps before install or after lint, or the action's outputs |

The workflow is a thin wrapper: a single job that skips draft pull requests, picks the runner, cancels superseded pull request runs, and runs the action of its own commit. Both forms take the same settings, with three differences: `checkout` belongs to the action only, `runner` and `timeout-minutes` to the workflow only, and the workflow takes `registry-tokens` and `test-env` as secrets rather than inputs. The [action](https://github.com/alvis/presetter/blob/main/.github/actions/quality/action.yaml) and the [workflow](https://github.com/alvis/presetter/blob/main/.github/workflows/quality.yaml) describe every input.

## Pin a Release Tag

Reference the gate at a Presetter release tag, `@vX.Y.Z`. The gate is available from v10.0.0, and the examples on this page use `@v10.0.0`; replace it with the [latest release](https://github.com/alvis/presetter/releases/latest).

The ref you call is the code you run. The workflow pins no action of its own: it checks out the commit your ref resolved to, sparsely, into a hidden `.presetter` folder beside your checkout, and runs the action from there, so `quality.yaml@vX.Y.Z` runs the action of `vX.Y.Z`, and a branch, a commit SHA or a [pre-release or preview build](../introduction/pre-releases.md) tag runs the action of that same commit. Pin a release tag all the same, as a branch moves with every merge.

The folder holds only `.github/actions`, with no `package.json`, and git ignores it through `.git/info/exclude`, so pnpm, your tests and a lint of changed files never pick it up. A tool that walks the whole tree by its own ignore files still reaches it: `prettier --check .` reads `.gitignore` and `.prettierignore`, not `.git/info/exclude`, so it checks `.presetter/**` too. If your lint or format runs over `.`, add `.presetter` to `.prettierignore`, and to your ESLint ignores when ESLint lints YAML or Markdown. Because the action runs from the checkout, the workflow checks out before the conflict gate: a pull request that conflicts with its base fails at the checkout, which finds no merge commit, rather than at the gate.

The workflows find their own commit through the `job.workflow_repository` and `job.workflow_sha` contexts, which github.com provides and GitHub Enterprise Server does not, so they run on github.com only. The composite actions need neither.

## Standalone Project

With the defaults, a project needs only the triggers and the call:

```yaml title=".github/workflows/quality.yaml"
name: Quality

on:
  pull_request:
    types:
      - opened
      - reopened
      - synchronize
      - ready_for_review
  push:
    branches:
      - main
  workflow_dispatch:

permissions:
  contents: read
  # the conflict gate reads pull requests
  pull-requests: read

jobs:
  quality:
    uses: alvis/presetter/.github/workflows/quality.yaml@v10.0.0
```

This runs the `typecheck`, `test` and `lint` package scripts, and collects coverage on the `test` run. The workflow skips draft pull requests, so list `ready_for_review` to run when a draft is promoted. A manual `workflow_dispatch` tests what its branch changes, and everything on the default branch. Keep the `push` trigger for the default branch: it runs everything in full, and only its runs save the pnpm store that every other run restores.

## Monorepo

A pnpm workspace uses the same call. Set the scripts and arguments your root `package.json` provides:

```yaml title=".github/workflows/quality.yaml"
name: Quality

on:
  pull_request:
    types:
      - opened
      - reopened
      - synchronize
      - ready_for_review
  workflow_dispatch:

permissions:
  contents: read
  pull-requests: read

jobs:
  quality:
    uses: alvis/presetter/.github/workflows/quality.yaml@v10.0.0
    with:
      install-args: --child-concurrency 4
      # a root script; leave it out if the root has none
      integration-test-script: test:integration
      cache-paths: |
        .eslintcache
        */*/.eslintcache
      # workflow inputs reject null, so a skip is ''
      coverage-test-by: ''
```

Run the test and lint scripts from the repository root, as a root vitest config with [projects](https://vitest.dev/guide/projects) does: lint receives changed paths relative to the root, and vitest's `--changed` resolves the changes from the git repository.

## Use the Action for Your Own Steps

Call the action when the job needs steps around the gate, for example system packages before install, or a custom check after lint. Its outputs are `changed-files`, the files lint was scoped to, and `stack-target`, the branch the pull request's stack finally merges into.

```yaml title=".github/workflows/quality.yaml (job)"
jobs:
  quality:
    if: ${{ !github.event.pull_request.draft }}
    runs-on: ubuntu-latest
    timeout-minutes: 30
    permissions:
      contents: read
      pull-requests: read
    steps:
      - name: Code Checkout
        uses: actions/checkout@v7
        with:
          # changed-only pull requests need the history back to the merge bases
          fetch-depth: 0
          # keep the checkout token away from the scripts the gate runs
          persist-credentials: false
      - name: Native Build Dependencies
        run: sudo apt-get update && sudo apt-get install -y --no-install-recommends libcairo2-dev
      - id: quality
        name: Quality
        uses: alvis/presetter/.github/actions/quality@v10.0.0
        with:
          # the first step already checked out
          checkout: false
          integration-test-script: test:int
          coverage-test-by: null
      - name: Changed Files Report
        env:
          # one path per line; empty on a full run
          CHANGED_FILES: ${{ steps.quality.outputs.changed-files }}
        run: printf '%s\n' "${CHANGED_FILES:-full run}"
```

When you check out yourself and keep `changed-only`, use `fetch-depth: 0`. The action tries to fetch a missing base branch and history, and runs in full when it still finds no merge base. That fetch uses the checkout's credentials: on a private repository checked out with `persist-credentials: false`, it can't authenticate, so a shallow checkout there always runs in full.

## Choose the Runner

The workflow's `runner` input takes a runner label, or a JSON `runs-on` value for runner groups and label sets:

```yaml
with:
  runner: ubuntu-24.04
  # or a runner group: runner: '{"group":"small"}'
  # or a label set:    runner: '["self-hosted","linux"]'
```

`timeout-minutes` defaults to 30. Action callers set `runs-on` and `timeout-minutes` on their own job.

## Skip a Step

Every script input is optional, and an empty value skips its step:

| Caller   | Skip with      | Why                                           |
| -------- | -------------- | --------------------------------------------- |
| Action   | `null` or `''` | an action input set to `null` arrives empty   |
| Workflow | `''`           | reusable-workflow string inputs reject `null` |

On the workflow, `runner`, `node-version` and `registry-oidc-audience` take their defaults for `''`, so a workflow of your own can pass its inputs straight through; on the publish workflow every input does, apart from `build-script` and `test-script`, which `''` skips, and `publish-registry`, which `''` resolves per package.

```yaml title="action"
with:
  typecheck-script: null
  lint-test-script: null
```

```yaml title="workflow"
with:
  typecheck-script: ''
  lint-test-script: ''
```

The type check runs with `pnpm run --if-present`, so a missing `typecheck` script is also skipped. The test and lint scripts are not: if the project has no `test` or `lint` script, skip that step explicitly.

## Conflict Gate

On `pull_request` events, the action first checks that the pull request can merge, before it installs anything. It fails the job, so no test runs, when:

- the pull request conflicts with its base branch;
- the pull request sits in a stack, and any layer below it conflicts with its own base.

The gate reads each pull request's `mergeable` field through the GitHub API with `github.token`, and polls briefly while GitHub is still computing it. To find the stack, it walks down from the pull request's base: while the base isn't a stop branch and an open pull request has that base as its head branch, that pull request is the layer below. The error names the conflicting pull request. The branch where the walk stops is the stack's final target, the `stack-target` output; for a standalone pull request, it is the base itself. The gate also fails when more than one open pull request has the same head branch, as the layer below is then ambiguous, and when the walk loops back to a pull request it has already checked.

The gate needs `pull-requests: read`. Every API error fails the job, as an unread stack is not a checked one, and the error carries the API's own message: a 403 that names a missing permission asks you to grant `pull-requests: read`, while a rate limit asks you to rerun later. If GitHub still hasn't computed `mergeable` after polling, the gate warns and lets the run continue. GitHub itself doesn't start `pull_request` runs for a pull request that conflicts with its base, but the gate also covers stack layers and reruns.

### Long-Lived Branches

The walk always stops at the default branch. In a git-flow repository, also list long-lived branches such as `develop` in `stack-stop-branches`, one per line:

```yaml
with:
  stack-stop-branches: |
    main
    develop
```

Otherwise an open `develop` → `main` release pull request counts as the layer below every feature pull request into `develop`: a conflict in the release pull request refuses them all, and their integration tests scope to `main` instead of `develop`. The release pull request itself also skips its integration and end-to-end tests while any of them is open. With `develop` listed, the walk stops there and `develop` becomes the stack's final target. The action's default is the default branch; the workflow's is `''`, which stops only at the default branch, as workflow inputs reject `null`.

Set `conflict-gate: false` to turn the gate off. The job then reads no pull requests, needs no `pull-requests: read`, scopes integration tests to the pull request's base branch, and runs integration and end-to-end tests on every layer of a stack.

### Slow Tests on the Stack Tip

In a stack, integration and end-to-end tests run once, on the tip, as its merge commit holds the layers below it too. The lower layers skip both and still run type checks, unit tests and lint. To run either suite on every layer, turn its option off:

```yaml
with:
  integration-test-script: test:int
  integration-test-tip-only: false
  end-to-end-test-script: test:e2e
  end-to-end-test-tip-only: false
```

The tip is the pull request that no other open pull request is based on, so a standalone pull request is its own tip. A draft on top counts as the tip. As the workflow skips drafts, neither suite then runs until that draft is ready. The conflict gate reads the stack, so with `conflict-gate: false` every layer runs both suites.

The tip's run covers the layers below it as they were when it started, so some cases need care:

- Closing the pull request on top starts no new run for the one below. Rerun that one's job.
- A push to a lower layer alone starts no run on the tip, and rerunning the tip's job tests its old merge commit. Rebase the layers above onto the push and push them too.
- A `pull_request` trigger limited to `branches: [main]` never starts on a tip based on another layer, while the bottom layer skips. Leave the filter out.
- With `coverage-test-by` set to `integration` or `end-to-end`, the lower layers collect no coverage.

### Slow Tests on Request

To run a suite only when someone asks for it, for example because it reaches a service that bills, name a label:

```yaml
with:
  integration-test-script: test:int
  integration-test-label: test/integration
  end-to-end-test-script: test:e2e
  end-to-end-test-label: test/e2e
```

The suite then runs on a pull request with that label, on any layer of a stack, whatever its `tip-only` option says. It also runs on a manual dispatch whose `integration-test` or `end-to-end-test` input is `true`. Every other run, pushes included, leaves it out. Declare those inputs, and listen for labels, in your workflow:

```yaml
on:
  pull_request:
    types: [opened, reopened, synchronize, ready_for_review, labeled, unlabeled]
  workflow_dispatch:
    inputs:
      integration-test:
        type: boolean
        default: false
      end-to-end-test:
        type: boolean
        default: false
```

Any label change then reruns the whole gate.

## Changed-Only Runs

On `pull_request` events with `changed-only` on (the default), the action finds the merge bases of the checked-out merge commit with the pull request's base branch and with the stack's final target, and scopes each step:

| Step              | Runs on                                                                                                               |
| ----------------- | --------------------------------------------------------------------------------------------------------------------- |
| Type check        | the whole project                                                                                                     |
| Unit tests        | `--changed <merge base with the base branch>`: the pull request's own change, above the layer below it                |
| Integration tests | `--changed <merge base with the stack's final target>`: everything the stack brings to its target                     |
| End-to-end tests  | the whole suite                                                                                                       |
| Lint              | every file changed since the merge base with the base branch, or all after a [dependency change](#dependency-changes) |

Vitest's [`--changed`](https://vitest.dev/guide/cli#changed) runs the specs that the files changed since that commit reach. For a standalone pull request both bases are the same.

A `workflow_dispatch` on a branch is scoped the same way, with the default branch as its base. To run everything from a manual dispatch, pass an input of your own to `changed-only`, such as `changed-only: ${{ !inputs.full }}`. On the default branch or a tag it runs in full, as does every other event, including `push` and `pull_request_target`.

### Dependency Changes

Vitest doesn't relate a changed dependency to the specs that use it. When `pnpm-lock.yaml` or `pnpm-workspace.yaml` changes, the action therefore compares the two lockfiles and also runs every unit and integration test of the packages that the change reaches: those that install a changed package, directly or through another one, and those that link to them. A change that installs nothing different, such as a wider version range, adds none. Lint then runs in full, as a dependency's types can change what it reports.

These tests are a second run of the same script, with the package directories as its arguments and without coverage. Set `passWithNoTests` in your Vitest config, as the essentials preset does, or that run fails when none of the packages has a test of its kind, or fewer test files than a `--shard` in your arguments expects.

Everything runs in full when the change can't be narrowed: the root package's own dependencies or Vitest changed, every package is reached, an install setting changed, or the lockfile records config dependencies or isn't in a format the action knows. A package whose tests use another tool must declare it, or the root must: one that is only hoisted from a different package isn't followed.

### Full Runs

A scoped run also goes full when:

- one of its changed files, deleted and renamed files included, matches a `full-run-paths` pattern (none by default; `*` also crosses `/`);
- no merge base with its base branch is available;
- no changed files remain after deletions.

A match only in a lower layer of the stack, or a missing merge base with the stack's target, runs just the integration tests in full. A full run logs its reason as a notice. Set `lint-changed-files-args` to put a word before the changed paths on the lint run, and `changed-only: false` to always run in full.

## Coverage

Coverage is collected on one test run, chosen by `coverage-test-by`: `unit` (the default), `integration` or `end-to-end`. Pass `''` (or `null` to the action) to collect none. That run gets `coverage-test-args`, `--coverage` by default, after its other arguments.

On a changed-only pull request, a unit or integration coverage run also gets `--coverage.changed=<commit>`, with the same commit as its `--changed`, so coverage reports on the changed files your coverage config includes. A changed file that no selected spec imports counts as uncovered and can fail your thresholds. End-to-end runs are never scoped, so they collect coverage in full.

## Script Requirements

The action calls each script as:

```bash
# tests
pnpm run <script> -- <args> [--changed <commit>] <coverage args>
# lint
pnpm run <script> -- [<lint-changed-files-args> <changed files...>] <args>
```

Your scripts must handle that call:

- **Drop a duplicated leading `--`.** The `--` keeps the arguments apart from the package manager's own flags, but pnpm 11 and 12 also forward it to the script: under both, `pnpm run test -- --changed <commit>` with `"test": "vitest run"` runs `vitest run -- --changed <commit>`. Vitest treats everything after that `--` as non-options, so it ignores `--changed` and the coverage arguments and silently runs the whole suite. Presetter's `run` drops one leading `--`, so a Presetter script such as `"test": "run test --"` reaches vitest as `vitest … --changed <commit>`; other scripts need a runner that does the same.
- **Run vitest.** The changed-only test runs rely on vitest's `--changed` and `--coverage.changed`. A test script for another runner should set `changed-only: false`.
- **Pass when nothing is affected.** A pull request that reaches no spec, such as a docs-only change, leaves vitest's `--changed` with no test to run, which fails unless vitest runs with `--passWithNoTests`, as Presetter's `test` script does.
- **Lint any file type.** Lint receives every changed file, including YAML, JSON and Markdown. Run Prettier with `--ignore-unknown` and ESLint with `--no-warn-ignored`, as Presetter's essentials preset does.
- **Ignore what you don't format.** On a changed-only pull request, lint also receives changed files that a full lint never touches, such as Markdown, YAML, JSON and generated files like `CHANGELOG.md`. List generated and deliberately unformatted files in `.prettierignore`, or a pull request that touches them fails the drift check while the same tree passes on push.
- **Leave lint clean.** With `fail-on-lint-changes` on (the default), the run fails when lint rewrites a tracked file. Its log lists the rewritten files and prints the patch, truncated after 500 lines, so you can apply the fix by hand. Otherwise, run `pnpm run lint` locally and commit the result.
- **Clear lint caches that can hide a rewrite.** A tool cache saved after lint rewrote a file can make a later run skip that file and pass. With an ESLint cache in `cache-paths`, delete the caches whose key starts with `quality-tools-` once when you upgrade from v10.0.0, which also saved them after a failed run, and again when you turn `fail-on-lint-changes` back on, as a run with it off passes and saves its cache. `gh cache list --key quality-tools- --limit 1000` lists them.

## Private Registries

List each private registry in `registries`, one per line. Each registry authenticates by the first method that works:

1. **OIDC.** The action requests a GitHub ID token with the registry as its audience. By default it presents that token directly, once `<registry>/-/whoami` accepts it. If the registry instead trades the ID token for an install token, set `registry-oidc-path`; the action POSTs the ID token there and uses the `token` field of the response.
2. **Token.** The `registry-tokens` line whose key covers that registry. A key is an origin or a URL with a path, compared without case, default port or trailing slash, and covers every registry under it; the longest matching key wins, so a token for `https://npm.example.com/team` beats one for `https://npm.example.com` on a registry under `/team`.
3. **Anonymous.** The install continues with a warning, so pull requests from forks, which receive no secrets, still install public packages.

```yaml
jobs:
  quality:
    permissions:
      contents: read
      pull-requests: read
      id-token: write # OIDC; the token secret is the fallback
    uses: alvis/presetter/.github/workflows/quality.yaml@v10.0.0
    with:
      registries: |
        https://npm.example.com
        https://npm.internal.example.com oidc-path=/-/oidc/token audience=npm:{host}
    secrets:
      registry-tokens: |
        https://npm.example.com=${{ secrets.EXAMPLE_NPM_TOKEN }}
```

A registry line is `<origin> [oidc-path=<path>] [audience=<aud>] [oidc=off]`. The options override `registry-oidc-path` and `registry-oidc-audience` for that registry; `oidc=off` skips OIDC for it and goes straight to its token. In an audience, `{origin}` stands for the registry origin, the default, and `{host}` for its hostname without the port. Action callers pass `registry-tokens` as an input, from secrets.

Tokens are masked in the log and never written to your repository. Authentication and install share one step: the tokens live only in that step's environment, and its temporary npmrc holds a `${…}` reference to them, never their value. The steps after install, including tests and lint, can't read them.

A registry that accepts GitHub ID tokens should check the `repository`, `ref` and `event_name` claims, so only the repositories, branches and events you trust can install.

## Permissions and Concurrency

The workflow sets no `permissions`: a called workflow can only narrow what its caller grants, so it runs with whatever the calling job grants. If you set `permissions`, grant `contents: read`, `pull-requests: read` when the gate runs on `pull_request` (the [conflict gate](#conflict-gate) reads pull requests), plus `id-token: write` for OIDC registry authentication.

The workflow does set `concurrency`, so a newer run of a pull request cancels an older one and you need no concurrency of your own. Its group is `<caller workflow>-quality-<ref>-<runner>-<node-version>`. On any other event the run id takes the place of the ref, so every push to a branch is checked to the end, even when another follows. That differs from a typical caller group such as `${{ github.workflow }}-${{ github.ref }}`, so the two can coexist if your workflow keeps its own; an identical group in caller and workflow would cancel the caller. Calls with different `runner` or `node-version` values, such as the legs of a matrix, don't cancel each other.

The action sets no `concurrency`. Action callers add it to their own job if newer pushes should cancel older runs.

## Secrets for Tests

Pass secrets that tests need through the `test-env` secret (the action input of the same name), one `KEY=VALUE` per line:

```yaml
secrets:
  test-env: |
    TEST_API_KEY=${{ secrets.TEST_API_KEY }}
    # blank lines and comments are ignored
    TEST_REGION=eu-west-1
```

Each value is masked and exported only to the test steps, never to install, type check or lint. A line that isn't a `KEY=VALUE` pair with a valid variable name fails the run without printing the line.

## `pull_request_target`

A `pull_request_target` run executes your base branch's workflow with access to secrets, and the action checks out the base branch, not the pull request's head. Such runs are not `pull_request` events, so they skip the conflict gate and always run in full. They also run in the base branch's cache scope, which later push and release runs restore from, so the action restores the pnpm store and the tool cache there but saves neither. pnpm/setup still saves its lockfile verification record on every run, so a pull request's code could write to that scope through it, or through any cache call of its own. Run a pull request's code on `pull_request`, never on `pull_request_target`, and never in a job that holds secrets or `id-token: write`. To report a fork's results with a secret, upload them as an artifact and report them from a separate `workflow_run` workflow that treats the artifact as data.

## Publish

The publish action checks out the repository, sets up pnpm and Node.js, authenticates your registries, installs, runs your `build` and `test` scripts, and then publishes in one of three modes:

| Mode        | What it publishes                                                                                                                                                                                                                                          |
| ----------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `release`   | the version of a squash-merged Release PR: it tags the commit, publishes every public package and writes the GitHub release; with `release-tag`, a GitHub release you published ([tag mode](#release-from-a-github-release))                               |
| `preview`   | a dated build of the checked-out commit, as tarballs on a GitHub prerelease (`preview-target: github-release`, the default) or on each package's registry (`preview-target: registry`); with `release-tag`, tarballs on a GitHub pre-release you published |
| `republish` | every public package again under its current version, in place, for registries that keep mutable snapshots; it refuses registry.npmjs.org                                                                                                                  |

Like the gate, it comes as a composite action, `alvis/presetter/.github/actions/publish@<tag>`, and a reusable workflow, `alvis/presetter/.github/workflows/publish.yaml@<tag>`, that runs the action as its only step. The workflow adds `runner`, `timeout-minutes`, a release gate and concurrency, and takes `registry-tokens` as a secret. The [action](https://github.com/alvis/presetter/blob/main/.github/actions/publish/action.yaml) and the [workflow](https://github.com/alvis/presetter/blob/main/.github/workflows/publish.yaml) describe every input.

Pin a release tag, as for the [gate](#pin-a-release-tag): the workflow runs the action of the ref you call it at. The examples below use `@v10.0.0`.

A preview, and [tag mode](#release-from-a-github-release) in either mode, take the version and release notes from git-cliff. The action runs it through the `changelog` script of `@presetter/preset-essentials` 10.0.0 or later, with `presetter run --template changelog`, so git-cliff comes from the preset and the `cliff.yaml` the preset generates at the root. Your root project needs a Presetter preset that extends essentials, such as `@presetter/preset-esm` or `@presetter/preset-monorepo`, but no `git-cliff` dependency of its own, though a git-cliff it declares takes precedence over the preset's. A `changelog` script in your `package.json` is not used, while a `changelog` override in your `presetter.config.ts` is.

### Release Flow

A release goes through a pull request, so the version bump and changelog are reviewed before anything is published:

1. `npx presetter run release:pr`, `npx presetter run release:pr -- beta.0` for a prerelease, or `npx presetter run release:pr -- 3.0.0` for an exact version, comes with the [essentials preset](https://github.com/alvis/presetter/blob/main/presets/essentials/README.md#release-pr) and, lock-step, the [monorepo preset](https://github.com/alvis/presetter/blob/main/presets/monorepo/README.md#release-pr). It resets `releases/next` to the default branch, regenerates the configuration there with `presetter bootstrap`, refusing to go on when that changes a file the branch tracks or doesn't ignore, computes the next version with git-cliff unless you name one, runs `release:changelog`, then your `release:prepare` script if you define one, which is the hook for anything else that must carry the new version. It formats the files it stages with `lint:prettier`, so the generated changelog passes the lint check of the Release PR, commits `chore(release): publish v<version>`, force-pushes the branch and opens the Release PR, whose description says how to publish and carries the release note git-cliff writes for the version. To run it as `npm run release:pr`, add a `"release:pr": "run release:pr --"` script to `package.json`.
2. Squash-merge the Release PR. Keep its title: the squash commit is titled `chore(release): publish v<version> (#<number>)`.
3. The push to the default branch runs your publish workflow. Its release gate runs the job only when the pushed commit's title starts with `chore(release): publish v`, so you can trigger on every push to the default branch and ordinary pushes skip the job. The gate doesn't apply to a dry run, to an event other than a push, such as `workflow_dispatch`, or to a push with no head commit message; for those, step 4 refuses a commit that isn't a Release PR.
4. The action installs, builds and tests, then checks that the commit was merged from a pull request whose head has the same tree, so only what was reviewed publishes. If the default branch moved after `release:pr`, the trees differ and the run fails: revert the commit, run `release:pr` again and merge the new Release PR.
5. It tags `v<version>` and pushes the tag, then publishes every public package with `pnpm publish -r --access public`. A stable version goes to the `latest` dist-tag. A prerelease goes to the dist-tag its version names, `beta` for `2.1.0-beta.0` and `next` when the version names none, or to the `phase` input when you set one.
6. It writes the GitHub release from the changelog, marked as a prerelease for a prerelease version; `github-release: 'false'` skips it. A stable release also deletes the dated preview prereleases up to its version, keeping their tags. Last, it deletes `releases/next`.

Each step skips itself when it is already done, such as a tag that exists, so a failed run can simply be rerun.

### Release from a GitHub Release

To decide at publish time whether a version goes to npm, publish from a GitHub release instead of from the merge. Pass the release's tag as `release-tag`, and the action runs in **tag mode**: the Release PR only prepares the version and changelog, plus anything your `release:prepare` stamps, and merging it publishes nothing. Then publish a GitHub release with a new `v<version>` tag, and choose the mode from its pre-release checkbox:

```yaml title=".github/workflows/release.yaml"
name: Release

on:
  release:
    types: [published]

jobs:
  release:
    if: ${{ startsWith(github.event.release.tag_name, 'v') }}
    permissions:
      # upload tarballs, rewrite the release note, prune pre-releases and delete releases/next
      contents: write
      # npmjs trusted publishing
      id-token: write
    uses: alvis/presetter/.github/workflows/publish.yaml@v10.0.0
    with:
      # a pre-release gets tarballs, a full release goes to npm
      mode: ${{ github.event.release.prerelease && 'preview' || 'release' }}
      release-tag: ${{ github.event.release.tag_name }}
    secrets:
      registry-tokens: https://registry.npmjs.org=${{ secrets.NPM_TOKEN }}
```

Subscribe to `published` only. A release published with a new tag also fires `push` for the tag, so a `push: tags` trigger would publish twice, and `released` fires when you promote a pre-release, which would publish its suffixed version as a full release. The `release` event checks out the tagged commit, so leave `ref` empty; the action fails when `release-tag` isn't on the checked-out commit.

| GitHub release | Tag           | Tag mode                                                                                                                          |
| -------------- | ------------- | --------------------------------------------------------------------------------------------------------------------------------- |
| Full release   | `v2.1.0`      | `release`: publishes every public package under `latest`, then deletes every published pre-release up to 2.1.0, keeping the tags  |
| Full release   | `v2.1.0-rc.1` | `release`: publishes under the dist-tag its version names, `rc` here and `next` when it names none, or under the `phase` input    |
| Pre-release    | `v2.1.0-rc.1` | `preview`: uploads every public package as `<package>-<version>.tgz` to the release, with `--clobber`; nothing goes to a registry |
| Pre-release    | `v2.1.0`      | refused before checkout and build                                                                                                 |

In release mode, every public package's `package.json` must carry the tag's version, so tag the merged Release PR commit; there is no Release PR check and no tag push. A pre-release needs no Release PR: its version must be at or above the root `package.json` version, and the tarballs are packed at it, with internal dependencies and peers pointing at the sibling tarballs. Both rewrite the release notes from git-cliff with `gh release edit --notes-file`, keeping your title; when git-cliff finds no commits for the version, as for a suffixed version rerun after a later stable release, the notes are kept. Release mode deletes `releases/next` only while that branch carries the tag's version, so a Release PR already opened for the next version stays open. `preview-target` must stay `github-release`, and `republish` takes no `release-tag`.

To rerun a failed publish, rerun the job: versions already on npm are skipped, and the tarballs and notes are replaced. Presetter's own [`release.yaml`](https://github.com/alvis/presetter/blob/main/.github/workflows/release.yaml) also takes a `workflow_dispatch`, and a `workflow_call` from any repository, with a `tag` input, resolved with `gh release view`, which refuses a draft or a missing release; a repository that calls it registers its own calling workflow as each package's trusted publisher. It also takes `publish.yaml`'s `runner`, `timeout-minutes`, `publish-registry`, `node-version`, `registries`, `registry-oidc-path`, `registry-oidc-audience` and `install-args`, plus a `registry-tokens` secret beside `NPM_AUTH_TOKEN`, so a repository on a private registry can call it as it is; each one's empty value keeps `ubuntu-latest`, the per-package registry resolution below and the other settings Presetter runs with, so set `publish-registry` when `registries` lists a registry only for installs, and the caller grants the job's `contents: write` and `id-token: write`. [`preview.yaml`](https://github.com/alvis/presetter/blob/main/.github/workflows/preview.yaml) takes the same runner and install inputs; see [Presetter's own workflows](https://github.com/alvis/presetter/blob/main/ACTIONS.md#-presetters-own-workflows). `release.yaml`'s runs of one tag never cancel one in progress, though GitHub still drops an older pending run when a third arrives, so dispatch a rerun for a dropped one.

Keep immutable releases off in the repository settings: tag mode uploads the tarballs and rewrites the notes after the release is published, which an immutable release refuses. A dated preview, created by a `preview` run with no `release-tag`, is made with `github.token`, which starts no workflow, so it never reaches this one.

### Which Packages Publish

Every package that isn't `"private": true` publishes. A repository without a `pnpm-workspace.yaml` is standalone and publishes its root package alone, so a nested `package.json`, such as a test fixture's, is never published; a monorepo publishes each public package `pnpm ls -r` lists. Every mode names each package by its directory, in a `--filter` of its own. A monorepo whose root isn't private publishes the root too, which is rarely meant, so the action warns: set `"private": true` in the root `package.json` unless you want it published.

### Registry Resolution

Each package publishes to the first registry these sources name:

1. the `publish-registry` input, which forces one registry for every package;
2. the package's `publishConfig.registry`, then the `@<scope>:registry=` line for its scope, then `registry=`, each npmrc line read from the repository root's `.npmrc`, then the user npmrc;
3. the only origin in `registries`, when it lists exactly one;
4. `https://registry.npmjs.org`.

Step 3 can misroute: a repository that lists one private registry in `registries` only so that install can reach it, and configures no publish registry, would publish its public packages to that private registry. Set `publish-registry` in that case.

The action doesn't read every source pnpm reads. It misses a registry named through `${VAR}` expansion in an npmrc value (it takes the value literally), in the `npm_config_registry` or `pnpm_config_registry` environment variables, in the global pnpm rc, or under `registry:` in `pnpm-workspace.yaml`. If you configure the registry in one of those places, set `publish-registry`.

When the resolved registry is one pnpm wouldn't pick on its own, from `publish-registry` or `registries`, the action writes it into the package's `publishConfig.registry`, which pnpm prefers over every other source, so the package lands where the action resolved it. The edit is made in place and never committed, so steps after the action in the same job see the edited `package.json`; with `checkout: 'false'`, that is your own checkout. A preview edits each `package.json` as well, for its version and internal dependencies.

### Registry Authentication

Authentication works as for the [gate's private registries](#private-registries): each registry in `registries` tries OIDC first, then its `registry-tokens` line, then continues anonymously with a warning, and `oidc=off` on a line goes straight to the token. One thing differs: publish targets authenticate too. The publish step authenticates `registries` plus every registry a package publishes to, so a publish-only registry needs only its `registry-tokens` line. Leave it out of `registries`, which is what install authenticates.

On npmjs, pnpm does trusted publishing (OIDC) itself, so the action adds registry.npmjs.org with `oidc=off`, and its token stays the fallback. Trusted publishing can't publish a package's first version, so keep an npmjs token in `registry-tokens`; with the secret unset, publishing is left to trusted publishing alone.

Each step sees only the tokens it needs:

| Step           | Registry tokens it sees                                                     |
| -------------- | --------------------------------------------------------------------------- |
| Install        | none when `registries` is empty; otherwise the whole `registry-tokens` list |
| Build and test | none                                                                        |
| Publish        | the whole `registry-tokens` list                                            |

Before pnpm runs, the step unsets the raw `registry-tokens` list, so pnpm and its lifecycle scripts inherit each token only as a masked `REGISTRY_TOKEN_<n>` variable, referenced from a per-step npmrc. That hides the list from their environment, not from a script that reads its parent process's environment, so treat every token in `registry-tokens` as reachable by the install step's dependency scripts whenever `registries` is set. A repository whose install needs no private registry, such as a public npm package, leaves `registries` empty, and its npmjs token then reaches only the publish step.

The repository token is reachable too. The action's own checkout keeps its credentials, because release mode pushes the tag and deletes `releases/next`, so install, build, test and publish scripts, and every step after the action, can use the repository token the job grants. The publish step also gets it as `GH_TOKEN` and `GITHUB_TOKEN`, and your packages' publish lifecycle scripts run there.

Provenance is automatic: a package publishes with `--provenance` when the repository is public and the package resolves to registry.npmjs.org, and without it otherwise, as npm refuses provenance for other registries and private repositories.

### Single npm Package

A public package on npmjs needs only the trigger, the permissions and its fallback token:

```yaml title=".github/workflows/release.yaml"
name: Release

on:
  push:
    branches:
      - main

jobs:
  release:
    permissions:
      # push the tag and write the GitHub release
      contents: write
      # find the Release PR the commit was merged from
      pull-requests: read
      # npmjs trusted publishing
      id-token: write
    uses: alvis/presetter/.github/workflows/publish.yaml@v10.0.0
    secrets:
      # trusted publishing goes first; the token covers a package's first version
      registry-tokens: https://registry.npmjs.org=${{ secrets.NPM_TOKEN }}
```

`release` is the default mode, and the release gate skips every push that isn't a Release PR. The same call publishes a monorepo's public packages.

On npmjs, register this file, `release.yaml`, as each package's trusted publisher, never `publish.yaml`: npm checks the calling workflow's file name.

### Private Registry Monorepo

A monorepo on a private registry authenticates by OIDC, with a token as fallback:

```yaml title=".github/workflows/snapshot.yaml"
name: Snapshot

on:
  push:
    branches:
      - main

jobs:
  publish:
    permissions:
      contents: read
      id-token: write
    uses: alvis/presetter/.github/workflows/publish.yaml@v10.0.0
    with:
      # every push replaces the snapshot; leave it out for versioned Release PRs
      mode: republish
      publish-registry: https://npm.example.com
      registries: |
        https://npm.example.com oidc-path=/-/oidc/token
      install-args: --child-concurrency 4
      # workflow inputs reject null, so a skip is ''
      test-script: ''
    secrets:
      registry-tokens: |
        https://npm.example.com=${{ secrets.EXAMPLE_NPM_TOKEN }}
```

`republish` unpublishes `<name>@<version>` and publishes it again, for each package in turn, tolerating a version that isn't published yet. A failing package doesn't stop the rest, and the step fails at the end. `phase` sets the dist-tag, `latest` by default. It refuses the run before unpublishing anything when any source names registry.npmjs.org for any package, the user npmrc included, as npmjs never lets a version be reused after an unpublish. It is not supported on GitHub Packages either, which doesn't offer `pnpm unpublish` for this. For versioned releases instead, leave `mode` at `release` and grant `contents: write` and `pull-requests: read` as well.

### Publish from Your Own Job

Call the action when the job needs steps of its own, such as system packages before install. The release gate and concurrency belong to the workflow, so set them on your job; without the gate, every ordinary push fails, as release mode refuses a commit that isn't a Release PR:

```yaml title=".github/workflows/release.yaml (job)"
jobs:
  release:
    if: "${{ startsWith(github.event.head_commit.message, 'chore(release): publish v') }}"
    runs-on: ubuntu-latest
    timeout-minutes: 30
    # never cancel a release in progress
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
          # release mode reads the tags and compares trees, and authenticates its tag push itself
          fetch-depth: 0
          # install and build run dependency scripts, which must not read a stored token
          persist-credentials: false
      - name: Native Build Dependencies
        run: sudo apt-get update && sudo apt-get install -y --no-install-recommends libcairo2-dev
      - name: Publish
        uses: alvis/presetter/.github/actions/publish@v10.0.0
        with:
          # the first step already checked out
          checkout: false
          registry-tokens: https://registry.npmjs.org=${{ secrets.NPM_TOKEN }}
```

The action takes `registry-tokens` as an input, from secrets. An action input set to `null` or `''` skips a script; the workflow takes only `''`.

### Preview Builds

A preview publishes the checked-out commit as `<next version>[-<phase>]-<commit date>-<short sha>`, such as `10.0.0-alpha-2026-11-11-711b49b`. It needs the [essentials `changelog` script](#publish) and the full history and tags, which the action's checkout fetches; with `checkout: 'false'`, check out with `fetch-depth: 0` yourself. A repository with no `v*` tag yet previews from `0.1.0`. Dispatch it by hand with a phase:

```yaml title=".github/workflows/preview.yaml"
name: Preview

on:
  workflow_dispatch:
    inputs:
      phase:
        description: phase added to the version
        type: choice
        options:
          - none
          - alpha
          - beta
          - rc
          - next
        default: none

jobs:
  preview:
    permissions:
      # create the GitHub prerelease
      contents: write
    uses: alvis/presetter/.github/workflows/publish.yaml@v10.0.0
    with:
      mode: preview
      phase: ${{ inputs.phase }}
```

By default, the tarballs go onto a GitHub prerelease tagged `v<version>`, with internal dependencies and peers pointing at the sibling tarballs, and nothing goes to a registry. A rerun on the same commit and phase replaces the tarballs. [Pre-release Builds](../introduction/pre-releases.md) shows how to install them. With `preview-target: registry`, each package publishes to its resolved registry under the phase's dist-tag, `next` for `none`, with internal dependencies and peers pinned to the exact preview version; grant `contents: read`, plus `id-token: write` for OIDC.

### Publish Permissions and Concurrency

Neither the workflow nor the action sets `permissions`, so grant them on the calling job:

| Mode                                    | Grant                                                                                          |
| --------------------------------------- | ---------------------------------------------------------------------------------------------- |
| `release`                               | `contents: write`, `pull-requests: read`, and `id-token: write` for trusted publishing or OIDC |
| `release` with `release-tag`            | `contents: write`, and `id-token: write` for trusted publishing or OIDC                        |
| `preview` to `github-release`           | `contents: write`                                                                              |
| `preview` to `registry`, or `republish` | `contents: read`, plus `id-token: write` for OIDC                                              |

Add `packages: write` to publish to GitHub Packages, whose token goes in `registry-tokens` as `https://npm.pkg.github.com=${{ secrets.GITHUB_TOKEN }}`. npm trusted publishing checks the file name of the calling workflow, so register your own workflow file, never `publish.yaml`.

The workflow queues runs: its job's concurrency group is `<caller workflow>-publish-<ref>` with `cancel-in-progress: false`, so a run waits for the one before it on the same ref and a running publish is never cancelled, as a cancelled publish can leave a tag without its packages. GitHub keeps only the newest pending run in a group, so a third run replaces the one still waiting. Different caller workflows, such as your release and preview workflows, have their own groups. A workflow-level `concurrency` with `cancel-in-progress: true` in your caller still cancels the whole run, so leave it off for publishing. The action sets no `concurrency`; action callers add their own, as in the example above.

### Dry Run

`dry-run: 'true'` installs, builds and tests as a real run does, and every mode that publishes to a registry still resolves the registries and makes the `publishConfig.registry` edit. Then it prints what it would do instead of doing it:

| Mode                          | Dry run                                                                                                                                                                                                                                                                                                   |
| ----------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `release`                     | runs on any commit: the release gate lets it through, a commit that isn't a merged Release PR only warns, and the version comes from the root `package.json` when the title has none. It publishes with `pnpm publish --dry-run`, and creates no tag, GitHub release, preview deletion or branch deletion |
| `preview` to `github-release` | packs the tarballs and lists them, without creating or uploading to a GitHub prerelease                                                                                                                                                                                                                   |
| `preview` to `registry`       | publishes with `pnpm publish --dry-run`                                                                                                                                                                                                                                                                   |
| `republish`                   | unpublishes nothing and publishes with `pnpm publish --dry-run`; the registry.npmjs.org refusal still applies                                                                                                                                                                                             |

In tag mode, a release dry run publishes with `pnpm publish --dry-run` and prints the note rewrite and the pruning, and a version or tag mismatch only warns; a pre-release dry run packs and lists the tarballs without uploading them or rewriting the notes.

## Related Resources

- [Essentials preset](../presets/foundation/essentials.md): the scripts the gate calls by default
- [Monorepo Setup](../tutorials/monorepo-setup.md): workspace layout and root scripts
- [Pre-release Builds](../introduction/pre-releases.md): pre-release and preview tags, and installing preview tarballs
- [Releasing with a Release PR](../tutorials/releasing.md): a walkthrough from the workflows to the first published version
- [Release PR](https://github.com/alvis/presetter/blob/main/presets/essentials/README.md#release-pr): what `release:pr` does, step by step
