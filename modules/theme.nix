{ config, pkgs, lib, ... }:

let
  home = config.home.homeDirectory;

  # One token source (themes/tokens.nix) for the bar stylesheet and the panel
  # palette; templates carry @token@ placeholders.
  tokens = import ../themes/tokens.nix;
  tokenNames = builtins.attrNames tokens;
  subst = text:
    builtins.replaceStrings
      (map (k: "@${k}@") tokenNames)
      (map (k: toString tokens.${k}) tokenNames)
      text;
  paletteJs = subst (builtins.readFile ../shell/Palette.js.in);
  quickshellShell = pkgs.runCommand "quickshell-shell" { } ''
    mkdir -p $out
    cp -r ${../shell}/. $out/
    chmod -R u+w $out
    rm -f $out/Palette.js $out/Palette.js.in
    cp ${pkgs.writeText "Palette.js" paletteJs} $out/Palette.js
  '';
in
{
  # Cat-A pure-static configs managed by Home Manager (read-only symlinks into the
  # Nix store). yazi has no ~/.config/yazi, so it is not migrated. btop/git/opencode
  # are left as real files (sysbackup covers them) because those apps write their
  # own config dirs at runtime.
  home.file = {
    ".config/waybar/style.css".text = subst (builtins.readFile ../themes/style.css.in);
    ".config/foot".source = ../dotfiles/foot;
    ".config/quickshell/shell".source = quickshellShell;
    ".local/share/sounds/shell".source = ../sounds;
    ".local/share/icons/spaces.svg".source = ../dotfiles/icons/spaces.svg;
    ".local/share/applications/spaces.desktop".text = ''
      [Desktop Entry]
      Type=Application
      Name=spaces
      Comment=A canvas of nodes
      Exec=spaces
      StartupNotify=true
      StartupWMClass=SPACE
      Icon=${home}/.local/share/icons/spaces.svg
      Terminal=false
      Categories=Utility;
      MimeType=application/json;
    '';
    # The notification listener plays this path when a notification arrives.
    ".local/share/sounds/notif.wav".source = ../sounds/notification.wav;

    # Hyprland and Waybar configs reference absolute command paths. They carry an
    # @HOME@ placeholder so the repo stays free of personal paths; substitute the
    # real home directory here at build time.
    ".config/hypr/hyprland.conf".text = builtins.replaceStrings [ "@HOME@" ] [ home ] (builtins.readFile ../dotfiles/hypr/hyprland.conf);
    ".config/hypr/hyprpaper.conf".text = builtins.replaceStrings [ "@HOME@" ] [ home ] (builtins.readFile ../dotfiles/hypr/hyprpaper.conf);
    ".config/waybar/config".text = builtins.replaceStrings [ "@HOME@" ] [ home ] (builtins.readFile ../dotfiles/waybar/config);
    ".config/hypr/hypridle.conf".source = ../dotfiles/hypr/hypridle.conf;
    ".config/hypr/hyprlock.conf".source = ../dotfiles/hypr/hyprlock.conf;
    ".config/hypr/wallpaper.png".source = ../dotfiles/hypr/wallpaper.png;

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
  };

  # Seed the mutable live wallpaper once. hyprpaper points at current.jpg so
  # future `wallpaper <image>` calls persist across logins without rebuilding.
  home.activation.seedWallpaper = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    mkdir -p "$HOME/.local/share/wallpapers"
    if [ ! -e "$HOME/.local/share/wallpapers/current.jpg" ]; then
      install -m 644 "${../dotfiles/hypr/wallpapers/default.jpg}" "$HOME/.local/share/wallpapers/current.jpg"
    fi
  '';

  # Render the custom '+' cursor (white core, black outline) into ~/.icons/pluscursor.
  home.activation.renderPlusCursor = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    ${pkgs.python3}/bin/python3 ${../scripts/pluscursor-gen.py} "$HOME/.icons/pluscursor"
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
}
