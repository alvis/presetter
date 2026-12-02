#!/usr/bin/env bash
# picks the pnpm version an action hands pnpm/setup, which fails both when nothing names a version and when its
# `version` input differs from the pin in package.json; run from the project root by each action's Lockfile Detection
# step
#
# input (env):
#   GITHUB_OUTPUT  set by the runner
# output ($GITHUB_OUTPUT):
#   pnpm-version  empty when package.json pins pnpm through `packageManager` (pnpm@…) or `devEngines.packageManager`
#                 (an object, or a list with an entry, named pnpm), so pnpm/setup reads that pin itself; 11 otherwise,
#                 including for a pin of another package manager, which gives pnpm/setup no version
set -euo pipefail

fallback=11
if [ -f package.json ] && jq -e '
  (.packageManager | type == "string" and startswith("pnpm@"))
  or ([.devEngines.packageManager?] | flatten | any(type == "object" and .name == "pnpm"))
' package.json > /dev/null 2>&1; then
  version=""
  echo "pnpm: the version package.json pins"
else
  version="$fallback"
  echo "pnpm: package.json pins none, so $fallback"
fi
echo "pnpm-version=$version" >> "$GITHUB_OUTPUT"
