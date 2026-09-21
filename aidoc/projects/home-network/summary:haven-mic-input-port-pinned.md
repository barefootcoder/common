# Haven: microphone dead in browsers (input port pinned to an empty headset jack)

**Date:** 2026-09-21
**Status:** RESOLVED; caused by a failed Vivaldi meeting attempt (see below).

**Fix now:** `fix-audio --mic` (`root/sbin/fix-audio`) repairs this entire fault
class; `fix-audio --check` probes without changing anything. That script carries
its own notes on repair order and on the NoMachine detection traps.

## Root cause

The ALC256 capture source had its active port pinned to
`analog-input-headset-mic` with nothing plugged into the jack, so it captured
dead air—even though that port is lower priority than
`analog-input-internal-mic` and PulseAudio flagged it **not available**.

With the mic's only active port unavailable, PulseAudio demoted it and made
`alsa_output.pci-0000_00_1f.3.analog-stereo.monitor`—the **loopback of the
speakers**—the default recording source. Ungoogled Chromium pins no capture
device of its own, so it follows that default.

Setting the default to a source whose active port is unavailable gets demoted
straight back to the monitor, so the port is the only thing to fix: correcting
it made PulseAudio re-elect the real mic **on its own**, with no explicit
`set-default-source`.

```bash
pactl set-source-port alsa_input.pci-0000_00_1f.3.analog-stereo analog-input-internal-mic
```

PulseAudio persists this in `~/.config/pulse/*.tdb`, so the breakage survives
restarts.

**TRAP for the next agent:** the mtimes under `~/.config/pulse/` are the only
dating evidence available, and diagnostic `pactl set-source-*` and `parecord`
calls rewrite them within seconds. `ls -la ~/.config/pulse/` **first**, before
touching anything.

## Second, independent fault: capture gain

40% is about right for this internal mic; 70% is far too hot. Note the trap:
this source reports `Base Volume: 10% / -60.00 dB`, so the percentages are *not*
attenuation-from-unity—10% is unity gain and the scale above it is boost.
Measure rather than eyeballing the number.

Gain is also remembered per device *and port*, in `device-volumes.tdb`, so
merely switching ports changes the gain you observe without anything having set
it. Fix the port first, *then* judge the gain.

## Vivaldi is a system-wide hazard on this box

**Dated to the minute:** `card-database.tdb`, where `module-card-restore` keeps
port preferences, was written **2026-09-17 17:01**, one minute after a capture
stream persisted its volume; the user confirmed 17:00 as when he tried a meeting
in Vivaldi.

So a failed Vivaldi call leaves persistent PulseAudio state that breaks the
*other* browsers too, surfacing days later as a dead mic in whichever browser is
used next. Nothing needs to happen in between, which is why the multi-day gap
between the two meetings is a red herring.

- **Cheapest prevention:** do not attempt meetings in Vivaldi on Haven at all.
- **After any Vivaldi call attempt, check the port before trusting the mic:**

  ```bash
  pactl list sources | awk '/Name: alsa_input/,/Formats/' | grep 'Active Port:'
  ```

  Anything other than `Active Port: analog-input-internal-mic` means it has
  re-pinned; run `fix-audio --mic`.

## The GUI is a dead end for this fault

The **Connector** dropdown—the port selector—would not change the port: a
`mate-volume-control` 1.26 presentation bug, not PulseAudio withholding the
option. `pactl set-source-port` was the only route to the fix.

That applet also ignores the canonical close request (`wmctrl -ic <window>`,
exactly what the titlebar X does) despite advertising `WM_DELETE_WINDOW`; it
catches no ordinary signals, so `kill -TERM` clears it. Safe: it is a stateless
prefs viewer whose changes apply live to PulseAudio.

## NoMachine: two more ways the audio looks broken

**It hijacks the default source.** A starting session loads `module-null-sink
sink_name=nx_voice_out` plus `module-remap-source source_name=nx_remapped_out
master=nx_voice_out.monitor`. `nx_remapped_out` is a **virtual source fed from
NoMachine's own null sink**, so it records nothing of the room, and
`module-switch-on-connect` promptly makes it the default source.

**A served desktop is silent on purpose.** When this desktop is being **served**
over NoMachine, its audio is redirected to the viewer and the local sink sits at
**0% / -181dB** legitimately. "Repairing" it would blast the speakers to
`VOL_RESTORE` and restart the music player.

## Diagnostic recipe worth reusing

```bash
timeout 3 parecord -d <source> --file-format=wav /tmp/t.wav
sox /tmp/t.wav -n stat 2>&1 | grep -E "RMS|Maximum"
```

Ambient room noise alone separates the cases cleanly: a dead path sits at
RMS ~1e-4 while a live mic at usable gain reads ~5e-2. Delete the capture
afterwards—it is a recording of the user's room.

## Camera: fine, not implicated

`v4l2-ctl` is **not** installed on Haven, so `--list-devices` is a dead end
here; use `ffmpeg -f v4l2 -i <dev> -frames:v 1`, which got a frame from both
`/dev/video0` and `/dev/video2`.
