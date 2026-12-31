#!/usr/bin/env bash
# simulates the quality action's scripts locally, with no runner and no network:
# the conflict gate against a fake GitHub API, the change scope against throwaway repositories with a pull request stack,
# the packages a lockfile change reaches,
# the arguments run-test.sh hands pnpm, the registry auth and install step against fake OIDC and registry endpoints,
# the pnpm version the Lockfile Detection step picks, the caches a failed or pull_request_target run never saves,
# and what the Lint Drift Check step logs
#
# usage: bash .github/actions/quality/spec/simulate.sh
# output: one line per case, then a summary; exits 1 when any case fails
set -euo pipefail

action="$(cd "$(dirname "$0")/.." && pwd)"
sandbox="$(mktemp -d "${TMPDIR:-/tmp}/quality-simulate.XXXXXX")"
trap 'rm -rf "$sandbox"' EXIT
mkdir -p "$sandbox/bin"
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
# logged <case> <text>: the last gate run logged the text
logged() { if grep -qF -- "$2" "$log"; then pass "$1"; else fail "$1" "missing: $2" "$(cat "$log")"; fi; }
# unlogged <case> <text>: the last gate run never logged the text
unlogged() { if grep -qF -- "$2" "$log"; then fail "$1" "unexpected: $2" "$(cat "$log")"; else pass "$1"; fi; }
# requested <pattern>: how many requests of the last gate run hit a fixture key matching the pattern
requested() { if [ -f "$FIXTURES/requests" ]; then grep -c -- "$1" "$FIXTURES/requests" || true; else echo 0; fi; }
# output <name>: a single-line value the last run wrote to its GITHUB_OUTPUT
output() { sed -n "s/^$1=//p" "$GITHUB_OUTPUT"; }

# --- fakes --------------------------------------------------------------------------------------------------------

# curl answers from $FIXTURES: the API path, with every non-alphanumeric character as `_`, names a file whose first line
# is the HTTP status and the rest the body; `<name>.<n>` answers the n-th request for a path, for polling; a status of
# `curl-exit-<n>` makes curl itself fail with that exit code; with -f, a status of 400 or more fails as exit 22;
# request headers go to $FIXTURES/headers and -X methods to $FIXTURES/methods
cat > "$sandbox/bin/curl" << 'EOF'
#!/usr/bin/env bash
out=/dev/stdout
format=""
fail=""
while [ $# -gt 0 ]; do
  case "$1" in
    -o) out="$2"; shift ;;
    -w) format="$2"; shift ;;
    -H) echo "$2" >> "$FIXTURES/headers"; shift ;;
    -X) echo "$2" >> "$FIXTURES/methods"; shift ;;
    --max-time | --retry) shift ;;
    -f*) fail=1 ;;
    http*) url="$1" ;;
  esac
  shift
done
key=$(printf '%s' "${url#"$GITHUB_API_URL"}" | tr -c 'A-Za-z0-9' '_')
count=$(($(cat "$FIXTURES/$key.count" 2> /dev/null || echo 0) + 1))
echo "$count" > "$FIXTURES/$key.count"
echo "$key" >> "$FIXTURES/requests"
file="$FIXTURES/$key.$count"
[ -f "$file" ] || file="$FIXTURES/$key"
if [ -f "$file" ]; then status=$(head -n 1 "$file"); tail -n +2 "$file" > "$out"; else status=404; echo '{}' > "$out"; fi
case "$status" in curl-exit-*)
  echo "curl: simulated failure" >&2
  exit "${status#curl-exit-}"
  ;;
esac
# like curl -f: an HTTP error prints nothing and exits 22
if [ -n "$fail" ] && [ "$status" -ge 400 ]; then
  : > "$out"
  exit 22
fi
[ -n "$format" ] && printf '%s' "${format//'%{http_code}'/$status}"
exit 0
EOF

# pnpm records its arguments, one per line, so the simulation sees exactly what a script would receive; with PNPM_ENV
# set, it also records the npmrc names and token variables it inherits, copies the npmrc they point at, and copies the
# raw REGISTRY_TOKENS list to $PNPM_ENV.raw when it inherits one
cat > "$sandbox/bin/pnpm" << 'EOF'
#!/usr/bin/env bash
printf '%s\n' "$@" > "$PNPM_ARGS"
if [ -n "${PNPM_ENV:-}" ]; then
  env | grep -E '^(pnpm_config_npmrc_auth_file|pnpm_config_userconfig|npm_config_userconfig|NPM_CONFIG_USERCONFIG|REGISTRY_TOKEN_[0-9]+)=' \
    | sort > "$PNPM_ENV"
  if [ -f "${npm_config_userconfig:-}" ]; then cp "$npm_config_userconfig" "$PNPM_ENV.npmrc"; fi
  if [ -n "${REGISTRY_TOKENS+set}" ]; then printf '%s\n' "$REGISTRY_TOKENS" > "$PNPM_ENV.raw"; fi
fi
EOF
chmod +x "$sandbox/bin/curl" "$sandbox/bin/pnpm"

# --- conflict gate ------------------------------------------------------------------------------------------------

export GITHUB_API_URL=https://api.github.test GITHUB_REPOSITORY=owner/repo GITHUB_REPOSITORY_OWNER=owner
# a distinctive token, so a leak into any log is found
export DEFAULT_BRANCH=main GH_TOKEN=ghs_simulatedSecretToken0123456789 POLL_ATTEMPTS=3 POLL_DELAY=0

# route <path> <status> <body> [<request number>]
route() {
  local key
  key=$(printf '%s' "$1" | tr -c 'A-Za-z0-9' '_')
  printf '%s\n%s\n' "$2" "$3" > "$FIXTURES/$key${4:+.$4}"
}
# pull <number> <head> <base> <mergeable> [<request number>]
pull() {
  route "/repos/owner/repo/pulls/$1" 200 \
    "{\"number\":$1,\"html_url\":\"https://github.test/owner/repo/pull/$1\",\"head\":{\"ref\":\"$2\",\"repo\":{\"full_name\":\"${head_repo:-owner/repo}\"}},\"base\":{\"ref\":\"$3\"},\"mergeable\":$4}" "${5:-}"
}
# heads <branch> [<number>...]: the open pull requests whose head is the branch
heads() {
  local head
  head=$(jq -rn --arg head "owner:$1" '$head | @uri')
  route "/repos/owner/repo/pulls?state=open&head=$head&per_page=2" 200 "$(jq -cn '$ARGS.positional | map({number: tonumber})' --args "${@:2}")"
}
# above <branch> [<number>...]: the open pull requests based on the branch
above() {
  local base
  base=$(jq -rn --arg base "$1" '$base | @uri')
  route "/repos/owner/repo/pulls?state=open&base=$base&per_page=1" 200 "$(jq -cn '$ARGS.positional | map({number: tonumber})' --args "${@:2}")"
}
# gate [<env>...]: runs the gate for PR_NUMBER into $log with the given environment, keeping its status
gate() {
  export GITHUB_OUTPUT="$FIXTURES/output"
  : > "$GITHUB_OUTPUT"
  status=0
  env PATH="$sandbox/bin:$PATH" "$@" bash "$action/conflict-gate.sh" > "$log" 2>&1 || status=$?
}
fresh() {
  export FIXTURES="$sandbox/api-$1"
  mkdir -p "$FIXTURES"
  log="$FIXTURES/log"
}

fresh standalone
export PR_NUMBER=10
pull 10 feat main true
gate
expect "gate: a standalone pull request that merges passes, targeting its base" "$status $(output target)" "0 main"

fresh conflict
pull 10 feat main false
gate
expect "gate: a conflicting pull request fails" "$status" "1"
logged "gate: the error names the conflicting pull request" '::error::https://github.test/owner/repo/pull/10 conflicts'

fresh stack
export PR_NUMBER=12
pull 12 feat-c feat-b true
heads feat-b 11
pull 11 feat-b feat-a true
heads feat-a 10
pull 10 feat-a main true
gate
expect "gate: a three-layer stack that merges passes, targeting the lowest base" "$status $(output target)" "0 main"

fresh stack-conflict
pull 12 feat-c feat-b true
heads feat-b 11
pull 11 feat-b feat-a false
gate
expect "gate: a stack whose middle layer conflicts fails" "$status $(output target)" "1 "
logged "gate: the error names the conflicting layer" '::error::https://github.test/owner/repo/pull/11 conflicts with its base feat-a'

fresh release-branch
export PR_NUMBER=20
pull 20 fix release/1.x true
heads release/1.x
gate
expect "gate: a base that no open pull request heads ends the walk" "$status $(output target)" "0 release/1.x"

fresh polling
export PR_NUMBER=10
pull 10 feat main null 1
pull 10 feat main null 2
pull 10 feat main false 3
gate
expect "gate: a conflict found after GitHub finishes computing fails" "$status $(grep -c pulls_10 "$FIXTURES/requests")" "1 3"

fresh unknown
pull 10 feat main null
gate
expect "gate: mergeability that stays unknown warns and passes" "$status $(output target) $(grep -c '::warning::' "$log")" "0 main 1"

fresh forbidden
route /repos/owner/repo/pulls/10 403 '{"message":"Resource not accessible by integration"}'
gate
expect "gate: a 403 fails closed" "$status" "1"
logged "gate: the 403 error asks for pull-requests: read" 'pull-requests: read'
logged "gate: the 403 error carries the API's message" '(403: Resource not accessible by integration)'

fresh rate-limited
route /repos/owner/repo/pulls/10 403 '{"message":"API rate limit exceeded for installation ID 1."}'
gate
expect "gate: a rate-limited 403 fails closed" "$status" "1"
logged "gate: a rate-limited 403 is reported as a rate limit" 'rate-limited /repos/owner/repo/pulls/10 (403: API rate limit exceeded'
unlogged "gate: a rate-limited 403 never asks for a permission" 'pull-requests: read'

fresh server-error
route /repos/owner/repo/pulls/10 502 '{"message":"Server Error"}'
gate
expect "gate: a non-403 API error fails closed" "$status" "1"
logged "gate: a non-403 API error names its status and message" 'answered 502 for /repos/owner/repo/pulls/10 (Server Error)'

fresh curl-failure
route /repos/owner/repo/pulls/10 curl-exit-28 ''
gate
expect "gate: a curl failure fails closed" "$status" "1"
logged "gate: a curl failure names curl's exit code" 'could not be reached for /repos/owner/repo/pulls/10 (curl exit 28)'

fresh layer-forbidden
export PR_NUMBER=12
pull 12 feat-c feat-b true
route "/repos/owner/repo/pulls?state=open&head=owner%3Afeat-b&per_page=2" 403 '{}'
gate
expect "gate: a 403 during the stack walk fails closed" "$status" "1"

fresh ambiguous
pull 12 feat-c feat-b true
heads feat-b 11 13
gate
expect "gate: a branch that heads several open pull requests fails" "$status $(requested pulls_11)" "1 0"
logged "gate: the error names the ambiguous branch" 'more than one open pull request has feat-b as its head branch'

fresh cycle
pull 12 feat-x feat-y true
heads feat-y 13
pull 13 feat-y feat-x true
heads feat-x 12
gate
expect "gate: a stack that loops fails at once" "$status $(requested pulls_13)" "1 1"
logged "gate: the error names where the stack loops" 'loops back to #12 at feat-x'

# git flow: develop -> main is an open release pull request that conflicts, which must not refuse a feature pull request
fresh stop-branch
export PR_NUMBER=20
pull 20 feat develop true
heads develop 30
pull 30 develop main false
gate STACK_STOP_BRANCHES=$'release\r\ndevelop'
expect "gate: the walk stops at a listed branch, which becomes the target" "$status $(output target) $(requested pulls_30) $(requested develop)" "0 develop 0 0"

fresh gate-off
gate CONFLICT_GATE=false TIP_ONLY=true
expect "gate: a disabled gate passes without reading the API, and names no target or tip" "$status [$(output target)] [$(output tip)] $(requested pulls)" "0 [] [] 0"

sent=$(cat "$sandbox"/api-*/headers | grep -cF -- "Authorization: Bearer $GH_TOKEN" || true)
leaked=$(cat "$sandbox"/api-*/log | grep -cF -- "$GH_TOKEN" || true)
expect "gate: the token reaches the API, but never the log" "$([ "$sent" -gt 0 ] && echo sent) $leaked" "sent 0"

fresh tip-standalone
export PR_NUMBER=10
pull 10 feat/a main true
above feat/a
gate TIP_ONLY=true
expect "tip: a standalone pull request is its own tip" "$status $(output tip) $(output target)" "0 true main"

fresh tip-below
pull 10 feat/a main true
above feat/a 11
gate TIP_ONLY=true
expect "tip: a pull request with another on top is not the tip" "$status $(output tip) $(output target)" "0 false main"

fresh tip-top
export PR_NUMBER=11
pull 11 feat/b feat/a true
above feat/b
heads feat/a 10
pull 10 feat/a main true
gate TIP_ONLY=true
expect "tip: the top layer of a stack is the tip, and still targets the lowest base" "$status $(output tip) $(output target)" "0 true main"

fresh tip-fork
export PR_NUMBER=10
head_repo=someone/repo pull 10 feat/a main true
above feat/a 11
gate TIP_ONLY=true
expect "tip: a fork's branch named like a base here is the tip, with no lookup" "$status $(output tip) $(requested base_)" "0 true 0"

fresh tip-long-lived
pull 10 develop main true
gate TIP_ONLY=true STACK_STOP_BRANCHES=develop
expect "tip: a release pull request from a stop branch is the tip, with no lookup" "$status $(output tip) $(requested base_)" "0 true 0"

fresh tip-unread
pull 10 feat/a main true
route "/repos/owner/repo/pulls?state=open&base=feat%2Fa&per_page=1" 500 '{"message":"boom"}'
gate TIP_ONLY=true
expect "tip: an unread stack fails the job" "$status $(output tip)" "1 "

fresh tip-off
pull 10 feat/a main true
gate
expect "tip: without TIP_ONLY nothing is looked up or output" "$status $(output tip) $(requested base_)" "0  0"

# --- change scope -------------------------------------------------------------------------------------------------

# a stack main <- feat-a <- feat-b, with HEAD at the merge of feat-b into feat-a, as refs/pull/N/merge checks it out
repo="$sandbox/repo"
git init -q --bare "$sandbox/origin.git"
git init -q -b main "$repo"
(
  cd "$repo"
  git config user.email simulate@example.com
  git config user.name simulate
  git config commit.gpgsign false
  commit() {
    mkdir -p "$(dirname "$1")"
    echo "$2" > "$1"
    git add "$1"
    git commit -q -m "$1"
  }
  commit README.md root
  commit pnpm-workspace.yaml workspace
  git remote add origin "$sandbox/origin.git"
  git switch -q -c feat-a
  commit src/a.ts a
  commit build.config.ts config
  git switch -q -c feat-b
  commit src/b.ts b
  commit src/c.ts c
  git switch -q main
  commit src/main.ts later
  # a pull request that only deletes a full-run path
  git switch -q -c delete-only
  git rm -q pnpm-workspace.yaml
  git commit -q -m 'delete pnpm-workspace.yaml'
  # a branch that shares no history with the stack
  git switch -q --orphan orphan
  commit unrelated.md unrelated
  git push -q origin main feat-a feat-b delete-only orphan
  git switch -q --detach feat-a
  git merge -q --no-ff -m merge feat-b
)

# scope <case-env...>: runs the change scope in $checkout (the stack repository by default) with the given environment
scope() {
  export GITHUB_OUTPUT="$sandbox/scope-output"
  : > "$GITHUB_OUTPUT"
  (cd "${checkout:-$repo}" && env "$@" bash "$action/change-scope.sh") > "$sandbox/scope-log" 2>&1
}
# scoped <case> <text>: the last scope run logged the text
scoped() { if grep -qF -- "$2" "$sandbox/scope-log"; then pass "$1"; else fail "$1" "missing: $2" "$(cat "$sandbox/scope-log")"; fi; }
rev() { git -C "$repo" rev-parse "$1"; }

scope CHANGED_ONLY=true EVENT=pull_request BASE_REF=feat-a TARGET_REF=main FULL_RUN_PATHS=''
expect "scope: unit tests diff against the merge base with the pull request's base" "$(output unit-base)" "$(rev feat-a)"
expect "scope: integration tests diff against the merge base with the stack's target" "$(output integration-base)" "$(rev main~1)"
expect "scope: lint gets the pull request's own changed files" "$(sed -n '/^changed-files<</,/^ghadelim_/p' "$GITHUB_OUTPUT" | sed '1d;$d' | tr '\n' ' ')" "src/b.ts src/c.ts "

scope CHANGED_ONLY=true EVENT=pull_request BASE_REF=feat-a TARGET_REF=main FULL_RUN_PATHS=build.config.ts
expect "scope: a full-run path below this layer runs only integration tests in full" "$(output unit-base) [$(output integration-base)]" "$(rev feat-a) []"

scope CHANGED_ONLY=true EVENT=pull_request BASE_REF=main TARGET_REF=main FULL_RUN_PATHS=build.config.ts
expect "scope: a full-run path in this pull request runs everything in full" "$(wc -c < "$GITHUB_OUTPUT" | tr -d ' ')" "0"

scope CHANGED_ONLY=true EVENT=pull_request BASE_REF=feat-a TARGET_REF='' FULL_RUN_PATHS=''
expect "scope: a standalone pull request scopes both runs to its base" "$(output integration-base)" "$(rev feat-a)"

git -C "$repo" update-ref -d refs/remotes/origin/main
scope CHANGED_ONLY=true EVENT=pull_request BASE_REF=feat-a TARGET_REF=main FULL_RUN_PATHS=''
expect "scope: a missing target branch is fetched" "$(output integration-base)" "$(rev main~1)"

scope CHANGED_ONLY=true EVENT=pull_request BASE_REF=feat-a TARGET_REF=orphan FULL_RUN_PATHS=''
expect "scope: no merge base with the target runs only integration tests in full" "$(output unit-base) [$(output integration-base)]" "$(rev feat-a) []"
scoped "scope: the notice names the missing merge base and why it may be missing" 'integration tests run in full: no merge base with orphan (shallow checkout, or a private repository checked out with persist-credentials: false'

git -C "$repo" worktree add -q --detach "$sandbox/delete-only" delete-only
checkout="$sandbox/delete-only" scope CHANGED_ONLY=true EVENT=pull_request BASE_REF=main TARGET_REF='' FULL_RUN_PATHS=pnpm-workspace.yaml
expect "scope: deleting a full-run path runs everything in full" "$(wc -c < "$GITHUB_OUTPUT" | tr -d ' ')" "0"
scoped "scope: the notice names the deleted full-run path" 'full run: pnpm-workspace.yaml matches pnpm-workspace.yaml'

# a depth-1 checkout of feat-b: fetching feat-a alone reaches no merge base, so the scope must unshallow
git clone -q --depth 1 --branch feat-b "file://$sandbox/origin.git" "$sandbox/shallow"
checkout="$sandbox/shallow" scope CHANGED_ONLY=true EVENT=pull_request BASE_REF=feat-a TARGET_REF='' FULL_RUN_PATHS=''
expect "scope: a shallow checkout is unshallowed to reach the merge base" \
  "$(output unit-base) $(git -C "$sandbox/shallow" rev-parse --is-shallow-repository)" "$(rev feat-a) false"

scope CHANGED_ONLY=false EVENT=workflow_dispatch BASE_REF='' TARGET_REF='' FULL_RUN_PATHS=''
expect "scope: a manual dispatch runs in full" "$(wc -c < "$GITHUB_OUTPUT" | tr -d ' ') $(grep -c 'full run: workflow_dispatch event' "$sandbox/scope-log")" "0 1"

# --- dependency scope ---------------------------------------------------------------------------------------------

# app -> lib -> left-pad -> repeat, and tool -> kleur; the root installs vitest and links app
deps="$sandbox/deps"
git init -q -b main "$deps"
git -C "$deps" config user.email simulate@example.com
git -C "$deps" config user.name simulate
git -C "$deps" config commit.gpgsign false
# lockfile [<name=value>...]: a pnpm lockfile, with the named versions replaced
lockfile() {
  local leftpad=1.0.0 repeat=1.0.0 kleur=1.0.0 vitest=1.0.0 range=^1.0.0 peers=true integrity=sha512-a extra=''
  [ $# -eq 0 ] || local "$@"
  cat << EOF
lockfileVersion: '9.0'

settings:
  autoInstallPeers: $peers

catalogs:
  default:
    kleur:
      specifier: $range
      version: $kleur

importers:

  .:
    devDependencies:
      app:
        specifier: workspace:*
        version: link:packages/app
      vitest:
        specifier: ^1.0.0
        version: $vitest

  packages/app:
    dependencies:
      lib:
        specifier: workspace:*
        version: link:../lib

  packages/lib:
    dependencies:
      '@scope/left-pad':
        specifier: ^1.0.0
        version: $leftpad(repeat@$repeat)

  packages/tool:
    dependencies:
      kleur:
        specifier: 'catalog:'
        version: $kleur
$extra
packages:

  '@scope/left-pad@$leftpad':
    resolution: {integrity: sha512-left}
    deprecated: |-
      Use String.prototype.padStart():
      it is built in

  kleur@$kleur:
    resolution: {integrity: $integrity}

  repeat@$repeat:
    resolution: {integrity: sha512-repeat}

  vitest@$vitest:
    resolution: {integrity: sha512-vitest}

snapshots:

  '@scope/left-pad@$leftpad(repeat@$repeat)':
    dependencies:
      repeat: $repeat

  kleur@$kleur: {}

  repeat@$repeat: {}

  vitest@$vitest: {}
EOF
}
# workspace [<name=value>...]: the workspace file, with the named values replaced
workspace() {
  local range=^1.0.0 builds=true
  [ $# -eq 0 ] || local "$@"
  printf 'packages:\n- packages/*\n\n# shared versions\ncatalog:\n  kleur: %s\n\nallowBuilds:\n  esbuild: %s\n' "$range" "$builds"
}
save() { git -C "$deps" add -A && git -C "$deps" commit -q --allow-empty -m "$1"; }
lockfile > "$deps/pnpm-lock.yaml"
workspace > "$deps/pnpm-workspace.yaml"
save base
# dependents <lockfile> <workspace file> [<base lockfile>]: what the change from the base reaches, space-joined, or the
# reason it cannot be scoped
dependents() {
  local base
  git -C "$deps" switch -q --detach main
  if [ $# -gt 2 ]; then
    printf '%s\n' "$3" > "$deps/pnpm-lock.yaml"
    save base
  fi
  base="$(git -C "$deps" rev-parse HEAD)"
  printf '%s\n' "$1" > "$deps/pnpm-lock.yaml"
  printf '%s\n' "$2" > "$deps/pnpm-workspace.yaml"
  save change
  (cd "$deps" && node "$action/dependency-scope.mjs" "$base" 2>&1) | tr '\n' ' '
}

expect "dependencies: an upgrade reaches the package that installs it" \
  "$(dependents "$(lockfile kleur=1.1.0)" "$(workspace)")" "packages/tool "
expect "dependencies: a transitive upgrade reaches every package above it, but not the root that links them" \
  "$(dependents "$(lockfile repeat=1.1.0)" "$(workspace)")" "packages/app packages/lib "
expect "dependencies: new contents of the same version reach their package" \
  "$(dependents "$(lockfile integrity=sha512-b)" "$(workspace)")" "packages/tool "
expect "dependencies: a catalog range that installs the same version reaches nothing" \
  "$(dependents "$(lockfile range=^1.0.1)" "$(workspace range=^1.0.1)")" ""
expect "dependencies: an added package is reached" \
  "$(dependents "$(lockfile extra=$'\n  packages/new: {}\n')" "$(workspace)")" "packages/new "
expect "dependencies: a changed dependency of the root cannot be scoped" \
  "$(dependents "$(lockfile vitest=1.1.0)" "$(workspace)")" "pnpm-lock.yaml: the root package's dependencies changed "
# the root gets vitest through a workspace package that it links, and names it nowhere
through_link() {
  lockfile "vitest=$1" extra=$'\n  packages/testing:\n    dependencies:\n      vitest:\n        specifier: ^1.0.0\n        version: '"$1"$'\n' |
    sed '/^  \.:$/,/^  packages/{/^      vitest:$/,/version:/d;}'
}
expect "dependencies: a changed test runner cannot be scoped, wherever it is installed" \
  "$(dependents "$(through_link 1.1.0)" "$(workspace)" "$(through_link 1.0.0)")" "pnpm-lock.yaml: the test runner changed "
# two packages of their own keep both versions installed, while testing moves from one to the other
both_runners() {
  local lock
  lock="$(lockfile vitest=1.0.0 extra=$'\n  packages/testing:\n    dependencies:\n      vitest:\n        specifier: ^1.0.0\n        version: '"$1"$'\n\n  packages/legacy:\n    dependencies:\n      vitest:\n        specifier: ^1.0.0\n        version: 1.0.0\n\n  packages/other:\n    dependencies:\n      vitest:\n        specifier: ^1.0.0\n        version: 1.1.0\n' |
    sed '/^  \.:$/,/^  packages/{/^      vitest:$/,/version:/d;}')"
  printf '%s\n\n  vitest@1.1.0: {}\n' "$lock"
}
expect "dependencies: a move to a test runner that is already installed cannot be scoped" \
  "$(dependents "$(both_runners 1.1.0)" "$(workspace)" "$(both_runners 1.0.0)")" "pnpm-lock.yaml: the test runner changed "
# the root links middle, which links one of two packages that install different versions of vitest
through_middle() {
  both_runners 1.0.0 | sed 's/link:packages\/app$/link:packages\/middle/' | awk -v to="$1" '
    /^  packages\/testing:$/ { printf "  packages/middle:\n    dependencies:\n      runner:\n        specifier: workspace:*\n        version: link:../%s\n\n", to }
    { print }'
}
expect "dependencies: a relinked package between the root and its test runner cannot be scoped" \
  "$(dependents "$(through_middle other)" "$(workspace)" "$(through_middle testing)")" "pnpm-lock.yaml: the test runner changed "
# published <kleur version> <link>: a site that links the directory which tool publishes from
published() {
  lockfile "kleur=$1" extra=$'\n  packages/site:\n    dependencies:\n      tool:\n        specifier: workspace:*\n        version: link:'"$2"$'\n' |
    awk '{ print } /^  packages\/tool:$/ { print "    publishDirectory: dist" }'
}
expect "dependencies: a link to the directory a package publishes from reaches what links it" \
  "$(dependents "$(published 1.1.0 ../tool/dist)" "$(workspace)" "$(published 1.0.0 ../tool/dist)")" "packages/tool packages/site "
expect "dependencies: a link to a directory of no known package cannot be scoped" \
  "$(dependents "$(published 1.1.0 ../tool/out)" "$(workspace)" "$(published 1.0.0 ../tool/out)")" "pnpm-lock.yaml: no workspace package at packages/tool/out "
expect "dependencies: a change that reaches every package cannot be scoped" \
  "$(dependents "$(lockfile kleur=1.1.0 leftpad=1.1.0)" "$(workspace)")" "pnpm-lock.yaml: the change reaches every package "
expect "dependencies: an install setting in the lockfile cannot be scoped" \
  "$(dependents "$(lockfile peers=false)" "$(workspace)")" "pnpm-lock.yaml: settings changed "
expect "dependencies: a workspace setting the lockfile does not show cannot be scoped" \
  "$(dependents "$(lockfile)" "$(workspace builds=false)")" "pnpm-workspace.yaml: allowBuilds changed "
expect "dependencies: another lockfile version cannot be scoped" \
  "$(dependents "$(lockfile | sed "s/'9.0'/'10.0'/")" "$(workspace)")" "pnpm-lock.yaml: unsupported lockfileVersion '10.0' "
expect "dependencies: a dependency with no snapshot cannot be scoped" \
  "$(dependents "$(lockfile | sed 's/^  repeat@1.0.0: {}$//')" "$(workspace)")" "pnpm-lock.yaml: no snapshot for repeat@1.0.0 "
expect "dependencies: an unreadable lockfile cannot be scoped" \
  "$(dependents '<<<<<<< ours' "$(workspace)")" "pnpm-lock.yaml: cannot read the line <<<<<<< ours "
# pinned <pnpm version> <lockfile>: the lockfile as pnpm 12 writes it, after a document that records pnpm itself
pinned() {
  cat << EOF
---
lockfileVersion: '9.0'

importers:

  .:
    configDependencies: {}
    packageManagerDependencies:
      pnpm:
        specifier: $1
        version: $1

packages:

  pnpm@$1:
    resolution: {integrity: sha512-pnpm}

snapshots:

  pnpm@$1: {}

---
$2
EOF
}
expect "dependencies: an upgrade is scoped in a lockfile that records pnpm itself" \
  "$(dependents "$(pinned 12.0.0 "$(lockfile kleur=1.1.0)")" "$(workspace)" "$(pinned 12.0.0 "$(lockfile)")")" "packages/tool "
expect "dependencies: an upgrade is scoped when only the new lockfile records pnpm itself" \
  "$(dependents "$(pinned 12.0.0 "$(lockfile kleur=1.1.0)")" "$(workspace)")" "packages/tool "
expect "dependencies: an upgrade is scoped in such a lockfile with CRLF line endings" \
  "$(dependents "$(pinned 12.0.0 "$(lockfile kleur=1.1.0)" | sed $'s/$/\r/')" "$(workspace)" "$(pinned 12.0.0 "$(lockfile)" | sed $'s/$/\r/')")" "packages/tool "
expect "dependencies: a config dependency recorded beside pnpm cannot be scoped" \
  "$(dependents "$(pinned 12.0.0 "$(lockfile)" | sed $'s/configDependencies: {}/configDependencies:\\\n      hooks:\\\n        specifier: ^1.0.0\\\n        version: 1.1.0/')" "$(workspace)")" "pnpm-lock.yaml: cannot read the line --- "
expect "dependencies: any other leading document cannot be scoped" \
  "$(dependents "$(pinned 12.0.0 "$(lockfile)" | sed 's/packageManagerDependencies/dependencies/')" "$(workspace)")" "pnpm-lock.yaml: cannot read the line --- "

# a stack main <- lower <- upper, whose lower layer upgrades kleur and whose upper layer changes a source file
export GITHUB_ACTION_PATH="$action"
git init -q --bare "$sandbox/deps-origin.git"
git -C "$deps" remote add origin "$sandbox/deps-origin.git"
git -C "$deps" switch -q -c lower main
lockfile kleur=1.1.0 > "$deps/pnpm-lock.yaml"
save lower
git -C "$deps" switch -q -c upper
echo 'export {}' > "$deps/index.ts"
save upper
git -C "$deps" push -q origin main lower upper
# block <name>: a multi-line value the last run wrote to its GITHUB_OUTPUT, space-joined
block() { sed -n "/^$1<</,/^ghadelim_/p" "$GITHUB_OUTPUT" | sed '1d;$d' | tr '\n' ' '; }

checkout="$deps" scope CHANGED_ONLY=true EVENT=pull_request BASE_REF=lower TARGET_REF=main FULL_RUN_PATHS=''
expect "scope: a dependency change below this layer adds its packages to the integration tests alone" \
  "[$(block unit-directories)] [$(block integration-directories)] [$(block changed-files)]" "[] [packages/tool ] [index.ts ]"

git -C "$deps" switch -q lower
checkout="$deps" scope CHANGED_ONLY=true EVENT=workflow_dispatch BASE_REF=main TARGET_REF='' FULL_RUN_PATHS=''
expect "scope: a dependency change adds its packages to both test runs, and lints in full" \
  "$(output unit-base) [$(block unit-directories)] [$(block integration-directories)] [$(block changed-files)]" \
  "$(git -C "$deps" rev-parse main) [packages/tool ] [packages/tool ] []"

checkout="$deps" scope CHANGED_ONLY=true EVENT=pull_request BASE_REF=main TARGET_REF='' FULL_RUN_PATHS=pnpm-lock.yaml
expect "scope: a caller can still run everything on a lockfile change" "$(wc -c < "$GITHUB_OUTPUT" | tr -d ' ')" "0"

git -C "$deps" switch -q -c root-tool main
lockfile vitest=1.1.0 > "$deps/pnpm-lock.yaml"
save root-tool
checkout="$deps" scope CHANGED_ONLY=true EVENT=pull_request BASE_REF=main TARGET_REF='' FULL_RUN_PATHS=''
expect "scope: a dependency change that cannot be scoped runs everything in full" "$(wc -c < "$GITHUB_OUTPUT" | tr -d ' ')" "0"
scoped "scope: the notice says why it cannot be scoped" "full run: pnpm-lock.yaml: the root package's dependencies changed"

# --- run-test.sh arguments ----------------------------------------------------------------------------------------

export PNPM_ARGS="$sandbox/pnpm-args"
# run <env...>: the pnpm arguments run-test.sh builds, space-joined
run() {
  : > "$PNPM_ARGS"
  env -u CHANGED_SINCE -u CHANGED_FILES -u CHANGED_FILES_ARGS -u COVERAGE_ARGS -u ARGS PATH="$sandbox/bin:$PATH" "$@" \
    bash "$action/run-test.sh" > /dev/null
  tr '\n' ' ' < "$PNPM_ARGS"
}

# vitest derives coverage.changed from --changed only when the config leaves it unset, so the action passes it too
expect "args: a changed-only unit run with coverage scopes both to the same commit" \
  "$(run SCRIPT=test ARGS=--project=UNIT CHANGED_SINCE=abc123 COVERAGE_ARGS=--coverage)" \
  "run test -- --project=UNIT --changed abc123 --coverage --coverage.changed=abc123 "
expect "args: a full run passes no --changed" \
  "$(run SCRIPT=test COVERAGE_ARGS=--coverage)" \
  "run test -- --coverage "
expect "args: a changed-only run without coverage passes --changed alone" \
  "$(run SCRIPT=test:int CHANGED_SINCE=def456)" \
  "run test:int -- --changed def456 "
expect "args: a run with no arguments passes no --" \
  "$(run SCRIPT=test)" \
  "run test "
expect "args: lint gets the changed files, with a leading - guarded" \
  "$(run SCRIPT=lint ARGS=--fix CHANGED_FILES=$'src/a.ts\n-b.ts')" \
  "run lint -- src/a.ts ./-b.ts --fix "

# pnpm that appends each run's arguments on a line, and fails the run whose arguments contain $FAIL_ON
mkdir -p "$sandbox/runs-bin" "$sandbox/project"
cat > "$sandbox/runs-bin/pnpm" << 'EOF'
#!/usr/bin/env bash
echo "$*" >> "$PNPM_ARGS"
case "$*" in *"${FAIL_ON:-no such argument}"*) exit 3 ;; esac
EOF
chmod +x "$sandbox/runs-bin/pnpm"
# runs <env...>: every pnpm run run-test.sh makes in a project, one per line, then the exit status
runs() {
  local code=0
  : > "$PNPM_ARGS"
  (cd "$sandbox/project" && env -u CHANGED_FILES -u CHANGED_FILES_ARGS -u COVERAGE_ARGS -u ARGS PATH="$sandbox/runs-bin:$PATH" "$@" \
    bash "$action/run-test.sh" > /dev/null) || code=$?
  sed "s|$(cd "$sandbox/project" && pwd)|<root>|g" "$PNPM_ARGS"
  echo "exit $code"
}
directories=$'packages/app\npackages/lib'
expect "args: directories run whole, by absolute path, after the changed-only run and without its coverage" \
  "$(runs SCRIPT=test ARGS=--project=UNIT CHANGED_SINCE=abc123 COVERAGE_ARGS=--coverage TEST_DIRECTORIES="$directories")" \
  "run test -- --project=UNIT --changed abc123 --coverage --coverage.changed=abc123
run test -- <root>/packages/app/ <root>/packages/lib/ --project=UNIT
exit 0"
expect "args: a failed changed-only run still runs the directories, and fails" \
  "$(runs SCRIPT=test CHANGED_SINCE=abc123 FAIL_ON=--changed TEST_DIRECTORIES=packages/app)" \
  "run test -- --changed abc123
run test -- <root>/packages/app/
exit 3"
expect "args: a failed run of the directories fails" \
  "$(runs SCRIPT=test CHANGED_SINCE=abc123 FAIL_ON=packages/app TEST_DIRECTORIES=packages/app | tail -n 1)" "exit 3"

# --- registry auth and install ------------------------------------------------------------------------------------

# the step's own run block, so the simulation also covers how it loads ../shared/registry-auth.sh
step=$(awk '
  /^    - name: Registry Auth and Dependencies Install$/ { found = 1; next }
  found && /^      run: \|$/ { body = 1; next }
  body && /^$/ { print; next }
  body && /^        / { print substr($0, 9); next }
  body { exit }
' "$action/action.yaml")
shared="$(cd "$action/../shared" && pwd)"
home="$sandbox/home"
runner_temp="$sandbox/runner-temp"
mkdir -p "$home" "$runner_temp"
# a seed without a trailing newline, as setup-node writes it
printf 'registry=https://npm.test/' > "$home/.npmrc"
oidc='https://oidc.test/token?api-version=2.0'

# install [<env>...]: runs the step as the runner would, in a fresh API fixture, into $log; npmrc and npmrc_env then read
# the npmrc and the npmrc names and tokens pnpm inherited
install() {
  : > "$PNPM_ARGS"
  export PNPM_ENV="$FIXTURES/pnpm-env"
  rm -f "$PNPM_ENV" "$PNPM_ENV.npmrc" "$PNPM_ENV.raw"
  status=0
  env -u ACTIONS_ID_TOKEN_REQUEST_URL -u ACTIONS_ID_TOKEN_REQUEST_TOKEN -u pnpm_config_npmrc_auth_file \
    -u pnpm_config_userconfig -u npm_config_userconfig -u NPM_CONFIG_USERCONFIG \
    PATH="$sandbox/bin:$PATH" HOME="$home" RUNNER_TEMP="$runner_temp" GITHUB_ACTION_PATH="$action" \
    REGISTRIES='' OIDC_PATH='' OIDC_AUDIENCE='{origin}' REGISTRY_TOKENS='' FROZEN=--frozen-lockfile INSTALL_ARGS='' "$@" \
    bash --noprofile --norc -eo pipefail -c "$step" > "$log" 2>&1 || status=$?
}
npmrc() { if [ -f "$PNPM_ENV.npmrc" ]; then tr '\n' ' ' < "$PNPM_ENV.npmrc"; fi; }
# npmrc_env: `npmrc=one` when all four npmrc names pnpm reads point at one file (`npmrc=<names>/<paths>` otherwise,
# nothing when none is set), then the tokens
npmrc_env() {
  local names paths
  names=$(grep -vc '^REGISTRY_TOKEN_' "$PNPM_ENV")
  paths=$(grep -v '^REGISTRY_TOKEN_' "$PNPM_ENV" | cut -d = -f 2- | sort -u | grep -c .)
  if [ "$names/$paths" = 4/1 ]; then printf 'npmrc=one '; elif [ "$names" -gt 0 ]; then printf 'npmrc=%s ' "$names/$paths"; fi
  grep '^REGISTRY_TOKEN_' "$PNPM_ENV" | tr '\n' ' '
}
# leftovers: what the step left in its temporary directory
leftovers() { find "$runner_temp" -type f | wc -l | tr -d ' '; }
tokens="REGISTRY_TOKENS=https://npm.test=fake-npm-token"

fresh auth-none
install INSTALL_ARGS='--child-concurrency 4'
expect "auth: no registries installs with pnpm's own config" \
  "$status $(tr '\n' ' ' < "$PNPM_ARGS")[$(npmrc_env)] $(grep -c '::' "$log")" \
  "0 install --frozen-lockfile --prefer-offline --child-concurrency 4 [] 0"

fresh auth-tokens
install REGISTRIES=$'https://npm.test/\r\n\r\nhttps://private.test:4873/sub' \
  REGISTRY_TOKENS=$'https://other.test=fake-other-token\r\nhttps://npm.test=fake-npm-token\r\nhttps://private.test:4873/sub/=fake-private-token'
expect "auth: each registry gets its own token, with or without a trailing slash" "$status $(npmrc_env)" \
  "0 npmrc=one REGISTRY_TOKEN_1=fake-npm-token REGISTRY_TOKEN_2=fake-private-token "
# shellcheck disable=SC2016
expect "auth: the npmrc keeps the seed on its own line and holds only token references" "$(npmrc)" \
  'registry=https://npm.test/ //npm.test/:_authToken=${REGISTRY_TOKEN_1} //private.test:4873/sub/:_authToken=${REGISTRY_TOKEN_2} '
logged "auth: the method is logged" 'private.test:4873/sub: authenticated via registry-tokens'
logged "auth: the token is masked" '::add-mask::fake-npm-token'
expect "auth: the temporary npmrc is removed when the step ends, and the user's is untouched" \
  "$(leftovers) $(ls -A "$home") $(cat "$home/.npmrc")" "0 .npmrc registry=https://npm.test/"
expect "auth: install runs after auth" "$(head -n 1 "$PNPM_ARGS")" "install"
expect "auth: the raw token list is unset before install runs" "$([ -e "$PNPM_ENV.raw" ] && echo inherited || echo unset)" "unset"
expect "auth: install gets registry-tokens only when registries lists a registry" \
  "$(grep -c "^        REGISTRY_TOKENS: \${{ inputs.registries != '' && inputs.registry-tokens || '' }}$" "$action/action.yaml")" "1"

fresh auth-oidc
route "$oidc&audience=https%3A%2F%2Fnpm.test" 200 '{"value":"fake-id-token"}'
route https://npm.test/-/whoami 200 '{"username":"ci"}'
install REGISTRIES=https://npm.test ACTIONS_ID_TOKEN_REQUEST_URL="$oidc" ACTIONS_ID_TOKEN_REQUEST_TOKEN=fake-request-token "$tokens"
expect "auth: an ID token the registry's whoami accepts is used directly" "$status $(npmrc_env)" \
  "0 npmrc=one REGISTRY_TOKEN_1=fake-id-token "
logged "auth: the direct OIDC method is logged" 'npm.test: authenticated via OIDC ID token'
logged "auth: the ID token is masked" '::add-mask::fake-id-token'
expect "auth: whoami gets the ID token as a bearer" "$(grep -c 'Authorization: Bearer fake-id-token' "$FIXTURES/headers")" "1"

fresh auth-oidc-rejected
route "$oidc&audience=https%3A%2F%2Fnpm.test" 200 '{"value":"fake-id-token"}'
route https://npm.test/-/whoami 401 '{"error":"unauthorized"}'
install REGISTRIES=https://npm.test ACTIONS_ID_TOKEN_REQUEST_URL="$oidc" "$tokens"
expect "auth: an ID token whoami rejects falls back to the token" "$status $(npmrc_env)" \
  "0 npmrc=one REGISTRY_TOKEN_1=fake-npm-token "
logged "auth: the rejection is noted" '::notice::npm.test: OIDC rejected by registry, falling back to token'

fresh auth-exchange
route "$oidc&audience=npm.test" 200 '{"value":"fake-id-token"}'
route https://npm.test/-/oidc/token 200 '{"token":"fake-exchanged-token"}'
install REGISTRIES='https://npm.test oidc-path=/-/oidc/token audience={host}' ACTIONS_ID_TOKEN_REQUEST_URL="$oidc" "$tokens"
expect "auth: a per-registry exchange path and audience trade the ID token" \
  "$status $(npmrc_env)$(cat "$FIXTURES/methods") $(requested whoami)" \
  "0 npmrc=one REGISTRY_TOKEN_1=fake-exchanged-token POST 0"
logged "auth: the exchange method is logged" 'npm.test: authenticated via OIDC exchange'
logged "auth: the exchanged token is masked" '::add-mask::fake-exchanged-token'

fresh auth-anonymous
install REGISTRIES='https://npm.test bogus=1' ACTIONS_ID_TOKEN_REQUEST_URL="$oidc"
expect "auth: no OIDC and no token still installs, with no auth line" "$status $(npmrc_env)[$(npmrc)]" \
  "0 npmrc=one [registry=https://npm.test/ ]"
logged "auth: an unknown registry option warns" '::warning::npm.test: ignoring unknown registry option bogus=1'
logged "auth: an unavailable ID token is noted" '::notice::npm.test: OIDC token unavailable, falling back to token'
logged "auth: the anonymous install warns" '::warning::npm.test: no OIDC and no token; installing anonymously'

# oidc=off: straight to the token, even where OIDC would have worked
fresh auth-oidc-off
route "$oidc&audience=https%3A%2F%2Fnpm.test" 200 '{"value":"fake-id-token"}'
route https://npm.test/-/whoami 200 '{"username":"ci"}'
install REGISTRIES='https://npm.test oidc=off' ACTIONS_ID_TOKEN_REQUEST_URL="$oidc" "$tokens"
expect "auth: oidc=off takes the token without fetching an ID token or probing whoami" \
  "$status $(npmrc_env)$(requested .)" "0 npmrc=one REGISTRY_TOKEN_1=fake-npm-token 0"
logged "auth: oidc=off logs the token method" 'npm.test: authenticated via registry-tokens'
unlogged "auth: oidc=off is a known option" 'ignoring unknown registry option'
unlogged "auth: oidc=off notes no OIDC fallback" '::notice::'

fresh auth-oidc-off-anonymous
install REGISTRIES='https://npm.test oidc=off' ACTIONS_ID_TOKEN_REQUEST_URL="$oidc"
expect "auth: oidc=off with no token stays anonymous, with no auth line and no request" \
  "$status $(npmrc_env)[$(npmrc)] $(requested .)" "0 npmrc=one [registry=https://npm.test/ ] 0"
logged "auth: oidc=off with no token warns" '::warning::npm.test: OIDC off and no token; continuing anonymously'

fresh auth-oidc-off-mixed
route "$oidc&audience=https%3A%2F%2Fprivate.test" 200 '{"value":"fake-id-token"}'
route https://private.test/-/whoami 200 '{"username":"ci"}'
install REGISTRIES=$'https://npm.test oidc=off audience={host}\nhttps://private.test' ACTIONS_ID_TOKEN_REQUEST_URL="$oidc" "$tokens"
expect "auth: oidc=off turns OIDC off for its own line only" \
  "$status $(npmrc_env)$(requested npm_test) $(requested private_test)" \
  "0 npmrc=one REGISTRY_TOKEN_1=fake-npm-token REGISTRY_TOKEN_2=fake-id-token 0 2"

# W7: a key is an origin or a URL with a path, compared normalised, and covers every registry under it
fresh auth-token-keys
install REGISTRIES=$'https://registry.test/npm/private\nhttps://npm.test\nhttps://registry.test/npmx' \
  REGISTRY_TOKENS=$'https://REGISTRY.test=fake-origin-token\nHTTPS://Npm.Test:443/=fake-npm-token'
expect "auth: an origin key covers a registry with a path, and a key's case and default port never matter" \
  "$status $(npmrc_env)" \
  "0 npmrc=one REGISTRY_TOKEN_1=fake-origin-token REGISTRY_TOKEN_2=fake-npm-token REGISTRY_TOKEN_3=fake-origin-token "
fresh auth-token-longest
install REGISTRIES=$'https://registry.test/npm/private\nhttps://registry.test/npmx\nhttps://registry.test/other' \
  REGISTRY_TOKENS=$'https://registry.test/npm=fake-path-token\nhttps://registry.test=fake-origin-token\nhttps://registry.test/npm/private/=fake-exact-token'
expect "auth: the longest matching key wins, whatever its order, and a path key covers only paths under it" \
  "$status $(npmrc_env)" \
  "0 npmrc=one REGISTRY_TOKEN_1=fake-exact-token REGISTRY_TOKEN_2=fake-origin-token REGISTRY_TOKEN_3=fake-origin-token "
fresh auth-token-path-only
install REGISTRIES=$'https://registry.test/npmx\nhttps://registry.test\nhttps://other.test/npm' \
  REGISTRY_TOKENS=$'https://registry.test/npm=fake-path-token\nhttps://other.test=fake-other-token'
expect "auth: a path key never covers a sibling path or its own origin" "$status $(npmrc_env)" \
  "0 npmrc=one REGISTRY_TOKEN_3=fake-other-token "
logged "auth: a registry no key covers stays anonymous" '::warning::registry.test/npmx: no OIDC and no token; installing anonymously'
# the helpers the auth loads: kept for a caller that had them, gone for one that had not
fresh auth-helpers
# shellcheck disable=SC2016
env -u ACTIONS_ID_TOKEN_REQUEST_URL PATH="$sandbox/bin:$PATH" HOME="$home" RUNNER_TEMP="$runner_temp" GITHUB_ACTION_PATH="$action" \
  bash --noprofile --norc -eo pipefail -c '
    auth=$(tr -d "\r" < "$1")
    REGISTRIES=https://a.test REGISTRY_TOKENS=https://a.test=fake-a-token
    eval "$auth"
    echo "bare: $(declare -F | grep -c " registry_" || true)"
    lib=$(tr -d "\r" < "$GITHUB_ACTION_PATH/../shared/registry-url.sh")
    eval "$lib"
    eval "$auth"
    echo "loaded: $(declare -F | awk "/ registry_/ { print \$3 }" | tr "\n" " ")"
  ' helpers "$shared/registry-auth.sh" > "$log" 2>&1 && status=0 || status=$?
expect "auth: the auth leaves no helper behind, and keeps the ones its caller loaded" \
  "$status $(sed -nE 's/^(bare|loaded): /\1=/p' "$log" | tr '\n' ' ')" \
  "0 bare=0 loaded=registry_is_npmjs registry_normalize  "

# a Windows checkout with core.autocrlf=true
fresh auth-crlf
mkdir -p "$sandbox/crlf/quality" "$sandbox/crlf/shared"
for file in registry-auth.sh registry-url.sh; do sed $'s/$/\r/' "$shared/$file" > "$sandbox/crlf/shared/$file"; done
install GITHUB_ACTION_PATH="$sandbox/crlf/quality" REGISTRIES=https://npm.test "$tokens"
expect "auth: a CRLF checkout of the shared scripts still authenticates" "$status $(npmrc_env)" \
  "0 npmrc=one REGISTRY_TOKEN_1=fake-npm-token "

fresh auth-missing
mkdir -p "$sandbox/lone/quality"
install GITHUB_ACTION_PATH="$sandbox/lone/quality" REGISTRIES=https://npm.test "$tokens"
expect "auth: a missing shared script fails the step before install" "$([ "$status" -ne 0 ] && echo failed) [$(cat "$PNPM_ARGS")]" "failed []"

# a later step, such as a publish, sourcing the script again in its own shell, or twice in one
fresh auth-twice
: > "$PNPM_ARGS"
export PNPM_ENV="$FIXTURES/pnpm-env"
# shellcheck disable=SC2016
env -u pnpm_config_npmrc_auth_file -u pnpm_config_userconfig -u npm_config_userconfig -u NPM_CONFIG_USERCONFIG \
  -u ACTIONS_ID_TOKEN_REQUEST_URL PATH="$sandbox/bin:$PATH" HOME="$home" RUNNER_TEMP="$runner_temp" \
  GITHUB_ACTION_PATH="$action" bash --noprofile --norc -eo pipefail -c '
    set -uo pipefail
    auth=$(tr -d "\r" < "$1")
    REGISTRIES=https://a.test REGISTRY_TOKENS=https://a.test=fake-a-token
    eval "$auth"
    REGISTRIES=https://b.test REGISTRY_TOKENS=https://b.test=fake-b-token
    eval "$auth"
    pnpm publish
  ' twice "$shared/registry-auth.sh" > "$log" 2>&1 && status=0 || status=$?
# shellcheck disable=SC2016
expect "auth: sourcing twice in one shell layers both registries" "$status $(npmrc_env)[$(npmrc)]" \
  '0 npmrc=one REGISTRY_TOKEN_1=fake-a-token REGISTRY_TOKEN_2=fake-b-token [registry=https://npm.test/ //a.test/:_authToken=${REGISTRY_TOKEN_1}  //b.test/:_authToken=${REGISTRY_TOKEN_2} ]'
expect "auth: sourcing twice leaves no temporary npmrc behind" "$(leftovers)" "0"

# W9: the inputs a reusable workflow passes through as '' take their defaults
# shellcheck disable=SC2016
expect "W9 action.yaml: checkout '' checks out, as only 'false' skips it" \
  "$(awk '/^    - name: Code Checkout$/ { on = 1; next } on && /^      if: / { print; exit }' "$action/action.yaml")" \
  "      if: \${{ inputs.checkout != 'false' }}"
# shellcheck disable=SC2016
expect "W9 action.yaml: registry-oidc-audience '' takes {origin}" \
  "$(grep -cxF "        OIDC_AUDIENCE: \${{ inputs.registry-oidc-audience || '{origin}' }}" "$action/action.yaml")" "1"
# shellcheck disable=SC2016
expect "W9 quality.yaml: runner '' runs on ubuntu-latest" \
  "$(grep -cF "&& fromJSON(inputs.runner) || inputs.runner || 'ubuntu-latest' }}" "$action/../../workflows/quality.yaml")" "1"

leaked=$(cat "$sandbox"/api-auth-*/log | grep -F -- fake- | grep -cv '^::add-mask::' || true)
stored=$(cat "$sandbox"/api-auth-*/pnpm-env.npmrc | grep -cF -- fake- || true)
expect "auth: tokens reach the log only to be masked, and the npmrc never" "$leaked $stored" "0 0"

# --- pnpm version -------------------------------------------------------------------------------------------------

# the Lockfile Detection step's own run block, so the simulation also covers how it loads ../shared/pnpm-version.sh
lockfile_step=$(awk '
  /^    - id: lockfile$/ { found = 1; next }
  found && /^      run: \|$/ { body = 1; next }
  body && /^$/ { print; next }
  body && /^        / { print substr($0, 9); next }
  body { exit }
' "$action/action.yaml")

# version <package.json content, or - for none>: the pnpm-version that step hands pnpm/setup, in brackets
version() {
  local project="$sandbox/pnpm-version"
  rm -rf "$project"
  mkdir -p "$project"
  [ "$1" = - ] || printf '%s\n' "$1" > "$project/package.json"
  export GITHUB_OUTPUT="$sandbox/pnpm-version-output"
  : > "$GITHUB_OUTPUT"
  (cd "$project" && GITHUB_ACTION_PATH="$action" bash --noprofile --norc -eo pipefail -c "$lockfile_step") > /dev/null
  echo "[$(output pnpm-version)]"
}

expect "pnpm: a packageManager pin is left to pnpm/setup" "$(version '{"packageManager":"pnpm@11.6.0+sha512.abc"}')" "[]"
expect "pnpm: a devEngines.packageManager pin is left to pnpm/setup" \
  "$(version '{"devEngines":{"packageManager":{"name":"pnpm","version":"^11.0.0"}}}')" "[]"
expect "pnpm: a pnpm entry in a devEngines.packageManager list is left to pnpm/setup" \
  "$(version '{"devEngines":{"packageManager":[{"name":"npm","version":"^11.0.0"},{"name":"pnpm","version":"^11.0.0"}]}}')" "[]"
expect "pnpm: a package.json without a pin falls back" "$(version '{"name":"project"}')" "[11]"
expect "pnpm: another package manager's pin falls back" "$(version '{"packageManager":"yarn@4.0.0"}')" "[11]"
expect "pnpm: so does a devEngines.packageManager for another package manager" \
  "$(version '{"devEngines":{"packageManager":{"name":"yarn","version":"4.0.0"}}}')" "[11]"
expect "pnpm: a missing package.json falls back" "$(version -)" "[11]"
# shellcheck disable=SC2016
expect "pnpm: the setup step takes that version" \
  "$(grep -cxF '        version: ${{ steps.lockfile.outputs.pnpm-version }}' "$action/action.yaml")" "1"

# --- cache saving -------------------------------------------------------------------------------------------------

# a failed lint run leaves an ESLint cache that hides the files it rewrote, and pull_request_target runs in the base
# branch's cache scope, which later push and release runs restore from
# condition <name>: the if: of the action step with that name
condition() { awk -v name="    - name: $1" '$0 == name { found = 1; next } found && /^    - / { exit } found && /^      if: / { sub(/^      if: /, ""); print }' "$action/action.yaml"; }
# shellcheck disable=SC2016
expect "cache: the tool cache is saved only by a run that passed, and never on pull_request_target" "$(condition 'Tool Cache Storing')" \
  "\${{ success() && inputs.cache-paths != '' && github.event_name != 'pull_request_target' }}"
# shellcheck disable=SC2016
expect "cache: the pnpm store is never saved on pull_request_target either" \
  "$(grep -cxF "        save-cache: \${{ github.ref_name == github.event.repository.default_branch && github.event_name != 'pull_request_target' }}" "$action/action.yaml")" "1"

# --- lint drift check ---------------------------------------------------------------------------------------------

# the Lint Drift Check step's own run block
drift_step=$(awk '
  /^    - name: Lint Drift Check$/ { found = 1; next }
  found && /^      run: \|$/ { body = 1; next }
  body && /^$/ { print; next }
  body && /^        / { print substr($0, 9); next }
  body { exit }
' "$action/action.yaml")
drift_repo="$sandbox/drift"
git init -q "$drift_repo"
(
  cd "$drift_repo"
  git config user.email simulate@example.com
  git config user.name simulate
  git config commit.gpgsign false
  # a line that would read as a workflow command once the runner trims its leading space
  printf 'const a = 1\n::error::injected\n' > small.ts
  for line in $(seq 600); do echo "const v$line = $line"; done > large.ts
  git add small.ts large.ts
  git commit -q -m init
)
log="$sandbox/drift-log"

# drift: runs the step as the runner would in the drift repository, into $log
drift() {
  status=0
  (cd "$drift_repo" && SCRIPT=lint bash --noprofile --norc -eo pipefail -c "$drift_step") > "$log" 2>&1 || status=$?
}

drift
expect "drift: a clean tree passes silently" "$status [$(cat "$log")]" "0 []"

printf 'const a = 2\n::error::injected\n' > "$drift_repo/small.ts"
echo untracked > "$drift_repo/output.js"
drift
expect "drift: a rewrite fails the step with exit 1" "$status" "1"
logged "drift: the error names the lint script" "::error::lint rewrote tracked files; run 'pnpm run lint' locally"
logged "drift: the summary lists the rewritten file" " small.ts | 2 +-"
logged "drift: the log carries the full patch" "+const a = 2"
summary=$(grep -n ' small.ts | ' "$log" | cut -d : -f 1 || true)
change=$(grep -n '^+const a = 2$' "$log" | cut -d : -f 1 || true)
expect "drift: the patch follows the summary" \
  "$([ "${summary:-0}" -gt 0 ] && [ "${change:-0}" -gt "${summary:-0}" ] && echo after)" "after"
unlogged "drift: untracked output is not part of the patch" "output.js"
unlogged "drift: a short patch is not truncated" "patch truncated"
token=$(sed -n 's/^::stop-commands:://p' "$log")
# where the error, the pause, the summary, the patch's command-like line and the resume first appear, in that order
positions=$(for pattern in '^::error::lint rewrote' '^::stop-commands::' '^ small.ts | ' '^ ::error::injected$' "^::$token::\$"; do
  grep -n -m 1 -e "$pattern" "$log" | cut -d : -f 1
done || true)
expect "drift: workflow commands pause after the error, before the summary and patch, and resume on the last line" \
  "$(wc -l <<< "$positions" | tr -d ' ') $(sort -n -c <<< "$positions" 2> /dev/null && echo ordered) $(tail -n 1 "$log")" \
  "5 ordered ::$token::"
expect "drift: each run pauses with its own token" \
  "$(drift && sed -n 's/^::stop-commands:://p' "$log" | grep -cxF -- "$token" || true)" "0"

git -C "$drift_repo" checkout -q -- small.ts
for line in $(seq 600); do echo "const v$line = $((line + 1))"; done > "$drift_repo/large.ts"
drift
expect "drift: a mass rewrite still fails with exit 1" "$status" "1"
logged "drift: its patch is truncated with a note" \
  "... patch truncated to its first 500 of 1205 lines; the summary above lists every rewritten file"
expect "drift: the log stays bounded" "$([ "$(wc -l < "$log")" -lt 520 ] && echo bounded)" "bounded"
echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
