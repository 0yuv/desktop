#!/usr/bin/env bash
# Hostel captive-portal auto-login (pfSense).
# Loops forever: checks the portal state, logs in only when the session drops.
# Username-agnostic: `hostel-portal <username>` overrides the default user,
# same password is reused. Manual source — managed via home.nix `bin/hostel-portal`.
set -u
export PATH="/home/yuv/.nix-profile/bin:/run/current-system/sw/bin:/usr/bin:/bin"
PORTAL="http://172.20.28.1:8002"
ZONE="hostelzone"
CREDS="$HOME/.config/hostel-portal/credentials"
LOG="$HOME/.local/share/hostel-portal/portal.log"

log() { mkdir -p "$(dirname "$LOG")"; echo "$(date '+%F %T') $*" >>"$LOG"; }

[ -f "$CREDS" ] || { log "ERROR: no credentials file"; exit 1; }
. "$CREDS"
[ -n "${1:-}" ] && PORTAL_USER="$1"
[ -z "${PORTAL_USER:-}" ] || [ -z "${PORTAL_PASS:-}" ] && { log "ERROR: credentials empty"; exit 1; }

TMP=$(mktemp)
trap 'rm -f "$TMP"' EXIT
log "started (user: $PORTAL_USER)"

down=false
while true; do
  if curl -sk --max-time 10 "$PORTAL/index.php?zone=$ZONE" -o "$TMP" 2>/dev/null; then
    if grep -q 'logout_id' "$TMP"; then
      $down && log "back online ($PORTAL_USER)"
      down=false
      sleep 15
    else
      log "session dropped — logging in ($PORTAL_USER)"
      down=true
      curl -sk --max-time 15 \
        --data-urlencode "auth_user=$PORTAL_USER" \
        --data-urlencode "auth_pass=$PORTAL_PASS" \
        --data-urlencode "zone=$ZONE" \
        --data-urlencode "redirurl=$PORTAL/index.php?zone=$ZONE" \
        --data-urlencode "accept=1" \
        "$PORTAL/" -o /dev/null
      sleep 5
    fi
  else
    sleep 5
  fi
done
