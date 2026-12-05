#!/usr/bin/env bash
set -euo pipefail

BACKUP_DIR="$HOME/os_backup"
CONFIGS_DIR="$BACKUP_DIR/configs"
BRAVE_SRC="$HOME/.config/BraveSoftware/Brave-Origin"

mkdir -p "$CONFIGS_DIR"

# 1. Live NixOS system config (world-readable, no sudo)
cp /etc/nixos/configuration.nix "$BACKUP_DIR/configuration.nix.backup"

# 2. Program configs (program-configs only; no home docs)
backup_dir() {
  local src="$1" dst="$CONFIGS_DIR/$2"
  if [ -d "$src" ]; then
    mkdir -p "$dst"
    cp -r --remove-destination "$src/." "$dst/"
  fi
}

backup_dir "$HOME/.config/opencode" opencode
# opencode skills/ are symlinks to ~/shared/skills/ (canonical, synced) — not real config.
rm -rf "$CONFIGS_DIR/opencode/skills"
backup_dir "$HOME/.config/btop" btop
backup_dir "$HOME/.icons/pluscursor" pluscursor
# NOTE: ~/.config/hypr, waybar, wofi are HM-generated read-only symlinks —
# their source lives in the home-manager backup below. Skipped to avoid
# read-only copy errors; restore via `home-manager switch` instead.

# Home Manager source — the dotfiles source of truth since Step 2 (flake.nix, home.nix, dotfiles/).
# Restores via `home-manager switch` (no sudo); do NOT back up the generated ~/.config/* symlinks
# (those are reproduced by HM from this source). .git excluded — GitHub (0yuv/dotfiles) is the history.
backup_hm() {
  local src="$HOME/.config/home-manager" dst="$CONFIGS_DIR/home-manager"
  mkdir -p "$dst"
  tar --exclude='./.git' -cf - -C "$src" . | tar -xf - -C "$dst"
}
backup_hm

# Encrypted vault CIPHERTEXT only (gocryptfs.conf + diriv). NEVER back up the plaintext ~/personal
# mount — only the encrypted bytes in ~/.vault are safe to store.
# chmod first so re-runs can overwrite read-only cipher files (e.g. 0400 gocryptfs.conf).
chmod -R u+rw "$CONFIGS_DIR/vault" 2>/dev/null || true
backup_dir "$HOME/.vault" vault

# ~/dev is intentionally EXCLUDED (per plan Step 7): it is live project source, not config to snapshot.

# opencode: node_modules is regenerable, exclude it
rm -rf "$CONFIGS_DIR/opencode/node_modules"

# Brave: settings-only (Local State + each profile's Preferences/Secure Preferences/Bookmarks).
# Only dirs that actually contain a Preferences file are real profiles (skips extension/cache dirs).
BRAVE_DST="$CONFIGS_DIR/BraveSoftware/Brave-Origin"
mkdir -p "$BRAVE_DST"
[ -f "$BRAVE_SRC/Local State" ] && cp "$BRAVE_SRC/Local State" "$BRAVE_DST/"
for prof in "$BRAVE_SRC"/*/; do
  [ -f "$prof/Preferences" ] || continue
  pname=$(basename "$prof")
  mkdir -p "$BRAVE_DST/$pname"
  for f in Preferences "Secure Preferences" Bookmarks; do
    [ -f "$prof$f" ] && cp "$prof$f" "$BRAVE_DST/$pname/"
  done
done

echo "Backup complete: $BACKUP_DIR"
