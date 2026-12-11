{ config, pkgs, lib, hermesSrc, ... }:

let
  home = config.home.homeDirectory;
in
{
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
  # reached through the ~/bin/yore-voice symlink. Watches an agent hook inbox,
  # queues speech through yore-say.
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

  # The shell panels: launcher, power, voice, notifications, microphone,
  # clipboard, and recording are quickshell panels anchored to the bar. One process serves all of them; IPC from keybinds and
  # bar clicks is `qs ipc -c shell call panels ...`.
  systemd.user.services."quickshell" = {
    Unit = {
      Description = "Shell panels (launcher, power, voice, notifications, mic, clip, rec)";
      PartOf = [ "graphical-session.target" ];
      After = [ "graphical-session.target" ];
    };
    Service = {
      Type = "simple";
      ExecStart = "${pkgs.quickshell}/bin/quickshell -c shell";
      Restart = "on-failure";
      RestartSec = 2;
    };
    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
  };

  # Interface sounds: workspace/open/close blips from the Hyprland event socket.
  # The player owns the mute state, so the daemon stays policy-free.
  systemd.user.services."sound-daemon" = {
    Unit = {
      Description = "Interface sounds from Hyprland events";
      PartOf = [ "graphical-session.target" ];
      After = [ "graphical-session.target" ];
    };
    Service = {
      Type = "simple";
      ExecStart = "${home}/bin/sound-daemon";
      Restart = "always";
      RestartSec = 2;
      Nice = 5;
    };
    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
  };

  # yore dashboard: a localhost view of the observer's live state and services.
  systemd.user.services."yore-dash" = {
    Unit = {
      Description = "yore dashboard on localhost:8899";
    };
    Service = {
      Type = "simple";
      ExecStart = "${home}/bin/yore-dash";
      Restart = "always";
      RestartSec = 3;
      Nice = 10;
    };
    Install = {
      WantedBy = [ "default.target" ];
    };
  };

  # yana: Hermes Agent gateway — WhatsApp control that drives an agent runtime
  # through ~/bin/yore-hands (a symlink into ~/dev/yore). Secrets live outside the store in
  # ~/.config/hermes/env (chmod 600); see ~/dev/yana/README.md.
  services.hermes-agent = {
    enable = true;
    gateway.enable = true;
    workingDirectory = "${home}/dev";
    environmentFiles = [ "${home}/.config/hermes/env" ];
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
}
