#!/run/current-system/sw/bin/bash
# FortiGate captive-portal auto-login (fgtauth).
# Event-driven: probes connectivity, logs in only when the portal intercepts.
# The fgtauth magic token is discovered fresh on every attempt; it is not stored,
# so a changing token does not need to be tracked.
# Manual source — deployed via home.nix `bin/forti-portal`.
set -u
export PATH="$HOME/.nix-profile/bin:/run/current-system/sw/bin:/usr/bin:/bin"

PROBE="${FORTI_PROBE:-http://connectivitycheck.gstatic.com/generate_204}"
PORTAL_FALLBACK="${FORTI_PORTAL:-https://10.255.255.1:1003}"
CREDS="${FORTI_CREDS:-$HOME/.config/forti-portal/credentials}"
LOG="${FORTI_LOG:-$HOME/.local/share/forti-portal/portal.log}"

log() { mkdir -p "$(dirname "$LOG")"; printf '%s %s\n' "$(date '+%F %T')" "$*" >>"$LOG"; }
usage() { printf 'usage: %s [--once | --status | <username>]\n' "$(basename "$0")"; }
die() { log "ERROR: $*"; printf 'error: %s\n' "$*" >&2; exit 1; }

decode_entities() {
  sed -e 's/&amp;/\&/g' -e 's/&quot;/"/g' -e "s/&#39;/'/g" -e 's/&lt;/</g' -e 's/&gt;/>/g'
}

# 204 from the probe means the portal is not in the way.
probe_online() {
  local code
  code=$(curl -sk --max-time 8 -o /dev/null -w '%{http_code}' "$PROBE" 2>/dev/null) || return 1
  [ "$code" = "204" ]
}

# Find the live login page: follow the interception redirect if there is one,
# otherwise use a page the probe returned directly, otherwise the portal root.
fetch_login_page() {
  local out="$1" url
  url=$(curl -sk --max-time 8 -o "$TMP/probe.body" -w '%{redirect_url}' "$PROBE" 2>/dev/null)
  if [ -n "$url" ]; then
    LOGIN_URL="$url"
  elif grep -Eqi 'fgtauth|name="magic"' "$TMP/probe.body" 2>/dev/null; then
    LOGIN_URL="$PORTAL_FALLBACK"
    cp "$TMP/probe.body" "$out"
    grep -Eqi 'fgtauth|name="magic"' "$out"
    return $?
  else
    LOGIN_URL="$PORTAL_FALLBACK"
  fi
  curl -sk --max-time 10 -c "$JAR" -b "$JAR" -L "$LOGIN_URL" -o "$out" 2>/dev/null || return 1
  grep -Eqi 'fgtauth|name="magic"' "$out"
}

# Resolve the form action against the portal origin.
form_action() {
  local a base
  a=$(grep -oE '<form[^>]*action="[^"]*"' "$1" 2>/dev/null | head -n1 \
      | sed -n 's/.*action="\([^"]*\)".*/\1/p' | decode_entities)
  [ -n "$a" ] || a="$PORTAL_FALLBACK/"
  case "$a" in
    http://*|https://*) printf '%s' "$a" ;;
    /*) base=$(printf '%s' "${LOGIN_URL:-$PORTAL_FALLBACK}" | sed -E 's#^([a-z]+://[^/]+).*#\1#'); printf '%s%s' "$base" "$a" ;;
    *) printf '%s/%s' "$PORTAL_FALLBACK" "$a" ;;
  esac
}

# Submit every field the form actually asks for, with username/password filled
# from the credentials. Hidden fields (magic, 4Tredir) are carried as-is.
do_login() {
  local page="$TMP/login.html" action args=() tag type name value code
  LOGIN_URL=""
  if ! fetch_login_page "$page"; then
    log "portal page not recognized"
    return 1
  fi
  action=$(form_action "$page")
  while IFS= read -r tag; do
    type=$(printf '%s' "$tag" | sed -n 's/.*type="\([^"]*\)".*/\1/p')
    name=$(printf '%s' "$tag" | sed -n 's/.*name="\([^"]*\)".*/\1/p')
    [ -n "$name" ] || continue
    case "${type:-text}" in
      submit|button|reset|image) continue ;;
      checkbox)
        case "$tag" in *checked*) : ;; *) continue ;; esac
        ;;
    esac
    case "$name" in
      username|user|ft_un|auth_user) value="$PORTAL_USER" ;;
      password|pass|ft_pd|auth_pass) value="$PORTAL_PASS" ;;
      *) value=$(printf '%s' "$tag" | sed -n 's/.*value="\([^"]*\)".*/\1/p' | decode_entities) ;;
    esac
    [ "$type" = "checkbox" ] && [ -z "$value" ] && value=on
    args+=(--data-urlencode "$name=$value")
  done < <(grep -oE '<input[^>]*>' "$page")
  code=$(curl -sk --max-time 15 -c "$JAR" -b "$JAR" -o "$TMP/login.resp" \
         -w '%{http_code}' -L "${args[@]}" "$action" 2>/dev/null) || return 1
  log "POST $action -> HTTP ${code:-?}"
  sleep 2
  probe_online
}

[ -f "$CREDS" ] || die "no credentials file: $CREDS"
. "$CREDS"

MODE=loop
for arg in "$@"; do
  case "$arg" in
    --once) MODE=once ;;
    --status) MODE=status ;;
    -h|--help) usage; exit 0 ;;
    -*) usage; exit 2 ;;
    *) PORTAL_USER="$arg" ;;
  esac
done
[ -n "${PORTAL_USER:-}" ] && [ -n "${PORTAL_PASS:-}" ] || die "credentials empty"

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
JAR="$TMP/cookies"

case "$MODE" in
  status)
    if probe_online; then say="online"; else say="portal intercept"; fi
    printf '%s\n' "$say"
    [ "$say" = "online" ]
    exit $?
    ;;
  once)
    if probe_online; then
      log "already online"
      printf 'already online\n'
      exit 0
    fi
    log "portal intercept — logging in ($PORTAL_USER)"
    if do_login; then
      log "back online ($PORTAL_USER)"
      printf 'online\n'
      exit 0
    fi
    log "login failed ($PORTAL_USER)"
    printf 'login failed\n'
    exit 1
    ;;
esac

log "started (user: $PORTAL_USER)"
down=false
while true; do
  if probe_online; then
    $down && log "back online ($PORTAL_USER)"
    down=false
    sleep 15
  else
    log "portal intercept — logging in ($PORTAL_USER)"
    down=true
    do_login || log "login attempt failed"
    sleep 5
  fi
done
