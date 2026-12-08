{ config, pkgs, lib, hermesSrc, ... }:

let
  # Single source of truth for absolute paths. Everything below interpolates
  # this instead of hardcoding a user directory, so the config installs for a
  # different username unchanged.
  home = config.home.homeDirectory;
in
{
  # Home Manager needs a bit of information about you and the paths it should
  # manage.
  home.username = "yuv";
  home.homeDirectory = "/home/yuv";

  # This value determines the Home Manager release that your configuration is
  # compatible with. This helps avoid breakage when a new Home Manager release
  # introduces backwards incompatible changes.
  #
  # You should not change this value, even if you update Home Manager. If you do
  # want to update the value, then make sure to first check the Home Manager
  # release notes.
  home.stateVersion = "25.11"; # Please read the comment before changing.

  # The home.packages option allows you to install Nix packages into your
  # environment.
  home.packages = [
    # wayland-native text injection at cursor (STT output)
    pkgs.wtype

    # local speech-to-text for ai-mic button
    pkgs.whisper-cpp

    # Wallpaper processing
    pkgs.imagemagick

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

    # # Adds the 'hello' command to your environment. It prints a friendly
    # # "Hello, world!" when run.
    # pkgs.hello

    # # It is sometimes useful to fine-tune packages, for example, by applying
    # # overrides. You can do that directly here, just don't forget the
    # # parentheses. Maybe you want to install Nerd Fonts with a limited number of
    # # fonts?
    # (pkgs.nerdfonts.override { fonts = [ "FantasqueSansMono" ]; })

    # # You can also create simple shell scripts directly inside your
    # # configuration. For example, this adds a command 'my-hello' to your
    # # environment:
    # (pkgs.writeShellScriptBin "my-hello" ''
    #   echo "Hello, ${config.home.username}!"
    # '')
  ];

  # Home Manager is pretty good at managing dotfiles. The primary way to manage
  # plain files is through 'home.file'.
  home.file = {
    # # Building this configuration will create a copy of 'dotfiles/screenrc' in
    # # the Nix store. Activating the configuration will then make '~/.screenrc' a
    # # symlink to the Nix store copy.
    # ".screenrc".source = dotfiles/screenrc;

    # # You can also set the file content immediately.
    # ".gradle/gradle.properties".text = ''
    #   org.gradle.console=verbose
    #   org.gradle.daemon.idletimeout=3600000
    # '';

    # Cat-A pure-static configs managed by Home Manager (read-only symlinks into the
    # Nix store). yazi has no ~/.config/yazi, so it is not migrated. btop/git/opencode
    # are left as real files (sysbackup covers them) because those apps write their
    # own config dirs at runtime.
    ".config/waybar/style.css".source = ./dotfiles/waybar/style.css;
    ".config/foot".source = ./dotfiles/foot;
    ".config/wofi".source = ./dotfiles/wofi;

    # Hyprland and Waybar configs reference absolute command paths. They carry an
    # @HOME@ placeholder so the repo stays free of personal paths; substitute the
    # real home directory here at build time.
    ".config/hypr/hyprland.conf".text = builtins.replaceStrings [ "@HOME@" ] [ home ] (builtins.readFile ./dotfiles/hypr/hyprland.conf);
    ".config/hypr/hyprpaper.conf".text = builtins.replaceStrings [ "@HOME@" ] [ home ] (builtins.readFile ./dotfiles/hypr/hyprpaper.conf);
    ".config/waybar/config".text = builtins.replaceStrings [ "@HOME@" ] [ home ] (builtins.readFile ./dotfiles/waybar/config);
    ".config/waybar/config-bottom".text = builtins.replaceStrings [ "@HOME@" ] [ home ] (builtins.readFile ./dotfiles/waybar/config-bottom);
    ".config/hypr/hypridle.conf".source = ./dotfiles/hypr/hypridle.conf;
    ".config/hypr/hyprlock.conf".source = ./dotfiles/hypr/hyprlock.conf;
    ".config/hypr/wallpaper.png".source = ./dotfiles/hypr/wallpaper.png;
    ".config/hypr/wallpapers/tony-stark.jpg".source = ./dotfiles/hypr/wallpapers/tony-stark.jpg;

    # Keep the graphical session target alive independently of Sunshine.
    # sunshine.service is the only unit that wants this target, so with
    # StopWhenUnneeded=yes a Sunshine stop tears down waybar, portals,
    # hyprpaper, and the rest of the session. Allow the manual start used
    # in hyprland.conf and keep the target alive when Sunshine stops.
    ".config/systemd/user/graphical-session.target.d/override.conf".text = ''
      [Unit]
      RefuseManualStart=no
      StopWhenUnneeded=no
    '';

    # Omarchy-port scripts (executable, land in ~/bin via sessionPath).
    # Sources live in ./scripts/ so `dev/sysbackup/backup.sh` picks them up
    # with the rest of the home-manager source.
    "bin/shot-region" = { source = ./scripts/shot-region.sh; executable = true; };
    "bin/shot" = { source = ./scripts/shot.sh; executable = true; };
    "bin/rec" = { source = ./scripts/rec.sh; executable = true; };
    "bin/vol" = { source = ./scripts/vol.sh; executable = true; };
    "bin/bright" = { source = ./scripts/bright.sh; executable = true; };
    "bin/gaps-toggle" = { source = ./scripts/gaps-toggle.sh; executable = true; };
    "bin/opacity-toggle" = { source = ./scripts/opacity-toggle.sh; executable = true; };
    "bin/idle-toggle" = { source = ./scripts/idle-toggle.sh; executable = true; };
    "bin/nightlight" = { source = ./scripts/nightlight.sh; executable = true; };
    "bin/anim-toggle" = { source = ./scripts/anim-toggle.sh; executable = true; };
    "bin/power-menu" = { source = ./scripts/power-menu.sh; executable = true; };
    "bin/power-saver" = { source = ./scripts/power-saver.sh; executable = true; };
    "bin/clip" = { source = ./scripts/clip.sh; executable = true; };
    "bin/music-preview" = { source = ./scripts/music-preview.sh; executable = true; };
    "bin/state-preview" = { source = ./scripts/state-preview.sh; executable = true; };

    # Hostel captive-portal auto-login (event-driven, logs in on disconnect).
    # Credentials stay OUT of the store in ~/.config/hostel-portal/credentials.
    "bin/hostel-portal" = { source = ./scripts/hostel-portal.sh; executable = true; };

    # Wi-Fi emergency recovery for the RTL8852BE that drops off the PCIe bus
    # after an rtw89 firmware hang (no wireless menu in nmtui while offline).
    "bin/wifi-rescue" = { source = ./scripts/wifi-rescue.sh; executable = true; };

    # Migrated real files from ~/bin (single source of truth, no duplication).
    "bin/ai-mic" = { source = ./scripts/ai-mic.sh; executable = true; };
    "bin/ai-mic-menu" = { source = ./scripts/ai-mic-menu.sh; executable = true; };
    "bin/ai-mic-preview" = { source = ./scripts/ai-mic-preview.sh; executable = true; };
    "bin/bb-type-watcher" = { source = ./scripts/bb-type-watcher.sh; executable = true; };
    "bin/brave-origin" = { source = ./scripts/brave-origin.sh; executable = true; };
    "bin/notif-listener" = { source = ./scripts/notif-listener.sh; executable = true; };
    "bin/notif-menu" = { source = ./scripts/notif-menu.sh; executable = true; };
    "bin/notif-preview" = { source = ./scripts/notif-preview.sh; executable = true; };
    "bin/notif-refresh-state" = { source = ./scripts/notif-refresh-state.sh; executable = true; };
    "bin/obsidian" = { source = ./scripts/obsidian.sh; executable = true; };
    "bin/opencode-v1-wrapper" = { source = ./scripts/opencode-v1-wrapper.sh; executable = true; };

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

    # iPad virtual display (Sunshine headless output; moved from stray ~/.local/bin).
    "bin/ipad-display" = { source = ./scripts/ipad-display.sh; executable = true; };
    "bin/ws-nav" = { source = ./scripts/ws-nav.py; executable = true; };

    # Keep the iPad headless layout repaired after Hyprland reloads its config.
    "bin/hypr-config-reload" = { source = ./scripts/hypr-config-reload.py; executable = true; };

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
    "bin/backup-sequence" = { source = ./scripts/backup-sequence.sh; executable = true; };

    # Wallpaper: process any image to the 1920x1080 dim/blur "Stark Lab" style
    # and apply it live through hyprpaper.
    "bin/wallpaper" = { source = ./scripts/wallpaper.sh; executable = true; };
  };

  # Seed the mutable live wallpaper once. hyprpaper points at current.jpg so
  # future `wallpaper <image>` calls persist across logins without rebuilding.
  home.activation.seedWallpaper = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    mkdir -p "$HOME/.local/share/wallpapers"
    if [ ! -e "$HOME/.local/share/wallpapers/current.jpg" ]; then
      install -m 644 "${./dotfiles/hypr/wallpapers/tony-stark.jpg}" "$HOME/.local/share/wallpapers/current.jpg"
    fi
  '';

  # Render the custom '+' cursor (white core, black outline) into ~/.icons/pluscursor.
  home.activation.renderPlusCursor = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    ${pkgs.python3}/bin/python3 ${./scripts/pluscursor-gen.py} "$HOME/.icons/pluscursor"
  '';

  # Waybar/GTK cannot load the symlinked or crosshair cursor files in pluscursor.
  # Generate pluscursor-gtk with real files and Adwaita fallbacks for hand2/arrow.
  home.activation.gtkCursorTheme = lib.hm.dag.entryAfter [ "renderPlusCursor" ] ''
    source="$HOME/.icons/pluscursor/cursors"
    target="$HOME/.icons/pluscursor-gtk"
    adwaita="${pkgs.adwaita-icon-theme}/share/icons/Adwaita/cursors"
    if [ -d "$source" ]; then
      mkdir -p "$target/cursors"
      printf '[Icon Theme]\nName=PlusCursor GTK\nComment=Plus/crosshair cursor theme with valid GTK fallbacks\n' > "$target/index.theme"
      for cursor in "$source"/*; do
        [ -e "$cursor" ] || continue
        cp -L "$cursor" "$target/cursors/$(basename "$cursor")"
      done
      if [ -e "$adwaita/pointer" ]; then
        cp -L "$adwaita/pointer" "$target/cursors/hand2"
      fi
      if [ -e "$adwaita/default" ]; then
        cp -L "$adwaita/default" "$target/cursors/arrow"
      fi
    fi
  '';

  systemd.user.services."hostel-portal" = {
    Unit = {
      Description = "Hostel portal auto-login (on disconnect)";
      After = [ "network-online.target" ];
      Wants = [ "network-online.target" ];
    };
    Service = {
      Type = "simple";
      ExecStart = "${home}/bin/hostel-portal";
      Restart = "always";
      RestartSec = 5;
    };
    Install = {
      WantedBy = [ "default.target" ];
    };
  };

  # yore voice: the layer over agentic activity. Lives in ~/dev/yore/voice,
  # reached through the ~/bin/yore-voice symlink. Watches the Command Code hook
  # inbox, queues speech through yore-say.
  systemd.user.services."yore-voice" = {
    Unit = {
      Description = "yore voice: announce and summarize finished agent sessions";
      PartOf = [ "graphical-session.target" ];
      After = [ "graphical-session.target" ];
    };
    Service = {
      Type = "simple";
      ExecStart = "${home}/bin/yore-voice daemon";
      Restart = "always";
      RestartSec = 3;
      Nice = 5;
    };
    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
  };

  # yore senses: the always-on observer. Tiered poller appends to the event log
  # that the voice layer, dashboard, and TUI all read. Nice 10 so it never
  # competes with work. See ~/dev/yore/docs/THESIS.md for why every data point is
  # kept. Disable capture at any time with `yore logging off`.
  systemd.user.services."yore-watch" = {
    Unit = {
      Description = "yore senses: desktop event observer";
      PartOf = [ "graphical-session.target" ];
      After = [ "graphical-session.target" ];
    };
    Service = {
      Type = "simple";
      ExecStart = "${home}/bin/yore-watch";
      Restart = "always";
      RestartSec = 5;
      Nice = 10;
    };
    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
  };

  # yana: Hermes Agent gateway — WhatsApp control that drives Command Code
  # through ~/bin/yore-hands (a symlink into ~/dev/yore). Secrets live outside the store in
  # ~/.config/hermes/env (chmod 600); see ~/dev/yana/README.md.
  services.hermes-agent = {
    enable = true;
    gateway.enable = true;
    workingDirectory = "${home}/dev";
    environmentFiles = [ "${config.home.homeDirectory}/.config/hermes/env" ];
    settings = {
      model = {
        base_url = "https://openrouter.ai/api/v1";
        default = "anthropic/claude-sonnet-4";
      };
      # Local shell backend; long timeout so builds are not cut off.
      terminal = { backend = "local"; timeout = 3600; };
      # Stay silent toward senders outside WHATSAPP_ALLOWED_USERS.
      whatsapp.unauthorized_dm_behavior = "ignore";
    };
  };
  programs.hermes-agent.enable = true;

  # Link yana's persona and skill from the live dev repo into HERMES_HOME.
  # Paths are resolved at activation time (pure flake eval cannot read
  # absolute paths outside the flake source at eval time).
  home.activation.hermesYana = lib.hm.dag.entryAfter [ "hermesAgentSetup" ] ''
    h="$HOME/.hermes"
    mkdir -p "$h/skills/build-with-command-code"
    ln -sfn ${home}/dev/yana/SOUL.md "$h/SOUL.md"
    ln -sfn ${home}/dev/yana/skills/build-with-command-code/SKILL.md "$h/skills/build-with-command-code/SKILL.md"
    # The Nix package omits the Node WhatsApp bridge; seed the writable mirror
    # Hermes looks for at HERMES_HOME/scripts/whatsapp-bridge (npm installs
    # its node_modules there on first start).
    if [ ! -e "$h/scripts/whatsapp-bridge/bridge.js" ]; then
      mkdir -p "$h/scripts"
      cp -r ${hermesSrc}/scripts/whatsapp-bridge "$h/scripts/whatsapp-bridge"
      chmod -R u+w "$h/scripts/whatsapp-bridge"
    fi
  '';

  # iPad virtual display: creates the Sunshine headless output at login and
  # moves the named SD workspace onto it, leaving numeric workspaces on eDP-1.
  systemd.user.services."ipad-display" = {
    Unit = {
      Description = "iPad virtual display + SD workspace layout";
      PartOf = [ "graphical-session.target" ];
      After = [ "graphical-session.target" ];
    };
    Service = {
      Type = "oneshot";
      ExecStart = "${home}/bin/ipad-display ensure";
      RemainAfterExit = true;
    };
    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
  };

  # Supervised wallpaper daemon. The helper restarts this after replacing
  # current.jpg because hyprpaper 0.8.4's IPC is newer than hyprctl 0.52.1.
  systemd.user.services."hyprpaper" = {
    Unit = {
      Description = "Hyprpaper wallpaper daemon";
      PartOf = [ "graphical-session.target" ];
      After = [ "graphical-session.target" ];
    };
    Service = {
      Type = "simple";
      ExecStart = "${pkgs.hyprpaper}/bin/hyprpaper";
      Restart = "on-failure";
      RestartSec = 2;
    };
    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
  };

  # Hyprland config reloads reset the headless output and move SD back to the
  # laptop. Poll the layout and re-apply it when it drifts. A persistent
  # configreloaded socket listener blocked Hyprland's command socket.
  systemd.user.services."hypr-config-reload" = {
    Unit = {
      Description = "Keep iPad headless layout repaired after Hyprland config reload";
      PartOf = [ "graphical-session.target" ];
      After = [ "graphical-session.target" ];
    };
    Service = {
      Type = "simple";
      ExecStart = "${home}/bin/hypr-config-reload";
      Restart = "always";
      RestartSec = 2;
    };
    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
  };

  # Read-only battery telemetry sampler. Never changes power settings.
  systemd.user.services."battery-monitor" = {
    Unit = {
      Description = "Battery usage monitor (read-only JSONL sampler)";
      PartOf = [ "graphical-session.target" ];
      After = [ "graphical-session.target" ];
    };
    Service = {
      Type = "simple";
      ExecStart = "${home}/bin/battery-monitor";
      Restart = "always";
      RestartSec = 5;
      Nice = 10;
    };
    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
  };

  systemd.user.services."battery-monitor-dash" = {
    Unit = {
      Description = "Battery usage dashboard (localhost:8901)";
      PartOf = [ "graphical-session.target" ];
      After = [ "graphical-session.target" ];
    };
    Service = {
      Type = "simple";
      ExecStart = "${home}/bin/battery-monitor-dash";
      Restart = "always";
      RestartSec = 5;
      Nice = 10;
    };
    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
  };

  # Daily backup safety net: snapshot + commit/push (never commits or syncthing).
  systemd.user.services."backup-sequence" = {
    Unit = {
      Description = "Daily backup sequence (snapshot + git push)";
    };
    Service = {
      Type = "oneshot";
      ExecStart = "${home}/bin/backup-sequence";
      Nice = 10;
    };
  };

  systemd.user.timers."backup-sequence" = {
    Unit = {
      Description = "Daily backup sequence timer";
    };
    Timer = {
      OnCalendar = "*-*-* 21:00:00";
      Persistent = true;
      RandomizedDelaySec = "15m";
    };
    Install = {
      WantedBy = [ "timers.target" ];
    };
  };

  # Weekly battery report, plus the one-week checkpoint on 2026-10-26.
  systemd.user.services."battery-report" = {
    Unit = {
      Description = "Battery usage report (weekly + one-week checkpoint)";
    };
    Service = {
      Type = "oneshot";
      ExecStart = "${home}/bin/battery-report --write";
      Nice = 10;
    };
  };

  systemd.user.timers."battery-report" = {
    Unit = {
      Description = "Battery usage report timer";
    };
    Timer = {
      OnCalendar = [ "Sun *-*-* 20:00:00" "2026-10-26 20:00:00" ];
      Persistent = true;
      RandomizedDelaySec = "10m";
    };
    Install = {
      WantedBy = [ "timers.target" ];
    };
  };

  systemd.user.services."waybar-top" = {
    Unit = {
      Description = "Waybar top bar";
      PartOf = [ "graphical-session.target" ];
      After = [ "graphical-session.target" ];
    };
    Service = {
      Type = "simple";
      ExecStart = "/run/current-system/sw/bin/waybar";
      Restart = "always";
      RestartSec = 2;
    };
    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
  };

  systemd.user.services."waybar-bottom" = {
    Unit = {
      Description = "Waybar bottom bar (music/idle/night/notif/mic)";
      PartOf = [ "graphical-session.target" ];
      After = [ "graphical-session.target" ];
    };
    Service = {
      Type = "simple";
      ExecStart = "/run/current-system/sw/bin/waybar -c %h/.config/waybar/config-bottom";
      Restart = "always";
      RestartSec = 2;
    };
    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
  };

  # Home Manager can also manage your environment variables through
  # 'home.sessionVariables'. These will be explicitly sourced when using a
  # shell provided by Home Manager. If you don't want to manage your shell
  # through Home Manager then you have to manually source 'hm-session-vars.sh'
  # located at either
  #
  #  ~/.nix-profile/etc/profile.d/hm-session-vars.sh
  #
  # or
  #
  #  ~/.local/state/nix/profiles/profile/etc/profile.d/hm-session-vars.sh
  #
  # or
  #
  #  /etc/profiles/per-user/yuv/etc/profile.d/hm-session-vars.sh
  #
  home.sessionVariables = {
    # Standard opt-out honored by Command Code (and other tools): stops all
    # telemetry, trace exporters, and machine fingerprinting.
    DO_NOT_TRACK = "1";
  };

  # Prepend ~/bin to PATH so local wrappers (e.g. obsidian/brave-origin forced to
  # XWayland+0.8 DSF for a 1.0 effective scale) shadow the system binaries.
  # Also add npm-global bin so globally installed npm CLIs (command-code, freebuff, manicode) resolve.
  home.sessionPath = [
    "${home}/bin"
    "${home}/.npm-global/bin"
  ];

  # Let Home Manager install and manage itself.
  programs.home-manager.enable = true;

  # Enable Bash management to ensure ~/.bashrc sources hm-session-vars.sh
  programs.bash.enable = true;

  # Ensure ~/.bashrc sources Home Manager session vars so npm-global CLIs resolve
  programs.bash.initExtra = ''
    if [ -f "$HOME/.nix-profile/etc/profile.d/hm-session-vars.sh" ]; then
      . "$HOME/.nix-profile/etc/profile.d/hm-session-vars.sh"
    fi
  '';
}
