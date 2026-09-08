# Haven: intermittent screen blinking (2026-09-08)

**Status: UNRESOLVED, parked at the user's request.** The symptom stopped on
its own after roughly 20 minutes. Every software-side cause that could be
measured was ruled out; the physical display path was never tested, because
that needs someone at the machine.

**If this recurs, skip straight to "Recurrence playbook" below.**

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

## Still open

- **The physical display path: the leading hypothesis, and entirely untested.**
  A marginal eDP cable through the lid hinge, a failing panel driver board, or a
  panel power-rail glitch would all produce exactly this symptom while leaving
  no software trace anywhere, which is what was observed. Consistent with, but
  not proof of, the hardware-degradation trajectory this project already tracks
  for Haven.
- **A brief DPMS blank: untested, NOT cleared.** The DPMS logger only started
  at 14:31:25, by which point the blinking had most likely already stopped, so
  it never overlapped a real blink. A DPMS blank would *not* move the backlight
  `brightness` value, so the brightness logger could never have seen one.
- **FBC (framebuffer compression).** Enabled and actively compressing
  (`i915_fbc_status`: `FBC enabled` / `Compressing: yes`). A known source of
  intermittent visual artifacts on Intel panels. **Expensive to test:**
  `/sys/module/i915/parameters/enable_fbc` is mode `-r--------` at `-1`, so
  there is no runtime toggle. Testing needs `i915.enable_fbc=0` on the kernel
  cmdline plus a reboot, and per the README Haven does not reboot and a cold
  boot stops at a LUKS passphrase prompt that needs a human. Do not reach for
  this before the cheap physical tests below.

## Recurrence playbook

**Run these in order, least perturbing first.** A modeset or a power-cycle may
itself end the episode, so do not burn the episode on the last test first.

1. **Lid flex: completely passive, so do it first.** Vary the lid angle a few
   degrees and press gently near each hinge corner. Blink rate tracking lid
   position is the classic cable-at-the-hinge signature, and nothing about the
   test can itself clear the fault.
2. **External monitor on the free `HDMI-1`: the most diagnostic single test.**
   Internal blinking with the external clean localizes the fault downstream of
   the GPU (panel or cable); both blinking in lockstep implicates the GPU side
   and is when FBC becomes worth a reboot. Note this does trigger a modeset.
3. **Bare text console:** `Ctrl+Alt+F2`, watch a minute or two, `Ctrl+Alt+F7` to
   return. Blinking on a bare VT excludes X, MATE and the whole userspace
   graphics stack in one shot. Also a modeset.
4. **The display power-cycle test, LAST:** see "The test that would settle it"
   for what it tests and how to run it.
5. **Re-run the cheap software sweep** only to confirm nothing has changed since
   2026-09-08: whole-boot `journalctl -k -b 0 | grep -iE 'i915|underrun|edp'`,
   `i915_edp_psr_status`, `i915_fbc_status`, `i915_dmc_info` (compare the DC5
   count against the 58-in-8-days baseline above), and the brightness logger.

## What cleared it

Unknown: nothing was observed between the last confirmed blink and the wake.
**The observer-effect theory is weakly disconfirmed:** all three loggers were
killed at about 14:58 and the blinking did **not** return. That leaves the DPMS
off/on cycle (14:38:48 – 14:50:56) and spontaneous remission, which one episode
cannot separate.

### The test that would settle it

At the next onset, run `blank` (the `rc/tcshrc` alias for `xset dpms force off`)
and wake with a keypress. Not the screen lock: that bundles lock, screensaver
and a delayed DPMS-off, and puts a password prompt in the way. Then watch at
least two or three minutes, since sets ran 15 – 30 s apart.

Record four timestamps: the last blink before the blank, the blank, the wake,
and either the first blink after the wake or the length of the clean window.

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
