# shellcheck shell=bash
# registry URL helpers, sourced (never run) by the publish action's validate.sh, registry.sh, republish.sh and
# targets.sh, and by registry-auth.sh for its registry-tokens keys, so every registry either action compares is spelled
# one way; loaded CRLF-safely as the other scripts are:
#   lib=$(tr -d '\r' < "$GITHUB_ACTION_PATH/../shared/registry-url.sh")
#   eval "$lib"

# registry_normalize <url>: the URL with its scheme and host lowercased, the scheme's default port (https :443, http
# :80) and every trailing / dropped; the path keeps its case, and no scheme is rewritten; empty stays empty
registry_normalize() {
  local url="$1" scheme rest authority path userinfo=""
  while [ "${url%/}" != "$url" ]; do url="${url%/}"; done
  case "$url" in
    *://*) ;;
    *)
      printf '%s\n' "$url"
      return
      ;;
  esac
  scheme=$(printf '%s' "${url%%://*}" | tr '[:upper:]' '[:lower:]')
  rest="${url#*://}"
  authority="${rest%%/*}"
  path="${rest#"$authority"}"
  case "$authority" in *@*)
    userinfo="${authority%@*}@"
    authority="${authority##*@}"
    ;;
  esac
  authority=$(printf '%s' "$authority" | tr '[:upper:]' '[:lower:]')
  case "$scheme:$authority" in
    https:*:443) authority="${authority%:443}" ;;
    http:*:80) authority="${authority%:80}" ;;
  esac
  printf '%s://%s%s%s\n' "$scheme" "$userinfo" "$authority" "$path"
}

# registry_is_npmjs <url>: whether the URL is on registry.npmjs.org, over https or http alike, on any port or path
registry_is_npmjs() {
  local url host
  url=$(registry_normalize "$1")
  case "$url" in
    https://* | http://*) ;;
    *) return 1 ;;
  esac
  host="${url#*://}"
  host="${host%%/*}"
  host="${host##*@}"
  # any port: fail closed on an odd spelling such as http://registry.npmjs.org:443
  host="${host%:*}"
  [ "$host" = registry.npmjs.org ]
}
