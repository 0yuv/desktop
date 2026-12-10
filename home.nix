{ config, pkgs, lib, hermesSrc, ... }:

# The only two personal values in the whole config. Change them to set up the
# shell for any user; everything else derives from these and the home path.
let
  username = "yuv";
in
{
  home.username = username;
  home.homeDirectory = "/home/${username}";

  # The Home Manager release this config is written against. Do not change it
  # unless you read the release notes first.
  home.stateVersion = "25.11";

  # Everything else is composed from modules/. Each module declares one slice of
  # the system: packages, dotfiles and theme, ~/bin commands, user services, the
  # bar, and the shell environment.
  imports = [
    ./modules/packages.nix
    ./modules/theme.nix
    ./modules/bin.nix
    ./modules/services.nix
    ./modules/bar.nix
    ./modules/env.nix
  ];
}
