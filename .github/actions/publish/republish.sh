#!/usr/bin/env bash
# republishes every public package in place under its current version, for registries that keep mutable snapshots
# such as theriety's 0.0.0 packages: for each package, unpublishes <name>@<version> (tolerating one that is not
# published yet), then publishes it again
#
# refuses the whole run, before unpublishing anything, when any source names registry.npmjs.org for any package (the
# forced input, publishConfig.registry, the package's scope line, registry=, or the resolved registry; see
# registry.sh --sources), over https or http alike: npmjs never lets a version be reused after an unpublish, so the
# package would be lost, and a scope line wins over --registry in both pnpm and npm-registry-fetch, so a stray one would
# send the unpublish there. A scoped package's calls also pass `--config.@<scope>:registry=<registry>`, which pnpm 11
# takes over any npmrc scope line; pnpm 12 rejects the bare `--@<scope>:registry=` form as an unknown argument but
# accepts this one. Packages run one after another and a failure does not stop the rest; the step fails at the end
#
# NOTE: auth comes from the shared registry-auth.sh the Publish step sources: on a registry without npm's OIDC
# exchange, pnpm 11's trusted-publishing attempt fails as an AuthTokenError and the registry-tokens token is kept. In
# pnpm 11.6.0 a raw network error while fetching the GitHub ID token is not caught that way and fails the publish;
# rerun the job
#
# input (env):
#   GITHUB_ACTION_PATH
#   PHASE               dist-tag to publish under; none keeps pnpm's default, latest
#   DRY_RUN             true unpublishes nothing and publishes with --dry-run
#   PUBLISH_REGISTRY, REGISTRIES, REPOSITORY_PRIVATE
#                       see registry.sh
set -euo pipefail

# the sibling scripts may arrive with CRLF endings on Windows, so they load as the action's own scripts do
sibling() {
  local script
  script=$(tr -d '\r' < "$GITHUB_ACTION_PATH/$1")
  bash -c "$script" "$@"
}
lib=$(tr -d '\r' < "$GITHUB_ACTION_PATH/../shared/registry-url.sh")
eval "$lib"
args=(--no-git-checks)
[ "${PHASE:-none}" = none ] || args+=(--tag "$PHASE")
dry=""
[ "${DRY_RUN:-false}" != true ] || { dry=1; args+=(--dry-run); }
# tokenless <command...>: runs it without the GitHub token, for pnpm, whose publish runs the packages' lifecycle scripts
tokenless() { env -u GH_TOKEN -u GITHUB_TOKEN "$@"; }

PKGS=$(sibling packages.sh)
[ -n "$PKGS" ] || { echo "::error::no public package to republish"; exit 1; }
dirs=()
while IFS= read -r dir; do dirs+=("$dir"); done <<< "$PKGS"

# every registry any source names, for every package, in one run, so a failure for any package fails the step
SOURCES=$(sibling registry.sh --sources "${dirs[@]}")
[ "$(grep -c ' resolved ' <<< "$SOURCES")" -eq "${#dirs[@]}" ] ||
  { echo "::error::registry.sh resolved $(grep -c ' resolved ' <<< "$SOURCES") of ${#dirs[@]} packages"; exit 1; }
refused=""
while read -r registry source dir; do
  if registry_is_npmjs "$registry"; then
    echo "::error::$(jq -r .name "$dir/package.json") names registry.npmjs.org ($source: $registry), which never lets a version be reused after an unpublish; point that source at the package's own registry, or remove it and set publish-registry"
    refused="$refused $dir"
  fi
done <<< "$SOURCES"
[ -z "$refused" ] || exit 1

# pinned only once the guard passed, so a refused run leaves the manifests alone
PLAN=$(sibling registry.sh --pin "${dirs[@]}")
[ "$(grep -c . <<< "$PLAN")" -eq "${#dirs[@]}" ] ||
  { echo "::error::registry.sh resolved $(grep -c . <<< "$PLAN") of ${#dirs[@]} packages"; exit 1; }
echo "$PLAN"

failed=0
while read -r registry _ _ dir; do
  name=$(jq -r .name "$dir/package.json")
  version=$(jq -r .version "$dir/package.json")
  # a scope line in any npmrc beats --registry, so a scoped package names its scope's registry too
  target=(--registry "$registry")
  case "$name" in @*/*) target+=("--config.${name%%/*}:registry=$registry") ;; esac
  echo "republishing $name@$version to $registry"
  if [ -n "$dry" ]; then
    echo "dry-run: would unpublish $name@$version from $registry"
  elif ! output=$(cd "$dir" && tokenless pnpm unpublish "$name@$version" --force "${target[@]}" 2>&1); then
    case "$output" in
      *E404* | *'404 Not Found'* | *'not found'* | *'Not Found'*) echo "$name@$version is not published yet" ;;
      *)
        printf '%s\n' "$output"
        echo "::error::could not unpublish $name@$version from $registry"
        failed=$((failed + 1))
        continue
        ;;
    esac
  fi
  (cd "$dir" && tokenless pnpm publish "${target[@]}" "${args[@]}") || {
    echo "::error::could not publish $name@$version to $registry"
    failed=$((failed + 1))
  }
done <<< "$PLAN"
[ "$failed" -eq 0 ]
