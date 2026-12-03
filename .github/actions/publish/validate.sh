#!/usr/bin/env bash
# checks the publish action's inputs before anything runs: reports every problem, then fails the step
#
# input (env), each already defaulted by the action when the caller passed '':
#   MODE              release | preview | republish
#   PHASE             none | alpha | beta | rc | next
#   PREVIEW_TARGET    github-release | registry
#   PUBLISH_REGISTRY  empty, or the registry every package is forced to
#   GH_RELEASE, DRY_RUN, CHECKOUT
#                     true | false
#   RELEASE_TAG       empty, or the v<semver> tag of a published GitHub release (tag mode)
#   GITHUB_ACTION_PATH
#                     the action directory, whose ../shared holds registry-url.sh, the shared registry normaliser
set -euo pipefail

errors=0
error() {
  echo "::error::$1"
  errors=$((errors + 1))
}

case "${MODE:-}" in
  release | preview | republish) ;;
  *) error "mode must be release, preview or republish, not '${MODE:-}'" ;;
esac
case "${PHASE:-}" in
  none | alpha | beta | rc | next) ;;
  *) error "phase must be none, alpha, beta, rc or next, not '${PHASE:-}'" ;;
esac
case "${PREVIEW_TARGET:-}" in
  github-release | registry) ;;
  *) error "preview-target must be github-release or registry, not '${PREVIEW_TARGET:-}'" ;;
esac
for input in "github-release=${GH_RELEASE:-}" "dry-run=${DRY_RUN:-}" "checkout=${CHECKOUT:-}"; do
  case "${input#*=}" in
    true | false) ;;
    *) error "${input%%=*} must be true or false, not '${input#*=}'" ;;
  esac
done

# the shared registry normaliser, loaded CRLF-safely (the assignment fails the step if it cannot be read)
lib=$(tr -d '\r' < "$GITHUB_ACTION_PATH/../shared/registry-url.sh")
eval "$lib"

# npmjs never lets a version be reused after an unpublish, so an in-place republish there would lose the package
if [ "${MODE:-}" = republish ] && registry_is_npmjs "${PUBLISH_REGISTRY:-}"; then
  error "republish cannot target registry.npmjs.org, which never lets a version be reused after an unpublish"
fi

# tag mode: a release's tag, never in republish, and only a suffixed version is a preview (a plain one goes to npm);
# refused here, before the checkout, install and build
if [ -n "${RELEASE_TAG:-}" ]; then
  if ! printf '%s\n' "$RELEASE_TAG" | grep -qxE 'v(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)(-[0-9A-Za-z.-]+)?'; then
    # no +build metadata: npm drops it from a published version, so no package.json could match the tag
    error "release-tag must be v<semver> without build metadata, e.g. v10.1.0 or v10.1.0-rc.1, not '$RELEASE_TAG'"
  elif [ "${MODE:-}" = republish ]; then
    error "release-tag publishes a GitHub release in release or preview mode; republish takes none"
  elif [ "${MODE:-}" = preview ]; then
    case "$RELEASE_TAG" in
      *-*) ;;
      *) error "$RELEASE_TAG is a stable version on a prerelease, which only gets tarballs; publish it as a full release for npm, or tag a prerelease version such as $RELEASE_TAG-rc.1" ;;
    esac
    [ "${PREVIEW_TARGET:-}" = github-release ] ||
      error "release-tag attaches the tarballs to its GitHub release, so preview-target must be github-release, not '${PREVIEW_TARGET:-}'"
  fi
fi

[ "$errors" -eq 0 ]
