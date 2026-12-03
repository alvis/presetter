#!/usr/bin/env bash
# prints the absolute directory of every project the publish modes publish, one per line: each workspace project that
# is not private, standalone or monorepo
#
# a repository without pnpm-workspace.yaml is listed as its root alone (or nothing, when the root is private): pnpm's
# recursive list there takes in every nested package.json, test fixtures included, so it is never asked; one whose
# pnpm-workspace.yaml lists no packages gets the root alone from pnpm itself; a monorepo whose root is not private
# publishes the root too, which is rarely meant, so it warns
# the modes publish these directories and no others: a recursive pnpm publish names each one in its own --filter
#
# usage: packages.sh, from the repository root
# requires pnpm and jq
set -euo pipefail

if [ -f pnpm-workspace.yaml ]; then
  projects=$(pnpm ls -r --depth -1 --json)
else
  projects=$(pnpm ls --depth -1 --json)
fi
public=$(jq -r '.[] | select(.private != true) | .path' <<< "$projects")

# pnpm reports real paths, so compare against the physical working directory
if [ "$(jq length <<< "$projects")" -gt 1 ] && grep -qxF -- "$(pwd -P)" <<< "$public"; then
  # stderr, so the warning never joins the list on stdout
  echo "::warning::the workspace root $(jq -r '.name // "(unnamed)"' package.json) is not private, so it is published with its packages; set \"private\": true in its package.json unless that is intended" >&2
fi

[ -z "$public" ] || printf '%s\n' "$public"
