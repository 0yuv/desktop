#!/usr/bin/env bash
# Power saver mode - reduces power consumption
# Usage: power-saver [on|off|toggle|status]

set -euo pipefail

POWER_STATE_FILE="/home/yuv/.local/state/power-saver"
CHUCKLE_FILE="/home/yuv/.local/state/power-saver-state"

get_cpu_governor() {
  cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor 2>/dev/null || echo "unknown"
}

get_brightness() {
  local b
  b=$(cat /sys/class/backlight/*/brightness 2>/dev/null | head -1)
  echo "${b:-unknown}"
}

count_cpus() {
  ls /sys/devices/system/cpu/cpu*/cpufreq/scaling_governor 2>/dev/null | wc -l
}

set_governor() {
  local gov="$1"
  for cpu in /sys/devices/system/cpu/cpu*/cpufreq/scaling_governor; do
    echo "$gov" > "$cpu" 2>/dev/null || true
  done
}

set_cpu_max_freq() {
  local freq="$1"
  for cpu in /sys/devices/system/cpu/cpu*/cpufreq/scaling_max_freq; do
    echo "$freq" > "$cpu" 2>/dev/null || true
  done
}

set_brightness() {
  local level="$1"
  for bl in /sys/class/backlight/*/brightness; do
    echo "$level" > "$bl" 2>/dev/null || true
  done
}

# Check if we have sudo access for cpufreq
has_sudo=0
if command -v sudo >/dev/null 2>&1; then
  if sudo -n true 2>/dev/null; then
    has_sudo=1
  fi
fi

enable_powersave() {
  echo "Enabling power saver mode..."

  # Try to set CPU governor (may need root)
  if [ "$has_sudo" = "1" ]; then
    for cpu in /sys/devices/system/cpu/cpu*/cpufreq/scaling_governor; do
      echo powersave > "$cpu"
    done
    for cpu in /sys/devices/system/cpu/cpu*/cpufreq/scaling_max_freq; do
      echo 800000 > "$cpu"
    done
  else
    # Use sudo if available
    for cpu in /sys/devices/system/cpu/cpu*/cpufreq/scaling_governor; do
      sudo echo powersave > "$cpu" 2>/dev/null || echo powersave > "$cpu"
    done
    for cpu in /sys/devices/system/cpu/cpu*/cpufreq/scaling_max_freq; do
      sudo echo 800000 > "$cpu" 2>/dev/null || echo 800000 > "$cpu"
    done
  fi

  # Dim screen through `bright` so the panel stays above its low-PWM
  # flicker floor (raw 1/255 causes heavy flicker).
  if command -v bright >/dev/null 2>&1; then
    bright --no-osd 10% || true
  else
    set_brightness "64"
  fi

  # Disable Bluetooth radio via bluetoothctl
  if command -v bluetoothctl >/dev/null 2>&1; then
    bluetoothctl power off 2>/dev/null || true
  fi

  # Create state file
  mkdir -p "$(dirname "$POWER_STATE_FILE")"
  echo "on" > "$POWER_STATE_FILE"

  notify-send "Power Saver" "Enabled: CPU powersave, max 800MHz, screen dimmed" 2>/dev/null || true

  # Log to state file
  cat >> "$POWER_STATE_FILE" <<EOF

last-changed=$(date '+%Y-%m-%d %H:%M:%S')
EOF
}

disable_powersave() {
  echo "Disabling power saver mode..."

  # Restore CPU governor and frequency
  if [ "$has_sudo" = "1" ]; then
    for cpu in /sys/devices/system/cpu/cpu*/cpufreq/scaling_governor; do
      echo schedutil > "$cpu"
    done
    for cpu in /sys/devices/system/cpu/cpu*/cpufreq/scaling_max_freq; do
      echo 4600000 > "$cpu"
    done
  else
    for cpu in /sys/devices/system/cpu/cpu*/cpufreq/scaling_governor; do
      sudo echo schedutil > "$cpu" 2>/dev/null || echo schedutil > "$cpu"
    done
    for cpu in /sys/devices/system/cpu/cpu*/cpufreq/scaling_max_freq; do
      sudo echo 4600000 > "$cpu" 2>/dev/null || echo 4600000 > "$cpu"
    done
  fi

  # Restore brightness (also clears any software gamma dimming)
  if command -v bright >/dev/null 2>&1; then
    bright --no-osd 50% || true
  else
    set_brightness "128"
  fi

  # Re-enable Bluetooth
  if command -v bluetoothctl >/dev/null 2>&1; then
    bluetoothctl power on 2>/dev/null || true
  fi

  # Remove state file
  rm -f "$POWER_STATE_FILE"

  notify-send "Power Saver" "Disabled: CPU schedutil, full frequency, brightness restored" 2>/dev/null || true

  # Log to state file
  cat >> "$POWER_STATE_FILE" <<EOF

last-changed=$(date '+%Y-%m-%d %H:%M:%S')
EOF
}

enable_user_optimize() {
  echo "Optimizing user services for battery..."

  # Suspend cron until needed
  for svc in cron-apt anacron at fstrim; do
    systemctl --user disable "$svc.service" 2>/dev/null || true
  done

  # Stop mount helpers (they spin up at boot/login)
  systemctl --user stop udisks2-mount.service 2>/dev/null || true
  systemctl --user disable home-kit-mdnsd.service 2>/dev/null || true

  # Disable magnetometer
  if [ -f /usr/lib/udev/hwdb/drirc.xml ]; then
    mkdir -p "$HOME/.config"
    echo '<!-- Disable magnetometer for power saving -->' > "$HOME/.config/magentometer.disabled"
  fi

  notify-send "Power Saver" "User service optimizations applied" 2>/dev/null || true
}

disable_user_optimize() {
  echo "Restoring user services..."

  # Re-enable disabled services
  for svc in cron-apt anacron at fstrim; do
    systemctl --user enable "$svc.service" 2>/dev/null || true
  done

  # Re-enable mdnsd
  systemctl --user enable home-kit-mdnsd.service 2>/dev/null || true

  notify-send "Power Saver" "User service optimizations restored" 2>/dev/null || true
}

toggle_mode() {
  if [ -f "$POWER_STATE_FILE" ]; then
    disable_powersave
    disable_user_optimize
  else
    enable_powersave
    enable_user_optimize
  fi
}

status_powersave() {
  local state
  state=$(cat "$POWER_STATE_FILE" 2>/dev/null || echo "off")
  local gov
  gov=$(get_cpu_governor)
  local bright
  bright=$(get_brightness)

  echo "=== Power Saver Status ==="
  echo "Mode: $state"
  echo "CPU Governor: $gov"
  echo "Screen Brightness: $bright"
  echo ""

  if [ "$state" = "on" ]; then
    echo "Suggested TLP adjustments (requires root):"
    echo "  tlp-config set CPU_SCALING_GOVERNOR=powersave"
    echo "  tlp-config set CPU_MAX_FREQUENCY=800000"
    echo "  tlp-config set BATTERY_CHARGER_DETACH=1"
    echo "  tlp-config set STOP_CHARGE_ON_BAT=90"
  fi
}

case "${1:-status}" in
  on|enable) enable_powersave ;;
  off|disable) disable_powersave ;;
  toggle) toggle_mode ;;
  status) status_powersave ;;
  *) echo "Usage: power-saver [on|off|toggle|status]"; exit 1 ;;
esac
