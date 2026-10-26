#!/usr/bin/env bash
# wallpaper — process an image into the current Stark Lab wallpaper and apply it.
# Usage: wallpaper <image> [raw]
#   raw  skip the dim/blur/tint treatment (plain 1920x1080 cover crop)
set -euo pipefail
export PATH="/home/yuv/.nix-profile/bin:/run/current-system/sw/bin:/usr/bin:/bin"

src=${1:-}
if [[ -z $src || ! -f $src ]]; then
  echo "usage: wallpaper <image> [raw]" >&2
  exit 2
fi

mode=${2:-styled}
out="$HOME/.local/share/wallpapers/current.jpg"
mkdir -p "$(dirname "$out")"

tmp="$out.tmp.$$"
if [[ $mode == raw ]]; then
  magick "$src" -auto-orient -filter Lanczos \
    -resize '1920x1080^' -gravity center -extent 1920x1080 \
    -quality 92 "$tmp"
else
  magick "$src" -auto-orient -filter Lanczos \
    -resize '1920x1080^' -gravity center -extent 1920x1080 \
    -colorspace Gray -modulate 42,100,100 -blur 0x2.2 \
    -background black -vignette 0x140 -quality 92 "$tmp"
fi
mv "$tmp" "$out"

# hyprpaper 0.8.4's IPC is newer than hyprctl 0.52.1, so restart the
# supervised service to reload current.jpg reliably.
if command -v systemctl >/dev/null 2>&1; then
  systemctl --user restart hyprpaper.service >/dev/null 2>&1 || true
fi

notify-send -i "$out" "Wallpaper" "$(basename "$src")" 2>/dev/null || true
