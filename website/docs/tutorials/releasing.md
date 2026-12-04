---
sidebar_position: 7
title: Releasing with a Release PR
description: Prepare a version and its changelog with release:pr, review them as a pull request, and publish by merging it
---

# Releasing with a Release PR 🚢

A Presetter project releases through a pull request. One command prepares the version bump and the changelog on a `releases/next` branch and opens a **Release PR**. You review it like any other change, and merging it publishes the packages.

```mermaid
flowchart LR
  A["npx presetter run release:pr"] --> B["releases/next:<br/>version + CHANGELOG.md"]
  B --> C["Release PR<br/>chore(release): publish v2.1.0"]
  C --> D["quality checks"]
  D --> E["squash-merge"]
  E --> F["publish workflow:<br/>tag, publish, GitHub release"]
```

Nothing is published until you merge, so the version and the changelog are reviewed first. If the default branch moves on, run `release:pr` again to refresh the same PR.

## Prerequisites

- A root project on a preset that extends [`@presetter/preset-essentials`](../presets/foundation/essentials.md), such as `@presetter/preset-esm`, or on [`@presetter/preset-monorepo`](../presets/quality/monorepo.md) for a workspace. Essentials brings `release:pr`, `release:changelog` and git-cliff, so your project needs no `git-cliff` dependency of its own.
- Commit messages that follow [Conventional Commits](https://www.conventionalcommits.org). git-cliff reads them to pick the next version and to group the changelog, so `feat:` bumps the minor version, `fix:` the patch and a `!` or a `BREAKING CHANGE` footer the major.
- An `origin` remote on GitHub, the [GitHub CLI](https://cli.github.com) signed in with `gh auth login`, and a POSIX shell. On Windows, run it from Git Bash or WSL.
- A publish workflow that runs when a Release PR is merged. The shared one is shown in the next step.

## Step 1: Add the Workflows

Call Presetter's reusable workflows: the quality gate checks every pull request, the Release PR included, and the publish workflow releases a merged Release PR.

```yaml title=".github/workflows/quality.yaml"
name: Quality

on:
  pull_request:
    types: [opened, reopened, synchronize, ready_for_review]
  push:
    branches: [main]

permissions:
  contents: read
  pull-requests: read

jobs:
  quality:
    uses: alvis/presetter/.github/workflows/quality.yaml@v10.0.0
```

```yaml title=".github/workflows/release.yaml"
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
      # npm trusted publishing
      id-token: write
    uses: alvis/presetter/.github/workflows/publish.yaml@v10.0.0
    secrets:
      registry-tokens: https://registry.npmjs.org=${{ secrets.NPM_TOKEN }}
```

The publish workflow runs on every push to `main`, but its release gate skips every commit except a merged Release PR, whose title starts with `chore(release): publish v`. With [npm trusted publishing](https://docs.npmjs.com/trusted-publishers) set up for your packages, the workflow publishes without a token. Register `release.yaml`, the workflow that calls `publish.yaml`, as each package's trusted publisher: npm checks the calling workflow's file name, so registering `publish.yaml` doesn't work. Trusted publishing can't publish a package's first version, though, so add an `NPM_TOKEN` repository secret before the first release. [Continuous Integration](../advanced/continuous-integration.md#publish) covers private registries, monorepos and every other option.

## Step 2: Add the Script Shortcut

`release:pr` is a Presetter script, so `npx presetter run release:pr` runs it as it is. To run it with `npm run` instead, add a delegate to `package.json`:

```json title="package.json"
{
  "scripts": {
    "release:pr": "run release:pr --"
  }
}
```

The trailing `--` passes your arguments on to the script.

## Step 3: Open the Release PR

From a clean working tree at the repository root, on any branch except `releases/next`:

```bash
npx presetter run release:pr                 # the next version git-cliff computes, e.g. v2.1.0
npx presetter run release:pr -- beta.0       # a prerelease of it, e.g. v2.1.0-beta.0
npx presetter run release:pr -- 3.0.0        # exactly v3.0.0
npx presetter run release:pr -- v3.0.0-rc.0  # exactly v3.0.0-rc.0
```

`release:pr`:

1. fetches the default branch and its tags, then resets `releases/next` to the default branch;
2. regenerates the configuration there with `presetter bootstrap`, so the version and changelog follow the current `cliff.yaml`. It stops if that changes a file the default branch tracks or doesn't ignore: commit the regenerated output on the default branch first;
3. computes the version with git-cliff, unless you named one, and stops if that version is already tagged;
4. runs `release:changelog`, which sets the version in `package.json` and writes `CHANGELOG.md`, then your `release:prepare` script if you define one;
5. commits `chore(release): publish v<version>`, force-pushes `releases/next`, and opens the Release PR, or updates the title and description of the one already open;
6. switches back to the branch you started on, even when a step fails.

The PR description says how to publish and carries the version's git-cliff section, which the GitHub release note is built from.

## Step 4: Review the Release PR

Check that the version is the one you expect and that the changelog reads well. The quality workflow runs on it like any other pull request.

If more changes land on the default branch before you merge, run `release:pr` again. It rebuilds `releases/next` from the new default branch and updates the open Release PR, so you never edit the branch by hand.

## Step 5: Merge to Publish

**Squash-merge** the Release PR and keep its title, so the squash commit reads `chore(release): publish v<version> (#<number>)`. The push to `main` starts the publish workflow, which:

1. installs, builds and tests the merged commit;
2. checks that the commit came from a pull request with the same tree, so only what you reviewed is published;
3. tags `v<version>` and publishes every public package: a stable version under `latest`, and a prerelease under the dist-tag its version names, such as `beta`;
4. writes the GitHub release from the changelog, marked as a prerelease for a prerelease version, and deletes `releases/next`.

Each step skips itself when it's already done, so you can rerun a failed run.

## Stamp the Version Elsewhere

When something besides `package.json` must carry the new version, such as a version constant or a pinned reference in your docs, define `release:prepare`. `release:pr` runs it on `releases/next` with the version in `VERSION`, and commits whatever it changes along with the release:

```json title="package.json"
{
  "scripts": {
    "release:prepare": "node scripts/stamp-version.js"
  }
}
```

If the hook fails, the release stops before anything is pushed.

## Monorepos

With `@presetter/preset-monorepo`, `release:pr` moves every tracked package to the one version and writes a changelog for each package that changed since the last stable release. To keep a package, such as an end-to-end test package, out of the release, name it with `--ignore` or `IGNORE_PATHS`:

```bash
npx presetter run release:pr -- --ignore './e2e/*'
npx presetter run release:pr -- rc.1 --ignore '@acme/e2e-*'
IGNORE_PATHS=examples npx presetter run release:pr
```

## Publish from a GitHub Release Instead

To decide at publish time whether a version goes to npm, run the publish workflow in tag mode. Merging the Release PR then lands only the version and changelog. You publish by creating a GitHub release tagged `v<version>` on the merged commit. [Release from a GitHub Release](../advanced/continuous-integration.md#release-from-a-github-release) shows the workflow.

## Troubleshooting

### `presetter bootstrap changed the files above`

The configuration Presetter generates on the default branch is out of date. Run `npx presetter bootstrap` on the default branch, commit the result, then run `release:pr` again.

### `v<version> is already tagged`

That version was already released. Pick another version, or another prerelease number such as `beta.1`.

### `main moved after the Release PR was prepared`

The publish run failed because the default branch changed between `release:pr` and the merge, so the merged tree isn't the one you reviewed. Revert the release commit, run `release:pr` again and merge the new Release PR.

### The first publish fails to authenticate

Trusted publishing can't create a package's first version. Add the `NPM_TOKEN` secret that `registry-tokens` reads, then rerun the job.

## Related Resources

- [Release PR in the essentials README](https://github.com/alvis/presetter/blob/main/presets/essentials/README.md#release-pr): every step `release:pr` takes, and its arguments
- [Continuous Integration](../advanced/continuous-integration.md#release-flow): how the publish workflow releases a merged Release PR
- [Pre-release Builds](../introduction/pre-releases.md): preview builds of unreleased commits
