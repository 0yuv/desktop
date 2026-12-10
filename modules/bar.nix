{ config, pkgs, lib, ... }:

{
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

}
