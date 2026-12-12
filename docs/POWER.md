# Power

The desktop's battery saver and its measurement, in one command: `power`.

The goal was a real 20% cut in average draw on battery. The first controlled run
(2026-12-12, daily profile, 2 alternating 90-second windows, integrated energy)
measured **7.49 W → 6.28 W, a 16.2% cut** at idle. That is the number; it is short of
20% and it is not dressed up. A single interrupted deep cycle measured 7.70 W →
5.78 W (**24.9%**) — indicative only, because one pair is not a full run; confirm
with `power ab --deep --cycles 2`.

## Save mode

`power save on` applies what can be changed without root, and records the prior
state so `power save off` restores exactly:

| lever | save mode |
|---|---|
| Hyprland animations | off |
| decoration blur | off |
| decoration shadows | off |
| backlight | 30% of maximum (if currently higher) |

`power save on --deep` additionally pauses the always-on watchers — `quickshell`,
`sound-daemon`, `yore-watch` — and `off` starts the ones that were running. Deep
mode trades panels, interface sound, and sensing for draw; it is for long unplugged
stretches, not daily driving.

Nothing here needs root. Save mode is idempotent: `status` shows what is active,
and a second `on` does nothing.

## Measurement

```
power measure --label baseline --seconds 120    # on battery, typical workload
power save on
power measure --label save --seconds 120
power compare
```

Each measurement samples the battery's own watts every five seconds, drops anything
that is not discharging, and stores the window in
`~/.local/share/power/measurements.jsonl`. `compare` prints the last two windows and
the delta; positive means the later window draws less.

`power ab` does the whole controlled test in one go: alternating baseline and save
windows (two cycles by default), restoring in a `finally` so an interrupt still
restores, and reporting the median delta. It uses integrated energy — charge lost
times voltage over the window — because instantaneous watts swing with a single
process starting. It refuses on wall power because charging current makes the numbers
meaningless.

Caveats, stated plainly:

- Brightness is the largest lever and the easiest to measure wrong. Compare windows
  at the same brightness, or compare save-on against save-off at the same workload.
- A short window on a busy CPU measures the workload, not the profile. Two minutes
  of the same task is the minimum worth trusting.
- The estimate (`est_runtime_h`) uses the pack's full energy over the measured
  average; it is arithmetic, not a prediction of your day.

## Root-only levers

`power levers` prints these; none are applied automatically:

```
platform profile   echo low-power | sudo tee /sys/firmware/acpi/platform_profile
Wi-Fi power save   sudo iw dev wlan0 set power_save on
CPU governor       echo powersave | sudo tee /sys/devices/system/cpu/cpu*/cpufreq/scaling_governor
```

Bluetooth radio off (`bluetoothctl power off`) also saves real watts; it is manual
because it changes what the machine can do.

## Where the data lives

| what | path |
|---|---|
| save-mode state | `~/.local/state/power/save.json` |
| measurements | `~/.local/share/power/measurements.jsonl` |

The former standalone battery sampler is retired; yore's senses already record
battery capacity, status, and wall power in its own event log.
