# Internet UPS: failed battery and an unsilenceable fault siren

**Date:** 2026-09-19

The Internet UPS (APC Back-UPS ES 850G2) failed its battery self-test, latched a
hardware fault alarm, and sounded a continuous siren that **no software control
could silence**. Replacement battery: **APC RBC17**.

Confirms hypothesis 1 (degraded battery) on [TODO.md](TODO.md)'s "Internet UPS"
item; hypothesis 3 (overload) stays ruled out at 7-8% of a 450 W rating.

## Findings

- The fault siren is one long continuous tone, not the intermittent chirp APC
  documents for "replace battery". **The UPS was identified by elimination, not
  inference**: the tone continued with Nakama fully powered off, and stopped
  the instant UPS power was cut. Keep this: without it the conclusion below is
  an assertion, and the next screaming device costs someone the same hour.
- **NUT's beeper commands do not quiet a latched fault on these units.**
  `beeper.disable` takes effect (`ups.beeper.status: disabled`, and it survives
  a power cycle, so it lives in NVRAM) and the unit keeps screaming.
  `beeper.mute` is accepted-but-ignored: returns `OK`, leaves
  `ups.beeper.status` at `enabled`.
- The trigger was a failed self-test: `ups.test.result: Done and warning`, with
  `ups.alarm: Replace battery!` and `RB` in the status. The battery is original
  (`battery.mfr.date: 2022/04/06`, ~4.5 years), past APC's stated 3-5 year
  service life.
- The `OFF` status flag was spurious. It appeared alongside `ALARM`/`RB` while
  the Eero and Nokia, both on that UPS, ran continuously, and cleared with the
  alarm.
- **The power cycle cleared the latch; it did not repair anything.** The unit
  now reads `ups.status: OL CHRG` with no `ups.alarm` field and
  `ups.test.result` back to `No test initiated`. These units self-test roughly
  every two weeks, so expect the alarm back: do not read the current clean
  status as the problem having resolved itself.

## Unresolved: Nakama's sensor reporting

`getsysinfo` reports `sysfan 1: 0 RPM`, `systmp: 0 C/32 F`, `cputmp:` empty and
`hdtmp 1: 0 C/32 F`, and still does **after a full power cycle**. But
`/sys/class/hwmon/hwmon0` (`coretemp`) reads **45-46 C** under a load average of
3.64 and 41-46 C at idle, against a 105 C critical point: **the fan spins and
the reporting path is broken**, tracked as its own item in [TODO.md](TODO.md).
Trust `hwmon`/`coretemp` over `getsysinfo` on this box.

## Traps worth remembering

- **Nakama**: a `bash -s` heredoc silently produces no output at all on QTS.
  Use plain inline `ssh nakama '<command>'`. This is the opposite of the rule
  for tcsh hosts like Avalir, where the heredoc is mandatory.
- **Nakama**: `poweroff` needs `sudo`. `nami` is uid 1000 and in
  `administrators`, but that is not root, and bare `poweroff` fails with
  "Operation not permitted". Passwordless `sudo` works.
- **Nakama**: after a reboot, key auth is refused for roughly two minutes,
  until the data volume holding `/share/homes` mounts. That looks identical to
  the documented key-auth lockout in
  [nas-sync/TODO.md](nas-sync/TODO.md) but is not it: wait before reaching for
  `nakama-firmware-fix`.
- **`power-witness`**: it logs `inet_ups=UNREACHABLE` whenever Nakama is down
  for *any* reason, including a planned shutdown, because `upsd` runs on
  Nakama.
- **QTS "Audio Alert" checkboxes** (Control Panel, Hardware) and `setcfg Misc
  "Buzzer Warning Enable" FALSE` both govern the *NAS* buzzer, and neither did
  anything here. `setcfg` also failed silently, with no error and no effect.

## Replacement battery

- **Part: APC RBC17**, a 12V 9Ah sealed lead-acid cartridge with F2 terminals,
  user-replaceable.
- Third-party equivalents of the same spec are common and much cheaper than the
  APC-branded cartridge.
