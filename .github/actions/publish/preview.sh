#!/usr/bin/env bash
# publishes a preview of every public package of the checked-out commit, versioned
# <next stable>[-<phase>]-<commit date, UTC>-<short sha>, e.g. 10.0.0-alpha-2026-11-11-711b49b:
#   github-release  packs tarballs onto a GitHub prerelease, their internal dependencies and peers pointing at the
#                   sibling tarballs; nothing goes to a registry
#   registry        publishes to each package's resolved registry, with public access as a release does, under the
#                   phase's dist-tag (next for none), its internal dependencies and peers pinned to the exact preview
#                   version
#
# tag mode (RELEASE_TAG set) packs a GitHub prerelease a maintainer already published instead: the version is the
# tag's, which must carry a prerelease suffix and a core at or above the root package.json version, the tarballs are
# <package>-<version>.tgz, uploaded to that release (replacing any already there), and its note is rewritten unless
# git-cliff lists no commits for it; the tag must be on the checked-out commit, and only github-release takes one
#
# a new prerelease targets the checked-out commit, which a caller's ref may make other than the event's; pnpm, whose
# pack and publish run the packages' lifecycle scripts, and the changelog script never see the GitHub token
#
# input (env):
#   GH_TOKEN, GITHUB_REPOSITORY, GITHUB_ACTION_PATH, RUNNER_TEMP
#   PHASE, PREVIEW_TARGET
#   RELEASE_TAG         empty, or the v<version> tag of the published GitHub prerelease to pack onto (tag mode)
#   DRY_RUN             true packs or publishes with --dry-run, and creates or uploads no GitHub release
#   PUBLISH_REGISTRY, REGISTRIES, REPOSITORY_PRIVATE
#                       see registry.sh
# requires a root project on a presetter preset with @presetter/preset-essentials' changelog script and its cliff.yaml,
# plus the history and tags (fetch-depth: 0)
set -euo pipefail

# the sibling scripts may arrive with CRLF endings on Windows, so they load as the action's own scripts do
sibling() {
  local script
  script=$(tr -d '\r' < "$GITHUB_ACTION_PATH/$1")
  bash -c "$script" "$@"
}
dry=()
[ "${DRY_RUN:-false}" != true ] || dry=(--dry-run)
# tokenless <command...>: runs it without the GitHub token, for pnpm, which runs the packages' lifecycle scripts and the
# changelog script, whose cliff.yaml needs no GitHub access here
tokenless() { env -u GH_TOKEN -u GITHUB_TOKEN "$@"; }
# changelog <git-cliff args...>: git-cliff with the root cliff.yaml, through the changelog script of
# @presetter/preset-essentials, as presetter's run puts the preset's git-cliff on PATH and the caller declares none;
# --template keeps a package.json script of the same name out, and run prints its progress on stdout, so every call
# writes git-cliff's output to a file with --output
changelog() { tokenless pnpm exec presetter run --template changelog -- "$@"; }

PHASE=${PHASE#none}
SHA=$(git rev-parse --short=7 HEAD)
DATE=$(TZ=UTC git show -s --format=%cd --date=format-local:%Y-%m-%d HEAD)
if [ -n "${RELEASE_TAG:-}" ]; then
  V=${RELEASE_TAG#v}
  case "$V" in
    *-*) ;;
    *) echo "::error::$RELEASE_TAG is a stable version on a prerelease; publish it as a full release for npm"; exit 1 ;;
  esac
  # core against core, so a root of 10.0.0-rc.1 still takes v10.0.0-rc.2
  root=$(jq -r .version package.json)
  root=${root%%-*}
  core=${V%%-*}
  [ "$(printf '%s\n' "$root" "$core" | sort -V | tail -1)" = "$core" ] ||
    { echo "::error::$RELEASE_TAG is a prerelease of $core, below the root package.json version $root"; exit 1; }
  T=$(git rev-parse -q --verify "refs/tags/$RELEASE_TAG^{commit}" || true)
  [ "$T" = "$(git rev-parse HEAD)" ] ||
    { echo "::error::$RELEASE_TAG is ${T:+on $T, }not on the checked-out commit $(git rev-parse HEAD); check out the tag with its history (fetch-depth: 0)"; exit 1; }
  [ "${PREVIEW_TARGET:-github-release}" = github-release ] ||
    { echo "::error::$RELEASE_TAG takes its tarballs to its own GitHub release, not to a registry"; exit 1; }
else
  changelog --bumped-version --output "$RUNNER_TEMP/bumped-version"
  V="$(sed 's/^v//' "$RUNNER_TEMP/bumped-version")${PHASE:+-$PHASE}-$DATE-$SHA"
fi
echo "preview version: $V"

PKGS=$(sibling packages.sh)
[ -n "$PKGS" ] || { echo "::error::no public package to preview"; exit 1; }
NAMES=$(while IFS= read -r dir; do jq -r .name "$dir/package.json"; done <<< "$PKGS")

# set <dir> <version or URL prefix>: the package's version, and its internal dependencies and peers
rewrite() {
  local name field
  (
    cd "$1"
    npm pkg set version="$V"
    for name in $NAMES; do
      for field in dependencies peerDependencies; do
        if jq -e --arg n "$name" ".${field}[\$n]" package.json >/dev/null; then
          npm pkg set "$field.$name=$("$2" "$name")"
        fi
      done
    done
  )
}

if [ "${PREVIEW_TARGET:-github-release}" = registry ]; then
  dirs=()
  while IFS= read -r dir; do dirs+=("$dir"); done <<< "$PKGS"
  # where each package goes, pinned there when pnpm would publish elsewhere; one run, so any package's failure fails
  PLAN=$(sibling registry.sh --pin "${dirs[@]}")
  [ "$(grep -c . <<< "$PLAN")" -eq "${#dirs[@]}" ] ||
    { echo "::error::registry.sh resolved $(grep -c . <<< "$PLAN") of ${#dirs[@]} packages"; exit 1; }
  echo "$PLAN"
  # shellcheck disable=SC2329 # called through rewrite's second argument
  exact() { printf '%s' "$V"; }
  while IFS= read -r dir; do rewrite "$dir" exact; done <<< "$PKGS"

  # provenance is per package, so a mix of registries publishes in two runs; each run names every one of its packages
  # by directory (./<path>, or . for the root), which selects that project alone, so it publishes the listed packages
  # and never a nested package.json pnpm would otherwise find, nor a project of the same name
  root=$(pwd -P)
  with=()
  without=()
  while read -r _ _ provenance dir; do
    if [ "$provenance" = provenance ]; then
      with+=(--filter ".${dir#"$root"}")
    else
      without+=(--filter ".${dir#"$root"}")
    fi
  done <<< "$PLAN"
  TAG=${PHASE:-next}
  [ ${#with[@]} -eq 0 ] || tokenless pnpm publish -r "${with[@]}" --no-git-checks --access public --provenance \
    --tag "$TAG" ${dry[@]+"${dry[@]}"}
  [ ${#without[@]} -eq 0 ] ||
    tokenless pnpm publish -r "${without[@]}" --no-git-checks --access public --tag "$TAG" ${dry[@]+"${dry[@]}"}
  exit 0
fi

URL="https://github.com/$GITHUB_REPOSITORY/releases/download/v$V"
OUT="$RUNNER_TEMP/preview"
mkdir -p "$OUT"

# file name: <package name without @, / as ->[-<phase>]-<commit date>-<short sha>.tgz
asset() { printf '%s%s-%s-%s.tgz' "$(printf '%s' "${1#@}" | tr / -)" "${PHASE:+-$PHASE}" "$DATE" "$SHA"; }
# tag mode: <package name without @, / as ->-<version>.tgz, named after the release the maintainer made
if [ -n "${RELEASE_TAG:-}" ]; then
  asset() { printf '%s-%s.tgz' "$(printf '%s' "${1#@}" | tr / -)" "$V"; }
fi
tarball() { printf '%s/%s' "$URL" "$(asset "$1")"; }

# written before the rewrite below, after which pnpm's pre-run dependency check rejects the URL peers
changelog --unreleased --tag "v$V" --strip all --output "$RUNNER_TEMP/changelog.md"
{
  cat "$RUNNER_TEMP/changelog.md"
  # shellcheck disable=SC2016 # the backticks are Markdown
  printf '\n## Install\n\nInstall the tarballs you need by URL; each one pulls in its sibling tarballs from this release. pnpm also needs `blockExoticSubdeps: false` and the packages they peer on listed directly. See https://presetter.dev/docs/introduction/pre-releases for npm, pnpm and Bun, upgrades and switching back to a stable release.\n\n'
  # shellcheck disable=SC2016 # the backticks are Markdown
  for name in $NAMES; do printf -- '- `%s`: %s/%s\n' "$name" "$URL" "$(asset "$name")"; done
} > "$OUT/notes.md"

# internal dependencies and peers point at the sibling tarballs, so one install line pulls the whole set
while IFS= read -r dir; do
  rewrite "$dir" tarball
  (
    cd "$dir"
    src=$(tokenless pnpm pack --pack-destination "$OUT" | tail -1)
    dst="$OUT/$(asset "$(jq -r .name package.json)")"
    # tag mode's name is the one pnpm packs to, and GNU mv refuses to move a file onto itself
    [ "$src" -ef "$dst" ] || mv "$src" "$dst"
  )
done <<< "$PKGS"

if [ ${#dry[@]} -gt 0 ]; then
  echo "dry-run: would attach to the GitHub prerelease v$V:"
  ls "$OUT"
# tag mode: onto the maintainer's release, replacing the assets of an earlier run, with the note rewritten
elif [ -n "${RELEASE_TAG:-}" ]; then
  gh release upload "$RELEASE_TAG" "$OUT"/*.tgz --clobber
  # once a later stable tag exists, the version's commits belong to it and git-cliff prints none above the install
  # list, so a rerun keeps the note it has rather than losing them
  if awk '/^## Install$/ { exit } /[^[:space:]]/ { found = 1 } END { exit !found }' "$OUT/notes.md"; then
    gh release edit "$RELEASE_TAG" --notes-file "$OUT/notes.md"
  else
    echo "::notice::git-cliff lists no commits for $RELEASE_TAG, as a later stable release holds them; its note is kept"
  fi
# a rerun on the same commit and phase replaces the assets of the existing release
elif gh release view "v$V" >/dev/null 2>&1; then
  gh release upload "v$V" "$OUT"/*.tgz --clobber
else
  gh release create "v$V" "$OUT"/*.tgz --target "$(git rev-parse HEAD)" --prerelease --title "v$V" --notes-file "$OUT/notes.md"
fi
