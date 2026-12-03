#!/usr/bin/env bash
# authenticates pnpm against private registries for the rest of the calling step, shared by the quality and publish
# actions: each registry tries a GitHub OIDC token first (unless its line says oidc=off), then the caller's token, then
# stays anonymous with a warning
#
# SOURCED, NOT RUN: the auth lives in exported variables that the step's later pnpm commands must see, so a child
# process could not hand them back. Windows runners may check the file out with CRLF endings, so strip them first; the
# assignment fails the step when the file cannot be read, which `. <(...)` would not:
#   auth=$(tr -d '\r' < "$GITHUB_ACTION_PATH/../shared/registry-auth.sh")
#   eval "$auth"
# the auth then lasts until that step's shell exits; another step sources it again with its own inputs
#
# input (env):
#   REGISTRIES                    registries, one per line, as `<origin> [oidc-path=<path>] [audience=<aud>]
#                                 [oidc=off]`; oidc=off skips that line's OIDC attempt and goes straight to its token,
#                                 e.g. for npmjs, where pnpm does trusted publishing itself and whoami only adds noise;
#                                 empty leaves pnpm's config untouched
#   OIDC_PATH                     path on each registry that trades the GitHub ID token for an install token; empty
#                                 presents the ID token itself, once <origin>/-/whoami names a user for it
#   OIDC_AUDIENCE                 audience of the GitHub ID token; {origin} is the registry origin, {host} its hostname
#   REGISTRY_TOKENS               fallback tokens as `<key>=<token>` lines; the key is an origin, or a URL with a
#                                 path, and covers every registry line it normalises to or lies under (registry-url.sh
#                                 lowercases the scheme and host and drops the default port and trailing slashes); the
#                                 longest matching key wins
#   GITHUB_ACTION_PATH            the calling action's directory, whose ../shared/registry-url.sh is loaded
#   ACTIONS_ID_TOKEN_REQUEST_URL  set by the runner when the job grants `id-token: write`; absent skips OIDC
#   ACTIONS_ID_TOKEN_REQUEST_TOKEN
#   RUNNER_TEMP                   where the per-step npmrc goes; falls back to TMPDIR, then /tmp
# output (exported, only when REGISTRIES lists a registry):
#   REGISTRY_TOKEN_<n>            the token of the n-th authenticated registry line, masked in the log
#   pnpm_config_npmrc_auth_file, pnpm_config_userconfig, npm_config_userconfig, NPM_CONFIG_USERCONFIG
#                                 a per-step npmrc, seeded from the user's, that adds one line per authenticated
#                                 registry, `//<host>/:_authToken=${REGISTRY_TOKEN_<n>}`: a reference, never a token
# cleanup: an EXIT trap removes the per-step npmrc, replacing any EXIT trap the step set before sourcing; a step that
# sets its own EXIT trap after sourcing must remove "${registry_auth_files[@]}" itself
# sourcing again in the same shell layers on top: the new npmrc is seeded from the current one, the token numbers carry
# on, and the trap removes every npmrc made
#
# requires bash 3.2+, curl and jq; works under the runner's `-eo pipefail` and under `-u`, and leaves the caller's
# shell options, variables and functions alone apart from the outputs above and its own `registry_auth_*` bookkeeping

registry_auth() {
  local curl_options=(--max-time 30 --retry 2)
  local npmrc user_npmrc line registry options host hostname token method exchange_path audience oidc word encoded
  local normalized
  local id_token variable registries="${REGISTRIES:-}"
  local -a words

  [ -n "${registries//[[:space:]]/}" ] || return 0

  # a per-step npmrc, seeded from the user's, keeps tokens out of the user npmrc and away from later steps
  npmrc="$(mktemp "${RUNNER_TEMP:-${TMPDIR:-/tmp}}/registry-npmrc.XXXXXX")" || return 1
  registry_auth_files=(${registry_auth_files[@]+"${registry_auth_files[@]}"} "$npmrc")
  trap 'rm -f "${registry_auth_files[@]}"' EXIT
  # seed from the config pnpm would read, then point every name pnpm checks at the per-step file
  user_npmrc="${pnpm_config_npmrc_auth_file:-${pnpm_config_userconfig:-${npm_config_userconfig:-${NPM_CONFIG_USERCONFIG:-$HOME/.npmrc}}}}"
  # the trailing newline keeps the first auth line off a seed that lacks one (e.g. setup-node's npmrc)
  if [ -f "$user_npmrc" ]; then { cat "$user_npmrc"; echo; } > "$npmrc"; fi
  export pnpm_config_npmrc_auth_file="$npmrc" pnpm_config_userconfig="$npmrc" npm_config_userconfig="$npmrc" NPM_CONFIG_USERCONFIG="$npmrc"

  while IFS= read -r line; do
    line="${line%$'\r'}"
    # a line is `<registry> [oidc-path=<path>] [audience=<aud>] [oidc=off]`, the registry an origin or a URL with a
    # path; the token fallback matches it by key, see registry_auth_token
    read -r registry options <<< "$line"
    registry="${registry%/}"
    [ -z "$registry" ] && continue
    host="${registry#*://}"
    hostname="${host%%/*}"
    hostname="${hostname%%:*}"
    registry_auth_index=$((${registry_auth_index:-0} + 1))
    token=""
    method=""

    # per-registry options override the inputs
    exchange_path="${OIDC_PATH:-}"
    audience="${OIDC_AUDIENCE:-}"
    oidc=on
    read -ra words <<< "$options"
    for word in ${words[@]+"${words[@]}"}; do
      case "$word" in
        oidc-path=*) exchange_path="${word#oidc-path=}" ;;
        audience=*) audience="${word#audience=}" ;;
        oidc=off) oidc=off ;;
        *) echo "::warning::$host: ignoring unknown registry option $word" ;;
      esac
    done
    audience="${audience//'{origin}'/$registry}"
    audience="${audience//'{host}'/$hostname}"

    # prefer OIDC: needs the caller job to grant id-token: write, and the line not to turn it off
    if [ "$oidc" = on ] && [ -n "${ACTIONS_ID_TOKEN_REQUEST_URL:-}" ]; then
      encoded=$(jq -rn --arg a "$audience" '$a|@uri') || encoded=""
      [ -n "$encoded" ] && id_token=$(curl -fsSL "${curl_options[@]}" -H "Accept: application/json" -H "Authorization: bearer ${ACTIONS_ID_TOKEN_REQUEST_TOKEN:-}" \
        "$ACTIONS_ID_TOKEN_REQUEST_URL&audience=$encoded" | jq -er .value) || id_token=""
      registry_auth_usable "$id_token" || id_token=""

      if [ -z "$id_token" ]; then
        echo "::notice::$host: OIDC token unavailable, falling back to token"
      else
        echo "::add-mask::$id_token"
        if [ -n "$exchange_path" ]; then
          # exchange mode: the registry trades the ID token for an install token
          token=$(curl -fsSL "${curl_options[@]}" -X POST -H "Authorization: Bearer $id_token" "$registry$exchange_path" | jq -er .token) || token=""
          registry_auth_usable "$token" || token=""
          method="OIDC exchange"
        elif curl -fsS "${curl_options[@]}" -H "Accept: application/json" -H "Authorization: Bearer $id_token" "$registry/-/whoami" \
          | jq -e '.username // empty | select(type == "string" and . != "")' > /dev/null; then
          # direct mode: the registry accepts the ID token itself, shown by naming the user it maps to
          token="$id_token"
          method="OIDC ID token"
        fi
        [ -n "$token" ] || echo "::notice::$host: OIDC rejected by registry, falling back to token"
      fi
    fi

    # fall back to the caller's token for this registry, keyed by its origin or by a URL with a path, both sides
    # normalised, so the key's case and trailing slash never matter
    if [ -z "$token" ]; then
      token=$(registry_auth_token "$(registry_normalize "$registry")")
      registry_auth_usable "$token" || token=""
      [ -n "$token" ] && method="registry-tokens"
    fi

    if [ -z "$token" ]; then
      # fork PRs and public callers without secrets still install public packages
      if [ "$oidc" = on ]; then
        echo "::warning::$host: no OIDC and no token; installing anonymously"
      else
        echo "::warning::$host: OIDC off and no token; continuing anonymously"
      fi
      continue
    fi

    echo "$host: authenticated via $method"
    echo "::add-mask::$token"
    # one variable per registry line, so two hosts can never share a token
    variable="REGISTRY_TOKEN_$registry_auth_index"
    export "$variable=$token"
    # the npmrc holds a literal reference that pnpm expands at read time, never the token itself; its key is the
    # registry normalised, as pnpm keys auth by the lowercase host without the default port
    normalized=$(registry_normalize "$registry")
    # shellcheck disable=SC2016
    printf '%s\n' "//${normalized#*://}/:_authToken=\${$variable}" >> "$npmrc"
  done <<< "$registries"
}

# registry_auth_token <normalised registry>: the REGISTRY_TOKENS value whose key, normalised, is the registry or an
# origin or path it lies under; the longest such key wins, so a token for a path beats its origin's, and the first of
# two equal keys wins
registry_auth_token() {
  local line key value best="" length=-1
  while IFS= read -r line; do
    line="${line%$'\r'}"
    case "$line" in *=*) ;; *) continue ;; esac
    key=$(registry_normalize "${line%%=*}")
    value="${line#*=}"
    [ -n "$key" ] || continue
    case "$1" in "$key" | "$key"/*) ;; *) continue ;; esac
    if [ "${#key}" -gt "$length" ]; then
      best="$value"
      length=${#key}
    fi
  done <<< "${REGISTRY_TOKENS:-}"
  printf '%s' "$best"
}

# a token holding a line break cannot be a header or an npmrc value
registry_auth_usable() { case "$1" in '' | *$'\n'* | *$'\r'*) return 1 ;; esac; }

# tracing would print each token before its ::add-mask:: line, so it stays off while the auth runs
case $- in *x*) registry_auth_trace=1; set +x ;; *) registry_auth_trace="" ;; esac
# registry_normalize, from the helpers beside this script, loaded CRLF-safely; the assignment fails the step if they
# cannot be read, and helpers the caller had not loaded go again with the auth's own
registry_auth_loaded=$(declare -F registry_normalize registry_is_npmjs || true)
registry_auth_lib=$(tr -d '\r' < "${GITHUB_ACTION_PATH:?needs GITHUB_ACTION_PATH}/../shared/registry-url.sh")
eval "$registry_auth_lib"
# the step's own -e stays in force, so a failure to create or seed the npmrc fails the step
registry_auth
[ -z "$registry_auth_trace" ] || set -x
unset -f registry_auth registry_auth_token registry_auth_usable
[ -n "$registry_auth_loaded" ] || unset -f registry_normalize registry_is_npmjs
