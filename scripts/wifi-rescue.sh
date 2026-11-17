#!/usr/bin/env bash
# wifi-rescue — recover the Realtek RTL8852BE when it drops off the PCIe bus.
#
# Symptoms it fixes: nmtui shows only "back", no wireless menu; `nmcli` has no
# wifi device; the card is missing from `lspci` after an rtw89 firmware hang.
#
# Escalates least -> most invasive and never reboots on its own. If the card is
# completely absent from PCI after every stage, only a full power-off (power
# drain) can bring it back, and the script tells you exactly how.

set -uo pipefail

SELF=$(readlink -f "$0")
TAG=wifi-rescue

say()    { printf '%s\n' "$*"; printf '%s\n' "$*" | logger -t "$TAG" 2>/dev/null || true; }
section(){ printf '\n== %s ==\n' "$*"; }
usage()  { printf 'usage: %s [--status]\n  (no args)  run recovery\n  --status   print Wi-Fi state only\n' "$(basename "$0")"; }

# --- discovery -------------------------------------------------------------
wlan_dev() {
  local i n
  for i in /sys/class/net/wl*; do
    [ -e "$i" ] || continue
    n=$(basename "$i")
    case "$n" in p2p-*) continue ;; esac
    printf '%s' "$n"
    return 0
  done
  return 1
}

wifi_pci() {
  local d c
  for d in /sys/bus/pci/devices/*; do
    [ -r "$d/class" ] || continue
    c=$(cat "$d/class" 2>/dev/null) || continue
    [ "$c" = "0x028000" ] && basename "$d"
  done
  return 0
}

nm_wifi_connected() {
  nmcli -t -f DEVICE,TYPE,STATE device status 2>/dev/null \
    | awk -F: '$2=="wifi" && $3 ~ /^connected/{f=1} END{exit f?0:1}'
}

print_status() {
  local ids dev
  ids=$(wifi_pci | tr '\n' ' ')
  dev=$(wlan_dev || true)
  say "PCI controller : ${ids:-NONE}"
  say "wlan interface : ${dev:-NONE}"
  say "radio          : $(nmcli radio wifi 2>/dev/null || echo unknown)"
  say "devices        :"
  nmcli -t -f DEVICE,TYPE,STATE,CONNECTION device status 2>/dev/null \
    | while IFS=: read -r d t s c; do say "  $d [$t] $s${c:+ -> $c}"; done
  say "default route  : $(ip route show default 2>/dev/null | head -n1 || true)"
}

# --- args ------------------------------------------------------------------
case "${1:-}" in
  -h|--help) usage; exit 0 ;;
  --status)  section "Wi-Fi status"; print_status; nm_wifi_connected; exit $? ;;
  "")        ;;
  *)         usage; exit 2 ;;
esac

# Fast path: nothing to do (checked unprivileged so no password is needed).
if nm_wifi_connected; then
  section "Wi-Fi status"
  print_status
  say "Wi-Fi is already connected — nothing to do."
  exit 0
fi

# --- need root for the fix -------------------------------------------------
if [ "$(id -u)" -ne 0 ]; then
  exec sudo -- "$SELF" "$@"
fi

section "Initial state"
print_status

if nm_wifi_connected; then
  say "Wi-Fi came up on its own — nothing to do."
  exit 0
fi

# --- stage 1: radio / rfkill ----------------------------------------------
section "Stage 1: unblock radio"
rfkill unblock all 2>/dev/null || true
nmcli radio wifi on 2>/dev/null || true
sleep 1

# --- stage 2: PCI rescan ---------------------------------------------------
section "Stage 2: PCI rescan"
if [ -n "$(wifi_pci)" ]; then
  say "Wireless controller is on the bus."
else
  say "Wireless controller is missing from PCI — rescanning the bus..."
  echo 1 > /sys/bus/pci/rescan 2>/dev/null || true
  sleep 2
  [ -n "$(wifi_pci)" ] && say "Controller reappeared." || say "Still missing."
fi
[ -n "$(wifi_pci)" ] && nm_wifi_connected && exit 0

# --- stage 3: unbind / rebind / reload driver ------------------------------
section "Stage 3: rebind driver"
if [ -n "$(wifi_pci)" ]; then
  nmcli radio wifi off 2>/dev/null || true
  sleep 1
  for dev in $(wifi_pci); do
    say "Removing $dev from the bus..."
    echo 1 > "/sys/bus/pci/devices/$dev/remove" 2>/dev/null || true
  done
  sleep 2
  for m in rtw89_8852be rtw89_8852bt rtw89_8852b_common rtw89_pci rtw89_core; do
    modprobe -r "$m" 2>/dev/null || true
  done
  echo 1 > /sys/bus/pci/rescan 2>/dev/null || true
  sleep 2
  modprobe rtw89_8852be 2>/dev/null || true
  sleep 2
  nmcli radio wifi on 2>/dev/null || true
else
  say "No controller on the bus; skipping driver rebind."
fi

# --- stage 4: NetworkManager ----------------------------------------------
section "Stage 4: restart NetworkManager"
systemctl restart NetworkManager 2>/dev/null || true
sleep 2
nmcli radio wifi on 2>/dev/null || true
nmcli device wifi rescan 2>/dev/null || true
say "Waiting for association..."
for _ in $(seq 1 20); do nm_wifi_connected && break; sleep 1; done

# --- stage 5: bring up saved Wi-Fi profiles -------------------------------
if ! nm_wifi_connected && [ -n "$(wlan_dev)" ]; then
  section "Stage 5: try saved Wi-Fi profiles"
  while IFS=: read -r name type; do
    [ "$type" = "802-11-wireless" ] || continue
    say "Connecting '$name'..."
    timeout 25 nmcli --wait 20 connection up "$name" >/dev/null 2>&1 || true
    nm_wifi_connected && break
  done < <(nmcli -t -f NAME,TYPE connection show 2>/dev/null)
fi

# --- fallback: any other carrier (USB tethering / ethernet) ---------------
section "Other interfaces (USB tethering fallback)"
for dev in $(nmcli -t -f DEVICE,TYPE,STATE device status 2>/dev/null \
             | awk -F: '$2=="ethernet" && $3!="connected"{print $1}'); do
  [ "$(cat "/sys/class/net/$dev/carrier" 2>/dev/null)" = "1" ] || continue
  say "Bringing up $dev..."
  timeout 20 nmcli device connect "$dev" >/dev/null 2>&1 || true
done
say "For temporary internet: plug in your phone, enable USB tethering —"
say "NetworkManager picks it up as an ethernet device automatically."

# --- result ----------------------------------------------------------------
section "Result"
print_status

if nm_wifi_connected; then
  say "Wi-Fi is up."
  ip route show default 2>/dev/null | grep -q . && say "Internet route present."
  exit 0
fi

if [ -z "$(wifi_pci)" ]; then
  printf '\nThe wireless controller is not on the PCI bus at all, so software\n'
  printf 'cannot bring it back. A warm reboot will NOT fix this — the M.2 slot\n'
  printf 'must lose power:\n\n'
  printf '  1. sudo systemctl poweroff\n'
  printf '  2. Unplug the charger.\n'
  printf '  3. Hold the power button for ~30 seconds.\n'
  printf '  4. Plug the charger back in and boot.\n'
  printf '  5. Run: wifi-rescue --status\n'
else
  printf '\nThe controller is present but did not associate. Try:\n\n'
  printf '  sudo systemctl restart NetworkManager\n'
  printf '  nmcli device wifi list\n'
  printf '  nmcli device wifi connect "<SSID>" password "<PASSWORD>"\n\n'
  printf 'If the kernel log still shows rtw89 firmware errors, do a cold boot\n'
  printf '(full power-off + ~30s power drain) — that is the reliable recovery.\n'
fi
exit 1
