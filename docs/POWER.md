# Power

The desktop's battery saver and its measurement, in one command: `power`.

The goal is a real 20% cut in average draw on battery. That is a target, not a
promise: the only honest proof is `power compare` on this machine, under the same
workload. So the tool measures first and remembers what it changed.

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

`power ab --seconds 90` does the whole controlled test in one go: baseline with save
mode off, save mode on for the same window, then restore (in a `finally`, so an
interrupt still restores), and it prints the delta against the 20% target. It refuses
on wall power because charging current makes the numbers meaningless.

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
