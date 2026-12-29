#!/usr/bin/env bash
# prints the auth lines the Publish step adds to `registries`: one per registry a package publishes to that `registries`
# does not list, so a registry-tokens token for a publish target is used without the caller listing that registry,
# which would also hand its token to the install step and every dependency lifecycle script it runs
#
# npmjs lines carry oidc=off: pnpm 11 and 12 do npm trusted publishing themselves, so registry-auth.sh's own OIDC
# attempt there only adds an ID-token fetch and a whoami probe that npmjs rejects; the token stays the fallback for a
# package's first publish, which trusted publishing cannot do
# a github-release preview publishes to no registry, so it prints nothing; a republish never takes npmjs (republish.sh
# refuses it), so npmjs is left out there
#
# runs before the step's auth, so registry.sh reads the same root and user npmrc that the auth seeds its own from
#
# usage: targets.sh, from the workspace root
# input (env):
#   MODE, PREVIEW_TARGET  as the action defaults them
#   REGISTRIES            the registries input, `<origin> [option...]` lines, matched by normalised origin
#   PUBLISH_REGISTRY, REPOSITORY_PRIVATE
#                         see registry.sh
#   GITHUB_ACTION_PATH    where the sibling scripts are
# output: `<registry>` or `<registry> oidc=off` lines, the registry normalised, each once
# requires pnpm, jq and awk
set -euo pipefail

# the sibling scripts may arrive with CRLF endings on Windows, so they load as the action's own scripts do
sibling() {
  local script
  script=$(tr -d '\r' < "$GITHUB_ACTION_PATH/$1")
  bash -c "$script" "$@"
}
lib=$(tr -d '\r' < "$GITHUB_ACTION_PATH/../shared/registry-url.sh")
eval "$lib"

[ "${MODE:-release}:${PREVIEW_TARGET:-github-release}" != preview:github-release ] || exit 0

PKGS=$(sibling packages.sh)
# no package: the mode script reports it
[ -n "$PKGS" ] || exit 0
dirs=()
while IFS= read -r dir; do dirs+=("$dir"); done <<< "$PKGS"
PLAN=$(sibling registry.sh "${dirs[@]}")

listed=$(printf '%s\n' "${REGISTRIES:-}" | tr -d '\r' | awk 'NF { print $1 }' |
  while IFS= read -r origin; do registry_normalize "$origin"; done)

awk '{ print $1 }' <<< "$PLAN" | sort -u | while IFS= read -r registry; do
  if grep -qxF -- "$registry" <<< "$listed"; then continue; fi
  if ! registry_is_npmjs "$registry"; then
    echo "$registry"
  elif [ "${MODE:-release}" != republish ]; then
    echo "$registry oidc=off"
  fi
done
