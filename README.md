# desktop

My NixOS desktop as one declarative config: Home Manager, Hyprland, a monochrome
one-bar shell, and the small services that make it work. Clone it, change one
username, rebuild.

![the desktop](docs/img/01-desktop.png)

## What it is

A NixOS + Home Manager configuration, split into modules so each part of the system
lives in one file:

```
home.nix          the entry point: username, home path, module imports
modules/
  packages.nix    the installed tools
  theme.nix       hyprland/waybar configs, cursor, wallpaper seeding
  bin.nix         ~/bin commands (symlinked from scripts/)
  services.nix    systemd user services (yore, notifications, power, ...)
  bar.nix         the bottom waybar instance
  env.nix         PATH, session vars, bash
dotfiles/         hypr, waybar, foot configs (with @HOME@ placeholders)
shell/            quickshell panels: launcher, power, voice, notifications, mic, clip, rec, network, bluetooth
scripts/          the ~/bin commands
docs/             SYSTEM.md (what runs), ROADMAP.md (where this is going)
```

Tiling, keyboard-first, monochrome:

![tiling layout](docs/img/02-tiling.png)

The launcher is a panel that rises from the bottom bar:

![launcher](docs/img/03-launcher.png)

## Use it

The config assumes one user and one home directory. Set them in `home.nix`:

```nix
let username = "yourname";
```

Every other path derives from that (`config.home.homeDirectory`, `$HOME` in scripts,
`@HOME@` in the hypr/waybar configs substituted at build time), so nothing else needs
editing.

### NixOS with flakes

```sh
git clone https://github.com/0yuv/desktop ~/.config/home-manager
cd ~/.config/home-manager
home-manager switch --flake .#yuv
```

`.#yuv` is the `homeConfigurations.yuv` output in `flake.nix`; rename it to your user
if you changed the username.

### On another distro

Home Manager runs on any Linux or macOS (Nix the package manager, no NixOS needed):

```sh
nix run nixpkgs#home-manager -- switch --flake .#yuv
```

The NixOS-specific pieces are the systemd user services and the Hyprland server; on
macOS drop `modules/services.nix` and `modules/bar.nix` and keep the rest.

## The shell

- **Hyprland**, tiling, monochrome, fast fades. Config in `dotfiles/hypr/`.
- **Waybar**, one bar at the bottom: launcher, session, yore voice, mic, recording,
  awake (no idle timeout, lid close keeps running), nightlight, notifications, network,
  bluetooth, battery, volume, brightness, clock.
- **foot** terminal, **quickshell** panels for every menu (launcher, power, voice,
  notifications, microphone, clipboard, recording, network, bluetooth), rising from the
  bar and invoked by keys or clicks.
- **Sounds**: short synthesized clicks only, on bar actions and notifications; workspace
  switches and new windows are silent. `Super+Alt+S` mutes it. Regenerate with
  `scripts/gen-sounds.py`.
- **Windows** fade in and out at a fixed size (no pop-in scaling); layers and workspaces cross-fade.
- **Services** (systemd user): the yore stack (observer, voice, speech, hands),
  notification listener, power saver, backup timer, interface sounds.

`docs/SYSTEM.md` lists every service and command with what it does and how to roll
it back. See it before touching anything.

## Where this is going

`docs/ROADMAP.md` has the plan: the bars moving to quickshell, synthesized UI sounds, faster
animation, a separate dev environment for trials, and eventually depth in the canvas.
Nothing risky swaps on the live session first.

## Layout

Right now everything lives in one config. The shell is being rebuilt component by
component (see the roadmap) but stays a single `home-manager switch` away from a
working desktop.

## License

MIT.
