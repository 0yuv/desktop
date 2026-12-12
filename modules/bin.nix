{ config, pkgs, lib, ... }:

let
  home = config.home.homeDirectory;
in
{
  # Commands land in ~/bin via sessionPath. Local sources live in ../scripts/ so
  # sysbackup picks them up with the rest of the home-manager source; the yore and
  # battery-monitor commands are out-of-store symlinks into their dev repos.
  home.file = {
    # Omarchy-port scripts (executable).
    "bin/shot-region" = { source = ../scripts/shot-region.sh; executable = true; };
    "bin/shot" = { source = ../scripts/shot.sh; executable = true; };
    "bin/rec" = { source = ../scripts/rec.sh; executable = true; };
    "bin/vol" = { source = ../scripts/vol.sh; executable = true; };
    "bin/bright" = { source = ../scripts/bright.sh; executable = true; };
    "bin/gaps-toggle" = { source = ../scripts/gaps-toggle.sh; executable = true; };
    "bin/opacity-toggle" = { source = ../scripts/opacity-toggle.sh; executable = true; };
    "bin/idle-toggle" = { source = ../scripts/idle-toggle.sh; executable = true; };
    "bin/awake" = { source = ../scripts/awake.sh; executable = true; };
    "bin/bt" = { source = ../scripts/bt.sh; executable = true; };
    "bin/sound" = { source = ../scripts/sound.sh; executable = true; };
    "bin/sound-daemon" = { source = ../scripts/sound-daemon.py; executable = true; };
    # spaces: the canvas app lives in its dev repo; this is the launcher wrapper.
    "bin/spaces" = {
      source = config.lib.file.mkOutOfStoreSymlink "${home}/dev/spaces/run.sh";
    };
    "bin/nightlight" = { source = ../scripts/nightlight.sh; executable = true; };
    "bin/anim-toggle" = { source = ../scripts/anim-toggle.sh; executable = true; };
    "bin/power-saver" = { source = ../scripts/power-saver.sh; executable = true; };
    "bin/clip" = { source = ../scripts/clip.sh; executable = true; };
    "bin/state-preview" = { source = ../scripts/state-preview.sh; executable = true; };

    # Hostel captive-portal auto-login (event-driven, logs in on disconnect).
    # Credentials stay OUT of the store in ~/.config/hostel-portal/credentials.
    "bin/hostel-portal" = { source = ../scripts/hostel-portal.sh; executable = true; };

    # Wi-Fi emergency recovery for the RTL8852BE that drops off the PCIe bus
    # after an rtw89 firmware hang (no wireless menu in nmtui while offline).
    "bin/wifi-rescue" = { source = ../scripts/wifi-rescue.sh; executable = true; };

    # Migrated real files from ~/bin (single source of truth, no duplication).
    "bin/ai-mic" = { source = ../scripts/ai-mic.sh; executable = true; };
    "bin/ai-mic-preview" = { source = ../scripts/ai-mic-preview.sh; executable = true; };
    "bin/bb-type-watcher" = { source = ../scripts/bb-type-watcher.sh; executable = true; };
    "bin/brave-origin" = { source = ../scripts/brave-origin.sh; executable = true; };
    "bin/notif-listener" = { source = ../scripts/notif-listener.sh; executable = true; };
    "bin/notif-preview" = { source = ../scripts/notif-preview.sh; executable = true; };
    "bin/notif-refresh-state" = { source = ../scripts/notif-refresh-state.sh; executable = true; };
    "bin/obsidian" = { source = ../scripts/obsidian.sh; executable = true; };
    "bin/opencode-v1-wrapper" = { source = ../scripts/opencode-v1-wrapper.sh; executable = true; };

    # Yore: the local stack. Every command is an out-of-store symlink into
    # ~/dev/yore, so the repo is the single source of truth and edits apply on
    # the next run without a rebuild. Layers: senses (root), voice, speech, hands.
    "bin/yore-watch" = {
      source = config.lib.file.mkOutOfStoreSymlink "${home}/dev/yore/yore-watch.py";
    };
    "bin/yore" = {
      source = config.lib.file.mkOutOfStoreSymlink "${home}/dev/yore/yore";
    };
    "bin/yore-menu" = {
      source = config.lib.file.mkOutOfStoreSymlink "${home}/dev/yore/yore-menu.sh";
    };
    "bin/yore-tui" = {
      source = config.lib.file.mkOutOfStoreSymlink "${home}/dev/yore/yore-tui.sh";
    };
    "bin/yore-status-preview" = {
      source = config.lib.file.mkOutOfStoreSymlink "${home}/dev/yore/yore-status-preview.sh";
    };
    "bin/yore-dash" = {
      source = config.lib.file.mkOutOfStoreSymlink "${home}/dev/yore/yore-dash.py";
    };
    "bin/yore-dash-open" = {
      source = config.lib.file.mkOutOfStoreSymlink "${home}/dev/yore/yore-dash-open.sh";
    };
    "bin/yore-voice" = {
      source = config.lib.file.mkOutOfStoreSymlink "${home}/dev/yore/voice/yore-voice";
    };
    "bin/yore-voice-preview" = {
      source = config.lib.file.mkOutOfStoreSymlink "${home}/dev/yore/voice/yore-voice-preview";
    };
    "bin/yore-say" = {
      source = config.lib.file.mkOutOfStoreSymlink "${home}/dev/yore/speech/yore-say";
    };
    "bin/yore-hands" = {
      source = config.lib.file.mkOutOfStoreSymlink "${home}/dev/yore/hands/yore-hands";
    };

    # iPad virtual display (Sunshine headless output).
    "bin/ipad-display" = { source = ../scripts/ipad-display.sh; executable = true; };
    "bin/ws-nav" = { source = ../scripts/ws-nav.py; executable = true; };

    # Keep the iPad headless layout repaired after Hyprland reloads its config.
    "bin/hypr-config-reload" = { source = ../scripts/hypr-config-reload.py; executable = true; };

    # Battery usage monitor (dev source in ~/dev/battery-monitor, git-backed).
    # Out-of-store symlinks keep the dev files live without copying them into the
    # Nix store; editing them does not require a rebuild (restart the service).
    "bin/battery-monitor" = {
      source = config.lib.file.mkOutOfStoreSymlink "${home}/dev/battery-monitor/monitor.py";
    };
    "bin/battery-monitor-dash" = {
      source = config.lib.file.mkOutOfStoreSymlink "${home}/dev/battery-monitor/dashboard.py";
    };
    "bin/battery-report" = {
      source = config.lib.file.mkOutOfStoreSymlink "${home}/dev/battery-monitor/report.py";
    };

    # Daily backup safety net (snapshot + push; excludes commits + syncthing).
    "bin/backup-sequence" = { source = ../scripts/backup-sequence.sh; executable = true; };

    # Wallpaper: process any image to the 1920x1080 dim/blur "Stark Lab" style
    # and apply it live through hyprpaper.
    "bin/wallpaper" = { source = ../scripts/wallpaper.sh; executable = true; };
  };
}
