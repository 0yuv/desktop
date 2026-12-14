# SYSTEM: what runs on this machine

The permanent answer to "what is this, what is running, and how do I undo it."
Generated 2026-12-07 from live state. Update it whenever a service, command, or
keybind changes; a stale copy of this file is worse than none.

- OS: NixOS with Home Manager; the flake lives in `~/.config/home-manager`.
- Session: Hyprland (Wayland), one Waybar, foot terminal, quickshell panels
  (launcher, power, voice, notifications, microphone, clipboard, recording).
- Machine specifics (GPU, battery device, display names) are host facts and change
  per install; the commands below are the parts that stay the same.

---

## 1. The layers

```
/etc/nixos/configuration.nix   system: boot, kernel, firmware, power, tailscale, user
        │ home-manager
        ▼
~/.config/home-manager/        the source of truth for everything user-level
        │ home-manager switch --flake .#yuv
        ▼
live symlinks in ~/.config     read-only, generated. Never edit these; edit the source.
```

Rule: edit `~/.config/home-manager/...`, then `home-manager switch --flake .#yuv`.
Editing a live `~/.config` file that is a store symlink does nothing (read-only) or
gets overwritten on the next switch.

---

## 2. Services (systemd user)

Enabled units, and what each does. All live under `systemctl --user`.

| Unit | What it does | Logs |
|---|---|---|
| `waybar-top.service` | The bar: launcher, session, yore, mic, rec, awake, night, notifications, network, bluetooth, battery | `journalctl --user -u waybar-top` |
| `quickshell.service` | Shell panels: every former menu, one process, rising from the bar (launcher, power, voice, notifications, mic, clipboard, recording, network, bluetooth) | `-u quickshell` |
| `sound-daemon.service` | Interface cues: sharp click/return ticks for bar actions and notifications; no workspace or window-open sounds | `-u sound-daemon` |
| `yore-dash.service` | yore dashboard on http://127.0.0.1:8899 | `-u yore-dash` |
| `yore-voice.service` | yore's voice layer: announces/summarizes finished agent sessions | `-u yore-voice` |
| `notif-listener.service` | Single DBus notification owner, feeds the bar + history | `-u notif-listener` |
| `hyprpaper.service` | Wallpaper | `-u hyprpaper` |
| `hypr-config-reload.service` | Repairs the iPad headless layout after Hyprland reloads | `-u hypr-config-reload` |
| `ipad-display.service` | iPad virtual display + Sunshine workspace layout | `-u ipad-display` |
| `sunshine.service` | Streaming host for the iPad display | `-u sunshine` |
| `yore-watch.service` | yore's always-on event observer (senses) | `-u yore-watch` |
| `forti-portal.service` | FortiGate captive-portal auto-login on disconnect | `-u forti-portal` |
| `hermes-agent.service` | WhatsApp agent gateway (drives yore-hands) | `-u hermes-agent` |
| `backup-sequence.timer` | Daily snapshot + push | `-u backup-sequence` |

**The bar's bluetooth button** is a custom module (`scripts/bt.sh`), not waybar's
built-in one. The built-in module blocks ~25 s on BlueZ's object manager and then
segfaults the whole bar when bluetoothd is wedged (observed 2026-12-12:
`GetManagedObjects` never returned, waybar restarted 75 times). The custom module
bounds every call at 2 s and degrades to `blt ?` instead. If bluetooth ever wedges
again, `sudo systemctl restart bluetooth` is the recovery.

**Wi-Fi and Bluetooth are GUI panels** (`Network.qml`, `Bluetooth.qml`) opened from the
bar, replacing `nmtui` and `bluetuith`. Network lists nearby SSIDs with an in-panel
password prompt, connects on click, disconnects the active network, and falls back to
showing the wired connection when no Wi-Fi hardware is present. Bluetooth lists known
devices, connects/disconnects on click, toggles the radio in the header, and scans for
10 s; every `nmcli`/`bluetoothctl` call is bounded with `timeout` so a wedged daemon
cannot hang the shell.

**yore-watch (senses):** the always-on event observer, enabled and running. Appends to
`~/.local/share/yore/events.jsonl`. Capture can be paused any time with `yore logging off`
(the daemon keeps running, but writes nothing); `yore logging on` resumes.

### Reset one service
```
systemctl --user restart <unit>          # pick up code/config changes
systemctl --user status <unit>           # what it is doing
journalctl --user -u <unit> -n 50        # last 50 log lines
systemctl --user disable --now <unit>    # stop and keep it off across reboots
```

---

## 3. Commands in `~/bin` (48 scripts)

Grouped by purpose. Run `command -v <name>` to confirm, `<name> --help` where offered.

**yore (the local stack, one banner)**
`yore` (ask/log/tail/status/tui) · `yore-tui` · `yore-menu` · `yore-watch` ·
`yore-dash` · `yore-dash-open` · `yore-status-preview` · `yore-voice` ·
`yore-voice-preview` · `yore-say` · `yore-hands`

**shell / desktop**
`anim-toggle` · `gaps-toggle` · `opacity-toggle` · `nightlight` · `idle-toggle` · `sound` ·
`sound-daemon` · `spaces` · `awake` · `vol` · `bright` · `clip` · `shot` · `shot-region` · `wallpaper` ·
`power` · `ws-nav`

**bar modules (called by Waybar; not usually typed)**
`state-preview` · `notif-preview` ·
`notif-refresh-state` · `notif-listener` · `ai-mic` · `ai-mic-preview` ·
`rec` · `yore-voice-preview`

**STT (mic → text: `ai-mic`)**
`ai-mic toggle | mode | enable | disable | always-on | kill | status` records the
default source to `~/.cache/ai-mic.wav` (16 kHz mono) and transcribes the whole file on
stop; the mode decides where the text goes (`stt` types it, `agent` hands it to yore,
`computer-use` is a stub). Every whisper call is bounded by `timeout`.
Models in `~/.local/share/ai-mic/models/`:

| File | Role | Measured on this host (Ryzen 3 7320U, CPU, 4 threads) |
|---|---|---|
| `ggml-small.en.bin` (466 MB) | final pass, default | RTF 0.29–0.33, ~770 MB RSS, the accurate one ("Ryzen processor", "real-time factor") |
| `ggml-base.en.bin` (148 MB) | fallback + live pass | RTF 0.10–0.12 final, ~1.6 s per 2.5 s chunk live, ~300 MB RSS |

A quantized `ggml-small.en-q5_1.bin` was measured for the live pass and rejected: 6.36 s
per 2.5 s chunk versus 1.93 s for `base.en`, with worse wording ("half, past 9"). The
live pass stays on `base.en`; the final pass stays on the accurate `small.en`.

While recording, `ai-mic-live.sh` (shipped beside `ai-mic`) decodes ~2.5 s chunks with
the fast model and rewrites `~/.cache/ai-mic-live.txt` (one update per chunk, ≈2.5 s,
never faster than 2/s); near-silent chunks are skipped, the decoder is `nice`d and
capped at 8 s per chunk, and a chunk window never exceeds 12 s. The voice panel and
`yore-dash` show that text live; the file is emptied when recording starts or stops.
Routing and the yore event log are untouched: only the final, full-file transcript is
typed/sent/logged.

Knobs live in `~/.config/ai-mic/stt.env` (or the same names as env vars):
`AI_MIC_MODEL` (default `ggml-small.en.bin`), `AI_MIC_LIVE_MODEL`
(`ggml-base.en.bin`), `AI_MIC_THREADS` (`4`; 8 is slower — SMT), `AI_MIC_LIVE`
(`on`/`off`), `AI_MIC_LIVE_CHUNK` (`2.5`), `AI_MIC_LIVE_FILE`, and
`AI_MIC_MIN_MEM_MB` (`900`: under that much free RAM the final pass falls back to
base.en instead of thrashing). `ai-mic test-live <wav>` replays a wav through the live
pipeline with no microphone.

**system / recovery**
`forti-portal` · `hypr-config-reload` ·
`ipad-display` · `s10e` · `s10e-control` · `brave-origin` · `obsidian` · `opencode` ·
`opencode-v1-wrapper` · `bb-type-watcher`

**monitoring**
`backup-sequence` ·
`yore-watch`

---

**Power saver:** `power status`, `power save on|off [--deep]`, `power measure
--label X`, `power compare`, `power levers`. Details and the measurement method:
`docs/POWER.md`. Battery percentage itself stays a waybar module; yore's senses
record capacity, status, and wall power in its event log.

## 4. Keybinds (Hyprland, 97 total)

`~/.config/hypr/hyprland.conf` (source in the HM repo). The ones to remember:

| Keys | Action |
|---|---|
| Super + Return | terminal (foot) |
| Super + D | command launcher (path commands) |
| Super + R | application launcher |
| Super + W | window switcher |
| Super + Ctrl + V | clipboard panel |
| Super + Escape | session (power) panel |
| Super + Alt + S | mute or unmute interface sounds |
| Super + Q | close window |
| Super + 1..9 | workspace |
| Super + Shift + 1..9 | send window to workspace |
| Super + arrows | focus |
| Super + Shift + arrows | move window |
| Super + Tab | keep your custom terminal bind (do not clobber) |
| Super + grave | ai-mic (voice) in agent mode |
| Print | screenshot region |

Full list: `grep "^bind" ~/.config/hypr/hyprland.conf`.

---

## 5. Hardware quirks (host facts)

- Wi-Fi: RTL8852BE (10ec:b85b) on root port `00:02.3` (ACPI `\_SB.PCI0.GPP2.WLAN`).
  The failure is a firmware/ASIC latch, not only a power-state bug: during normal
  operation the firmware stops consuming H2C (`failed to pre-release fwcmd`,
  `FW does not process h2c registers`), the chip cannot re-initialise
  (`xtal si not ready` offset=90, `mac init fail ret:-110`), and after the next
  power cycle it is gone from `lspci` until the M.2 slot loses standby power.
  Recurred 2026-12-09, 12-10, 12-11 and twice on 12-13, including with every
  earlier mitigation active. Layers in `/etc/nixos/configuration.nix`:
  `pcie_port_pm=off`, `rtw89_core.disable_ps_mode=1`,
  `rtw89_pci disable_aspm_l1/l1ss/clkreq`, a udev rule forcing
  `d3cold_allowed=0` **and** `power/control=on` on the card and its port (D3hot
  was still allowed before), plus `pcie_aspm=off` on the kernel command line. The
  `wifi-guard` service watches the kernel log and, on a hang signature, runs the full
  recovery that was proven live on 2026-12-14: unbind, endpoint FLR/bus reset,
  secondary-bus reset on the parent root port (`00:00:02.3/reset_subordinate`, PERST#
  to the slot), **forced PCI remove + rescan**, `modprobe`, then an explicit
  `rtw89_8852be/bind` if the driver did not attach, and a 30 s wait for reassociation.
  Two live results shaped this: on a merely stuck link, slot reset + bind returned
  `wlo1` in ~1 s; on a real firmware/DMA latch (`fw PC`, `txdma ch busy`, probe error
  -110), slot reset + bind alone failed, while remove → 3 s → rescan → 6 s → bind
  recovered it. `modprobe` alone never reprobes an unbound device. The old
  `wifi-rescue` wrapper is archived. If even remove/rescan leaves the link dead
  (`Data Link Layer Link Active not set`), cold power-off + ~30 s drain or USB
  tethering is the fallback. Durable fixes: HP BIOS update (F.10 / 2024-05-30
  installed) or replace the M.2 2230 card with an Intel AX210/AX200.
- GPU: Radeon 610M (integrated). No discrete GPU; heavy blur/compositor effects cost
  real frames. Keep animations cheap.
- Display scaling was matched across primary and any extended display on request.

---

## 6. Where data lives

| Data | Location |
|---|---|
| yore event log | `~/.local/share/yore/events.jsonl` |
| yore voice state | `~/.local/share/yore/voice/` |
| yore hands sessions | `~/.local/share/yore/hands/` |
| STT models | `~/.local/share/ai-mic/models/` (`ggml-small.en.bin` final, `ggml-base.en.bin` fallback/live) |
| last STT recording + live partials | `~/.cache/ai-mic.wav`, `~/.cache/ai-mic-live.txt` |
| TTS model | `~/.local/share/kokoro/` |
| OpenRouter key | `~/.config/yore/openrouter.key` (or `~/.config/hermes/env`) |
| Hermes env | `~/.config/hermes/env` (chmod 600) |
| System snapshot backup | `~/dev/sysbackup/` (remote `0yuv/sysbackup`, private) |

Never in any repo: keys, tokens, bank/government IDs. `~/syncthing/` is off-limits to
all agents by standing rule.

---

## 7. Rollback, layer by layer

| If this broke | Do this |
|---|---|
| User config / a service | `home-manager switch --flake ~/.config/home-manager#yuv` to re-apply; or `home-manager generations` then `home-manager --switch-generation <N>` |
| A specific commit | `git -C ~/.config/home-manager checkout <tag>` then switch. Known-good tags: `fresh-working-2026-12-07` |
| yore after an update | `git -C ~/dev/yore checkout fresh-working-2026-12-07`, then `systemctl --user restart yore-voice` |
| A Waybar/component trial | trials live in the TTY2 session only (see ROADMAP); the live session is untouched until a trial passes |
| Wi-Fi dead | `systemctl status wifi-guard`; the guard resets the card on a kernel-log hang signature. If the card is absent from `lspci`, cold power-off + ~30 s power drain |
| Everything | fresh install from `~/.config/home-manager` (roadmap phase P5) |

Before any risky change: commit, tag `last-good`, note `home-manager generations`,
print the rollback line.

---

## 8. Backup

`backup-sequence` (daily timer + on demand): local snapshot to `~/dev/sysbackup`, then
push the config and the snapshot repos. Secrets,
vault ciphertext, and browser data are excluded by design. See the backup-sequence
skill for the exact inclusion rules.

---

## 9. Known gaps (honest)

- `yore-watch` runs at login and appends continuously; `yore status` and the TUI show
  the live stream.
- The OpenRouter key is still the `CHANGEME` placeholder; voice summaries and the
  WhatsApp agent's model calls need a real key.
- The panels (launcher, power, voice, notifications, mic, clipboard, recording) run on
  quickshell and rise from the bar; the bar itself is still Waybar. A full bar
  replacement is roadmap phase P2, trialled in TTY2 only.
