# nixos-setup

A declarative NixOS + Home Manager configuration: flake, dotfiles, and a set of
user services, with every non-obvious choice explained.

## Philosophy

Bare minimum, declared once, rebuilt anywhere. No manual editing of live config:
the source of truth is this flake, and a rebuild regenerates the rest. Services
are small and single-purpose. Anything that can be a systemd user unit is one.

## Layout

```
flake.nix        inputs + the home-manager output
flake.lock       pinned revisions
home.nix         packages, programs, dotfile bindings, user services
dotfiles/        hypr, waybar, foot, wofi configs bound via home.file
```

## What is declared

- **Shell and editor:** bash with a small `initExtra`; home-manager managed.
- **Window manager:** Hyprland, with waybar (top and bottom bars) and hyprpaper.
- **Dotfiles:** symlinked from `dotfiles/` by `home.file`, so live configs are
  read-only generated links and edits go to the source.
- **User services:** a set of `systemd.user.services` + timers — backup sequence,
  battery monitoring (report + dashboard), portal login, hypr config reload,
  display helpers, and the two waybar instances.
- **Packages:** a single `home.packages` list, kept intentionally lean.

## Rebuild

```
home-manager switch --flake .#<user>
```

The flake pins its inputs in `flake.lock`, so a rebuild is reproducible.

## Why each choice (the part a dotfiles dump never has)

- **Systemd user services over ad-hoc scripts.** A service restarts on failure,
  survives logout with lingering, and is inspectable with `systemctl --user`.
  That is worth more than a background `&` in a shell profile.
- **Symlinked dotfiles, not copies.** One source, no drift between the repo and
  `~/.config`. Editing the live file is editing the repo.
- **Bars split into top and bottom user units.** Two waybar instances with
  independent lifecycles; restarting one does not disturb the other.
- **Battery monitoring as its own service.** Notifications and a dashboard run
  without touching the WM; a battery event does not require a shell loop.
- **Minimal `home.packages`.** Every package is a maintenance cost. The list stays
  small on purpose.

## What is deliberately absent

- No secrets. Credentials and environment files live outside the store, referenced
  by path, never committed.
- No machine-specific identifiers in the source; the username/home directory are
  the only personal values and are expected in a public dotfiles repo.
- No personal wallpaper images. The repo expects you to supply your own in
  `dotfiles/hypr/wallpapers/`, which is gitignored.

## Status

Private. Published only if and when it is scrubbed and approved item by item.
