# Haven: intermittent screen blinking (2026-09-08, recurring)

**Status: CAUSE NOT PROVEN, but the software stack is eliminated.** The symptom
recurred repeatedly through 2026-09-14/15 and escalated from sub-second blinks to
full blanks. Two observations carry the case, and **neither came from logging**:
the blank **survived a VT switch** (a full kernel modeset, bypassing X, MATE, the
compositor and NoMachine), and **moving the lid recovered a blank**, which nothing
in the graphics stack can explain.

**What remains is physical**: the path from the board's eDP output, through the
cable and connector, to the panel. The two tests that would localize it need
someone at the machine; they are under "What would actually settle the remaining
question". An event marker was built on 2026-09-15 for correlating future
episodes, but treat it as a refinement -- the VT test already did the heavy
lifting, a week earlier, for free.

## Symptom as reported

The screen briefly loses the image and "tries to fade to black", for a fraction
of a second: sometimes a single blink, sometimes 2 – 5 in a row. Roughly
15 – 30 seconds between blink sets, occasionally less, never observed longer.
Onset was spontaneous, with nothing unusual running. **Not** correlated with
typing: it continued while the user was idle, though possibly with longer gaps
between sets.

## The episode (2026-09-08, PDT)

Onset ~14:13, last confirmed blink ~14:28, nothing for the rest of the session.
At 14:27:54 the user reported "it just blinked twice" as it happened, and both
the 10 Hz brightness logger and the `dmesg -w` watcher caught **nothing**.

The 13:54:10 unplug to battery is the one system change that preceded onset. On
that transition the AC udev rule's `powertop --auto-tune` and `powerprofilesctl
set power-saver` both exited 1.

## 2026-09-14/15: recurrence, escalation, and the decisive negative

The symptom returned repeatedly over the following week, with three changes:

- **Blinks now sometimes become full blanks** that persist instead of clearing
  themselves in a fraction of a second.
- **Typing sometimes restarts it** after it had seemingly stopped, and sometimes
  brings a blank back.
- **Moving the lid slightly recovered the display from a blank once.** Pressing
  the hinges directly did little.

A 20 Hz logger watched the kernel's own view of the panel: eDP connector `status`
never left `connected`, `enabled` never changed, `dpms` never left `On` outside
ordinary idle blanks, the backlight `brightness` value moved only for ordinary
idle-dim and power-source changes, and `dmesg` stayed silent. Sampled 20 s apart,
`i915_display_info` showed the pipe at `enable=yes, active=yes`, mode
`1920x1080@60`, unchanged.

**Read that with care, because the obvious stronger claim is NOT established.**
None of those samples is confirmed to overlap an actual blink. Reporting a blink
means typing, which is exactly what the symptom makes hard, so by the time "it is
blinking now" arrives the episode may already have ended; on 2026-09-15 the
logger had also expired on a 12 h deadline and missed 10:31 to 14:29 entirely.
An earlier session in this investigation asserted "75 seconds of active blinking
caught nothing" and had to retract it: the window was measured after the report,
not during the symptom.

The one interval CONFIRMED to overlap a real blink is 2026-09-08 at ~14:28, when
the brightness logger and the `dmesg` watcher were both live. They caught nothing
-- but they covered only backlight PWM and the kernel log, not connector state,
DPMS, or pipe state.

So the defensible claim is narrower than it looks: **backlight PWM and the kernel
log are confirmed clean during a real blink; connector, DPMS and pipe state are
clean across roughly 12 h of monitoring that probably, but not provably, included
blinks.** Closing that gap needs a way to mark an event without looking at the
screen, since the screen is the thing that is failing.

**Power source is ruled out.** The 2026-09-08 episode ran start to finish on
battery; the 2026-09-14 evening episode ran start to finish on AC. A ~1.1 s
unplug/replug during the 03:56 episode (visible in `viv-mon.log` as 8.32 V to
7.68 V and back) is far too short to count as a test, since blink sets are
15 – 30 s apart.

## The VT test: the strongest elimination, and it predates all the logging

On the very first blinkstorm (2026-09-08), before anything was instrumented, the
user pressed `Ctrl+Alt+F4` and `Ctrl+Alt+F5` to reach text consoles. **The VT
switches demonstrably happened** -- confirmed by returning to those consoles later
once the screen was readable -- **and the blank persisted across them.**

That eliminates, in a single observation and without any of the correlation
problems the logging suffered:

- **X**, which does not draw a text console at all
- **the compositor**, which is not even running here
  (`compositing-manager = false`)
- **MATE and the rest of userspace**
- **NoMachine**, reinforced separately: blinkstorms normally happen on Haven with
  no NoMachine session involved, and `nxkill` did not help the one episode where
  a session was up

And most usefully, **a VT switch is a full kernel modeset**: the display pipe is
reprogrammed and the panel re-driven from scratch. The fault survived that.

Treat this as the headline software-side result. **It was available from day one,
and two sessions of logging went on to re-derive a weaker version of it.** Ask
what has already been tried before building instrumentation.

## Ruled out, with evidence

| Candidate | Verdict | Evidence |
|---|---|---|
| Backlight dim / PWM change | Ruled out | 11 min at 10 Hz on `/sys/class/backlight/intel_backlight/brightness`: only the expected idle-dim transitions, zero transients |
| MATE idle-dim | Ruled out as *cause* | It does fire (`idle-dim-battery true`, `idle-dim-time 30`, `idle-brightness 30`), but as a single sustained dim of minutes, not sub-second blinks |
| Idle blank / display sleep | Ruled out as *cause* | One DPMS Off window (14:38:48 – 14:50:56), exactly 10 min after idle onset per `sleep-display-battery = 600`. Expected behavior |
| PSR (panel self refresh) | Ruled out | `i915_edp_psr_status` reports `PSR mode: disabled`, on both AC and battery |
| Compositor unredirect flash | Ruled out | `org.mate.Marco.general compositing-manager = false`: no compositor running at all |
| Thermal / power crash precursor | Ruled out | pkg 3 – 6 W, temps 44 – 47 °C, load ~1.8. The documented crash regime is ~30 W sustained with peaks in the high 30s: two regimes apart |
| GPU frequency cap regression | Ruled out | `gt_max_freq_mhz = 400` as `termstart` intends, min 100, unchanged on AC |
| i915 faults, pipe underruns, link-training failures | Ruled out | Zero across the **entire 8-day boot** in journald, not just the ring buffer. 79 `i915|drm|underrun|edp` matches, all boot-time init lines |
| Xorg errors | Ruled out | No `EE`/`WW` in `/var/log/Xorg.0.log` |
| Window-manager instability | Ruled out | marco stable 7d22h, no respawn churn (cf. `summary:avalir-marco-respawn-loop.md`) |
| Mode or output changes | Ruled out | Single `eDP-1` at a fixed 1920x1080@60; HDMI/DP all disconnected |
| Media playback / fullscreen video | Ruled out | Only a corked (paused) Clementine stream |

**Ring buffer trap:** with an 8-day uptime, `dmesg` has long since wrapped past
boot-time display messages. Absence of `edp`/`panel` lines in `dmesg` means
nothing. Use `journalctl -k -b 0` instead.

**Underrun-suppression trap, checked and cleared:** i915 reports a display pipe
FIFO underrun **once** and then suppresses further reports, so "quiet dmesg" is
not by itself evidence against underruns.

## Weakened theories (measured, do not re-run blindly)

- **Display power states (DC5/DC6 via DMC firmware).** This is Alder Lake-P,
  `adlp_dmc.bin` v2.20, and buggy panel/firmware combinations do flicker on DC
  transitions with no kernel trace. But `i915_dmc_info` shows `DC3 -> DC5
  count: 58` for the whole 8-day boot and `DC5 -> DC6 count: 0`, static across
  a 10-second sample. Blink clusters every 15 – 30 seconds would have driven
  that counter hard.
- **TLP battery profile / `powertop --auto-tune`.** TLP did log a real
  misconfiguration (`INTEL_GPU_MIN_FREQ_ON_BAT=""`: frequency invalid or out of
  range). But FBC, PSR and all three GPU frequency knobs read **identically**
  on AC and on battery, so no observable display setting actually changes
  across the transition. The correlation is unexplained rather than
  mechanistic.

## What the software side has and has not shown

- **DPMS blanking: clean across ~12 h, but not across a confirmed blink.**
  Watched at 20 Hz; `dpms` stayed `On` apart from ordinary idle blanks. Treat as
  likely-cleared, not proven, until an event marker lines a blink up with it.
- **FBC (framebuffer compression): excluded.** It survived every earlier test
  because a GPU-side compression glitch would move none of the values being
  logged. What excludes it is physical: **moving the lid recovered the display
  from a blank.** No GPU feature is fixable by flexing a hinge. That also spares
  the expensive test FBC would otherwise need (`i915.enable_fbc=0` on the kernel
  cmdline plus a reboot into a LUKS prompt that needs a human).
- **Display power-cycling does not clear it.** Both `blank`
  (`xset dpms force off`) and `Ctrl+Alt+L` were tried at onset on 2026-09-14 and
  neither stopped an episode.
- **The physical display path is what is left**, and it is the one thing no
  amount of logging can reach.

## Recurrence playbook

**The two most valuable tests are physical.** Do not re-run the broad software
sweep, which has now come back clean many times over.

**Marking events blind (built 2026-09-15).** The screen is unreadable exactly
when you need to report it, which is what left every earlier capture merely
suggestive. `local/haven/bin/blink-mark` timestamps to
`~/local/log/blink-marks.log`; two keybindings drive it, registered in
`local/haven/dconf-load-custom-overrides` as custom26/27: **Meta+backtick** marks
a blink, **Meta+1** marks a full blank. Press as often as you can manage.
Under-marking only narrows the window, it cannot produce a wrong conclusion. A
short sound acks each press, since the screen cannot, and a failed sound logs
`ACK-FAILED` rather than going silent. Correlate the marks against the eDP state
logger.

**Trap: `mate-settings-daemon` picks up NO keybinding change without a restart.**
Not new slots, not edits to existing ones. Writing dconf alone does nothing and
looks exactly like a broken script. `mate-settings-daemon --replace` is the fix
and is safe: unlike restarting Marco it leaves windows, taskbar order and the WM
alone, and the keycode-91 colon mapping survived two restarts (with `keymap-mon`
running as the backstop). Also note `<Shift><Mod4>grave` can never match, because
keycode 49 is `grave asciitilde` and Shift yields `asciitilde`.

1. **Flashlight during a full blank, at a sharp angle.** Backlight-dead versus
   signal-dead: see "What would actually settle the remaining question".
2. **External monitor on the free `HDMI-1`.** Internal blank with the external
   clean confirms the fault is downstream of the GPU.

Two earlier playbook entries are retired, recorded so nobody re-runs them:

- **Lid flex** was run. Pressing the hinges directly did little, though moving
  the lid did recover one blank. Useful once, unlikely to add more.
- **The display power-cycle** (`blank`, `Ctrl+Alt+L`) was run and **failed to
  stop an episode**, which is what retired the idle-blank theory.

## What cleared the 2026-09-08 episode

Nothing did: it remitted on its own. That was the third and least interesting of
the three candidates considered at the time, and the other two are now dead. The
observer-effect theory (a polling loop suppressing it) died when the loggers were
killed and the symptom stayed away. The display-blank theory died on 2026-09-14,
when `blank` and `Ctrl+Alt+L` both failed to stop an active episode.

### What would actually settle the remaining question

Two tests, and no amount of logging substitutes for either:

1. **Flashlight at a sharp angle, during a full blank.** A faint visible image
   means the backlight power path died while the LCD still has signal; a wholly
   black screen means signal loss. Different faults, different repairs, and
   software cannot tell them apart: the backlight `brightness` value is just a
   register, so it reads normally either way.
2. **External monitor on the free `HDMI-1`.** Internal blank with the external
   clean confirms the fault is downstream of the GPU, and doubles as a
   workaround if the panel is failing.

Then, since **Haven is already overdue to be opened** for the battery
replacement and CPU/GPU repaste tracked in `TODO.md`, fold an inspection of the
eDP path into that job. The fault may be at either end: the hinge-side cable run,
or the connector where the cable meets the mainboard. The board end fits the
observed asymmetry better, since typing and pushing in the AC jack both flex the
chassis and board while direct hinge pressure did little.

## Incidental findings (unrelated to the blinking)

- **Battery went 71% to 21% in 42 minutes** at an ~18 W draw, then bulk-charged
  at **39.3 W** on plug-in at 20 – 21%: the highest bulk rate in
  `bulk-charge-mon.log`'s recorded history. This is the charging-discipline
  risk the TODO already tracks: per `summary:haven-jun10-video-crash.md` the
  June 10 mechanism was bulk-charge draw stacking onto system load and crossing
  the adapter's limit. System load happened to be light this time.
- **`battery-warn-mon` worked as designed:** `WARN on pct=28% mins=19.8` at
  14:51:17, about five minutes of usable warning before the user plugged in.
- **`bulk-charge-mon`'s BULK on/off pairs are demonstrably firing**, many clean
  pairs logged from 2026-09-04 onward. See the TODO item: only the in-place
  live-% bubble update still wants an eyeball.
- **The hibernate guard is still armed:** `GetCriticalAction` returns
  `HybridSleep`, so the four load-bearing pieces in the README's battery section
  are still intact as of 2026-09-08.
