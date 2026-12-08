{ config, pkgs, lib, ... }:

let
  home = config.home.homeDirectory;
in
{
  home.sessionVariables = {
    # Standard opt-out honored by Command Code (and other tools): stops all
    # telemetry, trace exporters, and machine fingerprinting.
    DO_NOT_TRACK = "1";
  };

  # Prepend ~/bin to PATH so local wrappers (e.g. obsidian/brave-origin forced to
  # XWayland+0.8 DSF for a 1.0 effective scale) shadow the system binaries.
  # Also add npm-global bin so globally installed npm CLIs resolve.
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
