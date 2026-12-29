#!/usr/bin/env bash
# resolves the registry each given package publishes to, and whether it publishes with provenance
#
# the first source that names a registry wins:
#   1. input         PUBLISH_REGISTRY, forcing one registry for every package
#   2. publishConfig the package's publishConfig.registry
#      scope         `@<scope>:registry=` for the package's scope
#      npmrc         `registry=`
#                    the npmrc lines come from the workspace root's .npmrc, then the user npmrc pnpm reads; a package's
#                    own .npmrc is not read, since pnpm 11 and 12 ignore it inside a workspace. pnpm's built-in default
#                    never counts: `pnpm config get registry` answers https://registry.npmjs.org/ for a repository that
#                    configures nothing, so the files are read directly
#   3. registries    REGISTRIES naming exactly one origin
#   4. default       https://registry.npmjs.org
# NOTE: step 3 misroutes a public package in a repository that lists one private registry in `registries` only for
# installs and configures no publish registry: it resolves to that private registry; such a repository sets
# publish-registry
# NOTE: sources pnpm reads but this script does not, so a registry named only there is not seen: `${VAR}` expansion in
# npmrc values (the value is taken literally), the npm_config_registry and pnpm_config_registry environment
# variables, the global pnpm rc (e.g. ~/.config/pnpm/rc), and `registry:` in pnpm-workspace.yaml; a repository that
# configures its registry that way sets publish-registry
#
# every registry, from any source, is normalised by registry-url.sh: scheme and host lowercased, the default port and
# every trailing / dropped
#
# provenance is on only when the repository is public and the package resolves to https://registry.npmjs.org:
# libnpmpublish refuses it for any other registry, and for a private repository
#
# usage: registry.sh [--pin | --sources] <package directory>..., from the workspace root
#   --pin      when pnpm itself would publish elsewhere (only from sources input and registries), writes the resolved
#              registry into the package's publishConfig.registry, which pnpm 11 and 12 prefer over --registry, a scope
#              line and registry=, so the package lands where the republish guard and provenance looked
#   --sources  instead lists every registry any source names for the package, whether or not it wins, one line each as
#              `<registry> <source> <directory>`, the source one of input, publishConfig, scope:root, scope:user,
#              npmrc:root, npmrc:user and resolved; the republish guard refuses a package when any of them is npmjs
# input (env):
#   PUBLISH_REGISTRY      empty, or the registry to force
#   REGISTRIES            the auth registries, one per line as `<origin> [option...]`
#   REPOSITORY_PRIVATE    false for a public repository; true or empty (unknown) leaves provenance off
#   pnpm_config_npmrc_auth_file, pnpm_config_userconfig, npm_config_userconfig, NPM_CONFIG_USERCONFIG, HOME
#                         the user npmrc, found as pnpm finds it (and as registry-auth.sh seeds its own from it)
#   GITHUB_ACTION_PATH    the action directory, whose ../shared holds registry-url.sh; this script's own directory when
#                         unset
# output: one line per package, `<registry> <source> <provenance|-> <directory>`, the registry normalised
# requires jq and awk
set -euo pipefail

# the shared registry normaliser, loaded CRLF-safely (the assignment fails the script if it cannot be read)
lib=$(tr -d '\r' < "${GITHUB_ACTION_PATH:-$(dirname "$0")}/../shared/registry-url.sh")
eval "$lib"

npmjs=https://registry.npmjs.org
mode=""
case "${1:-}" in
  --pin | --sources)
    mode="${1#--}"
    shift
    ;;
esac
root_npmrc="$PWD/.npmrc"
user_npmrc="${pnpm_config_npmrc_auth_file:-${pnpm_config_userconfig:-${npm_config_userconfig:-${NPM_CONFIG_USERCONFIG:-$HOME/.npmrc}}}}"

# npmrc_value <file> <key>: the key's value in one npmrc, empty when unset; within a file the last line wins, as in ini
npmrc_value() {
  [ -f "$1" ] || return 0
  key="$2" awk '
    BEGIN { key = ENVIRON["key"] }
    {
      sub(/\r$/, "")
      sub(/^[ \t]+/, "")
      if ($0 ~ /^[#;]/) next
      i = index($0, "=")
      if (i == 0) next
      k = substr($0, 1, i - 1)
      v = substr($0, i + 1)
      sub(/[ \t]+$/, "", k)
      sub(/^[ \t]+/, "", v)
      sub(/[ \t]+$/, "", v)
      if (k == key) found = v
    }
    END { if (found != "") print found }' "$1"
}
# npmrc <key>: the key's value from the root npmrc, else the user npmrc
npmrc() {
  local file value
  for file in "$root_npmrc" "$user_npmrc"; do
    value=$(npmrc_value "$file" "$1")
    if [ -n "$value" ]; then
      printf '%s\n' "$value"
      return
    fi
  done
}

# the distinct origins `registries` lists
origins=$(printf '%s\n' "${REGISTRIES:-}" | tr -d '\r' | awk 'NF { print $1 }' |
  while IFS= read -r origin; do registry_normalize "$origin"; done | sort -u)
forced=$(registry_normalize "${PUBLISH_REGISTRY:-}")

for dir in "$@"; do
  name=$(jq -r '.name // ""' "$dir/package.json")
  scope=""
  case "$name" in @*/*) scope="${name%%/*}" ;; esac
  published=$(jq -r '.publishConfig.registry // ""' "$dir/package.json")

  # what pnpm's own config names, which is also where pnpm publishes when nothing is pinned
  configured="$published"
  source=publishConfig
  if [ -z "$configured" ] && [ -n "$scope" ]; then
    configured=$(npmrc "$scope:registry")
    source=scope
  fi
  if [ -z "$configured" ]; then
    configured=$(npmrc registry)
    source=npmrc
  fi
  configured=$(registry_normalize "$configured")

  if [ -n "$forced" ]; then
    registry="$forced"
    source=input
  elif [ -n "$configured" ]; then
    registry="$configured"
  elif [ -n "$origins" ] && [ "$(grep -c . <<< "$origins")" -eq 1 ]; then
    registry="$origins"
    source=registries
  else
    registry="$npmjs"
    source=default
  fi

  if [ "$mode" = sources ]; then
    # emit <registry> <source>: one source's registry, when it names one
    emit() { [ -z "$1" ] || printf '%s %s %s\n' "$(registry_normalize "$1")" "$2" "$dir"; }
    emit "$forced" input
    emit "$published" publishConfig
    if [ -n "$scope" ]; then
      emit "$(npmrc_value "$root_npmrc" "$scope:registry")" scope:root
      emit "$(npmrc_value "$user_npmrc" "$scope:registry")" scope:user
    fi
    emit "$(npmrc_value "$root_npmrc" registry)" npmrc:root
    emit "$(npmrc_value "$user_npmrc" registry)" npmrc:user
    emit "$registry" resolved
    continue
  fi

  if [ "$mode" = pin ] && [ "$registry" != "${configured:-$npmjs}" ]; then
    manifest=$(jq --arg registry "$registry/" '.publishConfig.registry = $registry' "$dir/package.json")
    printf '%s\n' "$manifest" > "$dir/package.json"
    echo "$name: publishConfig.registry pinned to $registry/ ($source)" >&2
  fi

  provenance=-
  [ "${REPOSITORY_PRIVATE:-}" != false ] || [ "$registry" != "$npmjs" ] || provenance=provenance
  printf '%s %s %s %s\n' "$registry" "$source" "$provenance" "$dir"
done
