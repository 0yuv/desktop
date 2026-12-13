# Roadmap: the desktop shell

Where this repo is going. The current state is a working, agnostic NixOS + Home Manager
desktop: Hyprland, one Waybar, quickshell panels for every menu, foot, yore for the
local stack. The goal
is a coherent, fast, futuristic desktop that feels like an instrument panel: quiet
synthesized sound feedback, fast fades, monochrome minimal, everything declarative.

Nothing risky swaps on the live session. Every trial runs in a separated dev environment
first.

## Ground rules

- The repo is the single source of truth. Commands are symlinked in, not copied.
- The config is agnostic: home.nix derives every path from `config.home.homeDirectory`,
  configs use an `@HOME@` placeholder, scripts use `$HOME`. A stranger can clone and
  switch after setting one username.
- No component swaps on the live session until a trial passes in the dev environment.
- Never break what works. Tag a known-good state before each phase.

## Phases

**P0 (done).** Backup + tags, `docs/SYSTEM.md` inventory, modules split (home.nix is now
a 25-line import list over `modules/`), agnostic path audit.

**P1. The dev environment.** A second Hyprland instance on TTY2 with a separate
`XDG_CONFIG_HOME` (`~/.config-shelldev`), so component trials can crash without touching
the live session. Cost ~200 MB + the shell under test. A minimal flake VM for boot-level
tests only (software rendering, useless for judging animation).

**P2. Component trials** (TTY2 only, each against a written checklist: boots, RAM cost,
no input lag, survives a dogfooding day):

| Slot | Now | Trial | Notes |
|---|---|---|---|
| Bar/shell | waybar + quickshell panels | quickshell for the bar too | Panels already run on it; the bar is the remaining waybar piece |
| Launcher | quickshell panel | fuzzel trial | The panel works and is wired to keys and bar clicks; fuzzel only if it earns the swap |
| Notifications | custom scripts | swaync | Proper center + panel |
| Terminal | foot | keep | Already the right answer |
| UI sounds | in-house pack | keep | CC0, reproducible from `scripts/gen-sounds.py`, toggles + master switch |
| Animations | defaults | tune | Fast fades 120-220 ms, no slides; skip blur on the 610M iGPU |

**P3. Aesthetics.** Done: the sound layer (CC0 pack, master kill-switch on
Super+Alt+S, per-event toggles, click/return cues only), `docs/DESIGN.md`, fixed-size fade windows with fade-only layers, and `themes/tokens.nix` generating both `style.css` and the panel `Palette.js` from one
source (build-verified byte-identical to the hand-written versions).

**P4. Window manager ladder.** Hyprland config + official plugins, then a custom C++
plugin, then a fork under a nix overlay if needed. A from-scratch wlroots compositor is
parked until a hard requirement 1-3 cannot meet.

**P5. The fresh installation.** Once this repo can rebuild the system from a clean
clone, do a real reinstall as the proof it is agnostic. Full backup first, selective
restore after.

## Non-goals (for now)

- Replacing NixOS. Vinix OS is a watch item (quarterly VM check), not a migration: it is
  pre-alpha with narrow hardware support, and NixOS reproducibility is load-bearing here.
- Anything risky on the live session.

## Where the pieces live

- `modules/` — the composed config (packages, theme, bin, services, bar, env).
- `dotfiles/` — hypr, waybar, foot configs (with `@HOME@` placeholders).
- `shell/` — the quickshell panels (one panel per former menu).
- `scripts/` — the `~/bin` commands and survival utilities.
- `docs/SYSTEM.md` — the current-state inventory (what runs, where data lives, rollback).
- The local stack itself (yore) lives in `~/dev/yore`; the self-model (yana) in
  `~/dev/yana`.
