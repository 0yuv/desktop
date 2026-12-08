{ config, pkgs, lib, hermesSrc, ... }:

{
  # Home Manager needs a bit of information about you and the paths it should
  # manage.
  home.username = "yuv";
  home.homeDirectory = "/home/yuv";

  # This value determines the Home Manager release that your configuration is
  # compatible with. This helps avoid breakage when a new Home Manager release
  # introduces backwards incompatible changes. Do not change it unless you read
  # the release notes first.
  home.stateVersion = "25.11";

  # Everything else is composed from modules/. Each module declares one slice of
  # the system (packages, dotfiles/theme, ~/bin commands, services, the bar, env).
  imports = [
    ./modules/packages.nix
    ./modules/theme.nix
    ./modules/bin.nix
    ./modules/services.nix
    ./modules/bar.nix
    ./modules/env.nix
  ];
}
