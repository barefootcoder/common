# Haven: the RAPL power cap was never in force, and has been removed

**Date:** 2026-09-21
**Status:** RESOLVED. Finding confirmed, cause narrowed but not proven, and the
user's decision applied: the RAPL writes are **gone** from
`local/haven/bin/termstart`.

Answers the standing TODO "Validate RAPL cap is working".

## Intended vs. actual

`local/haven/bin/termstart` used to write PL1 20W / PL2 27W. Measured 20
days into the current uptime:

| constraint | termstart wants | actually set |
|---|---|---|
| `constraint_0` (long_term / PL1) | 20W | **15W** |
| `constraint_1` (short_term / PL2) | 27W | **61W** |
| `constraint_2` (peak_power) | not set | 126W |

Only the RAPL writes failed to stick: the 400MHz
`gt_max_freq_mhz`/`gt_boost_freq_mhz` cap (lines 30 – 31) and `powersave`
governor are still in force, and the line-13 `sudo chmod` succeeded, so this is
not a privilege failure.

## Ruled out

- **BIOS/firmware lock**, the TODO's own hypothesis: a no-op write, writing the
  current value straight back, was accepted. RAPL is writable, so something
  reverts termstart's values rather than rejecting them.
- **AC vs. battery switching.** Identical 15W/61W while discharging and again
  immediately after plugging in.
- **TLP's platform-profile switching.** `/etc/tlp.d/juno-tlp.conf` sets
  `PLATFORM_PROFILE_ON_AC=performance` / `PLATFORM_PROFILE_ON_BAT=low-power`,
  but `/sys/firmware/acpi/platform_profile` is empty with no
  `platform_profile_choices`: the interface does not exist on this machine, so
  those two settings are no-ops—anyone reading juno-tlp.conf will assume
  otherwise.
- **`juno-pp`.** `juno-pp.service` is present but inactive/dead.

## Leading suspect: thermald

`thermald.service` is active, writing `intel-rapl` constraints is one of the
main levers it pulls, and 15W is a very typical thermald-managed PL1.

**Not proven.** Confirming it means watching the constraint files while thermald
runs, or stopping thermald and seeing whether termstart's values then stick—but
stopping a thermal daemon on a machine with this one's crash history is not a
casual experiment.

## What to do about it

Do not simply force termstart's values: **the live PL1 of 15W is STRICTER than
termstart's 20W**, so "making the cap stick" would *raise* the sustained power
limit on a machine whose whole limp-along posture is about reducing power
stress. Only PL2, live at 61W, is arguably a real exposure—and even that may be
irrelevant to the actual failure mode: the June 4 analysis
(`summary:haven-jun4-gpu-ramp-crash.md`) put the killer at a sub-millisecond GPU
inrush transient that RAPL's averaging windows cannot see, with measured package
draw at that crash only ~24W, *within* the cap. The 400MHz GPU frequency cap,
which **is** holding, is the mitigation that addresses the real mechanism.

Options, cheapest first:

1. **Decide the cap is moot** and drop the RAPL writes from termstart, or leave
   them with a comment saying they are known not to stick and why.
2. **Set only PL2**, leaving PL1 to the firmware, and re-apply it periodically
   (a timer or a thermald-aware hook) rather than once at login.
3. **Investigate/limit thermald** so termstart's values survive. Most invasive,
   and it means overriding a thermal daemon on a thermally marginal box.

**Decision taken (user, 2026-09-21): option 1.** The writes are out of
`local/haven/bin/termstart`, with a short comment there naming the trap so nobody
re-adds them. That also retired the companion TODO about moving the
`intel-rapl:0` writes into a systemd unit ahead of `juno-pp`/TLP: there are no
writes left to order.

**What would reopen this:** stock PL1 is **200W**, so the protective live 15W is
thermald's doing, not the firmware's. If PL1 is ever seen back at 200W, the
machine has lost sustained-power protection entirely.

## Battery health is flat, not newly worse

On battery on 2026-09-21 the pack reported **31.2% of design capacity**
(`upower`), matching the README battery section's 31.2% as of 2026-08-31: stable
for three weeks rather than newly decaying. The ~40% in
`summary:haven-jun10-video-crash.md` is stale. **Quote battery health from the
README battery section, or measure it, never from a crash summary.**

The charge gauge moved erratically (87% discharging, then 66% shortly after
plugging in), itself characteristic of a badly degraded pack. This strengthens
the case for the battery replacement, which is leg #1 of the June 10 crash
analysis and the gate on the whole hardware intervention.
