{ config, pkgs, lib, ... }:

{
  # The home.packages option installs Nix packages into the user environment.
  home.packages = [
    # wayland-native text injection at cursor (STT output)
    pkgs.wtype

    # local speech-to-text for ai-mic button
    pkgs.whisper-cpp

    # Wallpaper processing
    pkgs.imagemagick

    # Page snapshots for spaces' in-canvas web rendering (Qt WebKit)
    pkgs.wkhtmltopdf

    # Interactive browsing inside spaces (headless Chromium broker)
    pkgs.chromium

    # Cursor fallbacks for GTK/Waybar
    pkgs.adwaita-icon-theme

    # Omarchy-port utilities (capture, OSD deps, idle/nightlight)
    pkgs.slurp
    pkgs.wf-recorder
    pkgs.hyprpicker
    pkgs.jq
    pkgs.libnotify
    pkgs.wl-clipboard
    pkgs.hyprsunset
    pkgs.hypridle
    pkgs.hyprpaper
    pkgs.gh

    # Shell panels: one process serves every former menu (launcher, power,
    # voice, notifications, mic, clipboard, recording).
    pkgs.quickshell
  ];
}
