# Haven, 2026-08-31: critical battery powered off instead of suspending

**Status: RESOLVED, verified by a manual round trip on 2026-08-31 and then by
the automatic path firing unattended on 2026-09-01** (see "Field test"). That
field test also caught and fixed a self-inflicted double-sleep regression. One
open follow-up: confirm the 32 GiB swapfile is still big enough once Haven has
run a typical long uptime (see "Still to do").

Haven ran its battery flat and powered off. The user saw the "battery critically
low" bubble, plugged in AC within a second or two of the shutdown starting, and
expected the machine to have suspended or hibernated, so that restoring AC
mid-transition would have cost nothing. It powered off instead, losing the
session.

## Timeline (verified from `journalctl -b -1` and `/var/lib/upower/history-*`)

```
14:51:02  AC unplugged (udev fires `powerprofilesctl set power-saver`)
14:55     94%   ...steady ~20 W discharge...
15:51:02  24%
15:53:55  10%   <- UPower's 2-min poll skipped clean over the 20% "low" mark
15:54:55   5%   (critical)
15:55:58   2%   = UPower PercentageAction; MATE pops "...about to suspend"
15:56:19  systemd-logind: "System is powering down."  (~21 s grace delay)
15:56:22  AC udev event fires, mid-shutdown: 3 seconds too late
15:56:30  clean poweroff.  15:59:50 boot
```

## Root cause

UPower was configured `CriticalPowerAction=HybridSleep`, but **silently fell
back to `PowerOff`** because hibernation was impossible. Verified live at the
time:

```
org.freedesktop.UPower.GetCriticalAction  ->  ('PowerOff',)
logind CanHibernate / CanHybridSleep      ->  ('na',) / ('na',)
```

Two independent blockers, both now fixed:

1. **No hibernation-capable swap.** 62 GiB RAM against a 980 MiB swap LV, no
   `resume=` on the kernel cmdline, `/sys/power/resume` = `0:0`.
2. **Mint disables hibernate by polkit.**
   `/var/lib/polkit-1/localauthority/10-vendor.d/com.ubuntu.desktop.pkla` carries
   "Disable hibernate by default" stanzas for both `org.freedesktop.upower.hibernate`
   and `org.freedesktop.login1.hibernate`. **This is the non-obvious one**: after
   fixing the swap, `CanHibernate` went from `na` to `no`, not to `yes`. `na`
   means the kernel/swap can't do it; `no` means polkit refuses.

   The file belongs to **`policykit-desktop-privileges`** (0.21), a Mint default.
   **All** of these machines are Mint and all have the package installed (Haven
   and Avalir 21.1, Zadash 20). Haven is only distinctive in that the package's
   file still **exists** there: on Avalir and Zadash it has been deleted from its
   package-owned path at some point. That is worth knowing two ways round: this
   is not a Haven quirk and will recur on any fresh Mint laptop, and deleting the
   vendor file is the *fragile* fix, since a package update or reinstall
   restores it silently. The `50-local.d` override wins by precedence and
   survives that. Zadash is also a laptop with a live battery (BAT0, 100%, Full)
   but answers `CanHibernate=na`, having no hibernate-capable swap, so polkit is
   never consulted there.

   **Two measurement traps met while establishing the above**, both of which
   produced a wrong conclusion before being caught:
   - **`lsb_release -ds` lies on Mint.** Haven prints `Ubuntu 22.04` while
     Avalir prints `Linux Mint 21.1`, though both are Mint 21.1 Vera: Haven's
     Description field carries the upstream release. Read `/etc/lsb-release`'s
     `DISTRIB_DESCRIPTION`.
   - **A package being installed does not mean its files are present.**
     `dpkg -l` showed `policykit-desktop-privileges` on Avalir while the pkla it
     owns was gone. Test the file, not the package.

MATE's `action-critical-battery` was `'suspend'` (hence the "about to suspend"
bubble), but MATE takes its warning level from UPower and UPower's `PowerOff`
is what actually ran. UPower deliberately offers **only** PowerOff/Hibernate/
HybridSleep as critical actions: suspend keeps drawing, so on a dying pack it
just loses the session later instead of now.

This retro-explains the May 18 travel incident, recorded in the README as a
"critical-battery shutdown at 14:15" with no explanation of why it wasn't a
suspend. Same mechanism.

**Would plugging in 2 seconds sooner have helped?** Probably yes. UPower cancels
the pending action if the warning level drops before its ~20 s timer fires, and
an AC plug is an immediate udev event rather than a poll. But the AC event
landed 3 s *after* logind began the poweroff, and nothing cancels an in-flight
shutdown. (The cancel-on-recovery path is inferred from UPower's design; nothing
in these logs exercised it.)

## Contributing factor: the pack is dying

`2997 / 9600 mAh = 31.2%` health, down from the 40.5% recorded in May 2026: ~9
points in 3.5 months. 23.1 Wh effective against a 26 – 28 W draw is ~50 minutes
from full. Worse, the gauge over-reports at the bottom: the last 24% went in 5
minutes (13 s per point) against ~48 s per point higher up. Battery replacement
is deliberately deferred (import-cost reasons), so everything below is built to
limp along on this pack.

## What was changed

**Hibernation, enabled with no reboot.** `/sys/power/resume` and
`resume_offset` are runtime-writable, Secure Boot is disabled and kernel
lockdown is `[none]`, so the live kernel was told where to write while the
persistent config was staged for the next boot. That ordering is safe: a resume
can only ever follow a boot, and the next boot already has the config.

- `/swapfile`, **32 GiB**, `dd`-allocated (not `fallocate`: unwritten extents
  are refused), `mkswap`, fstab at `pri=100` so it outranks the 980 MiB LV.
- `resume_offset=72689664`, from `filefrag -v /swapfile` first physical extent.
  Filesystem block size is 4096 = PAGE_SIZE, so the block number is directly
  usable.
- Runtime: `echo 72689664 > /sys/power/resume_offset`, then `echo 252:1 >
  /sys/power/resume`. **Order matters**: set the offset first.
- Persistent: `resume=/dev/mapper/vgmint-root resume_offset=72689664` appended to
  `GRUB_CMDLINE_LINUX_DEFAULT`, plus `RESUME=/dev/mapper/vgmint-root` in
  `/etc/initramfs-tools/conf.d/resume`; `update-grub` + `update-initramfs -u`.
- **`update-initramfs` warns** "no matching swap device is available ... will
  attempt to resume from /dev/dm-2". **This warning is cosmetic and wrong here.**
  initramfs-tools validates `RESUME` against `/proc/swaps` and a swapfile's
  filesystem device is not in it. Reading the built initramfs confirms
  `RESUME=/dev/mapper/vgmint-root` was baked in correctly, and that
  `scripts/local-premount/resume` takes an explicit swapfile branch when
  `resume_offset` is set: it multiplies the offset by PAGE_SIZE, probes with
  `blkid -p -O <bytes>`, and hands `MAJMIN:offset` to `/sys/power/resume`.
  Pre-flight check of exactly that probe returns `swap`, so the offset is right:

      sudo blkid -p -O $((72689664 * 4096)) /dev/mapper/vgmint-root -s TYPE -o value

- `/etc/polkit-1/localauthority/50-local.d/com.ubuntu.enable-hibernate.pkla`
  overrides the vendor stanzas. Master copy is tracked at
  **`local/haven/conf/com.ubuntu.enable-hibernate.pkla`**; `setup/laptop.setup`
  carries the deploy step, placed after the `common` clone since it installs from
  the repo. Deployment is a manual `install(1)`, deliberately not a symlink into
  the repo: a broken symlink would silently drop the override and take
  hibernation with it, which is precisely the failure mode this whole incident
  was about.

**Warning thresholds.** `/etc/UPower/UPower.conf`: `PercentageLow` 20 → **35**,
`PercentageCritical` 5 → **20**, `PercentageAction` 2 → **12**. On this pack that
is roughly 9 min / 4 min / 2.5 min of real warning rather than 21 seconds. MATE's
`action-critical-battery` was also set from `'suspend'` to `'hibernate'` here, on
the theory that making the two daemons agree would settle the race. **That was
wrong and was reverted on 2026-09-01**: they both still act. See the field test
below.

**`battery-warn-mon`** (`local/haven/bin/battery-warn-mon`, Perl, core-only,
modeled on `bulk-charge-mon`): polls every 20 s and warns on **minutes
remaining**, not percentage, because the percentage gauge collapses at the
bottom of this pack. Persistent critical bubble at <=20 min that refreshes its
countdown in place, transient all-clear on AC. Launched pidfile-guarded from
`termstart`. `battery-warn-mon status` for a one-shot check; log at
`~/local/log/battery-warn-mon.log`.

## Verified end state

```
swapon:            /swapfile  32G  pri=100   (LV still present at pri -2)
CanHibernate:      yes        CanHybridSleep: yes
GetCriticalAction: HybridSleep
/sys/power/resume: 252:1      offset: 72689664
grub.cfg:          resume=/dev/mapper/vgmint-root resume_offset=72689664
```

## Damage from the shutdown: none

It was a clean, ordered poweroff, not a power cut. Filesystems synced, no fsck,
no errors. All watchers came back via `termstart`, GPU cap at 400, `mem_sleep`
deep, LID0 disarmed.

## Two unrelated things found on the way

- **`system-monitor` had been dead since 2026-05-14.** Not missing: **not
  executable**. It is committed to git as mode **100644** while its sibling
  `power-event-monitor` is 100755, so every deploy of `/root/common/sbin/`
  reinstated a non-executable copy and the timer failed 203/EXEC every 60 s for
  3.5 months. Fixed with `chmod +x` on the repo copy plus a redeploy. **`root/sbin/event-correlator`
  has the identical problem and is still unfixed.** The script's own tiered log
  cleanup then pruned its 4,022 stale files (33 MB) down to 172 KB on first run,
  so the earlier read that it "spams logs" was wrong: rotation was always there,
  it just never got to run.
- **`fix-swap` aborted before re-enabling swap.** It is `#!/bin/bash -e` and ran
  `systemctl restart zram-config.service`, but `zram-config` is not installed on
  Haven, so it exited 5 and `swapon -a` never ran, leaving the box swapless until
  the next reboot. (The user knew, and worked around it with a manual `swapon
  -a`.) Now guarded with `systemctl cat ... >/dev/null 2>&1` so it skips the
  RAMdisk step on hosts without it, and logs a before/after line to
  `/var/log/fix-swap.log` so we learn how often the dance is really needed.

## The round-trip test: PASSED (2026-08-31 19:07)

Run from the Mint Menu (deliberately, not `systemctl hibernate`: the menu acts
as the session user, which is the identity the polkit override governs, so it
exercises strictly more of the chain). **Resume was perfect**: same desktop,
same browser tabs, a paused video still paused at the same frame, the terminal
session intact, and NoMachine from Avalir reconnected itself.

The proof that it was a true resume rather than a cold boot is that the boot
record is continuous across it:

```
$ journalctl --list-boots | tail -1
 0  825606df...  Mon 2026-08-31 15:59:50 PDT—Mon 2026-08-31 19:32:28 PDT
$ uptime
 19:32:45 up 3:35
```

One boot ID, uptime unbroken back to 15:59.

### It looks broken while it works: do NOT interrupt it

The test was alarming to watch, and the shape will recur every time, so know it
in advance. Observed: screen went dark (looked like a normal power-off), then
~30 s later the machine **came back on with the pre-hibernate desktop showing
and the keyboard backlight lit, but completely dead to input**: no mouse
cursor, no keyboard, no `Ctrl-Alt-F<n>` console, no battery-icon update on AC.
75 seconds after that it went dark a second time, for real.

Nothing was wrong. That is the normal sequence for a large image:

```
19:07:50  hibernation entry
          Allocated 25736828 kbytes in 19.72 seconds   <- ~20 s of "nothing happening"
          printk: Suspending console(s)
          clevo_keyboard: Set keyboard enabled to: 0   <- screen dark; looks powered off
          ACPI: PM: Preparing to enter system sleep state S4
          Disabling non-boot CPUs ...
          PM: hibernation: Creating image:             <- snapshot taken
          PM: hibernation: Need to copy 6408835 pages  <- 24.4 GiB
          ACPI: PM: Restoring platform NVS memory      <- devices deliberately brought BACK UP
          ACPI: EC: EC started                            so the disk can be written
          Enabling non-boot CPUs ...                   <- screen relights, backlight on
          [ writes 24.4 GiB to /swapfile, ~75 s ]      <- the "phantom mode" window
          [ powers off for real ]
```

The relit screen is just the framebuffer, unchanged since the snapshot; input
is dead because userspace is still frozen (`Restarting tasks` does not happen
until resume). **The practical consequence for travel: the machine is still on
and still writing well after the screen first goes dark.** The safe signal that
it is genuinely off is the *second* darkening, not the first.

### Follow-up applied: `image_size` capped at 8 GiB

That 24.4 GiB image was mostly **page cache** from the same session's disk churn
(a 32 GiB `dd`, a 60 GB delete; `free` showed 52 GiB of buff/cache), all of it
discarded on resume anyway. `Active(anon)` at the time was ~4.6 GiB. The stock
`/sys/power/image_size` is 2/5 of RAM (24.93 GiB here), so the kernel had no
reason to drop any of it.

`local/haven/bin/termstart` now sets `/sys/power/image_size` to **8 GiB**
(8589934592), idempotently, next to the RAPL cap. Expected effect: image ~6 – 8
GiB and hibernate ~30 s rather than ~115 s. **Measured next day: ~62 s, not ~30.**
See the field test below for why the estimate was optimistic.

**This is a shrink target, not a limit.** If unfreeable memory exceeds it the
kernel writes a bigger image and takes longer; it does not fail and does not
lose data. So it cannot make a heavy-memory hibernate worse than it is today,
and it slightly *reduces* the swap-capacity risk below, since a smaller image is
likelier to fit. (That behavior is from the kernel's
`hibernate_preallocate_memory()`; kernel docs are not installed on Haven, so it
was not verified locally. The local evidence is consistent: the run above
targeted `image_size` and landed just under it.)

## Field test, 2026-09-01: the automatic path fired, and it double-slept

```
17:13:08  AC unplugged
18:21:09  battery-warn-mon: WARN on  pct=21%  mins=19.7  draw=14.5W
18:29:39  12%  = PercentageAction
18:29:59  systemd-sleep: Entering sleep state 'hybrid-sleep'   <- NOT PowerOff
          PM: hibernation: Allocated 8181952 kbytes in 48.44 seconds (168.90 MB/s)
          PM: hibernation: Need to copy 1972237 pages          <- 7.5 GiB
          PM: hibernation: Wrote 7364980 kbytes in 11.84 seconds (622.04 MB/s)
          ACPI: PM: Preparing to enter system sleep state S3   <- the "hybrid" half
18:31:19  systemd-logind: Power key pressed
          ACPI: PM: Waking up from system sleep state S3       <- resumed from RAM
18:31:21  systemd-sleep: Entering sleep state 'hibernate'      <- SECOND sleep, S4
18:32:54  back up, this time a real resume from the disk image (LUKS prompt)
```

**`battery-warn-mon` validated in the field.** It predicted 19.7 minutes at
18:21:09; the pack reached the 12% action threshold 8.5 minutes later and would
have hit zero at about 21 minutes, so the estimate was off by ~1.3 minutes.

**`image_size` measured, and the Aug 31 estimate of ~30 s was wrong:**

| | Aug 31 (24.9 GiB cap) | Sep 1 (8 GiB cap) |
|---|---|---|
| preallocation | 19.72 s | **48.44 s** |
| image | 24.4 GiB | 7.5 GiB |
| write | ~75 s (observed) | **11.84 s** (kernel-measured) |
| total | ~115 s | **~62 s** |

The write collapsed as predicted; what was missed is that **preallocation nearly
tripled**, because the kernel now has to genuinely reclaim memory rather than
just claim free pages (throughput fell 1305 to 169 MB/s). Corroborating detail:
the *second* sleep that night preallocated the same ~8 GiB in only 7.10 s, since
memory was already shrunk, which confirms the 48 s is one-time reclaim cost and
not a per-hibernate tax.

### The double sleep, and the fix

Two sleeps fired, with two different verbs: `hybrid-sleep` then plain
`hibernate`. That is the **UPower/mate-power-manager race**: both act at
UPower's ACTION warning level and they do not coordinate. UPower (holding
`CriticalPowerAction=HybridSleep`) went first; MATE's own action timer survived
the first sleep and completed on resume, taking the machine down again **two
seconds** after the power button woke it, for a further 93 seconds.

**This was a self-inflicted regression.** On Aug 31 the race was noticed and
"fixed" by setting MATE's `action-critical-battery` from `suspend` to
`hibernate` so the two would *agree*. Agreeing on the verb does nothing: they
still both act. **Set it to `nothing` and let UPower own the action alone**,
which is now done, in `local/haven/dconf-load-custom-overrides`.

The cost of the bug was exactly the benefit hybrid-sleep exists to provide: the
S3 wake needed **no LUKS passphrase**, and the second sleep threw that away and
forced a real resume-from-hibernation with a passphrase prompt.

(Confidence: strong but circumstantial. logind does not log which client
requested a sleep, so the attribution rests on the verb split matching the two
daemons' configured actions exactly, with nothing else on the box set to
`hibernate`.)

### Where the settings live now

`/etc/UPower/UPower.conf`'s thresholds (35/20/12) are recorded in
`setup/laptop.setup` as an in-place `sed`, **not** as a tracked file: it is a
dpkg conffile with no conf.d drop-in. So an upgrade may prompt to replace the
file; `setup/laptop.setup` is then the record of what to put back, and
`GetCriticalAction` is the check that says whether it matters.

## Still to do

- **Revisit the 32 GiB sizing.** systemd only hibernates when `Active(anon)` fits
  in free swap. At 40 minutes' uptime that was ~5.1 GiB; the long-uptime
  high-water mark is unmeasured, which is why `system-monitor` now appends
  `/var/log/memory-trend.tsv` every 15 minutes. Resizing a swapfile is cheap
  (swapoff, resize, `mkswap`, recompute `resume_offset`, update grub, swapon),
  so this is a data-driven revisit, not a decision that had to be right today.

  **Judge by FREE swap, not total.** Capping `image_size` makes the kernel
  reclaim by evicting anon pages, so a hibernate now leaves residual swap in
  use: 3.7 GiB after the 2026-09-01 cycle. Those pages are dormant, not
  pressure (PSI memory `some` and `full` both 0.00 across avg10/60/300, 56 GiB
  available), but they do consume swap the *next* image has to fit around.
  Headroom is currently enormous (29.3 GiB free against a 7.5 GiB image).
