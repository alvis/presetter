#!/usr/bin/env bash
# simulates the publish action locally, with no runner, no network and no real publish:
# the input validation, the package list against real pnpm on throwaway standalone and monorepo fixtures, the registry
# resolver against throwaway npmrc files, and each mode run as the Publish step runs it, against stubbed pnpm, gh, git
# (only its writes and remote reads) and curl that record every call
#
# usage: bash .github/actions/publish/spec/simulate.sh
# output: one line per case, then a summary; exits 1 when any case fails
# requires a real pnpm on PATH (the list cases read what pnpm itself lists), jq and git, and the repository's installed
# dependencies (pnpm install), as the tagless preview case runs the real git-cliff with the essentials cliff.yaml
set -euo pipefail

action="$(cd "$(dirname "$0")/.." && pwd)"
shared="$(cd "$action/../shared" && pwd)"
repository="$(cd "$action/../../.." && pwd)"
sandbox="$(mktemp -d "${TMPDIR:-/tmp}/publish-simulate.XXXXXX")"
sandbox="$(cd "$sandbox" && pwd -P)"
trap 'rm -rf "$sandbox"' EXIT
mkdir -p "$sandbox/bin" "$sandbox/home" "$sandbox/runner-temp"
passed=0
failed=0

pass() {
  passed=$((passed + 1))
  echo "ok   $1"
}
fail() {
  failed=$((failed + 1))
  echo "FAIL $1"
  printf '     %s\n' "${@:2}"
}
# expect <case> <actual> <expected>
expect() { if [ "$2" = "$3" ]; then pass "$1"; else fail "$1" "expected: $3" "actual:   $2"; fi; }
# logged / unlogged <case> <text>: the last run logged, or never logged, the text
logged() { if grep -qF -- "$2" "$log"; then pass "$1"; else fail "$1" "missing: $2" "$(cat "$log")"; fi; }
unlogged() { if grep -qF -- "$2" "$log"; then fail "$1" "unexpected: $2" "$(cat "$log")"; else pass "$1"; fi; }
# called / uncalled <case> <line>: the last run made, or never made, the call (a whole line of $calls)
called() { if grep -qxF -- "$2" "$calls"; then pass "$1"; else fail "$1" "missing: $2" "$(cat "$calls" "$log")"; fi; }
uncalled() { if grep -qF -- "$2" "$calls"; then fail "$1" "unexpected: $2" "$(cat "$calls")"; else pass "$1"; fi; }

real_git="$(command -v git)"
real_pnpm="$(command -v pnpm)"
pnpm_version="$(cd "$repository" && pnpm --version)"
log="$sandbox/log"
calls="$sandbox/calls"
export CALLS="$calls" REAL_GIT="$real_git" REAL_PNPM="$real_pnpm"

# --- stubs --------------------------------------------------------------------------------------------------------

# pnpm records each call as `<directory relative to the fixture root>: pnpm <args>`; `ls` answers $PNPM_LS, or asks the
# real pnpm when it is empty; `exec presetter` takes only `run --template changelog -- <git-cliff args>`, prints run's
# progress on stdout as presetter does, and writes to the file of --output a fixed next version or notes (none with
# CLIFF_EMPTY set), or with CLIFF_REAL set hands the arguments to that git-cliff with $CLIFF_CONFIG; `pack` writes
# an empty tarball, `unpublish` answers $UNPUBLISH_OUTPUT and exits $UNPUBLISH_STATUS; with PNPM_ENV set it also records
# the npmrc names and token variables it inherits, the raw REGISTRY_TOKENS list included; every call that is not `ls`
# also appends `<command> <GH_TOKEN> <GITHUB_TOKEN>`, each `set` or `unset`, to $CALLS.token
cat > "$sandbox/bin/pnpm" << 'EOF'
#!/usr/bin/env bash
where="${PWD#"$FIXTURE"}"
echo "${where:-.}: pnpm $*" | sed 's|^/||' >> "$CALLS"
if [ -n "${PNPM_ENV:-}" ]; then
  env | grep -E '^(npm_config_userconfig|REGISTRY_TOKENS|REGISTRY_TOKEN_[0-9]+)=' | sort > "$PNPM_ENV"
  if [ -f "${npm_config_userconfig:-}" ]; then cp "$npm_config_userconfig" "$PNPM_ENV.npmrc"; fi
fi
case "$1" in
  ls) ;;
  *)
    gh=unset github=unset
    [ -z "${GH_TOKEN+x}" ] || gh=set
    [ -z "${GITHUB_TOKEN+x}" ] || github=set
    echo "$1 $gh $github" >> "$CALLS.token" ;;
esac
case "$1 ${2:-}" in
  'ls '*) if [ -n "${PNPM_LS:-}" ]; then cat "$PNPM_LS"; else exec "$REAL_PNPM" "$@"; fi ;;
  'exec presetter')
    [ "${*:2:5}" = 'presetter run --template changelog --' ] ||
      { echo "pnpm $*: not the changelog script" >&2; exit 1; }
    shift 6
    echo '❯ Running changelog...'
    [ -z "${CLIFF_REAL:-}" ] || exec "$CLIFF_REAL" --config "$CLIFF_CONFIG" "$@"
    out='' previous=''
    for arg in "$@"; do
      [ "$previous" != --output ] || out="$arg"
      previous="$arg"
    done
    [ -n "$out" ] || { echo "pnpm $*: git-cliff writes to stdout, which run shares with its progress" >&2; exit 1; }
    case "$*" in
      *--bumped-version*) echo v10.1.0 > "$out" ;;
      *) if [ -n "${CLIFF_EMPTY:-}" ]; then : > "$out"; else echo '### Features' > "$out"; fi ;;
    esac ;;
  'pack '*)
    file="$3/$(jq -r '.name | ltrimstr("@") | gsub("/"; "-")' package.json)-$(jq -r .version package.json).tgz"
    : > "$file"
    echo "$file" ;;
  'unpublish '*)
    [ -z "${UNPUBLISH_OUTPUT:-}" ] || echo "$UNPUBLISH_OUTPUT" >&2
    exit "${UNPUBLISH_STATUS:-0}" ;;
esac
exit 0
EOF

# gh records each call; the pull request API answers $GH_HEAD, `release view` exits $GH_RELEASE_VIEW (1: none yet),
# `release list` answers $GH_PRERELEASES, or with GH_RELEASES set, its --jq filter over that JSON release list
cat > "$sandbox/bin/gh" << 'EOF'
#!/usr/bin/env bash
echo "gh $*" >> "$CALLS"
case "$1 ${2:-}" in
  'api '*) echo "$GH_HEAD" ;;
  'release view') exit "${GH_RELEASE_VIEW:-1}" ;;
  'release list')
    if [ -n "${GH_RELEASES:-}" ]; then
      while [ "$1" != --jq ]; do shift; done
      jq -r "$2" <<< "$GH_RELEASES"
    elif [ -n "${GH_PRERELEASES:-}" ]; then
      printf '%s\n' "$GH_PRERELEASES"
    fi ;;
esac
exit 0
EOF

# git records and fakes what writes or reaches the remote (`ls-remote` exits $GIT_TAG_EXISTS, 2: no such tag; a fetch
# of refs/tags/<tag>:refs/tags/<tag> creates that local tag on $GIT_REMOTE_TAG, HEAD by default; a fetch of
# releases/next leaves the commit $GIT_NEXT, HEAD by default, in FETCH_HEAD, and fails when it is empty, as for a
# missing branch; with GIT_REAL_PUSH set, a push goes on to the real git), and hands every local read to the real git;
# each call that reaches the remote also appends `<command> header` to $CALLS.auth when it carries the one-off auth
# header for $SIMULATED_TOKEN (after an empty value that clears any persisted one), `<command> bare` when it does not,
# followed by ` hooks` when the caller's git hooks are on and ` token` when GH_TOKEN or GITHUB_TOKEN is in its
# environment
cat > "$sandbox/bin/git" << 'EOF'
#!/usr/bin/env bash
auth() {
  local key="http.https://github.com/.extraheader" header state
  header="AUTHORIZATION: basic $(printf 'x-access-token:%s' "${SIMULATED_TOKEN:-}" | base64 | tr -d '\n')"
  if [ "${GIT_CONFIG_KEY_0:-}" = "$key" ] && [ -z "${GIT_CONFIG_VALUE_0-x}" ] &&
    [ "${GIT_CONFIG_KEY_1:-}" = "$key" ] && [ "${GIT_CONFIG_VALUE_1:-}" = "$header" ] && [ -n "${SIMULATED_TOKEN:-}" ]; then
    state="$1 header"
  else
    state="$1 bare"
  fi
  # the effective config, the command's own GIT_CONFIG_* entries included
  [ "$("$REAL_GIT" config core.hooksPath)" = /dev/null ] || state="$state hooks"
  [ -z "${GH_TOKEN+x}${GITHUB_TOKEN+x}" ] || state="$state token"
  echo "$state" >> "$CALLS.auth"
}
case "$1" in
  fetch)
    echo "git $*" >> "$CALLS"
    auth fetch
    last="${*: -1}"
    case "$last" in
      releases/next)
        [ -n "${GIT_NEXT-HEAD}" ] || exit 128
        "$REAL_GIT" rev-parse "${GIT_NEXT-HEAD}^{commit}" > "$("$REAL_GIT" rev-parse --git-dir)/FETCH_HEAD" ;;
      refs/tags/*:refs/tags/*) "$REAL_GIT" tag -f "${last##*:refs/tags/}" "${GIT_REMOTE_TAG:-HEAD}" > /dev/null ;;
    esac
    exit 0 ;;
  push)
    echo "git $*" >> "$CALLS"
    auth push
    [ -z "${GIT_REAL_PUSH:-}" ] || exec "$REAL_GIT" "$@"
    exit 0 ;;
  tag)
    echo "git $*" >> "$CALLS"
    exit 0 ;;
  ls-remote)
    echo "git $*" >> "$CALLS"
    auth ls-remote
    exit "${GIT_TAG_EXISTS:-2}" ;;
esac
exec "$REAL_GIT" "$@"
EOF

# curl never reaches a network: every request fails, as a runner without id-token: write would see OIDC
cat > "$sandbox/bin/curl" << 'EOF'
#!/usr/bin/env bash
echo "curl $*" >> "$CALLS"
exit 22
EOF
chmod +x "$sandbox/bin/"*

# --- fixtures -----------------------------------------------------------------------------------------------------

# manifest <dir> <json>: writes the package.json, with the packageManager real pnpm runs under
manifest() {
  mkdir -p "$1"
  jq -n --argjson m "$2" --arg pm "pnpm@$pnpm_version" '$m + {packageManager: $pm}' > "$1/package.json"
}

# a monorepo: a private root, @s/a depending on and peering @s/b, @s/b, and a private @s/c, at a Release PR commit
fixture="$sandbox/repo"
manifest "$fixture" '{"name":"root","version":"10.1.0","private":true}'
manifest "$fixture/packages/a" '{"name":"@s/a","version":"10.1.0","dependencies":{"@s/b":"workspace:*","other":"^1.0.0"},"peerDependencies":{"@s/b":"^10.0.0"}}'
manifest "$fixture/packages/b" '{"name":"@s/b","version":"10.1.0"}'
manifest "$fixture/packages/c" '{"name":"@s/c","version":"10.1.0","private":true}'
printf 'packages:\n  - packages/*\n' > "$fixture/pnpm-workspace.yaml"
(
  cd "$fixture"
  git init -q -b main
  git config user.email simulate@example.com
  git config user.name simulate
  git config commit.gpgsign false
  git add -A
  git commit -q -m 'feat: something'
  git commit -q --allow-empty -m 'chore(release): publish v10.1.0 (#7)'
)
jq -n --arg r "$fixture" '[
  {name: "root", path: $r, private: true},
  {name: "@s/a", path: ($r + "/packages/a"), private: false},
  {name: "@s/b", path: ($r + "/packages/b"), private: false},
  {name: "@s/c", path: ($r + "/packages/c"), private: true}
]' > "$sandbox/ls.json"
head_sha="$(git -C "$fixture" rev-parse HEAD)"
# a commit whose tree differs from every fixture commit, as a Release PR head that main moved past
other_sha="$(cd "$fixture" && git commit-tree "$(git mktree < /dev/null)" -m other)"

# --- input validation ---------------------------------------------------------------------------------------------

# step <name>: the run block of the action step with that name (its name: line may follow an id: line), as the
# runner would hand it to bash
step() {
  awk -v name="$1" '
    $0 == "    - name: " name || $0 == "      name: " name { found = 1; next }
    found && /^      run: \|$/ { body = 1; next }
    body && /^$/ { print; next }
    body && /^        / { print substr($0, 9); next }
    body { exit }
  ' "$action/action.yaml"
}
# condition <name>: the if: line of the action step with that name
condition() { awk -v name="    - name: $1" '$0 == name { found = 1; next } found && /^    - / { exit } found && /^      if:/ { sub(/^      if: /, ""); print }' "$action/action.yaml"; }

validate() {
  status=0
  env GITHUB_ACTION_PATH="$action" MODE=release PHASE=none PREVIEW_TARGET=github-release PUBLISH_REGISTRY='' \
    GH_RELEASE=true DRY_RUN=false CHECKOUT=true "$@" bash --noprofile --norc -eo pipefail -c "$(step 'Input Validation')" > "$log" 2>&1 || status=$?
}

validate
expect "validate: the defaults pass" "$status" "0"
for mode in preview republish; do
  validate MODE=$mode PHASE=beta PREVIEW_TARGET=registry DRY_RUN=true PUBLISH_REGISTRY=https://npm.private.test/
  expect "validate: $mode with a private publish-registry passes" "$status" "0"
done
validate MODE=publish PHASE=gamma PREVIEW_TARGET=npm GH_RELEASE=yes DRY_RUN='' CHECKOUT=1
expect "validate: every bad input is reported, then the step fails" "$status $(grep -c '::error::' "$log")" "1 6"
logged "validate: a bad mode is named" "::error::mode must be release, preview or republish, not 'publish'"
logged "validate: a bad boolean is named" "::error::dry-run must be true or false, not ''"
validate MODE=republish PUBLISH_REGISTRY=https://registry.npmjs.org/
expect "validate: republish forced to npmjs fails" "$status" "1"
logged "validate: the npmjs republish error says why" 'republish cannot target registry.npmjs.org'
validate MODE=release PUBLISH_REGISTRY=https://registry.npmjs.org
expect "validate: release forced to npmjs passes" "$status" "0"
# the shared normaliser: npmjs over http, with doubled slashes, or with an uppercase host and its default port
for spelling in http://registry.npmjs.org/ https://registry.npmjs.org// https://REGISTRY.npmjs.org:443/; do
  validate MODE=republish PUBLISH_REGISTRY="$spelling"
  expect "validate: republish forced to npmjs as $spelling fails" "$status" "1"
done
validate MODE=republish PUBLISH_REGISTRY=https://NPM.private.test:443/Path//
expect "validate: republish forced to another host with its default port passes" "$status" "0"

# the action defaults '' to each input's default, since a reusable workflow can only pass ''
expect "action: '' takes the default mode, phase, target and booleans" \
  "$(grep -cE "^        (MODE|PHASE|PREVIEW_TARGET|GH_RELEASE|DRY_RUN): \\\$\\{\\{ inputs\\.[a-z-]+ \\|\\| '[a-z-]+' \\}\\}$" "$action/action.yaml")" "10"
expect "action: '' or null skips the build" "$(condition Build)" "\${{ inputs.build-script != '' }}"
expect "action: '' or null skips the test" "$(condition Test)" "\${{ inputs.test-script != '' }}"
expect "action: only an explicit false skips the checkout" "$(condition 'Code Checkout')" "\${{ inputs.checkout != 'false' }}"

# build and test run their own script in their own step
for name in Build Test; do
  : > "$calls"
  (cd "$fixture" && env FIXTURE="$fixture" PATH="$sandbox/bin:$PATH" SCRIPT="my-$name" bash -eo pipefail -c "$(step "$name")") > "$log" 2>&1
  expect "action: the $name step runs its script" "$(cat "$calls")" ".: pnpm run my-$name"
done

# --- the reusable workflow ----------------------------------------------------------------------------------------

workflow="$repository/.github/workflows/publish.yaml"
# action_inputs <action.yaml>: the action's input names
action_inputs() {
  awk '/^inputs:$/ { on = 1; next } on && /^[^ #]/ { exit } on && /^  [a-z][a-z0-9-]*:$/ { sub(/^  /, ""); sub(/:$/, ""); print }' "$1"
}
# declared <workflow.yaml>: `input <name>` or `secret <name>` for each workflow_call input and secret
declared() {
  awk '
    /^  workflow_call:$/ { on = 1; next }
    on && /^[^ #]/ { exit }
    on && /^    inputs:$/ { kind = "input"; next }
    on && /^    secrets:$/ { kind = "secret"; next }
    on && /^    [^ ]/ { kind = "" }
    on && kind != "" && /^      [A-Za-z][A-Za-z0-9_-]*:$/ { name = $0; sub(/^ +/, "", name); sub(/:$/, "", name); print kind, name }
  ' "$1"
}
# passed <workflow.yaml>: each `with:` key of the step that runs the action that passes through the workflow's own
# input or secret of that name, and `<key>=<value>` for any other
passed() {
  local kinds line key value kind
  kinds=$(declared "$1")
  awk '
    /^        uses: \.\/\.presetter\/\.github\/actions\// { step = 1; next }
    step && /^        with:$/ { on = 1; next }
    on && !/^          / { exit }
    on && !/^ *#/ { sub(/^ +/, ""); print }
  ' "$1" |
    while IFS= read -r line; do
      key=${line%%:*}
      value=${line#*: }
      kind=$(printf '%s\n' "$kinds" | awk -v key="$key" '$2 == key { print $1 }')
      if { [ "$kind" = input ] && [ "$value" = "\${{ inputs.$key }}" ]; } ||
        { [ "$kind" = secret ] && [ "$value" = "\${{ secrets.$key }}" ]; }; then
        echo "$key"
      else
        echo "$key=$value"
      fi
    done
}
# setdiff <expected> <actual>: `-<line>` for each expected line missing, `+<line>` for each unexpected one
setdiff() {
  comm -3 <(printf '%s\n' "$1" | sort) <(printf '%s\n' "$2" | sort) |
    awk -F '\t' '{ printf "%s ", ($1 != "" ? "-" $1 : "+" $2) }'
}
# mirror <action.yaml> <workflow.yaml>: `declared[...]` the workflow's inputs and secrets against the action's inputs
# plus runner and timeout-minutes, `passed[...]` its with: entries against the action's inputs; both empty when mirrored;
# the workflow checks the caller's repository out itself (D7), so it keeps ref for its own checkout and passes
# checkout: 'false'
mirror() {
  local inputs
  inputs=$(action_inputs "$1")
  printf 'declared[%s] passed[%s]' \
    "$(setdiff "$(printf '%s\nrunner\ntimeout-minutes\n' "$inputs")" "$(declared "$2" | cut -d ' ' -f 2)")" \
    "$(setdiff "$(printf '%s\n' "$inputs" | grep -vx ref | sed "s/^checkout\$/checkout='false'/")" "$(passed "$2")")"
}

expect "workflow: the parser reads the action's inputs and the workflow's inputs and secret" \
  "$(action_inputs "$action/action.yaml" | grep -cxE 'mode|test-script|registry-tokens') $(declared "$workflow" | grep -cxE 'input (runner|mode|test-script)|secret registry-tokens')" \
  "3 4"
expect "workflow: mirrors every action input, plus runner and timeout-minutes, and passes each one through" \
  "$(mirror "$action/action.yaml" "$workflow")" "declared[] passed[]"
expect "workflow: registry-tokens is its only secret" "$(declared "$workflow" | awk '$1 == "secret" { print $2 }')" "registry-tokens"
# the mirror check itself: an input added to, or dropped from, either file is caught
awk '/^runs:$/ { print "  new-input:"; print "    description: added to the action only"; print "    default: '"''"'" } { print }' \
  "$action/action.yaml" > "$sandbox/action-added.yaml"
expect "workflow: an input added to the action alone is caught" \
  "$(mirror "$sandbox/action-added.yaml" "$workflow")" "declared[-new-input ] passed[-new-input ]"
awk '{ print } /^    inputs:$/ { print "      new-input:"; print "        type: string" }' "$workflow" > "$sandbox/workflow-added.yaml"
expect "workflow: an input added to the workflow alone is caught" \
  "$(mirror "$action/action.yaml" "$sandbox/workflow-added.yaml")" "declared[+new-input ] passed[]"
# shellcheck disable=SC2016
grep -vxF '          phase: ${{ inputs.phase }}' "$workflow" > "$sandbox/workflow-unpassed.yaml"
expect "workflow: an input the workflow declares but does not pass is caught" \
  "$(mirror "$action/action.yaml" "$sandbox/workflow-unpassed.yaml")" "declared[] passed[-phase ]"
sed 's/^          phase: \${{ inputs.phase }}$/          phase: ${{ inputs.mode }}/' "$workflow" > "$sandbox/workflow-crossed.yaml"
# shellcheck disable=SC2016
expect "workflow: an input passed from another input is caught" \
  "$(mirror "$action/action.yaml" "$sandbox/workflow-crossed.yaml")" 'declared[] passed[-phase +phase=${{ inputs.mode }} ]'
# defaults <action.yaml> <workflow.yaml>: `-<name>=<default>` for each action default the workflow does not repeat,
# `+<name>=<default>` for each workflow default the action does not have; runner and timeout-minutes are the workflow's
# own, and an input the workflow takes as a secret has no default there; quotes are dropped, so 'true' and true compare
# equal
unquote_default='
  function unquote(v) {
    if (v ~ /^\047.*\047$/) { v = substr(v, 2, length(v) - 2); gsub(/\047\047/, "\047", v) }
    else if (v ~ /^".*"$/) v = substr(v, 2, length(v) - 2)
    return v
  }'
defaults() {
  local secrets
  secrets=$(declared "$2" | awk '$1 == "secret" { print $2 }')
  setdiff \
    "$(secrets="$secrets" awk "$unquote_default"'
      BEGIN { n = split(ENVIRON["secrets"], list, "\n"); for (i = 1; i <= n; i++) secret[list[i]] = 1 }
      /^inputs:$/ { on = 1; next }
      on && /^[^ #]/ { exit }
      on && /^  [a-z][a-z0-9-]*:$/ { name = $1; sub(/:$/, "", name) }
      on && /^    default: / && !(name in secret) { v = $0; sub(/^    default: /, "", v); print name "=" unquote(v) }
    ' "$1")" \
    "$(awk "$unquote_default"'
      /^  workflow_call:$/ { on = 1; next }
      on && /^[^ #]/ { exit }
      on && /^    [^ ]/ { inputs = ($0 == "    inputs:") }
      inputs && /^      [a-z][a-z0-9-]*:$/ { name = $1; sub(/:$/, "", name) }
      inputs && /^        default: / && name != "runner" && name != "timeout-minutes" {
        v = $0; sub(/^        default: /, "", v); print name "=" unquote(v)
      }
    ' "$2")"
}
# types <workflow.yaml>: `<name> <type>` for each workflow input that is not a string
types() {
  awk '
    /^  workflow_call:$/ { on = 1; next }
    on && /^[^ #]/ { exit }
    on && /^    [^ ]/ { inputs = ($0 == "    inputs:") }
    inputs && /^      [a-z][a-z0-9-]*:$/ { name = $1; sub(/:$/, "", name) }
    inputs && /^        type: / && $2 != "string" { print name, $2 }
  ' "$1"
}
expect "workflow: the defaults parser reads both files" \
  "$(defaults "$action/action.yaml" /dev/null | tr ' ' '\n' | grep -cxE -- "-(mode=release|github-release=true|registry-oidc-audience=\{origin\}|publish-registry=)") $(defaults /dev/null "$workflow" | tr ' ' '\n' | grep -cxE -- "\+(mode=release|dry-run=false|registry-oidc-audience=\{origin\}|ref=)")" "4 4"
expect "workflow: every input the workflow passes through keeps the action's default" \
  "$(defaults "$action/action.yaml" "$workflow")" ""
expect "workflow: every input is a string, but timeout-minutes" "$(types "$workflow")" "timeout-minutes number"
# the defaults and types checks themselves
sed 's/^        default: lts$/        default: 24/' "$workflow" > "$sandbox/workflow-default.yaml"
expect "workflow: a default changed in the workflow alone is caught" \
  "$(defaults "$action/action.yaml" "$sandbox/workflow-default.yaml")" "+node-version=24 -node-version=lts "
awk '/^    default: none$/ && !done { print "    default: alpha"; done = 1; next } { print }' "$action/action.yaml" > "$sandbox/action-default.yaml"
expect "workflow: a default changed in the action alone is caught" \
  "$(defaults "$sandbox/action-default.yaml" "$workflow")" "-phase=alpha +phase=none "
awk '/^      dry-run:$/ { on = 1 } on && /^        type: string$/ { print "        type: boolean"; on = 0; next } { print }' \
  "$workflow" > "$sandbox/workflow-boolean.yaml"
expect "workflow: an input that is not a string is caught" \
  "$(types "$sandbox/workflow-boolean.yaml" | sort | tr '\n' ',')" "dry-run boolean,timeout-minutes number,"

# the gate's title prefix is the one release.sh accepts, so a renamed title cannot leave every release skipped
prefix=$(sed -n "s/^  '\\(chore(release): publish v\\)'\\*).*/\\1/p" "$action/release.sh")
expect "workflow: the release gate admits the title release.sh accepts" \
  "$(grep -cF "startsWith(github.event.head_commit.message, '$prefix')" "$workflow") [$prefix]" "1 [chore(release): publish v]"

# --- packages.sh, against real pnpm -------------------------------------------------------------------------------

# packages <dir>: what packages.sh lists in the fixture, relative to it, space-joined, into $log for warnings
packages() {
  (cd "$1" && bash "$action/packages.sh" 2> "$log") | sed "s|^$1|.|" | tr '\n' ' '
}

manifest "$sandbox/standalone" '{"name":"solo","version":"1.0.0"}'
expect "packages: a standalone repository without pnpm-workspace.yaml lists its root (A6)" "$(packages "$sandbox/standalone")" ". "

manifest "$sandbox/standalone-workspace" '{"name":"solo","version":"1.0.0"}'
printf 'allowBuilds:\n  esbuild: true\n' > "$sandbox/standalone-workspace/pnpm-workspace.yaml"
expect "packages: a standalone repository with a settings-only pnpm-workspace.yaml lists its root" "$(packages "$sandbox/standalone-workspace")" ". "

manifest "$sandbox/standalone-private" '{"name":"solo","version":"1.0.0","private":true}'
expect "packages: a private standalone repository lists nothing" "$(packages "$sandbox/standalone-private")" ""

# W1: pnpm's recursive list in a repository without pnpm-workspace.yaml takes in every nested package.json
manifest "$sandbox/standalone-nested" '{"name":"solo","version":"1.0.0"}'
manifest "$sandbox/standalone-nested/test/fixtures/app" '{"name":"fixture-app","version":"0.0.1"}'
expect "W1: real pnpm's recursive list there does take in a nested fixture" \
  "$(cd "$sandbox/standalone-nested" && pnpm ls -r --depth -1 --json | jq -r '.[].name' | sort | tr '\n' ' ')" "fixture-app solo "
expect "W1: a standalone repository with a public nested fixture lists its root alone" \
  "$(packages "$sandbox/standalone-nested")" ". "
manifest "$sandbox/standalone-nested" '{"name":"solo","version":"1.0.0","private":true}'
expect "W1: a private standalone repository with a public nested fixture lists nothing" \
  "$(packages "$sandbox/standalone-nested")" ""

manifest "$sandbox/monorepo" '{"name":"root","version":"1.0.0","private":true}'
manifest "$sandbox/monorepo/packages/a" '{"name":"@s/a","version":"1.0.0"}'
manifest "$sandbox/monorepo/packages/b" '{"name":"@s/b","version":"1.0.0","private":true}'
printf 'packages:\n  - packages/*\n' > "$sandbox/monorepo/pnpm-workspace.yaml"
expect "packages: a monorepo with a private root lists its public packages only" "$(packages "$sandbox/monorepo")" "./packages/a "
unlogged "packages: a private root draws no warning" '::warning::'

manifest "$sandbox/monorepo" '{"name":"root","version":"1.0.0"}'
expect "packages: a monorepo with a public root lists the root too" "$(packages "$sandbox/monorepo")" ". ./packages/a "
logged "packages: a public monorepo root warns" '::warning::the workspace root root is not private'

# --- registry.sh --------------------------------------------------------------------------------------------------

resolver="$sandbox/resolver"
user_npmrc="$sandbox/user.npmrc"
# resolve <package json> [<env>...]: registry.sh's `<registry> <source> <provenance>` for one package in $resolver,
# whose root .npmrc and the user npmrc each case writes
resolve() {
  rm -rf "$resolver/pkg"
  manifest "$resolver/pkg" "$1"
  (cd "$resolver" && env -u pnpm_config_npmrc_auth_file -u pnpm_config_userconfig -u NPM_CONFIG_USERCONFIG \
    npm_config_userconfig="$user_npmrc" PUBLISH_REGISTRY='' REGISTRIES='' REPOSITORY_PRIVATE=false "${@:2}" \
    bash "$action/registry.sh" "$resolver/pkg" 2> "$log") | sed "s| $resolver/pkg\$||"
}
# npmrcs <root .npmrc> <user npmrc>
npmrcs() {
  mkdir -p "$resolver"
  printf '%b' "$1" > "$resolver/.npmrc"
  printf '%b' "$2" > "$user_npmrc"
}
scoped='{"name":"@s/x","version":"1.0.0"}'
unscoped='{"name":"x","version":"1.0.0"}'

npmrcs '@s:registry=https://npm.scope.test/\nregistry=https://npm.root.test/\n' 'registry=https://npm.user.test/\n'
expect "registry 1: publish-registry wins over every other source" \
  "$(resolve '{"name":"@s/x","publishConfig":{"registry":"https://npm.pc.test/"}}' PUBLISH_REGISTRY=https://npm.forced.test/ REGISTRIES=https://npm.one.test)" \
  "https://npm.forced.test input -"
expect "registry 2: publishConfig.registry wins over the npmrc lines" \
  "$(resolve '{"name":"@s/x","publishConfig":{"registry":"https://npm.pc.test/"}}')" "https://npm.pc.test publishConfig -"
expect "registry 2: the package's scope line wins over registry=" "$(resolve "$scoped")" "https://npm.scope.test scope -"
expect "registry 2: an unscoped package takes registry=, the root .npmrc before the user's" "$(resolve "$unscoped")" "https://npm.root.test npmrc -"
npmrcs '# registry=https://npm.comment.test/\n' ' @s:registry = https://npm.user-scope.test/\r\nregistry=https://npm.user.test/\n'
expect "registry 2: the user npmrc answers when the root is silent, comments ignored" \
  "$(resolve "$scoped") / $(resolve "$unscoped")" "https://npm.user-scope.test scope - / https://npm.user.test npmrc -"
mkdir -p "$resolver/pkg"
npmrcs '' ''
expect "registry 2: a package's own .npmrc is not read, as pnpm 11 ignores it in a workspace" \
  "$(manifest "$resolver/own" "$unscoped"; echo 'registry=https://npm.own.test/' > "$resolver/own/.npmrc"; cd "$resolver" && REGISTRIES='' bash "$action/registry.sh" "$resolver/own" | cut -d ' ' -f 1-2)" \
  "https://registry.npmjs.org default"
expect "registry 3: one origin in registries answers when nothing is configured" \
  "$(resolve "$scoped" REGISTRIES=$'https://npm.one.test/ oidc-path=/-/oidc/token\r\n\r\nhttps://npm.one.test')" "https://npm.one.test registries -"
expect "registry 4: several origins in registries fall through to npmjs" \
  "$(resolve "$scoped" REGISTRIES=$'https://npm.one.test\nhttps://npm.two.test')" "https://registry.npmjs.org default provenance"
expect "registry 4: no registries resolves to npmjs" "$(resolve "$scoped")" "https://registry.npmjs.org default provenance"
# A7: pnpm config get registry answers https://registry.npmjs.org/ with or without configuration; only an explicit line counts
expect "registry: pnpm's built-in default does not count, so the single registries origin wins (A7)" \
  "$(resolve "$unscoped" REGISTRIES=https://npm.one.test)" "https://npm.one.test registries -"
npmrcs 'registry=https://registry.npmjs.org/\n' ''
expect "registry: an explicit registry=npmjs counts, and wins over the single registries origin (A7)" \
  "$(resolve "$unscoped" REGISTRIES=https://npm.one.test)" "https://registry.npmjs.org npmrc provenance"
npmrcs '' ''
# a public package in a repository that lists its private registry only to install from it
expect "registry: the misroute, a lone install registry also takes the public packages" \
  "$(resolve '{"name":"public-pkg","version":"1.0.0"}' REGISTRIES=https://npm.install-only.test)" "https://npm.install-only.test registries -"
expect "registry: publish-registry corrects the misroute" \
  "$(resolve '{"name":"public-pkg","version":"1.0.0"}' REGISTRIES=https://npm.install-only.test PUBLISH_REGISTRY=https://registry.npmjs.org/)" \
  "https://registry.npmjs.org input provenance"
expect "registry: provenance needs a public repository" \
  "$(resolve "$scoped" REPOSITORY_PRIVATE=true) / $(resolve "$scoped" REPOSITORY_PRIVATE='')" \
  "https://registry.npmjs.org default - / https://registry.npmjs.org default -"

# every source is normalised one way: scheme and host lowercased, default port and trailing slashes dropped, path kept
npmrcs '@s:registry=HTTP://Npm.Scope.TEST:80//\n' 'registry=https://npm.user.test:8443/Some/Path/\n'
expect "registry: the normaliser covers npmjs over http, doubled slashes, and an uppercase host on :443" \
  "$(resolve "$scoped" PUBLISH_REGISTRY=http://registry.npmjs.org/) / $(resolve "$scoped" PUBLISH_REGISTRY=https://registry.npmjs.org//) / $(resolve "$scoped" PUBLISH_REGISTRY=https://REGISTRY.npmjs.org:443/)" \
  "http://registry.npmjs.org input - / https://registry.npmjs.org input provenance / https://registry.npmjs.org input provenance"
expect "registry: publishConfig keeps its path's case and loses its default port" \
  "$(resolve '{"name":"@s/x","publishConfig":{"registry":"HTTPS://NPM.Pc.TEST:443/Path/Repo//"}}')" "https://npm.pc.test/Path/Repo publishConfig -"
expect "registry: the npmrc lines are normalised, keeping another port and the scheme" \
  "$(resolve "$scoped") / $(resolve "$unscoped")" "http://npm.scope.test scope - / https://npm.user.test:8443/Some/Path npmrc -"
npmrcs '' ''
expect "registry: two spellings of one registries origin count once" \
  "$(resolve "$scoped" REGISTRIES=$'https://NPM.one.test:443/\nhttps://npm.one.test')" "https://npm.one.test registries -"
# --sources: every registry each source names, winning or not
sources() {
  rm -rf "$resolver/pkg"
  manifest "$resolver/pkg" "$1"
  (cd "$resolver" && env -u pnpm_config_npmrc_auth_file -u pnpm_config_userconfig -u NPM_CONFIG_USERCONFIG \
    npm_config_userconfig="$user_npmrc" PUBLISH_REGISTRY='' REGISTRIES='' "${@:2}" \
    bash "$action/registry.sh" --sources "$resolver/pkg" 2> "$log") | sed "s| $resolver/pkg\$||" | tr '\n' ','
}
npmrcs '@s:registry=https://npm.scope.test/\nregistry=https://npm.root.test/\n' '@s:registry=https://REGISTRY.npmjs.org/\nregistry=https://npm.user.test/\n'
expect "registry --sources: lists every source, the shadowed user scope line included" \
  "$(sources '{"name":"@s/x","publishConfig":{"registry":"https://npm.pc.test/"}}' PUBLISH_REGISTRY=https://npm.forced.test/)" \
  "https://npm.forced.test input,https://npm.pc.test publishConfig,https://npm.scope.test scope:root,https://registry.npmjs.org scope:user,https://npm.root.test npmrc:root,https://npm.user.test npmrc:user,https://npm.forced.test resolved,"
expect "registry --sources: an unscoped package has no scope lines" \
  "$(sources "$unscoped")" "https://npm.root.test npmrc:root,https://npm.user.test npmrc:user,https://npm.root.test resolved,"
npmrcs '' ''
expect "registry --sources: a package nothing configures lists only its resolved registry" \
  "$(sources "$scoped")" "https://registry.npmjs.org resolved,"

# pin: only when pnpm itself would publish elsewhere, and then pnpm follows it
pin() {
  rm -rf "$resolver/pkg"
  manifest "$resolver/pkg" "$1"
  (cd "$resolver" && env npm_config_userconfig="$user_npmrc" PUBLISH_REGISTRY='' REGISTRIES='' "${@:2}" \
    bash "$action/registry.sh" --pin "$resolver/pkg" > /dev/null 2> "$log")
  jq -r '.publishConfig.registry // "unpinned"' "$resolver/pkg/package.json"
}
npmrcs '@s:registry=https://npm.scope.test/\n' ''
expect "pin: a configured registry stays unpinned" "$(pin "$scoped")" "unpinned"
expect "pin: the npmjs default stays unpinned" "$(pin "$unscoped")" "unpinned"
expect "pin: a lone registries origin is pinned" "$(pin "$unscoped" REGISTRIES=https://npm.one.test)" "https://npm.one.test/"
expect "pin: publish-registry is pinned over publishConfig and the scope line" \
  "$(pin '{"name":"@s/x","version":"1.0.0","publishConfig":{"registry":"https://npm.pc.test/"}}' PUBLISH_REGISTRY=https://npm.forced.test)" \
  "https://npm.forced.test/"
# real pnpm, in dry-run: the pinned publishConfig beats the scope line pnpm would otherwise follow
expect "pin: real pnpm publishes where the pin points" \
  "$(cd "$resolver/pkg" && npm_config_userconfig="$user_npmrc" pnpm publish --dry-run --no-git-checks 2>&1 | grep -o '→ .*')" \
  "→ https://npm.forced.test/"

# --- modes, as the Publish step runs them -------------------------------------------------------------------------

publish_step="$(step Publish)"
# publish [<env>...]: runs the Publish step in a clean copy of the fixture, into $log and $calls
publish() {
  : > "$calls"
  : > "$calls.auth"
  : > "$calls.token"
  git -C "$fixture" checkout -q -- .
  git -C "$fixture" clean -qfdx
  rm -rf "$sandbox/runner-temp/"*
  # $prepare, when set, runs in the fixture after the reset, e.g. to write a root .npmrc
  [ -z "${prepare:-}" ] || (cd "$fixture" && eval "$prepare")
  status=0
  (cd "$fixture" && env -u ACTIONS_ID_TOKEN_REQUEST_URL -u pnpm_config_npmrc_auth_file -u pnpm_config_userconfig \
    -u npm_config_userconfig -u NPM_CONFIG_USERCONFIG \
    PATH="$sandbox/bin:$PATH" HOME="$sandbox/home" RUNNER_TEMP="$sandbox/runner-temp" FIXTURE="$fixture" \
    PNPM_LS="$sandbox/ls.json" GH_HEAD="$head_sha" GITHUB_ACTION_PATH="$action" GITHUB_REPOSITORY=owner/repo \
    GITHUB_SHA="$head_sha" GH_TOKEN=ghs_simulatedSecretToken0123456789 GITHUB_TOKEN=ghs_simulatedSecretToken0123456789 \
    SIMULATED_TOKEN=ghs_simulatedSecretToken0123456789 MODE=release PHASE=none PREVIEW_TARGET=github-release PUBLISH_REGISTRY='' GH_RELEASE=true DRY_RUN=false \
    REPOSITORY_PRIVATE=false REGISTRIES='' OIDC_PATH='' OIDC_AUDIENCE='{origin}' REGISTRY_TOKENS='' "$@" \
    bash --noprofile --norc -eo pipefail -c "$publish_step") > "$log" 2>&1 || status=$?
}
commit_as() { git -C "$fixture" commit -q --amend --allow-empty -m "$1"; head_sha="$(git -C "$fixture" rev-parse HEAD)"; }

publish GH_PRERELEASES=$'v10.1.0-2026-11-01-abcdef1\nv10.0.0-beta.1\nv10.2.0-alpha-2026-11-02-1234567'
expect "release: a stable release succeeds" "$status" "0"
called "release: checks the merged tree against the Release PR head" "git fetch -q origin $head_sha"
called "release: tags the version" "git tag v10.1.0"
called "release: pushes the tag" "git push --no-verify -q origin v10.1.0"
called "release: publishes every package to latest with provenance from a public repository to npmjs" \
  ".: pnpm publish -r --filter ./packages/a --filter ./packages/b --no-git-checks --access public --provenance --tag latest"
called "release: writes the GitHub release from the changelog, with a pinned tool" ".: pnpm dlx github-release-from-changelog@3.0.0"
called "release: prunes the dated previews up to the version" "gh release delete v10.1.0-2026-11-01-abcdef1 --yes"
uncalled "release: keeps newer previews and undated prereleases" "gh release delete v10.2.0"
uncalled "release: keeps undated prereleases" "gh release delete v10.0.0-beta"
called "release: deletes releases/next" "git push --no-verify -q origin --delete releases/next"
# W4: the checkout stores no credentials, so every command that reaches origin carries its own header, and pnpm, which
# runs the packages' lifecycle scripts, never gets the token; the GitHub release tool keeps it, as it writes the release
expect "W4: every git command that reaches origin carries a one-off auth header, with hooks off and no token" \
  "$(sort -u "$calls.auth" | tr '\n' ' ')" "fetch header ls-remote header push header "
expect "W4: no credential is stored in the repository's git config" \
  "$(grep -ciE 'extraheader|ghs_simulated|x-access-token' "$fixture/.git/config" || true)" "0"
expect "W4: pnpm publishes without the GitHub token; only the release tool gets it" \
  "$(sort -u "$calls.token" | tr '\n' ' ')" "dlx set set publish unset unset "
header64=$(printf 'x-access-token:%s' ghs_simulatedSecretToken0123456789 | base64 | tr -d '\n')
expect "W4: the header is masked, and reaches the log only to be masked" \
  "$(grep -cxF -- "::add-mask::$header64" "$log") $(grep -F -- "$header64" "$log" | grep -cv '^::add-mask::' || true)" "1 0"
# CI's own pushes never run the caller's git hooks: a real push to a local origin, through a failing pre-push hook
# installed as husky does (core.hooksPath), which records that it ran and whether a GitHub token reached it
git init -q --bare "$sandbox/origin.git"
git -C "$fixture" push -q "$sandbox/origin.git" HEAD:refs/heads/releases/next
# shellcheck disable=SC2016
hook='#!/bin/sh\n{ echo ran; [ -z "${GH_TOKEN:-}${GITHUB_TOKEN:-}" ] || echo token; } >> "$HOOK_LOG"\nexit 1\n'
: > "$sandbox/hook-log"
prepare="mkdir .hooks && printf '$hook' > .hooks/pre-push && chmod +x .hooks/pre-push && git config core.hooksPath .hooks &&
  git remote add origin '$sandbox/origin.git' && git tag v10.1.0" publish GIT_REAL_PUSH=1 HOOK_LOG="$sandbox/hook-log"
expect "hooks: a release pushes through a failing pre-push hook" "$status" "0"
expect "hooks: the caller's pre-push hook never runs, so no token reaches it" "[$(tr '\n' ' ' < "$sandbox/hook-log")]" "[]"
expect "hooks: the tag reaches origin and releases/next is deleted there" \
  "$(git -C "$sandbox/origin.git" for-each-ref --format='%(refname)' | tr '\n' ' ')" "refs/tags/v10.1.0 "
git -C "$fixture" config --unset core.hooksPath
git -C "$fixture" remote remove origin
git -C "$fixture" tag -d v10.1.0 > /dev/null

publish GIT_TAG_EXISTS=0 GH_RELEASE_VIEW=0
called "release: an existing tag is fetched" "git fetch -q origin refs/tags/v10.1.0:refs/tags/v10.1.0"
uncalled "release: an existing tag is not pushed again" "git tag"
uncalled "release: an existing GitHub release is not written again" "github-release-from-changelog"
expect "W4: fetching an existing tag carries the auth header too" "$(grep -c '^fetch header$' "$calls.auth")" "2"
# W8: an existing tag on another commit means the version was already released from there
publish GIT_TAG_EXISTS=0 GIT_REMOTE_TAG="$(git -C "$fixture" rev-parse HEAD~1)"
expect "W8: an existing tag on another commit fails" "$status" "1"
logged "W8: the refusal says where the tag points" \
  "::error::v10.1.0 is already tagged on $(git -C "$fixture" rev-parse HEAD~1), not on the checked-out commit $head_sha"
uncalled "W8: a tag on another commit publishes nothing" "pnpm publish"
publish GIT_TAG_EXISTS=0 GIT_REMOTE_TAG="$(git -C "$fixture" rev-parse HEAD~1)" DRY_RUN=true
expect "W8: a dry run only warns about the tag" "$status" "0"
logged "W8: the dry-run warning says where the tag points" "::warning::v10.1.0 is already tagged on"
git -C "$fixture" tag -d v10.1.0 > /dev/null
# W3: a caller's ref can check out another commit than the event's; the Release PR is looked up from the checkout
publish GITHUB_SHA="$other_sha"
expect "W3: a release whose event commit is not the checked-out one succeeds" "$status" "0"
called "W3: the Release PR is looked up from the checked-out commit" \
  "gh api repos/owner/repo/commits/$head_sha/pulls --jq .[0].head.sha // empty"
uncalled "W3: never from the event's commit" "commits/$other_sha/pulls"

commit_as 'chore(release): publish v10.1.0-beta.0 (#8)'
publish
called "release: a prerelease goes to its phase's dist-tag" ".: pnpm publish -r --filter ./packages/a --filter ./packages/b --no-git-checks --access public --provenance --tag beta"
called "release: a prerelease is marked on GitHub" "gh release edit v10.1.0-beta.0 --prerelease"
uncalled "release: a prerelease prunes nothing" "gh release list"
publish PHASE=rc
called "release: the phase input sets a prerelease's dist-tag" ".: pnpm publish -r --filter ./packages/a --filter ./packages/b --no-git-checks --access public --provenance --tag rc"
commit_as 'chore(release): publish v10.1.0 (#7)'

publish GH_RELEASE=false
uncalled "release: github-release false writes no GitHub release" "github-release-from-changelog"

publish DRY_RUN=true GH_PRERELEASES=$'v10.1.0-2026-11-01-abcdef1\nv10.2.0-alpha-2026-11-02-1234567'
expect "release: a dry run succeeds" "$status" "0"
called "release: a dry run publishes with --dry-run" ".: pnpm publish -r --filter ./packages/a --filter ./packages/b --no-git-checks --access public --provenance --tag latest --dry-run"
uncalled "release: a dry run creates no tag" "git tag"
uncalled "release: a dry run pushes nothing" "git push"
uncalled "release: a dry run writes no GitHub release" "github-release-from-changelog"
logged "release: a dry run says what it would do" "dry-run: would run: git tag v10.1.0"
logged "release: a dry run prints the preview prune" "dry-run: would run: gh release delete v10.1.0-2026-11-01-abcdef1 --yes"
uncalled "release: a dry run deletes no GitHub release" "gh release delete"
logged "release: a dry run prints the releases/next deletion" "dry-run: would delete the releases/next branch"
uncalled "release: a dry run deletes no branch" "git push"

publish GH_HEAD="$other_sha"
expect "release: a merged tree that differs from the Release PR fails" "$status" "1"
logged "release: the tree error says what to do" '::error::main moved after the Release PR was prepared'
uncalled "release: a mismatched tree publishes nothing" "pnpm publish"

commit_as 'feat: not a release'
publish
expect "release: a commit that is not a Release PR squash fails" "$status" "1"
uncalled "release: a commit that is not a Release PR squash publishes nothing" "pnpm publish"
publish DRY_RUN=true GH_HEAD=''
expect "release: a dry run on an ordinary commit carries on" "$status" "0"
logged "release: a dry run warns that the title is not a Release PR's" "::warning::release mode publishes the squash commit of a Release PR"
logged "release: a dry run warns that the commit was not merged from a pull request" "::warning::v10.1.0 was not merged from a pull request"
unlogged "release: a dry run on an ordinary commit raises no error" "::error::"
logged "release: a dry run on an ordinary commit takes the root package.json version" "dry-run: would run: git tag v10.1.0"
called "release: a dry run on an ordinary commit publishes with --dry-run" \
  ".: pnpm publish -r --filter ./packages/a --filter ./packages/b --no-git-checks --access public --provenance --tag latest --dry-run"
publish DRY_RUN=true GH_HEAD="$other_sha"
expect "release: a dry run past a moved tree carries on" "$status" "0"
logged "release: a dry run warns that the tree moved" "::warning::main moved after the Release PR was prepared"
commit_as 'chore(release): publish v10.1.0 (#7)'

# a registry.sh failure for any package, not only the last, fails the mode before it publishes
jq --arg r "$fixture" '[{name: "@s/gone", path: ($r + "/packages/gone"), private: false}] + .' "$sandbox/ls.json" > "$sandbox/ls-gone.json"
for run in "MODE=release" "MODE=preview PREVIEW_TARGET=registry" "MODE=republish PUBLISH_REGISTRY=https://npm.private.test"; do
  # shellcheck disable=SC2086 # each run is a list of assignments
  publish $run PNPM_LS="$sandbox/ls-gone.json"
  expect "plan: ${run%% *} fails when registry.sh fails for a package that is not the last" "$([ "$status" -ne 0 ] && echo fails)" "fails"
  logged "plan: ${run%% *} names the package registry.sh could not read" "$fixture/packages/gone/package.json"
  uncalled "plan: ${run%% *} publishes nothing when registry.sh fails" "pnpm publish"
done

# provenance: on only for a public repository publishing to npmjs
for visibility in true ''; do
  publish REPOSITORY_PRIVATE="$visibility"
  called "provenance: off for a ${visibility:-unknown} private flag" ".: pnpm publish -r --filter ./packages/a --filter ./packages/b --no-git-checks --access public --tag latest"
done
publish REGISTRIES=https://npm.private.test
called "provenance: off for a private registry" ".: pnpm publish -r --filter ./packages/a --filter ./packages/b --no-git-checks --access public --tag latest"
expect "provenance: a private registry from registries is pinned in the manifest" \
  "$(jq -r .publishConfig.registry "$fixture/packages/a/package.json")" "https://npm.private.test/"
# a mixed repository: @s/b goes to its private registry by .npmrc, @s/a to npmjs
publish_npmrc() { printf '%s\n' "$1" > "$fixture/.npmrc"; }
git -C "$fixture" checkout -q -- . && manifest "$fixture/packages/b" '{"name":"@s/b","version":"10.1.0","publishConfig":{"registry":"https://npm.private.test/"}}'
git -C "$fixture" commit -qam 'mixed' && commit_as 'chore(release): publish v10.1.0 (#7)'
publish
called "provenance: a mix publishes npmjs packages with provenance" \
  ".: pnpm publish -r --filter ./packages/a --no-git-checks --access public --provenance --tag latest"
called "provenance: a mix publishes the rest without" ".: pnpm publish -r --filter ./packages/b --no-git-checks --access public --tag latest"

# republish: @s/b goes to its private registry, so the guard refuses only on account of @s/a
publish MODE=republish
expect "republish: a package resolving to npmjs refuses the run" "$status" "1"
logged "republish: the guard names the package and its source" '::error::@s/a names registry.npmjs.org (resolved: https://registry.npmjs.org)'
uncalled "republish: the guard unpublishes nothing" "unpublish"
uncalled "republish: the guard publishes nothing" "pnpm publish"

publish MODE=republish PUBLISH_REGISTRY=https://npm.private.test/
expect "republish: a private registry republishes" "$status" "0"
expect "tokenless: republish unpublishes and publishes without the GitHub token" \
  "$(sort -u "$calls.token" | tr '\n' ' ')" "publish unset unset unpublish unset unset "
called "republish: unpublishes each version first, naming its scope's registry too" \
  "packages/a: pnpm unpublish @s/a@10.1.0 --force --registry https://npm.private.test --config.@s:registry=https://npm.private.test"
called "republish: then publishes it again, naming its scope's registry too" \
  "packages/a: pnpm publish --registry https://npm.private.test --config.@s:registry=https://npm.private.test --no-git-checks"
called "republish: every public package" "packages/b: pnpm publish --registry https://npm.private.test --config.@s:registry=https://npm.private.test --no-git-checks"
uncalled "republish: private packages stay" "packages/c"
uncalled "republish: never with provenance" "--provenance"

publish MODE=republish PUBLISH_REGISTRY=https://npm.private.test PHASE=next UNPUBLISH_STATUS=1 UNPUBLISH_OUTPUT='npm error code E404'
expect "republish: a version not published yet is tolerated" "$status" "0"
called "republish: the phase is the dist-tag" "packages/a: pnpm publish --registry https://npm.private.test --config.@s:registry=https://npm.private.test --no-git-checks --tag next"

publish MODE=republish PUBLISH_REGISTRY=https://npm.private.test UNPUBLISH_STATUS=1 UNPUBLISH_OUTPUT='npm error code E403 forbidden'
expect "republish: any other unpublish error fails the step" "$status" "1"
uncalled "republish: a package that could not unpublish is not published" "pnpm publish"
called "republish: the other packages still run" "packages/b: pnpm unpublish @s/b@10.1.0 --force --registry https://npm.private.test --config.@s:registry=https://npm.private.test"

publish MODE=republish PUBLISH_REGISTRY=https://npm.private.test DRY_RUN=true
expect "republish: a dry run succeeds" "$status" "0"
uncalled "republish: a dry run unpublishes nothing" "unpublish"
called "republish: a dry run publishes with --dry-run" "packages/a: pnpm publish --registry https://npm.private.test --config.@s:registry=https://npm.private.test --no-git-checks --dry-run"

# P1: a scope line at npmjs beats --registry in pnpm and npm-registry-fetch, so any source naming npmjs refuses the run
jq '[.[] | select(.name == "@s/b")]' "$sandbox/ls.json" > "$sandbox/ls-b.json"
publish MODE=republish PNPM_LS="$sandbox/ls-b.json"
expect "republish: a package whose publishConfig names a private registry republishes" "$status" "0"
called "republish: it goes to its publishConfig registry" \
  "packages/b: pnpm unpublish @s/b@10.1.0 --force --registry https://npm.private.test --config.@s:registry=https://npm.private.test"
# setup-node's `scope:` writes this line to the user npmrc, which registry-auth.sh seeds the step's npmrc from
printf '@s:registry=https://registry.npmjs.org/\n' > "$sandbox/home/.npmrc"
publish MODE=republish PNPM_LS="$sandbox/ls-b.json"
expect "republish: publishConfig private plus a user scope line at npmjs refuses the run" "$status" "1"
logged "republish: the refusal names the scope line" '::error::@s/b names registry.npmjs.org (scope:user: https://registry.npmjs.org)'
uncalled "republish: the scope-line refusal unpublishes nothing" "unpublish"
rm -f "$sandbox/home/.npmrc"
prepare="printf '@s:registry=HTTP://Registry.NPMJS.org:80//\\n' > .npmrc" publish MODE=republish PUBLISH_REGISTRY=https://npm.private.test
expect "republish: forced private plus a root scope line at npmjs, however spelt, refuses the run" "$status" "1"
logged "republish: the refusal names the root scope line" '::error::@s/a names registry.npmjs.org (scope:root: http://registry.npmjs.org)'
uncalled "republish: the forced refusal unpublishes nothing" "unpublish"
unlogged "republish: the forced refusal pins nothing" "pinned"
prepare="printf 'registry=https://registry.npmjs.org/\\n' > .npmrc" publish MODE=republish PUBLISH_REGISTRY=https://npm.private.test
expect "republish: forced private plus registry= at npmjs refuses the run" "$status" "1"
prepare="printf '@s:registry=https://npm.private.test/\\n' > .npmrc" publish MODE=republish PUBLISH_REGISTRY=https://npm.private.test
expect "republish: a scoped package with no npmjs anywhere republishes" "$status" "0"
called "republish: its unpublish carries --config.@scope:registry=" \
  "packages/a: pnpm unpublish @s/a@10.1.0 --force --registry https://npm.private.test --config.@s:registry=https://npm.private.test"
called "republish: its publish carries --config.@scope:registry=" \
  "packages/a: pnpm publish --registry https://npm.private.test --config.@s:registry=https://npm.private.test --no-git-checks"
# the stub above accepts any flag, so the real pnpm checks the form itself: it must parse it (pnpm 12 rejects the bare
# --@scope:registry=) and take it over a stray npmrc scope line
mkdir -p "$sandbox/scope-flag"
printf '@s:registry=https://npm.stray.test/\n' > "$sandbox/scope-flag/.npmrc"
expect "republish: the real pnpm takes --config.@scope:registry= over an npmrc scope line" \
  "$(cd "$sandbox/scope-flag" && "$real_pnpm" config get @s:registry --config.@s:registry=https://npm.private.test/)" \
  "https://npm.private.test/"

# preview, with @s/b's own registry from here on
date="$(TZ=UTC git -C "$fixture" show -s --format=%cd --date=format-local:%Y-%m-%d HEAD)"
version="10.1.0-alpha-$date-${head_sha:0:7}"
url="https://github.com/owner/repo/releases/download/v$version"
publish MODE=preview PHASE=alpha
expect "preview: a github-release preview succeeds" "$status" "0"
logged "preview: the version is <next>[-phase]-<date>-<sha>" "preview version: $version"
expect "preview: internal dependencies and peers point at the sibling tarballs" \
  "$(jq -r '[.version, .dependencies["@s/b"], .dependencies.other, .peerDependencies["@s/b"]] | join(" ")' "$fixture/packages/a/package.json")" \
  "$version $url/s-b-alpha-$date-${head_sha:0:7}.tgz ^1.0.0 $url/s-b-alpha-$date-${head_sha:0:7}.tgz"
called "preview: packs each public package" "packages/a: pnpm pack --pack-destination $sandbox/runner-temp/preview"
called "preview: creates the prerelease" \
  "gh release create v$version $sandbox/runner-temp/preview/s-a-alpha-$date-${head_sha:0:7}.tgz $sandbox/runner-temp/preview/s-b-alpha-$date-${head_sha:0:7}.tgz --target $head_sha --prerelease --title v$version --notes-file $sandbox/runner-temp/preview/notes.md"
uncalled "preview: a github-release preview publishes nothing" "pnpm publish"
expect "W4: the preview runs the changelog script and packs without the GitHub token" \
  "$(sort -u "$calls.token" | tr '\n' ' ')" "exec unset unset pack unset unset "
# W2: a caller's ref can check out another commit than the event's; the prerelease is created on the checkout
publish MODE=preview PHASE=alpha GITHUB_SHA="$other_sha"
called "W2: the prerelease targets the checked-out commit, not the event's" \
  "gh release create v$version $sandbox/runner-temp/preview/s-a-alpha-$date-${head_sha:0:7}.tgz $sandbox/runner-temp/preview/s-b-alpha-$date-${head_sha:0:7}.tgz --target $head_sha --prerelease --title v$version --notes-file $sandbox/runner-temp/preview/notes.md"
uncalled "W2: never the event's commit" "--target $other_sha"
# a repository with no v* tag yet, through the real git-cliff and the cliff.yaml preset-essentials generates: the
# version starts at 0.1.0 instead of failing, and run's progress on stdout never reaches it; the stub stands in for
# presetter's run, which the e2e suite's changelog case runs for real
[ -x "$repository/node_modules/.bin/git-cliff" ] ||
  { echo "the tagless preview case runs the real git-cliff: install the repository's dependencies first" >&2; exit 1; }
expect "tagless preview: the fixture has no tag" "$(git -C "$fixture" tag)" ""
publish MODE=preview PHASE=alpha CLIFF_REAL="$repository/node_modules/.bin/git-cliff" \
  CLIFF_CONFIG="$repository/presets/essentials/templates/cliff.yaml"
expect "tagless preview: succeeds" "$status" "0"
logged "tagless preview: the version starts at 0.1.0" "preview version: 0.1.0-alpha-$date-${head_sha:0:7}"
called "tagless preview: hands git-cliff its arguments through the changelog script" \
  ".: pnpm exec presetter run --template changelog -- --bumped-version --output $sandbox/runner-temp/bumped-version"
expect "tagless preview: the note lists the fixture's commit" \
  "$(grep -c 'something' "$sandbox/runner-temp/preview/notes.md")" "1"

publish MODE=preview PHASE=alpha GH_RELEASE_VIEW=0
called "preview: a rerun replaces the assets" \
  "gh release upload v$version $sandbox/runner-temp/preview/s-a-alpha-$date-${head_sha:0:7}.tgz $sandbox/runner-temp/preview/s-b-alpha-$date-${head_sha:0:7}.tgz --clobber"

publish MODE=preview DRY_RUN=true
expect "preview: a github-release dry run succeeds" "$status" "0"
uncalled "preview: a dry run creates no release" "gh release create"
uncalled "preview: a dry run uploads nothing" "gh release upload"

version="10.1.0-$date-${head_sha:0:7}"
publish MODE=preview PREVIEW_TARGET=registry
expect "preview: a registry preview succeeds" "$status" "0"
expect "preview: internal dependencies and peers are pinned to the exact preview version" \
  "$(jq -r '[.version, .dependencies["@s/b"], .peerDependencies["@s/b"]] | join(" ")' "$fixture/packages/a/package.json")" \
  "$version $version $version"
called "preview: npmjs packages publish to next with provenance" \
  ".: pnpm publish -r --filter ./packages/a --no-git-checks --access public --provenance --tag next"
called "preview: the private registry package publishes without, with public access" ".: pnpm publish -r --filter ./packages/b --no-git-checks --access public --tag next"
uncalled "preview: a registry preview makes no GitHub release" "gh release"

publish MODE=preview PREVIEW_TARGET=registry PHASE=beta DRY_RUN=true REPOSITORY_PRIVATE=true
called "preview: a registry dry run publishes with --dry-run under the phase" ".: pnpm publish -r --filter ./packages/a --filter ./packages/b --no-git-checks --access public --tag beta --dry-run"

# --- registry auth in the Publish step ----------------------------------------------------------------------------

export PNPM_ENV="$sandbox/pnpm-env"
publish MODE=republish PUBLISH_REGISTRY=https://npm.private.test REGISTRIES=https://npm.private.test \
  REGISTRY_TOKENS=https://npm.private.test=fake-publish-token ACTIONS_ID_TOKEN_REQUEST_URL='https://oidc.test/token?x=1'
expect "auth: the mode script inherits the token the step's auth exported" "$status $(grep -c '^REGISTRY_TOKEN_1=fake-publish-token$' "$PNPM_ENV")" "0 1"
# shellcheck disable=SC2016
expect "auth: pnpm reads an npmrc that holds only a reference to the token" "$(grep -c '^//npm.private.test/:_authToken=${REGISTRY_TOKEN_1}$' "$PNPM_ENV.npmrc") $(grep -c fake- "$PNPM_ENV.npmrc" || true)" "1 0"
called "auth: OIDC is tried first" "curl -fsSL --max-time 30 --retry 2 -H Accept: application/json -H Authorization: bearer  https://oidc.test/token?x=1&audience=https%3A%2F%2Fnpm.private.test"
expect "auth: the Publish step leaves no temporary npmrc" "$(find "$sandbox/runner-temp" -name 'registry-npmrc.*' | wc -l | tr -d ' ')" "0"
leaked=$(grep -F -- fake-publish-token "$log" | grep -cv '^::add-mask::' || true)
expect "auth: the token reaches the log only to be masked" "$leaked" "0"
unset PNPM_ENV

# the sourcing contract (PUB02 review): an EXIT trap the step set before sourcing is replaced, and the npmrc still goes
rm -rf "$sandbox/runner-temp/"*
trapped="$sandbox/trap-ran"
# shellcheck disable=SC2016
env -u ACTIONS_ID_TOKEN_REQUEST_URL HOME="$sandbox/home" RUNNER_TEMP="$sandbox/runner-temp" PATH="$sandbox/bin:$PATH" \
  GITHUB_ACTION_PATH="$action" REGISTRIES=https://npm.private.test REGISTRY_TOKENS=https://npm.private.test=fake-trap-token \
  bash --noprofile --norc -eo pipefail -c '
    trap "touch \"$2\"" EXIT
    auth=$(tr -d "\r" < "$1")
    eval "$auth"
    ls "$RUNNER_TEMP" | grep -c registry-npmrc
  ' trap "$shared/registry-auth.sh" "$trapped" > "$log" 2>&1 && status=0 || status=$?
expect "trap: the npmrc exists while the step runs" "$status $(tail -n 1 "$log")" "0 1"
expect "trap: an EXIT trap set before sourcing is replaced, as documented" "$([ -e "$trapped" ] && echo ran || echo replaced)" "replaced"
expect "trap: the temporary npmrc is still removed" "$(find "$sandbox/runner-temp" -type f | wc -l | tr -d ' ')" "0"

# --- which step sees which token (P2) ------------------------------------------------------------------------------

# the env lines that keep the raw token list from an install that authenticates nothing, and hand it to publish whole
expect "exposure: install gets registry-tokens only when registries lists a registry" \
  "$(grep -c "^        REGISTRY_TOKENS: \${{ inputs.registries != '' && inputs.registry-tokens || '' }}$" "$action/action.yaml")" "1"
# shellcheck disable=SC2016
expect "exposure: publish gets registry-tokens whole, for the registries its packages publish to" \
  "$(grep -c '^        REGISTRY_TOKENS: \${{ inputs.registry-tokens }}$' "$action/action.yaml")" "1"

export PNPM_ENV="$sandbox/pnpm-env"
oidc_url='https://oidc.test/token?x=1'
# seen: the token variables pnpm last inherited, the raw REGISTRY_TOKENS list included; auth_lines: its npmrc's auth lines
seen() { grep -E '^REGISTRY_TOKEN' "$PNPM_ENV" | tr '\n' ' ' || true; }
auth_lines() { grep -F ':_authToken=' "$PNPM_ENV.npmrc" 2> /dev/null | tr '\n' ' ' || true; }
# masked <case>: every fake token in the last log is only ever masked
masked() { expect "$1" "$(grep -F -- fake- "$log" | grep -cv '^::add-mask::' || true)" "0"; }

install_step="$(step 'Registry Auth and Dependencies Install')"
# install [<env>...]: runs the install step in the fixture, into $log and $calls
install() {
  : > "$calls"
  rm -f "$PNPM_ENV" "$PNPM_ENV.npmrc"
  rm -rf "$sandbox/runner-temp/"*
  status=0
  (cd "$fixture" && env -u ACTIONS_ID_TOKEN_REQUEST_URL -u pnpm_config_npmrc_auth_file -u pnpm_config_userconfig \
    -u npm_config_userconfig -u NPM_CONFIG_USERCONFIG \
    PATH="$sandbox/bin:$PATH" HOME="$sandbox/home" RUNNER_TEMP="$sandbox/runner-temp" FIXTURE="$fixture" \
    GITHUB_ACTION_PATH="$action" REGISTRIES='' OIDC_PATH='' OIDC_AUDIENCE='{origin}' REGISTRY_TOKENS='' \
    FROZEN=--frozen-lockfile INSTALL_ARGS='' "$@" \
    bash --noprofile --norc -eo pipefail -c "$install_step") > "$log" 2>&1 || status=$?
}
# publish_seen [<env>...]: runs the Publish step, recording what its pnpm calls inherit
publish_seen() {
  rm -f "$PNPM_ENV" "$PNPM_ENV.npmrc"
  publish "$@"
}
npm_token=https://registry.npmjs.org=fake-npm-token
jq '[.[] | select(.name == "@s/a")]' "$sandbox/ls.json" > "$sandbox/ls-a.json"

# presetter's release.yaml: no registries, the npmjs token in registry-tokens
install
expect "exposure: with no registries, install sees no token and no token list" "$status [$(seen)][$(auth_lines)]" "0 [][]"
called "exposure: with no registries, install still runs" ".: pnpm install --frozen-lockfile --prefer-offline"
install REGISTRY_TOKENS="$npm_token"
expect "exposure: a token list that reaches install with no registries is unset before pnpm runs" "$status [$(seen)]" "0 []"

publish_seen PNPM_LS="$sandbox/ls-a.json" REGISTRY_TOKENS="$npm_token" ACTIONS_ID_TOKEN_REQUEST_URL="$oidc_url"
expect "exposure: publish authenticates npmjs, a target registries does not list, from registry-tokens" \
  "$status [$(seen)]" "0 [REGISTRY_TOKEN_1=fake-npm-token ]"
# shellcheck disable=SC2016
expect "exposure: the npmjs auth line holds only a reference" "$(auth_lines)" '//registry.npmjs.org/:_authToken=${REGISTRY_TOKEN_1} '
logged "exposure: npmjs authenticates via its token" "registry.npmjs.org: authenticated via registry-tokens"
uncalled "exposure: npmjs gets oidc=off, so no ID-token fetch and no whoami" "curl"
called "exposure: the release still publishes to npmjs with provenance, where pnpm does trusted publishing itself" \
  ".: pnpm publish -r --filter ./packages/a --no-git-checks --access public --provenance --tag latest"
masked "exposure: the npmjs token reaches the log only to be masked"

publish_seen PNPM_LS="$sandbox/ls-a.json" REGISTRY_TOKENS='https://registry.npmjs.org=' ACTIONS_ID_TOKEN_REQUEST_URL="$oidc_url"
expect "exposure: an unset npm secret leaves publish anonymous, and it still runs" "$status [$(seen)][$(auth_lines)]" "0 [][]"
logged "exposure: the anonymous publish warns" "::warning::registry.npmjs.org: OIDC off and no token; continuing anonymously"
called "exposure: the anonymous publish still publishes, for pnpm's trusted publishing" \
  ".: pnpm publish -r --filter ./packages/a --no-git-checks --access public --provenance --tag latest"
uncalled "exposure: the anonymous publish fetches no ID token either" "curl"

# a theriety-style caller: its private registry in registries, with its token, and every package published there
theriety=(REGISTRIES=https://npm.private.test/ REGISTRY_TOKENS=$'https://npm.private.test=fake-private-token\nhttps://registry.npmjs.org=fake-npm-token')
install "${theriety[@]}" ACTIONS_ID_TOKEN_REQUEST_URL="$oidc_url"
# shellcheck disable=SC2016
expect "exposure: a theriety-style install authenticates its registry, and sees no other token" "$status [$(seen)][$(auth_lines)]" \
  '0 [REGISTRY_TOKEN_1=fake-private-token ][//npm.private.test/:_authToken=${REGISTRY_TOKEN_1} ]'
called "exposure: a theriety-style install tries OIDC first" \
  "curl -fsSL --max-time 30 --retry 2 -H Accept: application/json -H Authorization: bearer  $oidc_url&audience=https%3A%2F%2Fnpm.private.test"
masked "exposure: the theriety-style install masks its token"
install REGISTRIES=https://NPM.Private.Test:443/ REGISTRY_TOKENS=https://npm.private.test=fake-private-token
# shellcheck disable=SC2016
expect "auth: a registry typed with an uppercase host and its default port gets pnpm's normalised auth key" \
  "$status [$(auth_lines)]" '0 [//npm.private.test/:_authToken=${REGISTRY_TOKEN_1} ]'
publish_seen PNPM_LS="$sandbox/ls-a.json" "${theriety[@]}" ACTIONS_ID_TOKEN_REQUEST_URL="$oidc_url"
# shellcheck disable=SC2016
expect "exposure: a theriety-style publish authenticates its registry once, the listed origin covering the target" \
  "$status [$(seen)][$(auth_lines)]" '0 [REGISTRY_TOKEN_1=fake-private-token ][//npm.private.test/:_authToken=${REGISTRY_TOKEN_1} ]'
expect "exposure: a theriety-style publish still pins the lone registries origin" \
  "$(jq -r .publishConfig.registry "$fixture/packages/a/package.json")" "https://npm.private.test/"
masked "exposure: the theriety-style publish masks its token"

# a mixed repository: @s/a to npmjs, @s/b to its private registry by publishConfig, neither listed in registries
publish_seen REGISTRY_TOKENS=$'https://npm.private.test=fake-private-token\nhttps://registry.npmjs.org=fake-npm-token' \
  ACTIONS_ID_TOKEN_REQUEST_URL="$oidc_url"
expect "exposure: publish authenticates every target registry, each with its own token" \
  "$status [$(seen)]" "0 [REGISTRY_TOKEN_1=fake-private-token REGISTRY_TOKEN_2=fake-npm-token ]"
called "exposure: a private target still tries OIDC first" \
  "curl -fsSL --max-time 30 --retry 2 -H Accept: application/json -H Authorization: bearer  $oidc_url&audience=https%3A%2F%2Fnpm.private.test"
uncalled "exposure: the npmjs target skips OIDC" "audience=https%3A%2F%2Fregistry.npmjs.org"
masked "exposure: the mixed publish masks both tokens"

# the appended targets never change where a package goes: registries, as the caller gave it, still routes @s/b
prepare='jq ".publishConfig.registry = \"https://registry.npmjs.org/\"" packages/a/package.json > m && mv m packages/a/package.json
  jq "del(.publishConfig)" packages/b/package.json > m && mv m packages/b/package.json' \
  publish_seen REGISTRIES=https://npm.private.test REGISTRY_TOKENS="$npm_token"
expect "exposure: an npmjs target appended to a lone registries origin leaves the unconfigured package on that origin" \
  "$status $(jq -r .publishConfig.registry "$fixture/packages/b/package.json")" "0 https://npm.private.test/"
called "exposure: the npmjs package still publishes with provenance" \
  ".: pnpm publish -r --filter ./packages/a --no-git-checks --access public --provenance --tag latest"
# the private line has no token (anonymous), but still takes number 1
expect "exposure: the npmjs target was authenticated alongside" "$(seen)" "REGISTRY_TOKEN_2=fake-npm-token "

# a github-release preview publishes nowhere, and a republish never to npmjs, so neither authenticates npmjs
publish_seen MODE=preview PHASE=alpha REGISTRY_TOKENS="$npm_token"
expect "exposure: a github-release preview packs with no token" "$status [$(seen)]" "0 []"
publish_seen MODE=republish PUBLISH_REGISTRY=https://npm.private.test REGISTRY_TOKENS="$npm_token"
expect "exposure: a republish never authenticates npmjs" "[$(seen)]" "[]"
# a plan that fails in targets.sh stops right after its pnpm ls, so that call's environment is the one recorded
publish_seen PNPM_LS="$sandbox/ls-gone.json" REGISTRY_TOKENS="$npm_token"
expect "exposure: targets.sh runs pnpm with no token list, and a failing plan stops before any auth" \
  "$([ "$status" -ne 0 ] && echo fails) [$(seen)] $(tail -n 1 "$calls")" "fails [REGISTRY_TOKENS= ] .: pnpm ls -r --depth -1 --json"
unset PNPM_ENV

leaked=$(grep -cF -- ghs_simulatedSecretToken "$log" || true)
expect "auth: the GitHub token never reaches the log" "$leaked" "0"

# --- tag mode: a GitHub release a maintainer published (release-tag) ----------------------------------------------

validate MODE=release RELEASE_TAG=v10.1.0
expect "tag validate: a full release takes a plain tag" "$status" "0"
validate MODE=preview RELEASE_TAG=v10.1.0-rc.1
expect "tag validate: a prerelease takes a suffixed tag" "$status" "0"
validate MODE=preview RELEASE_TAG=v10.1.0
expect "tag validate: a prerelease with a plain tag is refused before the build (D3)" "$status" "1"
logged "tag validate: the refusal says to publish a full release instead" "::error::v10.1.0 is a stable version on a prerelease"
for tag in 10.1.0 v10.1 v10.1.0+build.1 'v10.1.0 '; do
  validate RELEASE_TAG="$tag"
  expect "tag validate: '$tag' is not a v<semver> tag" "$status" "1"
done
validate MODE=republish PUBLISH_REGISTRY=https://npm.private.test RELEASE_TAG=v10.1.0
expect "tag validate: republish takes no release-tag" "$status" "1"
validate MODE=preview PREVIEW_TARGET=registry RELEASE_TAG=v10.1.0-rc.1
expect "tag validate: a tag-mode preview goes to its GitHub release only" "$status" "1"
# shellcheck disable=SC2016
expect "tag action structure: release-tag reaches the validation and the Publish step" \
  "$(grep -c '^        RELEASE_TAG: \${{ inputs.release-tag }}$' "$action/action.yaml")" "2"

# a hand-made release needs no Release PR title, so the tagged commit is an ordinary one
commit_as 'feat: tagged by hand'
git -C "$fixture" tag v10.1.0
prereleases=$'v10.1.0-2026-11-01-abcdef1\nv10.1.0-rc.1\nv10.0.0-beta.1\nv10.2.0-alpha-2026-11-02-1234567\nv10.2.0-rc.1'
publish RELEASE_TAG=v10.1.0 GH_PRERELEASES="$prereleases"
expect "tag release: a stable full release succeeds" "$status" "0"
uncalled "tag release: no Release PR lookup" "gh api"
uncalled "tag release: no tree check fetch" "git fetch -q origin $head_sha"
uncalled "tag release: no tag is created" "git tag"
uncalled "tag release: no tag is pushed" "git push --no-verify -q origin v"
called "tag release: publishes to latest, with provenance on npmjs" \
  ".: pnpm publish -r --filter ./packages/a --no-git-checks --access public --provenance --tag latest"
called "tag release: the private registry package publishes without" ".: pnpm publish -r --filter ./packages/b --no-git-checks --access public --tag latest"
called "tag release: takes the tag's changelog section" \
  ".: pnpm exec presetter run --template changelog -- --current --strip all --output $sandbox/runner-temp/release-notes.md"
expect "tokenless: tag release runs the changelog script without the GitHub token" "$(grep '^exec ' "$calls.token" | sort -u)" "exec unset unset"
called "tag release: rewrites the release note" "gh release edit v10.1.0 --notes-file $sandbox/runner-temp/release-notes.md"
uncalled "tag release: creates no GitHub release" "github-release-from-changelog"
uncalled "tag release: leaves the maintainer's prerelease flag alone" "--prerelease"
called "tag release: prunes a dated preview of the version (D6)" "gh release delete v10.1.0-2026-11-01-abcdef1 --yes"
called "tag release: prunes a hand-made prerelease of the version (D6)" "gh release delete v10.1.0-rc.1 --yes"
called "tag release: prunes an older prerelease (D6)" "gh release delete v10.0.0-beta.1 --yes"
uncalled "tag release: keeps newer prereleases, dated or not (R11)" "gh release delete v10.2.0"
called "tag release: deletes releases/next" "git push --no-verify -q origin --delete releases/next"

publish RELEASE_TAG=v10.1.0
expect "tag release: a rerun succeeds" "$status" "0"
called "tag release: a rerun calls pnpm publish -r again" \
  ".: pnpm publish -r --filter ./packages/a --no-git-checks --access public --provenance --tag latest"
called "tag release: a rerun rewrites the note again" "gh release edit v10.1.0 --notes-file $sandbox/runner-temp/release-notes.md"
uncalled "tag release: a rerun with nothing left to prune deletes nothing" "gh release delete"
uncalled "tag release: a rerun pushes no tag" "git tag"

publish RELEASE_TAG=v10.1.0 DRY_RUN=true GH_PRERELEASES=v10.1.0-rc.1
expect "tag release: a dry run succeeds" "$status" "0"
logged "tag release: a dry run prints the note rewrite" "dry-run: would run: gh release edit v10.1.0 --notes-file"
logged "tag release: a dry run prints the prune" "dry-run: would run: gh release delete v10.1.0-rc.1 --yes"
uncalled "tag release: a dry run edits no release" "gh release edit"
uncalled "tag release: a dry run deletes no release" "gh release delete"

# a draft is never published, so the prune leaves it for its maintainer, as it does a full release
releases='[{"tagName":"v10.1.0-rc.2","isPrerelease":true,"isDraft":true},
  {"tagName":"v10.1.0-rc.1","isPrerelease":true,"isDraft":false},
  {"tagName":"v10.0.0","isPrerelease":false,"isDraft":false}]'
publish RELEASE_TAG=v10.1.0 GH_RELEASES="$releases"
called "tag release: prunes a published prerelease of the version" "gh release delete v10.1.0-rc.1 --yes"
uncalled "tag release: keeps a draft prerelease" "gh release delete v10.1.0-rc.2"
uncalled "tag release: keeps a full release" "gh release delete v10.0.0 --yes"

# releases/next is deleted only while it carries the released version, as it may already hold the next Release PR
next_sha=$(
  cd "$fixture"
  blob=$(jq '.version = "10.2.0"' package.json | git hash-object -w --stdin)
  tree=$({ git ls-tree HEAD | grep -v $'\tpackage.json$'; printf '100644 blob %s\tpackage.json\n' "$blob"; } | git mktree)
  git commit-tree "$tree" -p HEAD -m 'chore(release): publish v10.2.0'
)
publish RELEASE_TAG=v10.1.0 GIT_NEXT="$head_sha"
called "tag release: reads releases/next" "git fetch -q origin releases/next"
called "tag release: deletes a releases/next that carries the version" "git push --no-verify -q origin --delete releases/next"
publish RELEASE_TAG=v10.1.0 GIT_NEXT="$next_sha"
expect "tag release: a releases/next of a newer version succeeds" "$status" "0"
uncalled "tag release: keeps a releases/next that carries a newer version" "git push --no-verify -q origin --delete releases/next"
logged "tag release: says why releases/next is kept" "::notice::releases/next carries 10.2.0, not 10.1.0, so it is kept"
publish RELEASE_TAG=v10.1.0 GIT_NEXT=''
expect "tag release: a missing releases/next succeeds" "$status" "0"
uncalled "tag release: a missing releases/next is not deleted" "git push --no-verify -q origin --delete releases/next"
unlogged "tag release: a missing releases/next needs no notice" "releases/next carries"
publish RELEASE_TAG=v10.1.0 DRY_RUN=true
logged "tag release: a dry run prints the releases/next deletion" "dry-run: would run: git_remote push --no-verify -q origin --delete releases/next"
uncalled "tag release: a dry run deletes no branch" "git push --no-verify -q origin --delete releases/next"
publish RELEASE_TAG=v10.1.0 DRY_RUN=true GIT_NEXT="$next_sha"
unlogged "tag release: a dry run keeps a releases/next of a newer version" "would run: git_remote push --no-verify -q origin --delete releases/next"

# a full release of a suffixed version goes to npm under its phase (D3), and prunes nothing
git -C "$fixture" tag v10.1.0-rc.1
# shellcheck disable=SC2016 # expanded by the prepare eval
suffixed='for p in a b; do jq ".version = \"10.1.0-rc.1\"" packages/$p/package.json > m && mv m packages/$p/package.json; done'
prepare="$suffixed" publish RELEASE_TAG=v10.1.0-rc.1 GH_PRERELEASES="$prereleases"
expect "tag release: a suffixed full release succeeds" "$status" "0"
called "tag release: a suffixed full release goes to its phase's dist-tag" \
  ".: pnpm publish -r --filter ./packages/a --no-git-checks --access public --provenance --tag rc"
called "tag release: a suffixed note takes the commits since the last stable tag" \
  ".: pnpm exec presetter run --template changelog -- --unreleased --tag v10.1.0-rc.1 --strip all --output $sandbox/runner-temp/release-notes.md"
called "tag release: a suffixed note is rewritten" "gh release edit v10.1.0-rc.1 --notes-file $sandbox/runner-temp/release-notes.md"
uncalled "tag release: a suffixed full release prunes nothing" "gh release list"
uncalled "tag release: a suffixed full release stays a full release" "--prerelease"
# a rerun once a later stable tag exists: git-cliff finds no commits for the suffixed version
prepare="$suffixed" publish RELEASE_TAG=v10.1.0-rc.1 CLIFF_EMPTY=1
expect "tag release: a rerun with no commits for its note succeeds" "$status" "0"
uncalled "tag release: an empty note leaves the release's note alone" "gh release edit"
logged "tag release: an empty note is noticed" "::notice::git-cliff lists no commits for v10.1.0-rc.1"

# the version check (R2): a tag on a commit the Release PR did not prepare
git -C "$fixture" tag v10.2.0
publish RELEASE_TAG=v10.2.0
expect "tag release: a tag above the package versions fails" "$status" "1"
logged "tag release: the mismatch names the package and the fix" "::error::@s/a is 10.1.0, not 10.2.0: merge the Release PR for v10.2.0"
uncalled "tag release: a mismatch publishes nothing" "pnpm publish"
uncalled "tag release: a mismatch rewrites no note" "gh release edit"
prepare='jq ".version = \"10.0.0\"" packages/b/package.json > m && mv m packages/b/package.json' publish RELEASE_TAG=v10.1.0
expect "tag release: one package behind fails" "$status" "1"
logged "tag release: the mismatch names that package" "::error::@s/b is 10.0.0, not 10.1.0"
git -C "$fixture" tag v10.0.9 HEAD~1
publish RELEASE_TAG=v10.0.9
expect "tag release: a tag on another commit fails" "$status" "1"
logged "tag release: the error says where the tag is" "::error::v10.0.9 is on $(git -C "$fixture" rev-parse HEAD~1), not on the checked-out commit"
uncalled "tag release: a tag on another commit publishes nothing" "pnpm publish"
publish RELEASE_TAG=v10.9.9
expect "tag release: a tag missing from the checkout fails" "$status" "1"
logged "tag release: the missing tag error says to fetch the history" "::error::v10.9.9 is not on the checked-out commit"

# a prerelease: tarballs at the tag's own version, onto the maintainer's release (R4)
git -C "$fixture" tag v10.2.0-beta.1
tag_url="https://github.com/owner/repo/releases/download/v10.2.0-beta.1"
publish MODE=preview RELEASE_TAG=v10.2.0-beta.1
expect "tag preview: a prerelease succeeds" "$status" "0"
logged "tag preview: the version is the tag's" "preview version: 10.2.0-beta.1"
uncalled "tag preview: no dated version is computed" "--bumped-version"
expect "tag preview: internal dependencies and peers point at the sibling tarballs, named <pkg>-<version>.tgz" \
  "$(jq -r '[.version, .dependencies["@s/b"], .peerDependencies["@s/b"]] | join(" ")' "$fixture/packages/a/package.json")" \
  "10.2.0-beta.1 $tag_url/s-b-10.2.0-beta.1.tgz $tag_url/s-b-10.2.0-beta.1.tgz"
called "tag preview: uploads the tarballs onto the release" \
  "gh release upload v10.2.0-beta.1 $sandbox/runner-temp/preview/s-a-10.2.0-beta.1.tgz $sandbox/runner-temp/preview/s-b-10.2.0-beta.1.tgz --clobber"
called "tag preview: the note takes the commits since the last stable tag" \
  ".: pnpm exec presetter run --template changelog -- --unreleased --tag v10.2.0-beta.1 --strip all --output $sandbox/runner-temp/changelog.md"
called "tag preview: rewrites the note" "gh release edit v10.2.0-beta.1 --notes-file $sandbox/runner-temp/preview/notes.md"
expect "tag preview: the note's install list names the tag's tarballs" \
  "$(grep -c -- "- \`@s/[ab]\`: $tag_url/s-[ab]-10.2.0-beta.1.tgz" "$sandbox/runner-temp/preview/notes.md")" "2"
uncalled "tag preview: creates no release" "gh release create"
uncalled "tag preview: publishes nothing to a registry" "pnpm publish"
publish MODE=preview RELEASE_TAG=v10.2.0-beta.1 GH_RELEASE_VIEW=0
called "tag preview: a rerun replaces the assets" \
  "gh release upload v10.2.0-beta.1 $sandbox/runner-temp/preview/s-a-10.2.0-beta.1.tgz $sandbox/runner-temp/preview/s-b-10.2.0-beta.1.tgz --clobber"
uncalled "tag preview: a rerun creates no release" "gh release create"
publish MODE=preview RELEASE_TAG=v10.2.0-beta.1 DRY_RUN=true
expect "tag preview: a dry run succeeds" "$status" "0"
uncalled "tag preview: a dry run uploads nothing" "gh release upload"
uncalled "tag preview: a dry run edits no note" "gh release edit"
publish MODE=preview RELEASE_TAG=v10.2.0-beta.1 CLIFF_EMPTY=1
expect "tag preview: a rerun with no commits for its note succeeds" "$status" "0"
called "tag preview: an empty note still uploads the tarballs" \
  "gh release upload v10.2.0-beta.1 $sandbox/runner-temp/preview/s-a-10.2.0-beta.1.tgz $sandbox/runner-temp/preview/s-b-10.2.0-beta.1.tgz --clobber"
uncalled "tag preview: an empty note leaves the release's note alone" "gh release edit"
logged "tag preview: an empty note is noticed" "::notice::git-cliff lists no commits for v10.2.0-beta.1"

# the prerelease refusals (R2, D3), each before anything is packed
publish MODE=preview RELEASE_TAG=v10.1.0
expect "tag preview: a plain tag is refused (D3)" "$status" "1"
logged "tag preview: the plain-tag refusal says to publish a full release" "::error::v10.1.0 is a stable version on a prerelease"
uncalled "tag preview: a plain tag packs nothing" "pnpm pack"
git -C "$fixture" tag v10.0.0-rc.1
publish MODE=preview RELEASE_TAG=v10.0.0-rc.1
expect "tag preview: a prerelease below the root version is refused" "$status" "1"
logged "tag preview: the refusal names both versions" "::error::v10.0.0-rc.1 is a prerelease of 10.0.0, below the root package.json version 10.1.0"
uncalled "tag preview: a prerelease below the root version packs nothing" "pnpm pack"
# the cores compare, so a suffixed root takes a later prerelease of its own core, and still refuses a lower core
# shellcheck disable=SC2016 # expanded by the prepare eval
suffixed_root='jq ".version = \"10.2.0-alpha.0\"" package.json > m && mv m package.json'
prepare="$suffixed_root" publish MODE=preview RELEASE_TAG=v10.2.0-beta.1
expect "tag preview: a prerelease of a suffixed root's core is taken" "$status" "0"
logged "tag preview: a suffixed root keeps the tag's version" "preview version: 10.2.0-beta.1"
prepare="$suffixed_root" publish MODE=preview RELEASE_TAG=v10.1.0-rc.1
expect "tag preview: a prerelease below a suffixed root's core is refused" "$status" "1"
logged "tag preview: the refusal names the root's core" "::error::v10.1.0-rc.1 is a prerelease of 10.1.0, below the root package.json version 10.2.0"
publish MODE=preview RELEASE_TAG=v10.2.0-beta.1 PREVIEW_TARGET=registry
expect "tag preview: a registry target is refused" "$status" "1"
uncalled "tag preview: a registry target publishes nothing" "pnpm publish"
git -C "$fixture" tag v10.1.0-rc.9 HEAD~1
publish MODE=preview RELEASE_TAG=v10.1.0-rc.9
expect "tag preview: a tag on another commit is refused" "$status" "1"
uncalled "tag preview: a tag on another commit packs nothing" "pnpm pack"

# --- release.yaml and preview.yaml called from a private-registry repository ---------------------------------------

# both take publish.yaml's inputs for the runner, the runtime and the registries, and pass each one through, so a
# repository that installs from, or publishes to, its own registry can call them as they are
release_workflow="$repository/.github/workflows/release.yaml"
preview_workflow="$repository/.github/workflows/preview.yaml"
# caller_passed <workflow.yaml> <name>...: the names among the given that the workflow passes straight through
caller_passed() { local file=$1; shift; passed "$file" | grep -xE "($(IFS='|'; echo "$*"))" | sort | tr '\n' ' '; }
release_inputs=(install-args node-version publish-registry registries registry-oidc-audience registry-oidc-path)
preview_inputs=(install-args node-version registries registry-tokens)
expect "caller release.yaml: declares the tag, the runner, its timeout and publish.yaml's registry inputs, and both secrets" \
  "$(declared "$release_workflow" | sort | tr '\n' ',')" \
  "input install-args,input node-version,input publish-registry,input registries,input registry-oidc-audience,input registry-oidc-path,input runner,input tag,input timeout-minutes,secret NPM_AUTH_TOKEN,secret registry-tokens,"
expect "caller release.yaml: passes each registry input straight through to the action" \
  "$(caller_passed "$release_workflow" "${release_inputs[@]}")" "$(printf '%s ' "${release_inputs[@]}")"
# a preview holds no id-token: write and publishes to no registry, so OIDC and publish-registry would do nothing there
expect "caller preview.yaml: declares the runner, its timeout and the install's registry inputs, and registry-tokens" \
  "$(declared "$preview_workflow" | sort | tr '\n' ',')" \
  "input dry-run,input install-args,input node-version,input phase,input registries,input runner,input timeout-minutes,secret registry-tokens,"
expect "caller preview.yaml: passes each one, and registry-tokens, straight through to the action" \
  "$(caller_passed "$preview_workflow" "${preview_inputs[@]}")" "$(printf '%s ' "${preview_inputs[@]}")"
# the empty value each input takes on a release or dispatch, or from a caller that passes nothing, is the action's
# default, as before; runner and timeout-minutes, the job's own, fall back to what the job had before
publish_runs_on=$(grep '^    runs-on: ' "$workflow")
for name in release preview; do
  file="$repository/.github/workflows/$name.yaml"
  if [ "$name" = release ]; then names=("${release_inputs[@]}"); else names=("${preview_inputs[@]}"); fi
  expect "caller $name.yaml: each registry input defaults as the action does" \
    "$(defaults "$action/action.yaml" "$file" | tr ' ' '\n' | grep -E "^[+-]($(IFS='|'; echo "${names[*]}"))=" || true)" ""
  expect "caller $name.yaml: the runner and its timeout default to ubuntu-latest and GitHub's 360 minutes" \
    "$(awk '/^  workflow_call:$/ { on = 1; next } on && /^[^ #]/ { exit } on && /^      (runner|timeout-minutes):$/ { name = $1 }
      name && /^        default: / { printf "%s%s ", name, $2; name = "" }' "$file")" "runner:ubuntu-latest timeout-minutes:360 "
  expect "caller $name.yaml: parses the runner with publish.yaml's own runs-on line, empty taking ubuntu-latest" \
    "$(grep -cxF -- "$publish_runs_on" "$file")" "1"
  # shellcheck disable=SC2016
  expect "caller $name.yaml: an empty timeout, as on its own events, keeps GitHub's 360 minutes" \
    "$(grep -cxF '    timeout-minutes: ${{ inputs.timeout-minutes || 360 }}' "$file")" "1"
done

# release_tokens <registry-tokens> <NPM_AUTH_TOKEN>: the registry-tokens value release.yaml hands the action for those
# secrets, as GitHub renders its block
release_tokens() {
  local block
  block=$(awk '/^          registry-tokens: \|-$/ { on = 1; next } on && /^            / { print substr($0, 13); next } on { exit }' "$release_workflow")
  # shellcheck disable=SC2016
  block=${block//'${{ secrets.registry-tokens }}'/$1}
  # shellcheck disable=SC2016
  block=${block//'${{ secrets.NPM_AUTH_TOKEN }}'/$2}
  printf '%s' "$block"
}
export PNPM_ENV="$sandbox/pnpm-env"
# leaks: the fake tokens the last log holds other than in an ::add-mask:: line
leaks() { grep -F -- fake- "$log" | grep -cv '^::add-mask::' || true; }
npm_publish='.: pnpm publish -r --filter ./packages/a --no-git-checks --access public --provenance --tag latest'
# presetter's own release, or an npm caller that passes nothing: NPM_AUTH_TOKEN is the npmjs token, as before
publish_seen RELEASE_TAG=v10.1.0 PNPM_LS="$sandbox/ls-a.json" REGISTRY_TOKENS="$(release_tokens '' fake-npm-token)" \
  ACTIONS_ID_TOKEN_REQUEST_URL="$oidc_url"
expect "caller tokens: with no registry-tokens, NPM_AUTH_TOKEN authenticates npmjs for a provenance publish, as before" \
  "$status [$(seen)] $(grep -cxF -- "$npm_publish" "$calls") $(leaks)" "0 [REGISTRY_TOKEN_1=fake-npm-token ] 1 0"
publish_seen RELEASE_TAG=v10.1.0 PNPM_LS="$sandbox/ls-a.json" REGISTRY_TOKENS="$(release_tokens '' '')" \
  ACTIONS_ID_TOKEN_REQUEST_URL="$oidc_url"
expect "caller tokens: with neither secret, the caller's line comes first and npmjs is left to trusted publishing, as before" \
  "[$(release_tokens '' '' | tr '\n' '|')] $status [$(seen)] $(grep -c 'registry.npmjs.org: OIDC off and no token' "$log")" \
  "[|https://registry.npmjs.org=] 0 [] 1"
publish_seen RELEASE_TAG=v10.1.0 PNPM_LS="$sandbox/ls-a.json" ACTIONS_ID_TOKEN_REQUEST_URL="$oidc_url" \
  REGISTRY_TOKENS="$(release_tokens https://registry.npmjs.org=fake-caller-npm-token '')"
expect "caller tokens: an unset NPM_AUTH_TOKEN never shadows an npmjs line in registry-tokens" "$status [$(seen)] $(leaks)" \
  "0 [REGISTRY_TOKEN_1=fake-caller-npm-token ] 0"
publish_seen RELEASE_TAG=v10.1.0 PNPM_LS="$sandbox/ls-a.json" ACTIONS_ID_TOKEN_REQUEST_URL="$oidc_url" \
  REGISTRY_TOKENS="$(release_tokens https://registry.npmjs.org=fake-caller-npm-token fake-npm-token)"
expect "caller tokens: an npmjs line in registry-tokens overrides NPM_AUTH_TOKEN" "$status [$(seen)] $(leaks)" \
  "0 [REGISTRY_TOKEN_1=fake-caller-npm-token ] 0"

# a private-registry monorepo in tag mode: its registry in registries with oidc=off, every package published there; the
# job grants id-token: write, but oidc=off asks GitHub for no ID token
private_caller=(PUBLISH_REGISTRY=https://npm.private.test 'REGISTRIES=https://npm.private.test oidc=off'
  "REGISTRY_TOKENS=$(release_tokens https://npm.private.test=fake-private-token '')" ACTIONS_ID_TOKEN_REQUEST_URL="$oidc_url")
install "${private_caller[@]:1}"
# shellcheck disable=SC2016
expect "caller private: install authenticates its registry by token alone, and sees no other" \
  "$status [$(seen)][$(auth_lines)] $(grep -c curl "$calls" || true) $(leaks)" \
  '0 [REGISTRY_TOKEN_1=fake-private-token ][//npm.private.test/:_authToken=${REGISTRY_TOKEN_1} ] 0 0'
prepare="$suffixed" publish_seen MODE=preview RELEASE_TAG=v10.1.0-rc.1 "${private_caller[@]}"
prerelease="$status $(grep -c ': pnpm pack ' "$calls") $(grep -c 'pnpm publish' "$calls" || true) $(grep -cxF \
  "gh release upload v10.1.0-rc.1 $sandbox/runner-temp/preview/s-a-10.1.0-rc.1.tgz $sandbox/runner-temp/preview/s-b-10.1.0-rc.1.tgz --clobber" "$calls")"
publish_seen RELEASE_TAG=v10.1.0 "${private_caller[@]}"
expect "caller private: a full release publishes every package to publish-registry under latest, by token, with no provenance; a prerelease still uploads its tarballs" \
  "$status [$(seen)] $(grep -cxF '.: pnpm publish -r --filter ./packages/a --filter ./packages/b --no-git-checks --access public --tag latest' "$calls") $(jq -r .publishConfig.registry "$fixture/packages/a/package.json" "$fixture/packages/b/package.json" | tr '\n' ' ')$(grep -c curl "$calls" || true) $(leaks) | $prerelease" \
  "0 [REGISTRY_TOKEN_1=fake-private-token ] 1 https://npm.private.test/ https://npm.private.test/ 0 0 | 0 2 0 1"
unset PNPM_ENV

# R9: with release-tag empty, the dated preview is #69's byte for byte: its calls, log, note, tarballs and manifests
# snapshot: the last run's outputs, with the sandbox, commit, date and pnpm version as placeholders
snapshot() {
  {
    echo '## calls'; cat "$calls"
    echo '## log'; cat "$log"
    echo '## notes'; cat "$sandbox/runner-temp/preview/notes.md"
    echo '## tarballs'; ls "$sandbox/runner-temp/preview"
    echo '## a'; cat "$fixture/packages/a/package.json"
    echo '## b'; cat "$fixture/packages/b/package.json"
  } | sed -e "s|$sandbox|<sandbox>|g" -e "s|$head_sha|<sha>|g" -e "s|${head_sha:0:7}|<short>|g" -e "s|$date|<date>|g" \
    -e "s|pnpm@$pnpm_version|pnpm@<pnpm>|g"
}
date="$(TZ=UTC git -C "$fixture" show -s --format=%cd --date=format-local:%Y-%m-%d HEAD)"
dated69=$(cat << 'EOF'
## calls
.: pnpm exec presetter run --template changelog -- --bumped-version --output <sandbox>/runner-temp/bumped-version
.: pnpm ls -r --depth -1 --json
.: pnpm exec presetter run --template changelog -- --unreleased --tag v10.1.0-alpha-<date>-<short> --strip all --output <sandbox>/runner-temp/changelog.md
packages/a: pnpm pack --pack-destination <sandbox>/runner-temp/preview
packages/b: pnpm pack --pack-destination <sandbox>/runner-temp/preview
gh release view v10.1.0-alpha-<date>-<short>
gh release create v10.1.0-alpha-<date>-<short> <sandbox>/runner-temp/preview/s-a-alpha-<date>-<short>.tgz <sandbox>/runner-temp/preview/s-b-alpha-<date>-<short>.tgz --target <sha> --prerelease --title v10.1.0-alpha-<date>-<short> --notes-file <sandbox>/runner-temp/preview/notes.md
## log
❯ Running changelog...
preview version: 10.1.0-alpha-<date>-<short>
❯ Running changelog...
## notes
### Features

## Install

Install the tarballs you need by URL; each one pulls in its sibling tarballs from this release. pnpm also needs `blockExoticSubdeps: false` and the packages they peer on listed directly. See https://presetter.dev/docs/introduction/pre-releases for npm, pnpm and Bun, upgrades and switching back to a stable release.

- `@s/a`: https://github.com/owner/repo/releases/download/v10.1.0-alpha-<date>-<short>/s-a-alpha-<date>-<short>.tgz
- `@s/b`: https://github.com/owner/repo/releases/download/v10.1.0-alpha-<date>-<short>/s-b-alpha-<date>-<short>.tgz
## tarballs
notes.md
s-a-alpha-<date>-<short>.tgz
s-b-alpha-<date>-<short>.tgz
## a
{
  "name": "@s/a",
  "version": "10.1.0-alpha-<date>-<short>",
  "dependencies": {
    "@s/b": "https://github.com/owner/repo/releases/download/v10.1.0-alpha-<date>-<short>/s-b-alpha-<date>-<short>.tgz",
    "other": "^1.0.0"
  },
  "peerDependencies": {
    "@s/b": "https://github.com/owner/repo/releases/download/v10.1.0-alpha-<date>-<short>/s-b-alpha-<date>-<short>.tgz"
  },
  "packageManager": "pnpm@<pnpm>"
}
## b
{
  "name": "@s/b",
  "version": "10.1.0-alpha-<date>-<short>",
  "publishConfig": {
    "registry": "https://npm.private.test/"
  },
  "packageManager": "pnpm@<pnpm>"
}
EOF
)
publish MODE=preview PHASE=alpha RELEASE_TAG=''
expect "R9: an empty release-tag keeps #69's dated preview byte for byte" "$(snapshot)" "$dated69"
publish MODE=preview PHASE=alpha
expect "R9: so does a caller that sets no release-tag at all" "$(snapshot)" "$dated69"

# --- W1: a standalone repository with a public nested fixture, end to end ----------------------------------------

# the modes run against real pnpm's list here (PNPM_LS empty), in a repository with no pnpm-workspace.yaml
monorepo_fixture="$fixture"
monorepo_head="$head_sha"
fixture="$sandbox/standalone-repo"
manifest "$fixture" '{"name":"solo","version":"1.0.0"}'
manifest "$fixture/test/fixtures/app" '{"name":"fixture-app","version":"0.0.1"}'
(
  cd "$fixture"
  git init -q -b main
  git config user.email simulate@example.com
  git config user.name simulate
  git config commit.gpgsign false
  git add -A
  git commit -q -m 'chore(release): publish v1.0.0 (#1)'
)
head_sha="$(git -C "$fixture" rev-parse HEAD)"
publish PNPM_LS=''
expect "W1: a standalone release succeeds" "$status" "0"
called "W1: the release publishes the root alone, named by its directory" \
  ".: pnpm publish -r --filter . --no-git-checks --access public --provenance --tag latest"
uncalled "W1: the release never names the nested fixture" "fixture"
git -C "$fixture" tag v1.0.0
publish PNPM_LS='' RELEASE_TAG=v1.0.0
expect "W1: tag mode does not version-check the nested fixture" "$status" "0"
unlogged "W1: tag mode raises no version mismatch" "fixture-app is 0.0.1"
publish PNPM_LS='' MODE=preview
expect "W1: a standalone preview succeeds" "$status" "0"
called "W1: the preview packs the root" ".: pnpm pack --pack-destination $sandbox/runner-temp/preview"
uncalled "W1: the preview never packs the nested fixture" "test/fixtures/app: pnpm pack"
publish PNPM_LS='' MODE=preview PREVIEW_TARGET=registry
called "W1: a registry preview publishes the root alone" ".: pnpm publish -r --filter . --no-git-checks --access public --provenance --tag next"
publish PNPM_LS='' MODE=republish PUBLISH_REGISTRY=https://npm.private.test
expect "W1: a standalone republish succeeds" "$status" "0"
uncalled "W1: the republish never touches the nested fixture" "test/fixtures/app"
fixture="$monorepo_fixture"
head_sha="$monorepo_head"

# --- D7: every reusable workflow runs its action from its own commit -----------------------------------------------

# checkouts <workflow or action.yaml>: one `<step>|<uses>|<persist-credentials>|<repository>|<ref>|<path>|<sparse>|<cone>`
# line per step that uses actions/checkout, `-` for a key it does not set, numbering every step from 1
checkouts() {
  awk '
    function flush() {
      if (uses ~ /^actions\/checkout@/) print n "|" uses "|" pc "|" repo "|" ref "|" path "|" sparse "|" cone
      uses = ""; pc = repo = ref = path = sparse = cone = "-"
    }
    BEGIN { pc = repo = ref = path = sparse = cone = "-" }
    /^(    |      )- / { flush(); n++ }
    { line = $0; sub(/^ *(- )?/, "", line) }
    line ~ /^uses: / { uses = substr(line, 7) }
    line ~ /^persist-credentials: / { pc = substr(line, 22) }
    line ~ /^repository: / { repo = substr(line, 13) }
    line ~ /^ref: / { ref = substr(line, 6) }
    line ~ /^path: / { path = substr(line, 7) }
    line ~ /^sparse-checkout: / { sparse = substr(line, 18) }
    line ~ /^sparse-checkout-cone-mode: / { cone = substr(line, 28) }
    END { flush() }
  ' "$1"
}
# step_index <file> <pattern>: the number of the first step with a line matching the pattern
step_index() { awk -v pattern="$2" '/^(    |      )- / { n++ } $0 ~ pattern { print n; exit }' "$1"; }
# shellcheck disable=SC2016
self='|actions/checkout@v7|false|${{ job.workflow_repository }}|${{ job.workflow_sha }}|.presetter|/.github/actions/|false'
for name in preview publish quality release; do
  file="$repository/.github/workflows/$name.yaml"
  action_name=publish
  [ "$name" != quality ] || action_name=quality
  expect "D7 $name.yaml: checks its own commit out sparsely into .presetter, with no stored credentials" \
    "$(checkouts "$file" | grep -c -- "$self\$")" "1"
  expect "D7 $name.yaml: checks the caller's repository out first, then itself, then excludes it, then runs the action" \
    "$(step_index "$file" '^ +- name: Code Checkout$') < $(step_index "$file" 'repository: [$][{][{] job[.]workflow_repository') < $(step_index "$file" '^ +- name: Presetter Exclusion$') < $(step_index "$file" "uses: \\./\\.presetter/\\.github/actions/$action_name\$")" \
    "$([ "$name" = release ] && echo '2 < 3 < 4 < 5' || echo '1 < 2 < 3 < 4')"
  [ "$name" = release ] && expect "D7 release.yaml: the resolve step still comes first" "$(step_index "$file" '^ +- id: release$')" "1"
  expect "D7 $name.yaml: runs the action from .presetter, never from the caller's checkout or a static pin" \
    "$(grep -c "^        uses: ./.presetter/.github/actions/$action_name$" "$file") $(grep -cE 'uses: (\./\.github/actions/|alvis/presetter/\.github/actions/)' "$file" || true)" "1 0"
  expect "W4 $name.yaml: every checkout stores no credentials" \
    "$(checkouts "$file" | awk -F '|' '$3 != "false"' | wc -l | tr -d ' ') $(checkouts "$file" | wc -l | tr -d ' ')" "0 2"
  [ "$name" = release ] || [ "$name" = preview ] ||
    expect "D7 $name.yaml: tells the action the job checked out already" \
      "$(awk '/^        uses: \.\/\.presetter\// { on = 1 } on && /^          checkout: / { print; exit }' "$file")" "          checkout: 'false'"
done
# the steps found above (Code Checkout first) are D7's, not a coincidence of numbering: a reordered copy is caught
awk '/^      - name: Presetter Checkout$/ { hold = 1 } hold && /^      - name: Presetter Exclusion$/ { hold = 0 } hold { buffer = buffer $0 "\n"; next } { print } END { printf "%s", buffer }' \
  "$repository/.github/workflows/preview.yaml" > "$sandbox/preview-reordered.yaml"
expect "D7: a workflow that checks itself out after the exclusion is caught" \
  "$(step_index "$sandbox/preview-reordered.yaml" 'repository: [$][{][{] job[.]workflow_repository') > $(step_index "$sandbox/preview-reordered.yaml" '^ +- name: Presetter Exclusion$')" "4 > 2"
for name in preview publish quality release; do
  awk '/^      - name: Presetter Exclusion$/ { on = 1; next } on && /^        run: \|$/ { body = 1; next } body && /^          / { print substr($0, 11); next } body { exit }' \
    "$repository/.github/workflows/$name.yaml" > "$sandbox/exclusion-$name.sh"
done
expect "D7: the four exclusion steps are the same script" \
  "$(cat "$sandbox"/exclusion-*.sh | sort | uniq -c | awk '$1 != 4' | wc -l | tr -d ' ') $(grep -c . "$sandbox/exclusion-publish.sh")" "0 5"
# the exclusion in a checkout with the action's sparse folder in it, and in a workspace that is no repository at all
mkdir -p "$sandbox/d7-caller/.presetter/.github/actions/publish"
manifest "$sandbox/d7-caller" '{"name":"caller","version":"1.0.0"}'
(
  cd "$sandbox/d7-caller"
  git init -q -b main
  git add package.json
  git -c user.email=s@example.com -c user.name=s -c commit.gpgsign=false commit -q -m init
)
cp -R "$action/." "$sandbox/d7-caller/.presetter/.github/actions/publish/"
(cd "$sandbox/d7-caller" && git init -q .presetter)
(cd "$sandbox/d7-caller" && bash --noprofile --norc -eo pipefail "$sandbox/exclusion-publish.sh") > "$log" 2>&1 && status=0 || status=$?
expect "D7: after the exclusion, git status in the caller's checkout is clean" \
  "$status [$(git -C "$sandbox/d7-caller" status --porcelain --untracked-files=all)]" "0 []"
(cd "$sandbox/d7-caller" && bash --noprofile --norc -eo pipefail "$sandbox/exclusion-publish.sh") > "$log" 2>&1 && status=0 || status=$?
expect "D7: a second exclusion leaves the line once" "$status $(grep -cxF '/.presetter/' "$sandbox/d7-caller/.git/info/exclude")" "0 1"
mkdir -p "$sandbox/d7-bare"
(cd "$sandbox/d7-bare" && bash --noprofile --norc -eo pipefail "$sandbox/exclusion-publish.sh") > "$log" 2>&1 && status=0 || status=$?
expect "D7: the exclusion passes over a workspace that is no repository" "$status" "0"
# pnpm never takes the folder for a workspace package: .github/actions holds no package.json, even for a glob of all
expect "D7: the sparse folder, .github/actions, holds no package.json" \
  "$(find "$action/.." -name package.json | wc -l | tr -d ' ')" "0"
manifest "$sandbox/d7-monorepo" '{"name":"root","version":"1.0.0","private":true}'
manifest "$sandbox/d7-monorepo/packages/a" '{"name":"@s/a","version":"1.0.0"}'
printf 'packages:\n  - "**"\n' > "$sandbox/d7-monorepo/pnpm-workspace.yaml"
mkdir -p "$sandbox/d7-monorepo/.presetter/.github/actions"
cp -R "$(cd "$action/.." && pwd)/." "$sandbox/d7-monorepo/.presetter/.github/actions/"
expect "D7: a monorepo that globs every directory still lists only its own packages" \
  "$(packages "$sandbox/d7-monorepo")" "./packages/a "
expect "D7: so does a standalone repository" \
  "$(mkdir -p "$sandbox/standalone/.presetter/.github/actions" && cp -R "$(cd "$action/.." && pwd)/." "$sandbox/standalone/.presetter/.github/actions/" && packages "$sandbox/standalone")" ". "

# --- structure: the review fixes the simulation cannot run ----------------------------------------------------------

# the publish job holds id-token: write and contents: write, so no cache entry, which any default-branch run could
# have written, may reach it: no cache action, and pnpm/setup restores no store
expect "cache action.yaml: the publish action restores no cache, in any mode" \
  "$(grep -E 'uses: actions/cache|^ +cache(-dependency-path)?: ' "$action/action.yaml" | grep -cvxF '        cache: false' || true) $(grep -c 'uses: pnpm/setup@' "$action/action.yaml") $(grep -cxF '        cache: false' "$action/action.yaml")" \
  "0 1 1"

expect "W4 action.yaml: the action's own checkout stores no credentials" "$(checkouts "$action/action.yaml" | cut -d '|' -f 3)" "false"
expect "W4 quality action.yaml: so does the quality action's" "$(checkouts "$action/../quality/action.yaml" | cut -d '|' -f 3)" "false"
# W5: tag mode is not a Release PR squash, so the title gate must not skip it on a push either
# shellcheck disable=SC2016
expect "W5 publish.yaml: tag mode passes the release gate on any event" \
  "$(grep -cxF "        || inputs.release-tag != ''" "$workflow")" "1"
expect "W10 action.yaml: the header names the inputs where '' has a meaning of its own" \
  "$(grep -c "build-script and test-script skip their step, and publish-registry" "$action/action.yaml")" "1"
# shellcheck disable=SC2016
expect "W11 preview.yaml: one run per commit and phase, never cancelling one in progress" \
  "$(grep -cxE "      (group: \\\$\{\{ github.workflow \}\}-preview-\\\$\{\{ github.sha \}\}-\\\$\{\{ inputs.phase \|\| 'none' \}\}|cancel-in-progress: false)" "$repository/.github/workflows/preview.yaml")" "2"

# the pnpm version: 11 only for a project that pins none, as pnpm/setup refuses a version that differs from the pin;
# the step runs ../shared/pnpm-version.sh, the quality action's script too
lockfile_step="$(step 'Lockfile Detection')"
# pnpm_version <package json>: the pnpm-version output of the Lockfile Detection step for that package.json
pnpm_version() {
  rm -rf "$sandbox/pm"
  mkdir -p "$sandbox/pm"
  printf '%s' "$1" > "$sandbox/pm/package.json"
  (cd "$sandbox/pm" && GITHUB_ACTION_PATH="$action" GITHUB_OUTPUT="$sandbox/pm-output" bash --noprofile --norc -eo pipefail -c "$lockfile_step") > "$log" 2>&1
  sed -n 's/^pnpm-version=//p' "$sandbox/pm-output"
  rm -f "$sandbox/pm-output"
}
expect "pnpm: a project with no pnpm pin gets pnpm 11" "$(pnpm_version '{"name":"x"}')" "11"
expect "pnpm: a packageManager pin is left to pnpm/setup" "$(pnpm_version '{"packageManager":"pnpm@10.0.0"}')" ""
expect "pnpm: a devEngines.packageManager pin is left to pnpm/setup" \
  "$(pnpm_version '{"devEngines":{"packageManager":{"name":"pnpm","version":"11.6.0"}}}')" ""
expect "pnpm: a devEngines.packageManager list naming pnpm is left to pnpm/setup" \
  "$(pnpm_version '{"devEngines":{"packageManager":[{"name":"npm"},{"name":"pnpm","version":"11.6.0"}]}}')" ""
expect "pnpm: a yarn packageManager is no pnpm pin, so it gets pnpm 11" "$(pnpm_version '{"packageManager":"yarn@4.5.0"}')" "11"
expect "pnpm: a devEngines.packageManager for yarn is no pnpm pin either" \
  "$(pnpm_version '{"devEngines":{"packageManager":{"name":"yarn","version":"4.5.0"}}}')" "11"
# shellcheck disable=SC2016
expect "pnpm: the setup step takes that version" \
  "$(grep -cxF '        version: ${{ steps.lockfile.outputs.pnpm-version }}' "$action/action.yaml")" "1"

# --- release.yaml: the resolve step and the mode it picks ---------------------------------------------------------

release_workflow="$repository/.github/workflows/release.yaml"
# workflow_step <workflow.yaml> <id>: the run block of the job step with that id, as the runner would hand it to bash
workflow_step() {
  awk -v id="      - id: $2" '
    $0 == id { found = 1; next }
    found && /^        run: \|$/ { body = 1; next }
    body && /^$/ { print; next }
    body && /^          / { print substr($0, 11); next }
    body { exit }
  ' "$1"
}
# gh for the resolve step: `release view` answers $GH_RELEASE_JSON, or fails as for a missing release when it is empty
mkdir -p "$sandbox/bin-resolve"
cat > "$sandbox/bin-resolve/gh" << 'EOF'
#!/usr/bin/env bash
echo "gh $*" >> "$CALLS"
[ -n "${GH_RELEASE_JSON:-}" ] || { echo 'release not found' >&2; exit 1; }
echo "$GH_RELEASE_JSON"
EOF
chmod +x "$sandbox/bin-resolve/gh"
resolve_step="$(workflow_step "$release_workflow" release)"
output="$sandbox/github-output"
# resolve_release [<env>...]: runs the resolve step into $log, $calls and $output
resolve_release() {
  : > "$calls"
  : > "$output"
  status=0
  env PATH="$sandbox/bin-resolve:$PATH" GITHUB_OUTPUT="$output" GH_TOKEN=ghs_simulatedSecretToken0123456789 \
    GH_REPO=owner/repo EVENT=release TAG='' "$@" bash --noprofile --norc -eo pipefail -c "$resolve_step" > "$log" 2>&1 ||
    status=$?
}
# release_json <tag> <prerelease> <draft>
release_json() { jq -cn --arg t "$1" --argjson p "$2" --argjson d "$3" '{tagName: $t, isPrerelease: $p, isDraft: $d}'; }

expect "release.yaml structure: triggers on release, workflow_dispatch and workflow_call only, never push (R1)" \
  "$(awk '/^on:$/ { on = 1; next } on && /^[^ #]/ { exit } on && /^  [a-z_]+:$/ { printf "%s ", $1 }' "$release_workflow")" \
  "release: workflow_dispatch: workflow_call: "
expect "release.yaml structure: a release triggers it only once published (R1)" "$(grep -c '^    types: \[published\]$' "$release_workflow")" "1"
expect "release.yaml structure: the resolve step is found" "$([ -n "$resolve_step" ] && echo found)" "found"

resolve_release TAG=v10.2.0-beta.1 GH_RELEASE_JSON="$(release_json v10.2.0-beta.1 true false)"
expect "release.yaml: a published prerelease resolves to tarballs" "$status $(tr '\n' ' ' < "$output")" \
  "0 skip=false tag=v10.2.0-beta.1 prerelease=true "
called "release.yaml: reads the release as it stands" "gh release view v10.2.0-beta.1 --json tagName,isPrerelease,isDraft"
resolve_release EVENT=workflow_dispatch TAG=v10.1.0 GH_RELEASE_JSON="$(release_json v10.1.0 false false)"
expect "release.yaml: a dispatch for a full release resolves to npm" "$status $(tr '\n' ' ' < "$output")" \
  "0 skip=false tag=v10.1.0 prerelease=false "
resolve_release TAG=v10.1.0-alpha-2026-11-02-1234567 GH_RELEASE_JSON="$(release_json v10.1.0-alpha-2026-11-02-1234567 true false)"
expect "release.yaml: a dated preview is skipped (R10)" "$status $(tr '\n' ' ' < "$output")" "0 skip=true "
uncalled "release.yaml: a dated preview is not even looked up" "gh release view"
resolve_release EVENT=workflow_dispatch TAG=v10.1.0-2026-11-02-1234567 GH_RELEASE_JSON="$(release_json v10.1.0-2026-11-02-1234567 true false)"
expect "release.yaml: a dispatch for a dated preview is refused (R10)" "$status" "1"
logged "release.yaml: the dated refusal names preview.yaml" "::error::v10.1.0-2026-11-02-1234567 is a dated preview of preview.yaml"
resolve_release EVENT=push TAG=v10.1.0 GH_RELEASE_JSON="$(release_json v10.1.0 false false)"
expect "release.yaml: a caller on another event resolves the tag it names" "$status $(tr '\n' ' ' < "$output")" \
  "0 skip=false tag=v10.1.0 prerelease=false "
resolve_release EVENT=push TAG=v10.1.0-2026-11-02-1234567 GH_RELEASE_JSON="$(release_json v10.1.0-2026-11-02-1234567 true false)"
expect "release.yaml: a caller naming a dated preview is refused" "$status" "1"
logged "release.yaml: the caller's dated refusal names preview.yaml" "::error::v10.1.0-2026-11-02-1234567 is a dated preview of preview.yaml"
resolve_release EVENT=push
expect "release.yaml: a caller naming no tag outside a release event is refused" "$status" "1"
logged "release.yaml: the empty tag error says so" "::error::'' is not a v* tag"
resolve_release EVENT=workflow_dispatch TAG=v10.3.0
expect "release.yaml: a dispatch for a tag with no release is refused" "$status [$(cat "$output")]" "1 []"
logged "release.yaml: the missing release error says to publish one" "::error::no GitHub release for v10.3.0"
resolve_release EVENT=workflow_dispatch TAG=v10.3.0 GH_RELEASE_JSON="$(release_json v10.3.0 false true)"
expect "release.yaml: a draft is refused" "$status [$(cat "$output")]" "1 []"
logged "release.yaml: the draft error says to publish it" "::error::v10.3.0 is a draft release"
resolve_release EVENT=workflow_dispatch TAG=10.3.0
expect "release.yaml: a tag without v is refused" "$status" "1"
uncalled "release.yaml: a tag without v is not looked up" "gh release view"
# shellcheck disable=SC2016
expect "release.yaml structure: both checkouts, the exclusion and publish are skipped with the dated preview" \
  "$(grep -c "^        if: \${{ steps.release.outputs.skip != 'true' }}$" "$release_workflow")" "4"
# shellcheck disable=SC2016
expect "release.yaml structure: the prerelease flag picks the mode, and the resolved tag is the release-tag" \
  "$(grep -cxE "          (mode: \\\$\{\{ steps.release.outputs.prerelease == 'true' && 'preview' \|\| 'release' \}\}|release-tag: \\\$\{\{ steps.release.outputs.tag \}\}|preview-target: github-release)" "$release_workflow")" "3"
expect "release.yaml structure: one concurrency group per tag, never cancelling a run in progress (R1)" \
  "$(grep -cxE "      (group: release-\\\$\{\{ inputs.tag \|\| github.event.release.tag_name \}\}|cancel-in-progress: false)" "$release_workflow")" "2"
# shellcheck disable=SC2016
expect "release.yaml structure: the resolve step takes the same tag as the group, the input first" \
  "$(grep -cx '          TAG: \${{ inputs.tag || github.event.release.tag_name }}' "$release_workflow")" "1"
expect "release.yaml structure: workflow_call takes the tag input, a string defaulting to ''" \
  "$(awk '/^  workflow_call:$/ { call = 1; next } call && /^  [a-z_]+:$/ { exit } call && /^      tag:$/ { tag = 1; next }
    tag && /^      [a-z]/ { exit } tag && /^        (type|default):/ { sub(/^ +/, ""); printf "%s ", $0 }' "$release_workflow")" \
  "type: string default: '' "

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
