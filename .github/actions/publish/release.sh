#!/usr/bin/env bash
# publishes the version written by release:pr once its Release PR is squash-merged: checks that the merged tree is the
# reviewed one, tags it, publishes every public package and writes the GitHub release; the caller gates the run on the
# commit title `chore(release): publish v<version>`
#
# tag mode (RELEASE_TAG set) publishes a GitHub release a maintainer already published on a prepared commit instead:
# the tag must be on the checked-out commit and every public package must carry its version; there is no Release PR
# check and no tag push, the release note is rewritten from the changelog unless it lists no commits, a stable version
# prunes every published prerelease up to it, dated preview or not, keeping their tags, and releases/next is deleted
# only while it still carries this version, as it may already hold the next Release PR
#
# NOTE: auth comes from the shared registry-auth.sh the Publish step sources. On npmjs pnpm 11 and 12 try trusted
# publishing (OIDC) first and keep the registry-tokens token for a package's first publish, which trusted publishing
# cannot do. In pnpm 11.6.0 and 12.31.0 a raw network error while fetching the GitHub ID token is not caught as an
# AuthTokenError, so it fails the publish instead of falling back to the token; rerun the job
#
# the checkout keeps no credentials (persist-credentials: false), so every git command that reaches origin carries the
# token in a one-off header that lives only in that command's environment, with the caller's git hooks off, and pnpm,
# whose publish runs the packages' lifecycle scripts, and the changelog script never see the token at all
#
# input (env):
#   GH_TOKEN, GITHUB_REPOSITORY, GITHUB_ACTION_PATH, RUNNER_TEMP
#   GITHUB_SERVER_URL   where origin is; https://github.com when unset
#   RELEASE_TAG         empty, or the v<version> tag of the published GitHub release to publish (tag mode)
#   PHASE               dist-tag of a prerelease version; none derives it from the version
#   GH_RELEASE          false skips the GitHub release
#   DRY_RUN             true prints what would happen and publishes with --dry-run: no tag, release, prune or branch
#                       delete; it runs on any commit, warning where a real run would refuse one that is not a merged
#                       Release PR, and takes the version from the root package.json when the title has none
#   PUBLISH_REGISTRY, REGISTRIES, REPOSITORY_PRIVATE
#                       see registry.sh
# every step skips itself when already done, so a failed run can simply be rerun
set -euo pipefail

# the sibling scripts may arrive with CRLF endings on Windows, so they load as the action's own scripts do
sibling() {
  local script
  script=$(tr -d '\r' < "$GITHUB_ACTION_PATH/$1")
  bash -c "$script" "$@"
}
dry=()
[ "${DRY_RUN:-false}" != true ] || dry=(--dry-run)
# git_remote <git args...>: git, authenticated to origin for this one command; the empty value first clears any header
# a caller's own checkout persisted, so the request never carries two; it runs without the GitHub token in its
# environment, keeping only the one-off header, and with hooks off, since a caller's hooks (husky's core.hooksPath, a
# pre-push that runs the tests) would otherwise run with that header and could fail the push
auth_header="AUTHORIZATION: basic $(printf 'x-access-token:%s' "${GH_TOKEN:-}" | base64 | tr -d '\n')"
[ -z "${GH_TOKEN:-}" ] || echo "::add-mask::${auth_header#AUTHORIZATION: basic }"
auth_key="http.${GITHUB_SERVER_URL:-https://github.com}/.extraheader"
git_remote() {
  env -u GH_TOKEN -u GITHUB_TOKEN GIT_CONFIG_COUNT=3 GIT_CONFIG_KEY_0="$auth_key" GIT_CONFIG_VALUE_0='' \
    GIT_CONFIG_KEY_1="$auth_key" GIT_CONFIG_VALUE_1="$auth_header" \
    GIT_CONFIG_KEY_2=core.hooksPath GIT_CONFIG_VALUE_2=/dev/null git "$@"
}
# tokenless <command...>: runs it without the GitHub token, for pnpm, which runs the packages' lifecycle scripts and the
# changelog script, whose cliff.yaml needs no GitHub access here
tokenless() { env -u GH_TOKEN -u GITHUB_TOKEN "$@"; }
# changelog <git-cliff args...>: git-cliff with the root cliff.yaml, through the changelog script of
# @presetter/preset-essentials, as presetter's run puts the preset's git-cliff on PATH and the caller declares none;
# --template keeps a package.json script of the same name out, and run prints its progress on stdout, so every call
# writes git-cliff's output to a file with --output
changelog() { tokenless pnpm exec presetter run --template changelog -- "$@"; }
# act <command...>: runs it, or on a dry run only says it would
act() { if [ ${#dry[@]} -gt 0 ]; then echo "dry-run: would run: $*"; else "$@"; fi; }
# refuse <message>: fails the step, or on a dry run only warns, so a dry run works on any commit
refuse() {
  if [ ${#dry[@]} -gt 0 ]; then
    echo "::warning::$1 (a real run fails here; the dry run carries on)"
  else
    echo "::error::$1"
    exit 1
  fi
}

# the squash title is the Release PR title plus " (#123)"; a dry run on any other commit takes the root version, and
# tag mode takes the tag's below, whatever the title
S=$(git log -1 --format=%s)
case "$S" in
  'chore(release): publish v'*) V=$(printf '%s\n' "$S" | sed -e 's/^chore(release): publish v//' -e 's/ (#[0-9]*)$//') ;;
  *)
    [ -n "${RELEASE_TAG:-}" ] ||
      refuse "release mode publishes the squash commit of a Release PR, titled 'chore(release): publish v<version>', not '$S'"
    V=$(jq -r .version package.json)
    ;;
esac

if [ -n "${RELEASE_TAG:-}" ]; then
  # tag mode: publishing the release was the approval, and the version check below stops an unprepared commit; publish
  # what was tagged, which the checkout (fetch-depth: 0) holds with the tag GitHub created for the release
  V=${RELEASE_TAG#v}
  T=$(git rev-parse -q --verify "refs/tags/$RELEASE_TAG^{commit}" || true)
  [ "$T" = "$(git rev-parse HEAD)" ] ||
    refuse "$RELEASE_TAG is ${T:+on $T, }not on the checked-out commit $(git rev-parse HEAD); check out the tag with its history (fetch-depth: 0)"
else
  # publish only what was reviewed: the merged tree must equal the Release PR head; the commit is the checked-out one,
  # which a caller's ref may make other than the event's
  H=$(gh api "repos/$GITHUB_REPOSITORY/commits/$(git rev-parse HEAD)/pulls" --jq '.[0].head.sha // empty')
  if [ -z "$H" ]; then
    refuse "v$V was not merged from a pull request; run npm run release:pr"
  else
    git_remote fetch -q origin "$H"
    [ "$(git rev-parse "$H^{tree}")" = "$(git rev-parse 'HEAD^{tree}')" ] ||
      refuse "main moved after the Release PR was prepared; revert this commit, run npm run release:pr and merge again"
  fi
fi

PKGS=$(sibling packages.sh)
[ -n "$PKGS" ] || { echo "::error::no public package to release"; exit 1; }
dirs=()
while IFS= read -r dir; do dirs+=("$dir"); done <<< "$PKGS"
# tag mode: a tag on a commit the Release PR did not prepare would publish the old version under the new tag
if [ -n "${RELEASE_TAG:-}" ]; then
  for dir in "${dirs[@]}"; do
    have=$(jq -r .version "$dir/package.json")
    [ "$have" = "$V" ] ||
      refuse "$(jq -r .name "$dir/package.json") is $have, not $V: merge the Release PR for v$V, then publish the GitHub release on its commit"
  done
fi
# where each package goes, pinned there when pnpm would publish elsewhere; one run, so any package's failure fails here
PLAN=$(sibling registry.sh --pin "${dirs[@]}")
[ "$(grep -c . <<< "$PLAN")" -eq "${#dirs[@]}" ] ||
  { echo "::error::registry.sh resolved $(grep -c . <<< "$PLAN") of ${#dirs[@]} packages"; exit 1; }
echo "$PLAN"

if [ -n "${RELEASE_TAG:-}" ]; then
  : # tag mode: GitHub created the tag with the release
elif git_remote ls-remote --exit-code --tags origin "refs/tags/v$V" >/dev/null; then
  # a rerun finds its own tag; one on another commit means v$V was already released from there
  git_remote fetch -q origin "refs/tags/v$V:refs/tags/v$V"
  T=$(git rev-parse "refs/tags/v$V^{commit}")
  [ "$T" = "$(git rev-parse HEAD)" ] ||
    refuse "v$V is already tagged on $T, not on the checked-out commit $(git rev-parse HEAD); release a new version with npm run release:pr"
else
  act git tag "v$V"
  # --no-verify, with hooks off in git_remote: this is CI pushing its own release tag, not a developer's commit, so a
  # caller's pre-push hook has nothing to check and must not run with the auth header
  act git_remote push --no-verify -q origin "v$V"
fi

# a prerelease goes to its phase's dist-tag (10.0.0-alpha.0 → alpha) so `latest` stays on the last stable
case "$V" in
  *-*) DIST=${V#*-}; DIST=${DIST%%.*}; DIST=${DIST%%-*}; case "$DIST" in '' | [0-9]*) DIST=next ;; esac
    [ "${PHASE:-none}" = none ] || DIST=$PHASE ;;
  *) DIST=latest ;;
esac

# provenance is per package, so a mix of registries publishes in two runs; each run names every one of its packages by
# directory (./<path>, or . for the root), which selects that project alone, so it publishes the listed packages and
# never a nested package.json pnpm would otherwise find, nor a project of the same name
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
[ ${#with[@]} -eq 0 ] ||
  tokenless pnpm publish -r "${with[@]}" --no-git-checks --access public --provenance --tag "$DIST" ${dry[@]+"${dry[@]}"}
[ ${#without[@]} -eq 0 ] ||
  tokenless pnpm publish -r "${without[@]}" --no-git-checks --access public --tag "$DIST" ${dry[@]+"${dry[@]}"}

if [ -n "${RELEASE_TAG:-}" ] && [ "${GH_RELEASE:-true}" = true ]; then
  # tag mode: the maintainer's release keeps its title and prerelease flag, and gets the changelog as its note; the
  # stable-only tag_pattern makes --current print a stable tag's section, but finds no tag for a suffixed one, which
  # takes its commits since the last stable tag as a preview does
  notes="${RUNNER_TEMP:-/tmp}/release-notes.md"
  case "$V" in
    *-*) changelog --unreleased --tag "$RELEASE_TAG" --strip all --output "$notes" ;;
    *) changelog --current --strip all --output "$notes" ;;
  esac
  # once a later stable tag exists, a suffixed version's commits belong to it and git-cliff prints none, so a rerun
  # keeps the note it has rather than blanking it
  if grep -q '[^[:space:]]' "$notes"; then
    act gh release edit "$RELEASE_TAG" --notes-file "$notes"
  else
    echo "::notice::git-cliff lists no commits for $RELEASE_TAG, as a later stable release holds them; its note is kept"
  fi
elif [ "${GH_RELEASE:-true}" = true ]; then
  if [ ${#dry[@]} -gt 0 ]; then
    echo "dry-run: would write the GitHub release v$V from the changelog"
  else
    gh release view "v$V" >/dev/null 2>&1 || pnpm dlx github-release-from-changelog@3.0.0
    case "$V" in *-*) gh release edit "v$V" --prerelease ;; esac
  fi
fi

# a stable release ends the cycle: drop the dated preview builds up to this version, keeping their tags; in tag mode,
# every prerelease up to it, as its hand-made rc and beta releases are superseded too; a draft is never published, so
# it stays for its maintainer
prune='-[0-9]{4}-[0-9]{2}-[0-9]{2}-[0-9a-f]{7,}$'
[ -z "${RELEASE_TAG:-}" ] || prune='^v[0-9]+\.[0-9]+\.[0-9]+-'
if [ "$DIST" = latest ]; then
  gh release list --limit 1000 --json tagName,isPrerelease,isDraft --jq '.[] | select(.isPrerelease and (.isDraft | not)) | .tagName' |
    { grep -E -- "$prune" || true; } |
    while read -r tag; do
      core=${tag#v}
      core=${core%%-*}
      if [ "$(printf '%s\n' "$core" "$V" | sort -V | tail -1)" = "$V" ]; then
        act gh release delete "$tag" --yes
      fi
    done
fi

if [ -n "${RELEASE_TAG:-}" ]; then
  # tag mode: the release may come long after its Release PR merged, when releases/next already holds the next one,
  # which deleting the branch would close; so delete it only while it carries this version, and leave a missing one be
  if git_remote fetch -q origin releases/next 2>/dev/null; then
    next=$(git show FETCH_HEAD:package.json | jq -r .version)
    if [ "$next" = "$V" ]; then
      # --no-verify: CI deleting its own branch, as for the tag push above
      act git_remote push --no-verify -q origin --delete releases/next
    else
      echo "::notice::releases/next carries $next, not $V, so it is kept for its Release PR"
    fi
  fi
elif [ ${#dry[@]} -gt 0 ]; then
  echo "dry-run: would delete the releases/next branch"
else
  # --no-verify: CI deleting its own branch, as for the tag push above
  git_remote push --no-verify -q origin --delete releases/next 2>/dev/null || true
fi
