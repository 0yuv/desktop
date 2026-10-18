#!/usr/bin/env bash
set -euo pipefail

BACKUP_DIR="$HOME/os_backup"
CONFIGS_DIR="$BACKUP_DIR/configs"
STAGING="$HOME/configuration.nix.new"

# -- Restore user configs (no sudo needed) -----------------------------------
restore_dir() {
  local name="$1" dest="$2"
  if [ -d "$CONFIGS_DIR/$name" ]; then
    mkdir -p "$dest"
    cp -r "$CONFIGS_DIR/$name/." "$dest/"
    echo "restored: $dest"
  else
    echo "skip (no backup): $name"
  fi
}

restore_dir opencode   "$HOME/.config/opencode"
restore_dir btop       "$HOME/.config/btop"
restore_dir pluscursor "$HOME/.icons/pluscursor"
restore_dir BraveSoftware "$HOME/.config/BraveSoftware"
restore_dir home-manager  "$HOME/.config/home-manager"
restore_dir vault         "$HOME/.vault"
# NOTE: hypr/waybar/wofi/foot live in home-manager source — restored via
# `home-manager switch` below, not as separate dirs.

# -- Stage the NixOS system config (no sudo; user applies it) ----------------
cp "$BACKUP_DIR/configuration.nix.backup" "$STAGING"
echo "staged system config: $STAGING"

# -- Post-restore notes ------------------------------------------------------
echo
echo "=== next steps (require sudo, run manually) ==="
echo "  sudo cp $STAGING /etc/nixos/configuration.nix"
echo "  sudo nixos-rebuild switch"
echo
echo "=== regenerable bits to refresh after login ==="
echo "  opencode:  cd ~/.config/opencode && bun install   (node_modules not backed up)"
echo "  brave:     first launch re-downloads extensions + Safe Browsing from your settings"
echo "  home-manager: after restoring ~/.config/home-manager, run 'home-manager switch' to relink dotfiles"
echo "  vault:     ciphertext restored to ~/.vault; mount with 'gocryptfs ~/.vault/personal ~/personal'"
echo "             (needs your password / master key). Do NOT restore while the vault is mounted."
