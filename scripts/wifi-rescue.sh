#!/usr/bin/env bash
# wifi-rescue — recover the Realtek RTL8852BE when it drops off the PCIe bus.
#
# Symptoms it fixes: nmtui shows only "back", no wireless menu; `nmcli` has no
# wifi device; the card is missing from `lspci` after an rtw89 firmware hang.
#
# Root cause: the rtw89 firmware stops responding during normal operation
# ("FW does not process h2c registers"), then the chip cannot re-initialise
# ("xtal si not ready", "mac init fail, ret:-110"). The firmware/crystal latch
# until the M.2 slot loses power, which is why the card can be missing from
# lspci until a cold boot. This script first blocks D3cold and endpoint runtime
# PM so the chip is not handed a power state it cannot leave, then escalates
# least -> most invasive: rescan, PCIe secondary-bus reset (PERST#), driver
# reload. It never reboots on its own. The persistent layers live in
# configuration.nix (udev rule + pcie_port_pm=off + rtw89 module options) and a
# staged wifi-guard service; this is the on-demand recovery.

set -uo pipefail

SELF=$(readlink -f "$0")
TAG=wifi-rescue

say()    { printf '%s\n' "$*"; printf '%s\n' "$*" | logger -t "$TAG" 2>/dev/null || true; }
section(){ printf '\n== %s ==\n' "$*"; }
usage()  { printf 'usage: %s [--status | --harden [--no-reload]]\n  (no args)        run recovery\n  --status         print Wi-Fi state only\n  --harden         apply full protection to a healthy card now (D3cold block,\n                   parent-port PM off, driver reload) without a reboot\n  --no-reload      with --harden: skip the driver reload (no wifi blip)\n' "$(basename "$0")"; }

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

# The card's immediate parent (root port or bridge). D3cold is negotiated for
# the whole port subtree, so the block has to cover the parent too.
wifi_parent() {
  local d p
  for d in $(wifi_pci); do
    p=$(dirname "$(readlink -f "/sys/bus/pci/devices/$d")")
    [ -f "$p/vendor" ] && basename "$p"
    return 0
  done
  return 1
}

# Set d3cold_allowed=0 and power/control=on on the card and its parent. Both are
# per-boot state that resets on every enumeration, so they must be re-applied
# each time. power/control=on also blocks the D3hot runtime-suspend that
# d3cold_allowed alone leaves open.
block_d3cold() {
  local d
  for d in $(wifi_pci) $(wifi_parent); do
    [ -n "$d" ] || continue
    [ -e "/sys/bus/pci/devices/$d/d3cold_allowed" ] || continue
    echo 0 > "/sys/bus/pci/devices/$d/d3cold_allowed" 2>/dev/null \
      && say "Blocked D3cold on $d" || true
    echo on > "/sys/bus/pci/devices/$d/power/control" 2>/dev/null \
      && say "Runtime PM off on $d" || true
  done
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

# --- session hardening -----------------------------------------------------
# Apply the full protection to a currently-healthy card, no reboot required:
# block D3cold on the card + parent, take the parent port out of runtime PM
# for this session, and reload the driver so disable_ps_mode + the btusb
# softdeps take effect. (pcie_port_pm=off itself is boot-time only.)
harden() {
  local p m unloaded=0
  section "Hardening RTL8852BE (no reboot)"
  if [ -z "$(wifi_pci)" ]; then
    say "Card is not on the PCI bus; nothing to harden. Reboot to re-enumerate."
    return 1
  fi
  block_d3cold

  if [ "$NO_RELOAD" -eq 0 ]; then
    section "Reloading rtw89 driver (wifi blips ~15-30s)"
    for m in rtw89_8852be rtw89_8852b rtw89_8852b_common rtw89_pci rtw89_core; do
      [ -d "/sys/module/$m" ] || continue
      if modprobe -q -r "$m" 2>/dev/null; then
        unloaded=1
      else
        say "Could not unload $m (in use) — reboot will apply the driver options."
        break
      fi
    done
    if [ "$unloaded" -eq 1 ] && [ ! -d /sys/module/rtw89_8852be ]; then
      modprobe rtw89_8852be 2>/dev/null || say "modprobe failed; a reboot is needed."
      sleep 2
    fi
    block_d3cold
    nmcli radio wifi on 2>/dev/null || true
    say "Waiting for reconnection..."
    for _ in $(seq 1 30); do nm_wifi_connected && break; sleep 1; done
  fi

  section "Hardening result"
  p=$(wifi_parent)
  say "d3cold card    : $(cat "/sys/bus/pci/devices/$(wifi_pci | head -n1)/d3cold_allowed" 2>/dev/null || echo n/a)  (want 0)"
  say "d3cold parent  : $(cat "/sys/bus/pci/devices/$p/d3cold_allowed" 2>/dev/null || echo n/a)  (want 0)"
  say "card PM        : $(cat "/sys/bus/pci/devices/$(wifi_pci | head -n1)/power/control" 2>/dev/null || echo n/a)  (want on)"
  say "parent PM      : $(cat "/sys/bus/pci/devices/$p/power/control" 2>/dev/null || echo n/a)  (want on)"
  say "disable_ps_mode: $(cat /sys/module/rtw89_core/parameters/disable_ps_mode 2>/dev/null || echo n/a)  (want Y)"
  nm_wifi_connected && say "Wi-Fi is up." \
    || say "Wi-Fi not connected yet — NetworkManager will reconnect when it sees the device."
  say "Note: pcie_port_pm=off itself only takes effect after your next reboot."
}

# --- args ------------------------------------------------------------------
HARDEN=0
NO_RELOAD=0
for arg in "$@"; do
  case "$arg" in
    -h|--help)    usage; exit 0 ;;
    --status)     section "Wi-Fi status"; print_status; nm_wifi_connected; exit $? ;;
    --harden)     HARDEN=1 ;;
    --no-reload)  NO_RELOAD=1 ;;
    *)            usage; exit 2 ;;
  esac
done

# Hardening targets a HEALTHY card, so it runs even when already connected.
if [ "$HARDEN" -eq 1 ]; then
  if [ "$(id -u)" -ne 0 ]; then
    exec sudo -- "$SELF" "$@"
  fi
  harden
  exit $?
fi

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

# --- stage 0: prevent the D3cold death from recurring ---------------------
section "Stage 0: block D3cold on card + parent"
block_d3cold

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

# --- stage 3: secondary-bus reset + unbind / rebind / reload ---------------
section "Stage 3: PCIe bus reset and driver rebind"
if [ -n "$(wifi_pci)" ]; then
  nmcli radio wifi off 2>/dev/null || true
  sleep 1
  for dev in $(wifi_pci); do
    say "Unbinding and resetting $dev..."
    echo "$dev" > /sys/bus/pci/drivers/rtw89_8852be/unbind 2>/dev/null || true
    # "bus" forces the secondary-bus reset (PERST# to the slot) instead of the
    # D3hot power-state reset, which is exactly the transition this chip cannot
    # complete. The endpoint is alone on its bus, so this resets only the card.
    echo bus > "/sys/bus/pci/devices/$dev/reset_method" 2>/dev/null || true
    echo 1 > "/sys/bus/pci/devices/$dev/reset" 2>/dev/null \
      && say "Bus reset issued." \
      || say "Bus reset not accepted; falling back to detach and rescan."
    echo 1 > "/sys/bus/pci/devices/$dev/remove" 2>/dev/null || true
  done
  sleep 2
  for m in rtw89_8852be rtw89_8852b rtw89_8852b_common rtw89_pci rtw89_core; do
    modprobe -r "$m" 2>/dev/null || true
  done
  echo 1 > /sys/bus/pci/rescan 2>/dev/null || true
  sleep 2
  modprobe rtw89_8852be 2>/dev/null || true
  sleep 2
  # Re-enumeration reset d3cold_allowed to 1; block it again right away.
  block_d3cold
  nmcli radio wifi on 2>/dev/null || true
else
  say "No controller on the bus; skipping bus reset and driver rebind."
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
  printf '\nThe controller is present but did not associate.\n\n'
  printf 'A PCIe bus reset was already attempted in stage 3. If the kernel log\n'
  printf 'still shows "xtal si not ready" / "mac init fail", the chip has latched\n'
  printf 'and needs a cold boot (full power-off + ~30s power drain).\n\n'
  printf 'If this keeps happening, the card/firmware is the root cause: update the\n'
  printf 'HP BIOS (currently F.10, 2024-05-30) and, if it recurs, replace the M.2\n'
  printf '2230 RTL8852BE with an Intel AX210/AX200. A staged wifi-guard service\n'
  printf 'will catch the hang and reset the card before it gets this far, once applied.\n'
fi
exit 1
