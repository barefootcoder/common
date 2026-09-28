# Home Network Project

This project contains documentation and management information for the home network infrastructure.

## Project Overview

This is a mixed-platform home network with Linux systems, NAS storage, and smart home devices. The network is currently undergoing upgrades, particularly the replacement of a Synology NAS with a more powerful QNAP system.

## CRITICAL: System Environment Notes

### FIRST: confirm which host you are on before doing any host work
**The single most common agent mistake in this project is doing work on the
wrong machine -- or, worse, `ssh`-ing into the very box you are already running
on.** These machines share `~/common` (and much else) over Syncthing, so the
filesystem looks identical everywhere and it is genuinely easy to lose track of
where you are. This has actually happened: an agent ran `ssh haven bash -s`
repeatedly *while already on Haven*, looping back into itself over SSH and
fighting the tcsh quoting trap (below) the whole time, for commands it could
have just run directly.

Before any host-specific action (reading `/sys`, restarting a watcher, checking
`journalctl`, editing host-local files under `~/local`, inspecting the live
process table):

1. **Run `aidoc/check-environment`.** It reports which box you are on, whether
   your cwd and `~/common` are symlinks (and to where), and whether the git base
   is sound. (Bare `hostname` is enough if you only need the machine name.)
2. **If you are ALREADY on the target host, run the command directly** -- do not
   `ssh haven ...` from Haven. It loops back into yourself over SSH, wastes a
   round trip, and needlessly drags a perfectly good command through the tcsh
   login-shell quoting trap.
3. **Only reach for `ssh <host>` when that proves you are on a different box**
   (e.g. driving Haven from Avalir, or vice versa).

Tell-tale host-local paths that do NOT sync, so they differ per machine and
help confirm where you are: `~/local/`, `~/local/log/`, `/var/install/`, `/sys`,
and the live process table.

### Multiple agents edit these docs at once: re-read before you write
The `TODO.md` and `README.md` for this project are the files most likely to be
touched by another agent concurrently -- multiple sessions across Haven, Avalir,
etc. all maintain them, and Syncthing merges the tree underneath you. Two
consequences:

1. **Re-read right before editing.** A `TODO.md`/`README.md` you read at the
   start of the session may have changed by the time you go to write. If an
   Edit is rejected as stale, re-read and redo it -- do not try to force it
   through. (This very session saw exactly that: the `TODO.md` had grown two
   new items from another session mid-task.)
2. **At commit time, stage only your own changes**, by explicit path -- never
   `git add -A` / `git commit -a`. The working tree may hold another agent's
   in-flight edits to these same docs, and committing them as yours is the
   classic mistake here. `/x-commit` guards against this, but the scope is
   your responsibility.

### Uptime — Haven and Avalir do NOT reboot
**Common agent mistake:** assuming these machines reboot or shut down on any
normal cadence. They don't. Haven and Avalir effectively **never** shut down or
reboot except under extreme circumstances — Avalir's uptime is routinely measured
in *months* (165+ days is normal), and Haven only ever restarts when it *crashes*
(the recurring hardware instability), never a deliberate reboot. Do **not** assume
a reboot will clear state, restart a detached process, or reload config — a process
you start will keep running for months. If something must survive the *rare* crash,
treat that as the exceptional case (wire it into `termstart`), not the norm.
**The one recurring exception is a power outage long enough to flatten the UPS**,
which forces a clean shutdown and takes every detached process with it: that is
what ended Avalir's 254-day uptime on 2026-08-16 and silently killed the
`~/oneoff/trackball-mon` watcher (see the power section below). So "wire it into
`termstart`" applies to anything you want to survive an outage too, not just a
Haven crash.

### Power: solar batteries, the UPS, and the switchover blip
The house runs behind **solar batteries**, and the grid-to-solar switchover
takes a few seconds during which utility power is genuinely absent. In the NUT
log that appears as a **short `on battery` / `on line power` pair about ten
seconds apart**, e.g. `2026-08-16 19:01:28` then `19:01:38`. **That is expected
and is not a fault: do not chase it.** A real outage looks different, staying on
battery until the UPS gives out.

**There are TWO UPSes in the house, and they must be distinguished by name.**
They sit on **separate breakers**, so one can lose utility power while the other
does not: never treat one as evidence about the other's circuit.

| | **Avalir UPS** | **Internet UPS** |
|---|---|---|
| Covers | Avalir, its monitor, hub | NAS (Nakama), router (Eero), fiber modem |
| Model | APC Back-UPS ES **650G1** | APC Back-UPS ES **850G2** |
| Manufactured | 2024/08/20 | **2022/04/06** |
| Purchased | 2025-05-21 (by the company) | 2022-08-02 (Amazon) |
| Serial | `0B2434L09652` | `4B2214P10508` |
| Rated | | 850 VA / **450 W** |
| Monitored from | Avalir, `upsc apc` | Nakama, `upsc qnapups` |

Avalir's wired switch is on **neither** UPS: it rode out the 2026-08-16 blip.

These 850G2-class units ship with a **captive USB-A data cable** on the back
(not a Type-B socket, and not the unit's 2.4 A USB-C *charging* port on top).
Plugging that into Nakama was the whole intervention, on 2026-09-15: QTS
auto-detected it and started `usbhid-ups` and `upsd` with no configuration.

**Both UPSes read from Avalir:**

```
upsc apc                # Avalir UPS   (local NUT)
upsc qnapups@nakama     # Internet UPS (via Nakama's upsd)
```

QTS ships `/etc/config/ups/upsd.conf` with `ACCEPT localhost` / `REJECT all`, so
remote polls are refused ("Server disconnected") until opened up. Do that in the
QTS GUI (Control Panel -> External Device -> UPS): "Enable network UPS master",
then add the client IP and tick it. Not by editing the config files, which QTS
rewrites. Avalir (`<avalir-lan-ip>`) was added 2026-09-15, along with
**auto-protection after AC fails for 5 minutes**, so an outage shuts Nakama down
gracefully instead of letting it take another hard cut.

**Security note, carried into the sweep item in [TODO.md](TODO.md):**
`/etc/config/ups/upsd.users` holds QNAP's stock default login (see `private/network-details.md`) with
`instcmds = ALL` (which includes shutdown), now LAN-reachable. Nothing uses it,
since a read-only `upsc` poll needs no credentials at all, only the ACL accept.
A state-changing `upscmd`, by contrast, *does* need those credentials:
`upscmd -u <nut-user> -p <nut-pass> qnapups@nakama <command>`.

**The Internet UPS's battery failed on 2026-09-19, and its beeper is now
`disabled`.** That setting lives in the unit's NVRAM and survives a power cycle,
so `ups.beeper.status: disabled` is the expected steady state until someone
deliberately re-enables it. Two things follow that will otherwise mislead:

- **A silent unit is not a healthy unit here.** Judge by `ups.status` and
  `ups.alarm`, never by the noise.
- **The beeper setting does not govern a latched hardware fault siren.** On
  2026-09-19 the unit sounded continuously with the beeper verifiably
  `disabled`, and only cutting its power stopped it. `beeper.mute` is worse than
  useless on this model: it returns `OK` and does nothing at all.

Its replacement battery is an **APC RBC17** (12V 9Ah sealed lead-acid, F2
terminals, user-replaceable). Full incident account:
[summary:internet-ups-battery-failure.md](summary:internet-ups-battery-failure.md).

Avalir sits behind an **APC Back-UPS ES 650G1** (manufactured 2024/08/20),
monitored by **NUT** (`nut-server` + `nut-monitor`; `upsc apc` for live state).
Measured 2026-08-16: from a full battery it carried the load **42 minutes**
(`21:08:38` on battery, `21:50:58` "battery is low"), at which point `upsmon`
ran its automatic power-fail shutdown and the box was down by 21:51. Note that
42 minutes is to the *low-battery trigger*, which deliberately leaves a reserve
(`battery.charge.low` 10%, `battery.runtime.low` 120s) so the shutdown can
finish. Recharge from empty is slow: 5% to 8% over the first 47 minutes back.

**`~/bin/ups-status` is a GUI script**: it pipes `upsc apc` into `zenity`, so it
blocks forever when run headless and leaves a dialog on the user's desktop. From
an agent shell read `upsc apc` directly.

**Avalir's wired segment can die while the mesh stays up, and the failure is
deceptive.** On 2026-08-16 the wired path went dead at ~21:08 while `eno1` held
carrier the whole time (the only `r8169 eno1: Link is Down` in that boot is at
21:51:07, during shutdown), so nothing tore the link down and everything looked
healthy at L1. What the logs actually show: all traffic from other wired hosts
stopped at 21:08:10, and `dhclient` then issued unanswered `DHCPREQUEST for
<avalir-lan-ip> ... to 192.168.4.1` from 21:23 onward.
**The Eero mesh itself was NOT down** (an early guess that the user correctly
rejected: Haven, the TV streamers and the kids' devices all kept working, and at
21:34 Avalir associated fine to Eero BSSID `d4:05:de:4e:b4:86`). So the dead
element is somewhere in Avalir's *wired* path, between its NIC and the mesh, on
a circuit that lost power while the AP serving WiFi did not. **Exactly which box
that is has NOT been determined**: it needs the physical topology (what Avalir
plugs into, and which power source each hop is on), which is not recorded
anywhere in this project. **Worth mapping and writing down here**, since this
will recur every long outage.

**The old failover trap (fixed 2026-08-17, kept for the reasoning).** `eno1` used
to be legacy ifupdown (`/etc/network/interfaces.d/eno1`), which NM marks
`unmanaged` because `NetworkManager.conf` sets `[ifupdown] managed=false`. Its
dhclient default route installed at **metric 0** against **600** for the
NM-managed WiFi, and lower metric wins, so connecting WiFi did **not** move
traffic: packets kept leaving via `eno1` toward a gateway that could not be
ARPed, and `ping` reported `From avalir (<avalir-lan-ip>) Destination Host
Unreachable`, which is eno1's own address and a locally generated error. DNS
still resolved throughout (resolved queries went out the WiFi side), so
**"DNS resolves but nothing connects" is the signature** of this failure.
NM could not fail it over, because it managed only the WiFi side.

**Now `eno1` is NM-managed** (profile `Wired connection 1`, autoconnect, DHCP,
route metric 100 vs WiFi's 600, so wired is still preferred). The ifupdown stanza
was removed, with backups at `/var/tmp/eno1.ifupdown.bak-20260817` and
`.removed-20260817`. Three consequences worth knowing:
- **Failover is now automatic.** NM applies a **+20000 route-metric penalty** to a
  device that fails its connectivity check, so a wired link that keeps carrier but
  loses its gateway gets demoted below WiFi on its own. This was observed live
  during the migration (eno1 briefly at metric 20100, then back to 100 once the
  check passed). `sudo nmcli device disconnect eno1` also works now, where it
  previously failed on an unmanaged device.
- **`ipv4.dhcp-client-id` is load-bearing: do NOT change or clear it.** Avalir's
  **<avalir-lan-ip>** comes from an **Eero DHCP reservation**, and that reservation is
  keyed to the **RFC 4361** client identifier dhclient had always been sending, not
  to the MAC. NM defaults to its own machine-id-based identifier, so the migration
  silently moved Avalir off .44 until the original was set verbatim:
  `ff:41:30:02:b7:00:01:00:01:2f:92:de:23:1c:83:41:30:02:b7` (IAID `41:30:02:b7`
  plus a DUID-LLT). Neither `mac` nor `none` matches the reservation. If the
  address ever wanders again, that property is the first thing to check, and the
  authoritative copy of what the old client sent is in
  `/var/lib/dhcp/dhclient.eno1.leases` (`option dhcp-client-identifier`). Losing
  .44 is not cosmetic: **Haven and Zadash hardcode it in `/etc/hosts`**, and
  `private/network-details.md` records it.
- **The ifupdown stanza asked for `mtu 9000` but it never took effect**: the live
  link has always been 1500, and **Nakama's `eth0` is 1500 too**, so jumbo frames
  could not have worked end to end anyway. The NM profile is set to `mtu auto` to
  preserve reality. Do not "restore" 9000 without changing all three sides (Avalir,
  switch, NAS) and verifying with a DF-bit ping.

### Haven's battery, and the hibernate setup that is load-bearing
**The machine itself: Haven is a Juno Computers `Gemini v5`.** Run **`juno-info`**
(from the `juno-info` package) to get this straight from the machine: it prints
the Juno model name, BIOS/EC versions and the CPU/RAM/GPU summary. As of
2026-09-21 it reports Gemini v5, i7-1360P (12 cores), Raptor Lake-P Iris Xe
`8086:A7A0`, 62GB DDR5-4800, BIOS `1.07.04TPCS3`, EC `7.1`, OS installed
2023-06-23.

Underneath, it is a **CLEVO** ODM chassis: DMI reports `product_name`
`NS5x_NS7xAU`, `board_name` `NSxxAU`, `sys_vendor` `PCSpecialist` (the DMI vendor
string is NOT Juno, which is confusing but expected on a rebadge). **Search with
whichever name fits the target:** "Juno Gemini v5" for vendor docs and owner
reports, "Clevo NS50AU/NS70AU" for parts, and note the **System76 Darter Pro
`darp8` is the same chassis**, which makes System76's service docs the best
teardown reference available for this machine.

**The pack:** part **`L140BAT-4`**, 7.7V, 73Wh, 9350mAh, 4-cell Li-polymer (cell
`2ICP5/50/112-2`). Clevo SKUs for this chassis are `6-87-NS50S-72B00-E` and
`6-87-NS70S-72B00`; the identical pack is also stamped `6-87-L140S-72B01`, which
is what **System76's Darter Pro `darp8` service doc lists for this same chassis**
(an authoritative match, not a guess from a compatibility list). **Anything listed
at 15.2V or ~53Wh is the WRONG pack**, so match on "7.7V + 73Wh + `L140BAT-4`"
rather than on a seller's compatibility list: aftermarket listings advertise
L140/System76 fit and omit the NS-series entirely even though it is the same
battery.

**Self-replacement is a bottom-panel job, feasible but with one hazardous step.**
Phillips screwdriver plus a plastic spudger and a credit card; **15 – 16 screws in
three different lengths** (12 thin perimeter, 2 thick keyboard, 2 thick
inner-hinge) which must be sorted by position, since a thick screw in a thin hole
cracks the case. The panel needs **prying**, starting at the rear hinges. The
keyboard and palmrest do **not** have to come out, and the only thing to
disconnect is the battery's white plug (not a ZIF ribbon). Reported time ~30 min.
**The dangerous part is that the pack is held by three double-sided tape strips,
not screws**: levering a lithium-polymer pouch off adhesive risks puncturing it,
so use the credit card and never metal, and note a pack at 31% health may already
be slightly swollen. System76 rates the job difficulty "High" essentially for that
one step. Reference: System76 `darp8` Parts &amp; Repairs, plus the iFixit Darter Pro
battery guide.

**Domestic/untariffed sourcing: there isn't any** (checked 2026-09-21). Genuine
and aftermarket packs alike are China-made; every "USA" laptop-battery vendor
found is a seller or assembler, and only manufacturing origin affects tariffs.
System76 is the same (US seller, China-made cells, no online parts page, so
contact them directly).

**THIS PARAGRAPH IS THE SINGLE SOURCE OF TRUTH FOR BATTERY HEALTH. Never quote a
health figure from a dated crash summary**, which is a mistake an agent has
already made here: those read `then-40%-health` because 40.5% was correct when
written (May – June 2026), and citing 40% today is wrong. Better still, measure:
`upower -i $(upower -e | grep BAT) | grep -E 'capacity|percentage|state'`.

Haven's pack is at **31.2% health** (2997/9600 mAh, 2026-08-31; it was 40.5% in
May; **re-measured 31.2% on 2026-09-21, so it has been flat for three weeks**).
~23 Wh effective against a 26 – 28 W draw is **~50 minutes** from full, and
the gauge over-reports badly below ~25%. Replacement is deliberately deferred, so
the software has to carry it. Note `cycle_count` reads 0 and the pack identifies
only generically ("Notebook"/"BAT"), because the EC exposes no real pack
telemetry: every health figure here is energy-full-vs-design, not a vendor gauge.

Since 2026-08-31 Haven **hibernates** (hybrid-sleep) on critical battery instead
of powering off. Four pieces, and **all four must hold** or it silently degrades
back to `PowerOff` with no error anywhere:

1. `/swapfile`, 32 GiB, in fstab at `pri=100`. **If it is ever recreated, moved,
   or resized, `resume_offset` changes** and must be recomputed from
   `filefrag -v /swapfile` and rewritten into `/etc/default/grub`.
2. `resume=/dev/mapper/vgmint-root resume_offset=72689664` on the kernel cmdline.
3. `/etc/polkit-1/localauthority/50-local.d/com.ubuntu.enable-hibernate.pkla`,
   overriding the vendor rule that disables hibernate. **Tracked in the repo** at
   `local/haven/conf/com.ubuntu.enable-hibernate.pkla`; deployment is a manual
   `install` (there is no automated /etc deploy in this repo), and the laptop
   flow in `setup/laptop.setup` carries the step.

   The vendor rule ships in **`policykit-desktop-privileges`** (0.21), which is
   installed on **all** these machines: Haven, Avalir and Zadash are all Mint
   21.1/20, so this is a Mint default, not something peculiar to Haven. Haven is
   simply the only one where the package's file still **exists**: on Avalir and
   Zadash it has been deleted from its package-owned path. **Prefer the
   50-local.d override to deleting the vendor file**: deleting works until the
   next package update or reinstall silently restores it.

   **Trap: `lsb_release -ds` lies on Mint.** On Haven it prints `Ubuntu 22.04`
   (the Description field carries the upstream release) while on Avalir the same
   command prints `Linux Mint 21.1`. Read `/etc/lsb-release`
   (`DISTRIB_DESCRIPTION`) instead; using `lsb_release` to tell these hosts apart
   produced a wrong conclusion once already.
4. `CriticalPowerAction=HybridSleep` in `/etc/UPower/UPower.conf`.

**The one-command health check** (do this after any kernel, grub, initramfs, or
swap change):

```bash
gdbus call --system --dest org.freedesktop.UPower --object-path /org/freedesktop/UPower \
    --method org.freedesktop.UPower.GetCriticalAction     # must say HybridSleep, NOT PowerOff
```

`PowerOff` there means one of the four broke. **UPower never logs this fallback**,
which is exactly how it went unnoticed from the May 18 travel incident until
August. `update-initramfs` also emits a "no matching swap device is available"
warning on every rebuild: that one is cosmetic and expected, see the summary doc.

UPower's warning thresholds are **35/20/12** percent (low/critical/action), raised
from the stock 20/5/2 because the stock values gave 21 seconds of notice on this
pack. `local/haven/bin/battery-warn-mon` polls every 20 s on top of that.

**Hibernating looks exactly like a hang: do not interrupt it.** Verified by a
full round trip 2026-08-31. The screen goes dark (looks like a normal
power-off), then the machine comes **back on** showing the pre-hibernate desktop
with the keyboard backlight lit and **completely dead to input**: no cursor, no
keyboard, no `Ctrl-Alt-F<n>`, no battery-icon update. That is correct behavior,
not a fault: after taking the snapshot the kernel deliberately brings the
hardware back up so it can write the image to disk, and userspace stays frozen
throughout. **The machine is genuinely off only after the SECOND darkening**,
which matters if you are about to put it in a bag. `termstart` caps
`/sys/power/image_size` at 8 GiB, which cuts that window from ~115 s to a
**measured ~62 s** (2026-09-01, and ~65 s again on 2026-09-09: the number is
reproducible); it is a shrink target, not a limit, so a
heavy-memory hibernate still works, just slower. Full annotated kernel trace in
the summary doc.

**Trap: journal wall-clock timestamps lie across a suspend/resume boundary.**
journald is a userspace process, so `freeze_processes()` freezes it a second into
the hibernate sequence; every kernel message after that (`Marking nosave pages`
through `hibernation exit`) sits unread in the ring buffer until the machine
wakes, and journald then stamps the whole backlog with the **post-resume** wall
clock. A hibernate that ran ~65 s at 17:53 and then slept until 20:55 therefore
renders as if the image write happened at 20:55, with a three-hour hole before
it: that looks exactly like a hibernate stalled mid-freeze, and is not one.
**Confirm with `journalctl -o short-monotonic`**, whose numbers are real, since
the monotonic clock pauses across S3. The `--list-boots` boot ID is the
complementary check: unchanged means it resumed rather than rebooted, which is
also what proves no LUKS passphrase was needed.

**Only UPower may act on critical battery.** `org.mate.power-manager`'s
`action-critical-battery` is set to **`nothing`**, in
`local/haven/dconf-load-custom-overrides`. UPower and mate-power-manager both
act at UPower's ACTION warning level and do not coordinate, so any non-`nothing`
value here makes the machine sleep **twice**, throwing away the passphrase-free
resume-from-RAM that hybrid-sleep exists to give you. Setting MATE to *match*
UPower's action does not help.

### Trap: an agent can cut its own network with a Tailscale exit node

**`sudo tailscale set --exit-node=<node>` sends ALL of that box's egress through
the named node. If the node does not actually forward traffic, the box instantly
loses every external connection: including, when the box is running Claude Code,
the agent's own connection to the Anthropic API.** The agent is then stuck
retrying (`Connection refused, a firewall or proxy may be blocking it
(ConnectionRefused)`) and **cannot undo its own change**, because undoing it
needs the connection it just severed. This happened on Haven 2026-09-02 22:58.

Recovery, from any other machine on the LAN or tailnet:

```bash
ssh haven bash -s <<'EOF'
sudo tailscale set --exit-node=
EOF
```

Connectivity returns immediately: no NetworkManager restart, no reboot. (The
stuck session restarted NM three times on its own; none of it helped, because NM
was never the problem.)

Two things worth carrying forward:

- **quin advertises an exit node that does not work.** It shows up in
  `tailscale exit-node list` and the tunnel to it is healthy (`tailscale ping
  quin-1757731644` gives 0% loss at ~72ms, direct), but TCP through it never
  completes, and `journalctl -u tailscaled` fills with `open-conn-track: timeout
  opening (TCP ... => <dest>:443) to node [pFFUb]`. Most likely `ip_forward` or
  the NAT masquerade rule is off on quin; unconfirmed, because Tailscale SSH to
  quin (login user `ubuntu`) needs an interactive browser approval. **Do not
  select quin as an exit node until that is fixed and verified.**
- **A healthy tunnel to a node proves nothing about whether the node forwards.**
  Verify with one real fetch through the exit node before treating it as usable,
  and know how you would unset it from another box first.

Diagnosing this from outside also has a wrinkle worth knowing: an exit node does
**not** appear as a `default` route in `ip route show`. Tailscale installs it as
policy routing, so look at `ip rule show` (priority 5270) and `ip route show
table 52`, or just read `sudo tailscale debug prefs | grep -i exitnode`.

### Password-less sudo on Avalir and Haven
Both Avalir and Haven are set up for **password-less `sudo`** for the primary
user: `sudo` runs privileged commands without ever prompting for a password.
An agent can therefore run `sudo` freely (e.g. `sudo tlp start`, `sudo tee`
into `/etc/...`, editing root-owned config, `sudo journalctl`) without needing
a password and without the call silently hanging on a hidden prompt -- this
holds both on the box directly and when driving it over `ssh` (verified on
Haven via `sudo -n true`). This is specific to Avalir and Haven; do NOT assume
it on quin or other hosts.

### Encrypted root disks (LUKS) on Avalir and Haven
Both boxes run with their **root/system disk LUKS-encrypted** behind a fairly
long passphrase. `/etc/crypttab`'s key field is `none` -- no keyfile, no TPM
auto-unlock -- so the passphrase is typed at boot. Implications:
- `fdisk -l` / `lsblk` show a `crypto_LUKS` partition feeding a `dm-crypt`
  mapper into LVM (`vgmint-root` = `/`), NOT a plain filesystem on the raw
  partition. That is expected, not a misconfiguration. Per-host layout:
  - **Avalir**: single NVMe; `nvme0n1p3` (crypto_LUKS) -> `nvme0n1p3_crypt`
    -> `vgmint-root` (`/`). `/export` lives *inside* the encrypted root, so on
    Avalir effectively everything is encrypted at rest.
  - **Haven**: `nvme0n1p3` (crypto_LUKS) -> `nvme1n1p3_crypt` (the mapper name
    reflects the NVMe enumeration flip noted in the fstab-UUID summary) ->
    `vgmint-root` (`/`). But Haven's big **`/export` data partition
    (`nvme1n1p1`, ~950G) is plain ext4, NOT encrypted** -- the Syncthing-shared
    tree at rest is in the clear on Haven.
- Because the key is a boot-time passphrase (no auto-unlock), a **cold boot
  stops at a LUKS prompt that must be answered at the console.** Combined with
  "Haven and Avalir do NOT reboot" above, the disks are effectively
  always-unlocked in steady state -- but a Haven crash-reboot does NOT come
  back unattended: someone has to type the passphrase first.
- For security reasoning: data at rest on the encrypted volumes is protected,
  so weight live/online compromise over physical-disk theft -- with the caveat
  that Haven's `/export` is the exception (unencrypted at rest).

### Deliberately disabled -- so don't assume "broken" means broken
Hardware/services intentionally turned off on a given box, recorded here so a
future "why doesn't X work?" doesn't trigger a wild goose chase -- the answer
may simply be "we turned it off on purpose, here's how to undo it":

- _(Nothing currently disabled here.)_ **Bluetooth on Avalir was soft-blocked
  2026-06-11 -> 2026-06-17** as a 2.4GHz-interference elimination during the
  trackball-lag investigation, then **re-enabled 2026-06-17 once exonerated** (the
  trackball lag recurred with BT still blocked, so BT was cleared as a suspect).
  Kept here as a breadcrumb so a future agent knows the section is live but empty,
  not deleted. Background: `summary:avalir-trackball-lag.md`.

### Shell Environment (and the cross-host `ssh` quoting trap)
- **The interactive/login shell on every Linux box here (Haven, Avalir, Zadash,
  Caemlyn, quin) is `tcsh`, NOT bash.** A bare `ssh <host> '<command>'` runs
  `<command>` under the remote tcsh, which chokes on bash syntax (`$(...)`,
  `VAR=val`, `2>&1`, `for`/`if`, heredocs).
- **Why inline-quoted remote commands keep blowing up (the lesson that refuses
  to stick):** when you write `ssh haven bash -lc '...'`, YOUR local shell strips
  those quotes before `ssh` even runs, so `ssh` forwards the bare words, and the
  REMOTE tcsh then re-parses them -- splitting on `;`, spaces, and so on. The
  command gets chewed by two shells in a row, and piling on more quotes is just
  whack-a-mole. (Note: `bash -lc 'long; multi; statement'` falls into exactly
  this hole, despite naming bash, because the quotes never survive to bash.)
- **The form that is immune to all of it -- make it your DEFAULT for anything
  with a pipe, semicolon, redirect, loop, or more than a word or two of
  argument: a `bash -s` heredoc on stdin:**
  ```bash
  ssh haven bash -s <<'EOF'
  for f in gt_max_freq_mhz gt_cur_freq_mhz; do
      cat /sys/class/drm/card1/$f
  done
  EOF
  ```
  The single-quoted `<<'EOF'` stops your LOCAL shell from touching the body, and
  `bash -s` feeds that body to bash (not tcsh) verbatim on the REMOTE side. No
  quoting horrors; multi-line comes for free.
- A single trivial command inline is fine (`ssh haven uptime`), but the instant
  you need real shell syntax, go straight to the heredoc -- do not try to escape
  your way through tcsh.
- **And per the section above: check `hostname` first. If you are already on the
  target box, skip `ssh` entirely and just run the command.**
- **Set `SHELL=/bin/tcsh` when you drive tcsh from a Bash tool call, or you will
  silently break the user's shell startup.** Your Bash has `SHELL=/bin/bash`.
  `vc shell-complete` chooses its output syntax from `$ENV{SHELL}`, and
  `~/.vctoolsrc` regenerates `~/.tcshrc.complete.vc` whenever `$?tcsh_reset` is
  set, which **`resrc` always does**. So one `resrc` run from an agent shell
  overwrites that file with *bash* completion code; every tcsh startup afterward
  dies at `source $complete_file` with `Badly placed ()'s.`, which aborts
  `.tcshrc` partway, so `~/.tcshrc.local` never gets sourced and `$CEROOT` plus
  every CE alias silently vanish. Repair:
  `env SHELL=/bin/tcsh ~/proj/VCtools/bin/vc shell-complete > ~/.tcshrc.complete.vc`.
  Related: `tcsh -i -c` is NOT interactive enough to test rc changes (`$?prompt`
  is false, so `bail_early` becomes `unknown` and `.tcshrc` jumps to `END` before
  sourcing `~/.tcshrc.local`) -- use a pty, `script -qc 'tcsh -i' /dev/null`. And
  note `$CEROOT`/`$CE_REMOTE_USERNAME` are *inherited* into your Bash from the
  user's session, so seeing them set is NOT evidence that `tcshrc.local` ran;
  probe with an alias instead, since aliases are not inherited. Full detail:
  `summary:dataprinter-rc-version-split.md`.

### Linux Mint Filesystem Structure  
- **UsrMerge implementation**: On Haven and Avalir (Linux Mint 21.1), these are symlinks:
  - `/bin` → `/usr/bin`
  - `/sbin` → `/usr/sbin`
  - `/lib*` → `/usr/lib*`
- **Important**: `/bin/foo` and `/usr/bin/foo` are the SAME file - don't compare them
- **Package queries**: Use `/usr/bin/*` paths (e.g., `dpkg -S /usr/bin/python3`)

### Symlink-heavy environment (and the Edit-tool gotcha)
Managing these machines means constantly touching symlinked paths.  The ones
that matter for this project's work:
- **The repo itself**: host-dependent.  On Haven/Avalir, `~/common` is a symlink
  to `/export/proj/common` (same tree, two names); on quin it is a real directory
  Syncthing writes to directly.  Don't hardcode it -- `aidoc/check-environment`
  reports the truth for whichever host you are on.
- **Host-local scripts**: `~/local/bin` is a symlink into
  `~/common/local/<host>/bin`, so editing e.g. `~/local/bin/termstart` or
  `~/local/bin/viv-mon` *is* editing the synced repo copy -- the edit deploys
  itself across machines (that is the point).
- **Claude config**: the `~/.claude/*` entries (`CLAUDE.md`, `settings.json`,
  `keybindings.json`, `skills/`, ...) are symlinks into
  `~/common/conf/ai/claude/`; edit the repo copy.  Detail and the new-artifact
  rule live in the `/x-claude-setup` skill.
- **System (UsrMerge)**: `/bin`, `/sbin`, `/lib*` (see the subsection above).

**The Edit/Write tool refuses to write through a symlinked *file*** (e.g.
`~/.claude/CLAUDE.md`), erroring with `Refusing to write through symlink: ...`.
When that happens, run `readlink -f <path>` and edit the resolved real target
-- which is the git-tracked repo copy you wanted anyway.  A symlinked *parent
directory* (like `~/common/...` or `~/local/...`) is fine; only a symlinked
target file trips the guard.

### Crontab management via makeln
**Never edit a user's crontab directly with `crontab -e` / `crontab -`** on
any home-network machine (Haven, Avalir, Caemlyn, Zadash, Graymoor) — the
crontab is regenerated from source on every interactive tcsh startup:

- `~/common/makeln` runs from `rc/tcshrc` on every interactive tcsh.
- It concatenates `~/common/conf/crontab/default.cron` (header / env vars)
  with `~/common/conf/crontab/<hostname>.cron` (per-machine lines) into a
  tmp file.
- If that differs from the live crontab, `crontab <tmpfile>` overwrites it.

So any change made directly to `crontab` will silently vanish at the next
shell start. **To add / remove / modify a cron line, edit the appropriate
`conf/crontab/<hostname>.cron` in `~/common`** and let makeln pick it up
(or run `~/common/makeln refresh` manually to apply immediately).

**Don't run `makeln` over `ssh host bash -s`.** It expects the environment an
interactive tcsh login sets up, and will now abort rather than run
half-configured. On 2026-09-18, before it was hardened, that same path wiped
Zadash's crontab outright. To change a remote host's crontab, edit
`conf/crontab/<host>.cron` and let Syncthing carry it to that host's next
interactive tcsh. If it must be immediate, build the file yourself (`cat
conf/crontab/default.cron conf/crontab/<host>.cron`) and pipe it to
`ssh <host> crontab -`.

Same mechanism applies to **quin** (EC2 sandbox) via the ec2 branch of
makeln, reading `conf/crontab/quin.cron`.

**Exception — Zadash currently:** Zadash's `~/common` symlink points to
`/export/proj/common`, which depends on `/mnt/avalir/proj` being mounted.
The user mounts that manually after boot, so until they do, makeln fails
the `[[ -d $proj_dir ]]` check and never updates the crontab. Direct
`crontab` edits stick while in that state — but always *also* fix the
source file in `conf/crontab/`, since the mounts will be there next time.

### Launching Perl from cron / launchers / non-interactive contexts
Any Perl script invoked where the interactive shell environment is absent --
cron jobs, MATE/X keybindings, `.desktop` launchers, systemd units -- must run
through **`~/bin/launch-perl <script> [args]`**, NOT via its own shebang. A bare
`#!/usr/bin/env perl` picks up system Perl, which lacks the perlbrew/CPAN and
`myperl` modules and fails (often *silently*, since stderr is discarded in those
contexts). `launch-perl` locates perlbrew's Perl, sets `PATH`/`PERL5LIB`/
`local::lib`, and redirects stderr to `/tmp/launch-perl/<pid>.error`. This holds
on **quin** too -- its perlbrew env is reproduced there, so `launch-perl` finds
it. Canonical details: the "Launching Perl from constrained environments"
section of the repo `CLAUDE.md`. Concrete example in this project: the Haven
notification cron runs `launch-perl monitor-notifications avalir` rather than the
script's bare name.

## Key Documentation

### Core Network Documentation
- **[home-network-description.md](home-network-description.md)**: Complete technical description of the network infrastructure
  - Hardware components (Eero mesh WiFi, switches, modem)
  - Machine inventory (Haven, Avalir, Zadash, Caemlyn Linux systems)
  - Current and planned NAS systems (Synology Taaveren → QNAP Nakama)
  - Network services (Tailscale VPN, Syncthing file sync)
  - Security configuration and user management

### Project Planning
- **[qnap-upgrade-decisions.md](qnap-upgrade-decisions.md)**: Decision rationale and implementation plan for upgrading from Synology DS220j to a QNAP NAS (the TS-264 was *selected*, but the *deployed* unit is actually a **QNAP TS-364**, 3-bay -- see `summary:nakama-storage-reconfiguration.md`)
  - Performance requirements and migration considerations
  - Service setup priorities (Syncthing, Backblaze B2 backup)
  - Security and future expansion planning

### NAS Sync + Backup Architecture
- **[nas-sync/](nas-sync/)**: Target end-state for the whole home data-sync +
  backup topology -- share tiers, the Syncthing mesh, Graymoor as version
  authority, Nakama, and the periodic push to Backblaze B2 -- plus the phased
  [roadmap](nas-sync/roadmap.md) to get there and a `nas-sync/bin/whats-next`
  probe that reports the next action on demand. Keeps its own README/TODO in
  the subdir to stay out of this file's multi-agent churn; **put new NAS-sync
  deferred work in `nas-sync/TODO.md`, not here.** Supersedes the old one-off
  `/export/personal/technical/nas-xfer/` workspace.

### Desktop Workflow
- **[desktop-switching-shortcuts.md](desktop-switching-shortcuts.md)**: Interlocking `Ctrl+Alt+Up` / `Ctrl+Alt+Down` MATE shortcuts that switch between paired desktops (Haven↔Avalir, Zadash↔Caemlyn) via NoMachine. Documents the `show-desktop` script, the `WORK`/`HOME` symbolic targets, and the full behavior matrix.

### Haven Crash Forensics

- **[summary:haven-rapl-cap-not-holding.md](summary:haven-rapl-cap-not-holding.md)**: **The RAPL cap never worked, and was REMOVED 2026-09-21; do not cite it as a mitigation.** Measured: PL1 **15W** and PL2 **61W**, not the 20W/27W `termstart` wrote, even though termstart demonstrably ran (its `chmod`, the 400MHz GPU cap, the governor and the `viv-mon` autostart are all still in force). Answers the long-open "Validate RAPL cap is working" TODO, and **disproves that TODO's own BIOS-lock guess**: a no-op write is accepted, so RAPL is writable and something reverts it. Rules out AC-vs-battery (identical on both) and TLP's `PLATFORM_PROFILE_*` (that ACPI interface does not exist here, so those juno-tlp.conf lines are no-ops); leading unproven suspect is **thermald**. Why it was dropped rather than repaired: live PL1 15W is *stricter* than the 20W we ask for, so forcing termstart's value would *raise* sustained power, and per the June 4 analysis the real killer is a sub-ms transient RAPL cannot see anyway. Also re-measures battery health at **31.2% of design**, confirming the 2026-08-31 figure rather than showing new decay.

**If Haven just crashed, do these first:**

1. **keymap-mon**: as of 2026-07-15 termstart auto-restarts it via pidfile check
   (same as viv-mon/bulk-charge-mon), so it should come back on its own. Confirm:
   `pgrep -a keymap-mon`. If it's missing, or if the keypad colon is broken (kc91
   wiped), see the instructions at the top of
   [keypad-colon-investigation.md](keypad-colon-investigation.md) -- note a bare
   restart won't heal an already-wiped kc91, so `DISPLAY=:0 xmodmap ~/.Xmodmap`
   first.
1a. **battery-warn-mon**: termstart auto-restarts it via pidfile check, same as
   the others. Confirm: `pgrep -af battery-warn-mon`. Warns on minutes-remaining
   before the pack dies; see the tool entry below and
   [summary:haven-aug31-critical-battery-poweroff.md](summary:haven-aug31-critical-battery-poweroff.md).
2. **viv-mon**: termstart auto-restarts it via pidfile check on every session
   start. Confirm it's running: `pgrep -a viv-mon`. The log is at `~/viv-mon.log`
   (NOT `~/local/log/`); previous log at `~/viv-mon.log.prev` (rotated at 50 MB).
3. **bulk-charge-mon**: also termstart-restarted via pidfile (dies on crash like
   the others). Confirm: `pgrep -a bulk-charge-mon`. Log at
   `~/local/log/bulk-charge-mon.log`. See the "bulk-charge-mon" tool entry below.
4. **RAPL + GPU cap**: applied by termstart on each boot. Current values:
   `cat /sys/class/drm/card1/gt_max_freq_mhz` (should be 400).
5. **Vivaldi stuck on its startup splash?** After an unclean shutdown Vivaldi can
   come up showing ONLY its faded logo splash ("Made with love in Europe") with
   no browser UI -- no tab bar, toolbar, or menu, and unresponsive to keystrokes.
   This is NOT a compositing/GPU problem (the splash paints fine) and NOT a lost
   session: it's Vivaldi's known post-crash hang -- its UI is itself a web
   document that stalls loading the crash-recovery state (`exit_type` reads
   `CrashedOnlyOnce`). Recovery (tabs stay safe throughout; verified 2026-06-10 on
   the vivaldi-media profile -- recovered on the first relaunch, full session
   restored, ~5 W pkg, no crash-risk spike):
   a. **Back up the session first** (it's the only copy of those tabs):
      `cp -p ~/.config/vivaldi-<profile>/Default/Sessions/* /var/tmp/viv-sess-bak/`
   b. **Graceful kill** -- SIGTERM, not SIGKILL: `pkill -TERM -f vivaldi-bin`. The
      graceful signal makes Vivaldi record a clean exit. Confirm `exit_type`
      flipped to `SessionEnded`/`Normal` (NOT `Crashed*`):
      `grep -o '"exit_type":"[^"]*"' ~/.config/vivaldi-<profile>/Default/Preferences`
   c. **Relaunch** via the profile's normal launcher. The clean-exit flag makes it
      take the normal restore path instead of the hung crash-recovery path.
   (Profile shown is `vivaldi-media`; the default profile is `~/.config/vivaldi`.
   See `summary:haven-jun10-video-crash.md` for the session it was first hit in.)

### Keyboard / Input
- **[keypad-colon-investigation.md](keypad-colon-investigation.md)**: OPEN investigation into the Shift+keypad-`.` = colon mapping on Haven. Establishes the physical key is **keycode 91** (NOT the long-assumed 129), explains the NumLock-dependent behavior, and documents the running `keymap-mon` watcher. **If Haven just crashed, the watcher died -- restart it** (instructions at the top of that doc).
- **[summary:vim-control-key-map-bug.md](summary:vim-control-key-map-bug.md)**: OPEN. Long-running vim sessions silently stop firing **every** `<C-x>` mapping until restarted (hits the `timer` vim on Avalir and plain `vim -S` on Haven alike). Root cause is vim's sticky `seenModifyOtherKeys` flag (vim/vim#9014), fixed upstream by patch **9.0.0930**'s `'keyprotocol'` option; both boxes ship 8.2.3995. After a timer-only trial from 2026-07-31, an extracted vim **9.2.0881** AppImage is now **every** `vim` on both boxes (2026-09-27), via `/usr/local/bin/vim -> ~/local/vim/current/AppRun`, with Debian's `/etc/vim/vimrc` symlinked into it (without that, plain vims run `compatible` and every Ctrl map dies). **Declare-cured verdict due 2026-10-04: do NOT remove the `~/local/log/vimkeys/` instrumentation before then.** Read it before touching vim configs, the `timer` alias, or `rc/exrc`: it records several traps, including that `~/.exrc` (not `~/.vimrc`) is the global config, that adding a `~/.vimrc` would silently disable it, and that `local/tyr/` is a dead legacy host.
- **[keyboard-click-shortcuts.md](keyboard-click-shortcuts.md)**: Mouse clicks bound to the keyboard (`<Mod4>z` = left click, `<Mod4>x` = double, `<Mod4>KP_Enter` = middle, etc.) via `bin/safe-click`. **Read this if the user mentions `<Meta>z` or "the click shortcut".** Also records the Vivaldi menu gotcha and the `altwin:left_meta_win` drop that fixed it.

### Display
- **[summary:haven-screen-blink-intermittent.md](summary:haven-screen-blink-intermittent.md)**: OPEN/parked. Haven blinked intermittently (sub-second whole-image loss, clusters of 2 – 5, ~15 – 30 s apart) for ~35 minutes on 2026-09-08, then stopped on its own. **Read this before investigating any Haven display glitch:** it rules out, with commands, every software cause reachable that session (backlight PWM, idle-dim, PSR, compositor, thermal/power, GPU cap, i915 underruns and link training across the whole boot, Xorg, marco, modeset) and records two traps: on a long uptime `dmesg` has wrapped so display history must come from `journalctl -k -b 0`, and i915 suppresses pipe-underrun reports after the first one. Leading hypothesis is the physical eDP path; the untested-but-decisive test is an external monitor on `HDMI-1`.

### Audio
- **[summary:avalir-subwoofer-bass.md](summary:avalir-subwoofer-bass.md)**: Avalir's speakers are a **Logitech Z407** 2.1 set, driven analog from the headphone jack (PulseAudio 15.99.1 is the server, NOT the also-running pipewire). **Read this before any "adjust the bass/tone" request:** there is NO ALSA tone control on the `ALC269VC` codec and no separate subwoofer channel to attenuate, so the applet and `amixer` are both dead ends. The bass control is on the Z407's **wireless dial** (long-press 2 sec, then rotate), which takes 2x AAA, is not rechargeable, and opens by pressing and sliding the back cover. Also records the Clementine EQ band frequencies as the software fallback, and why cheap anti-vibration pads do not work under a 7 lb sub.
- **[summary:haven-mic-input-port-pinned.md](summary:haven-mic-input-port-pinned.md)**: RESOLVED 2026-09-21, cause user-confirmed. Haven's mic went dead in ungoogled-chromium because **a failed Vivaldi meeting attempt days earlier (2026-09-17 17:00, confirmed to the minute) pinned the ALC256 capture source to `analog-input-headset-mic` with nothing in the jack** and PulseAudio persisted it (that port is flagged "not available" and PA would never elect it itself); capture gain was separately down at 15%, ~30x too quiet. **So a failed Vivaldi call is a system-wide hazard on Haven, not just a browser whose own meetings fail—it silently breaks the mic for the OTHER browser, days later.** **Read this before any "the mic doesn't work" report:** it has the `parecord` + `sox -n stat` recipe that turns the question into a number (dead path reads RMS ~1e-4, live mic at usable gain ~5e-2), explains why the system default source had silently become the *speaker monitor* (downstream of the dead port, and it self-corrected when the port was fixed), warns that the **`~/.config/pulse/*.tdb` mtimes are the only dating evidence and any diagnostic `pactl` call destroys them—`ls -la ~/.config/pulse/` FIRST**, and records that **Sound Preferences is a dead end for this fault**: it will not let the connector be changed at all and any input-device change bounces back, so `pactl set-source-port` is the only route. Also records that `v4l2-ctl` is not installed (use `ffmpeg -f v4l2` to test the camera, which was fine) and that `mate-volume-control` 1.26.0 can ignore `WM_DELETE_WINDOW` entirely while otherwise healthy, where SIGTERM is the safe answer.

### Sync Maintenance
- **[syncthing-troubleshooting.md](syncthing-troubleshooting.md)**: Symptom→fix guide for the Syncthing cluster (out-of-sync states, inotify-drop case studies, connectivity, `synudge` helper).
- **[quin-syncthing-downgrade.md](quin-syncthing-downgrade.md)**: Standalone agent-runnable brief for rolling quin back from Syncthing v2.1.0 to v1.30.0 and disabling auto-upgrade. Hand this to a quin-side session when it's time to realign the cluster.
- **Recovering a clobbered/old version of ANY synced file**: Zadash is the cluster's version-history node -- it keeps every `export-*` share under `/srv/sync_hist/<share>/` with Syncthing file-versioning, so old copies survive on Zadash after a bad version propagates everywhere else. Procedure (path layout, timestamp semantics, read-only caveats) in the "Recovering a Previous Version of a Synced File" section of [syncthing-troubleshooting.md](syncthing-troubleshooting.md).

### Backup Hygiene (Timeshift)
- **[scenario:timeshift-space-audit.md](scenario:timeshift-space-audit.md)**: the recurring hunt (every few weeks, via `bin/timeshift-hogs`) for things Timeshift is backing up that it shouldn't be. **Read it before touching any Timeshift exclude list.** `du` cannot answer this question, because rsync hardlinks make it bill one snapshot for what the others share. Two traps it records: exclusions must be added *before* reclaiming, and `/var/tmp` must NOT be blanket-excluded on these machines, however obviously right that looks. Also says why Zadash's Timeshift is deliberately off.

### Machine Setup / Provisioning
- **`~/common/setup/`**: step-by-step instruction files (notes, not scripts) for
  provisioning fresh or restored machines — `home-dir.setup`, `laptop.setup`,
  `root-prep.setup`, `local-packages.setup`, etc.
- **Setting up or replacing a machine? Set up the `ops` Syncthing share too.** It
  carries the [ai-alerts](ai-alerts/README.md) alert and heartbeat files, so a new box
  without it is silently unmonitored, and a retired box's jobs stay unwatched until
  their lines in [ai-alerts/jobs.conf](ai-alerts/jobs.conf) are re-homed. It is
  configured unlike every other share here, so follow `setup/syncthing.setup` rather
  than copying a sibling.
- **`/var/install/`**: host-local stash (NOT Syncthing-synced — it's outside
  `/export` and `~`) of installers and artifacts referenced by those
  instructions: font archives (`Inconsolata.zip`, installed via `bin/addfont`),
  sideload APKs, one-off .debs. Artifacts needed on multiple machines are
  copied there manually (e.g. `Inconsolata.zip` lives on both Avalir and Haven).
- **New machine getting KeePassXC? Check `~/.config/keepassxc/keepassxc.ini` for a
  `[KeeShare]` `Own=` line.** Both Haven and Avalir had one holding a plaintext RSA
  private key: [summary:keepassxc-keeshare-private-key.md](summary:keepassxc-keeshare-private-key.md).

### Disaster Recovery
- **[fire-evac-recovery.md](fire-evac-recovery.md)**: **READ THIS FIRST POST-DISASTER.** Step-by-step recovery from the Backblaze B2 backup. Covers where the keys live on Haven, how to reconfigure rclone, full bucket layout, restoration order, and re-keying afterward. The crypt passphrase and B2 application keys live in `/export/personal/Dropbox/sensitive/` (Syncthing-replicated to Haven).

## Private Data (Local Only)

The `private/` directory contains sensitive information that is excluded from version control:

- **[private/network-details.md](private/network-details.md)**: Actual IP addresses, Tailscale VPN IPs, specific firewall port configurations, hardware model numbers, and ISP details
- **[private/credentials.md](private/credentials.md)**: System usernames, UIDs/GIDs, administrator account names, and group memberships
- **[private/gmail-personal.md](private/gmail-personal.md)**: How to read the user's
  PERSONAL Gmail -- see "Email access" below.

## Email Access (work vs personal)

Two separate accounts, two separate mechanisms -- don't confuse them:

- **Work** (employer Gmail): the claude.ai **Gmail connector** (MCP
  tool). Use it for work mail. It has NO access to the personal account.
- **Personal** (`barefootcoder@gmail.com`): a read-only Perl CLI,
  `local/haven/bin/gmail-personal` (`search`/`get`/`labels`, emits JSON), talking
  straight to the Gmail REST API. The claude.ai connector canNOT reach a consumer
  @gmail.com (403 at Google's gateway), which is why this exists. Full design +
  rebuild notes: `private/gmail-personal.md`.

**You do NOT have to run the agent on Haven to use personal mail.** The
credentials file lives only on Haven (`~/.config/gmail-personal/creds`) and never
leaves it, but any home box can invoke the CLI over ssh -- that is how an
Avalir/quin session reads personal mail. Because the remote login shell is tcsh
(quoting trap), drive it with a `bash -s` heredoc and the full path:

```bash
ssh haven bash -s <<'EOF'
~/local/bin/gmail-personal search 'QNAP after:2026/03/28'
EOF
```

So: running ON Haven is the most direct, but ssh-from-elsewhere is fully
supported and is the better default (it keeps the secret pinned to Haven while
letting any session use it).

## Historical Context (AI Session Summaries)

The following files contain summaries from previous AI collaboration sessions. These provide context for ongoing issues but should only be referenced when specifically relevant:

- `summary:dataprinter-rc-version-split.md` - Aug 4-5 2026: killed a ~2.7-year-old warning (`*** WARNING *** rc file '/home/bburden/.dataprinter' doesn't look like a plain file. Skipping.`) that fired from every Perl script in the CE stack. Cause was two stacked incompatibilities: Data::Printer **0.x deliberately refuses a symlinked rc file** (and makeln symlinks everything in `rc/`), *and* the rc-file format changed incompatibly at 1.00, so no single file can serve both and each generation rejects the other's format loudly. Not personal-vs-work as assumed: **only CE's stack is 0.x** (pinned to 0.39 in `etc/archer-boot/dists.yaml`); personal perlbrew AND archer-boot are all 1.x. Fix keeps both formats in `conf/` and points `$DATAPRINTERRC` at the right one: 1.x default in `rc/tcshrc`, repointed to 0.x by `local/avalir/rc/tcshrc.local` when cwd is `$CEROOT` or below (re-evaluated by both `vcd` and `resrc`, since both re-source `~/.tcshrc`). No work-repo change, no makeln change. Doc also records the `$SHELL`/`vc shell-complete` trap that bit during the session, several tcsh limitations (no `-ef`, no `:A`, `$?x` does not short-circuit), and an unanchored-prefix bug in archer-boot's `contains`.
- `summary:vagrant-sandbox-readonly-root-fsck.md` - June 29 2026: the **local Vagrant dev sandbox** (`avalir-dev-sandbox`, NOT quin) came up with root mounted **read-only**, so every `ssh-sandbox` action failed ("Read-only file system": perl-locallib `ambiguous redirect` storm, `/etc`/`/home`/`/tmp` write failures, dead ssh-agent). Cause: a prior unclean VM shutdown set ext4's error flag (`dumpe2fs` = `clean with errors`); with `errors=remount-ro` the FS stays ro until an fsck clears it, and the boot's preen-mode fsck bailed on a corrupted orphan-inode list and dropped to the initramfs BusyBox shell (so `vagrant up` timed out -- but the VM kept running). Two diagnostic red herrings noted (aliased `mount` defeating `grep ' / '`; a broad dmesg grep's 1865 benign hits vs 0 real FS errors). Fix: drive the headless console with `VBoxManage controlvm <vm> screenshotpng` (to `~/docs/ai/screenshots/`, agent-readable) + `keyboardputstring`/`keyboardputscancode 1c 9c`, run `e2fsck -fy /dev/mapper/vagrant--vg-root`, `exit` to resume boot -> clean `rw` root. Doc covers the reusable headless-fsck recipe, the auto-mode classifier gate on `-fy`, why the agent "failure" via `vagrant ssh -c` is a test artifact, data safety (vg-root holds only OS+locallib+dev MySQL; real work is on vboxsf shares), and the `vagrant destroy && up` alternative.
- `summary:ssh-remote-view-color-loss.md` - June 10 2026: Claude Code's submitted-prompt background tint (256-color index 237, a dark grey) renders crisply when a `screen` session is viewed locally but collapses into the background when the *same* session is reattached over `ssh` from another box: symmetric (local good / remote bad, in both directions), and visible even on an already-typed prompt, because it is purely a display-of-stored-cells difference, not anything Claude re-queries per view. Ruled out the OSC-11 / theme-detection and truecolor-quantization trails (the fill is a plain 256-*indexed* color, confirmed via `tmux capture-pane -e`). Root cause: `TERM` forced to colorless `vt100` on the ssh-attached display, by TWO synced layers: `rc/login`'s unconditional `set term=vt100` (fires on interactive login shells, not on local non-login kitty shells or `ssh host cmd`), and `bin/myterm`'s `faux_cmd="env TERM=vt100"` prepended before any `ssh`/`cessh` (forwarding `vt100` from the start, which is why fixing only `rc/login` left `termstart`-launched windows broken). Fix: gate the `rc/login` fallback to keep a real inherited `TERM`; make `myterm` pick `TERM` per emulator (`kitty`/`urxvt`/`gnome-terminal` get `xterm-256color`, Eterm/others keep `vt100`). Also corrects the now-falsified "faux_term ... actually an improvement" note in `summary:claude-code-terminal-corruption.md`.
- `summary:phone-music-playlist-sync.md` - May 27 2026: pushed `peaceful.m3u` (21 tracks) from Haven onto the Pixel 4a and got it playing as an ordered playlist in the phone's "Music Player" app (`mp3.music.download.player.music.search`). Documents the reusable song-push recipe (`adb push` to `/sdcard/Music/` + `content call scan_volume`), the app's playlist model (own private SQLite DB, no m3u import, ignores MediaStore playlists), the full set of ruled-out non-root DB-write avenues (root / `run-as` / `adb backup` all dead on Android 13, no exported provider), and the key finding: the playlist's track ORDER survived in the app's cloud-restored DB from the old phone, so selecting all songs and "Add to playlist" slotted them into the remembered order automatically. Limitation: that only works for playlists the old phone already knew — new ones need manual ordering or a different player (TODO captured).
- `summary:automox-deflect-and-crypt-vault.md` - May 20–22 2026: ops asked the user to run Automox endpoint-management on Avalir; pre-install analysis (root + osquery + cloud-pushed root scripts + lateral movement via Avalir's stored identity) led to MacOS-only scoping. Adjacent hygiene fix: plaintext personal credentials migrated from `Dropbox/sensitive/` (Syncthing-replicated) to age-encrypted vault at `/export/personal/crypt/` using identity-file pattern. Documents the architectural reasoning, the gotchas hit along the way (Avalir's GUI-only pinentry, libsecret per-symkey-id quirk, age 1.0's no-stdin-passphrase policy, prompt-cycle pain that drove the identity-file pivot), and the Avalir→work-only trajectory.
- `summary:haven-jun10-video-crash.md` - **[START HERE for Haven crash issues -- most recent]** June 10 2026: silent power-off at 14:53 PDT after ~6 days uptime, during video playback (vivaldi-media) over NoMachine on office-ac. **Three legs stacked**: (1) battery at 16% discharging when plugged in at 14:26 -> hard ~21W constant bulk-charge through the crash; (2) video-over-NoMachine sustained CPU+iGPU load, pkg peaked 27.86W (>PL2=27W); (3) flaky office-ac adapter couldn't supply ~48W combined. Sustained-load crash, NOT June 4's sub-ms GPU transient. **Corrects a first-pass error (user caught it):** vivaldi-guard worked -- vivaldi-media routes through it (panel launcher, --disable-gpu injected) and ran continuously for days (the "07:33 launch" was a viv-mon log rotation, not a restart). The GPU load isn't the browser (GPU disabled) but the display path --disable-gpu can't touch: marco compositing (on) + NoMachine nxnode capturing/encoding the framebuffer at realtime priority. Mitigations (best first): office-usb charging (avoids suspect adapter + lower bulk-charge wattage); don't drain to ~16% before plugging in; TLP GPU cap for AC durability; hardware fix (then-40%-health battery is leg #1). See TODO.md.
- `summary:haven-jun4-gpu-ramp-crash.md` - June 4 2026: silent power-off at 17:00:43 PDT after ~12d 13h uptime. User-confirmed trigger: exit + restart of ungoogled-chromium (a LIGHT profile -- one window, ~12 tabs) while setting up a video call. GPU frequency ramped from constant 300MHz to 1083/1100MHz at the restart moment (browser GPU-process init + camera-preview page reload); crash within ~1s. RAPL cap (PL1=20W / PL2=27W) was in place but did NOT prevent it -- measured pkg peaked at only ~24W, within the limit; the killer is the sub-millisecond inrush transient of the GPU idle→max ramp, which RAPL's averaging windows can't see. Key implication: workload size is irrelevant; ANY GPU wake-from-idle ramp now exceeds the degraded power-delivery margin (Vivaldi is immune only because it runs `--disable-gpu`; UC has no guard). Timeshift exonerated for THIS crash (its 17:00 fire was a 200ms no-op; the heavy daily snapshot ran at 14:00 and survived fine) -- but the side investigation SOLVED the May 17 cron-revert mystery (timeshift itself rewrites `timeshift-hourly`/`timeshift-boot` to match its settings on every run; mtime 14:00:02 = the 14:00 check) and surfaced that boot snapshots fire 10 min after every boot (hazard window). Second major finding: keymap revert mechanism #2 IDENTIFIED -- every ECOXGEAR Bluetooth speaker connect makes X add an AVRCP "keyboard" and recompile the keymap (pc105/us Xorg-log signature; historical hits all land on weekends, matching the Saturday speaker habit) -- giving the keypad investigation an on-demand reproducer. Recommended mitigation: GPU frequency cap in termstart (`gt_max_freq_mhz` AND `gt_boost_freq_mhz` to 400). See `summary:haven-jun4-gpu-ramp-crash.md`.
- `summary:haven-may22-double-crash.md` - May 22 2026: **two silent power-offs in 15 minutes**. Crash #1 at 17:07:23 PDT after a 3 d 19 h uptime, during browser-over-NoMachine activity, with three `AC:`-tagged udev firings landing in the crash second (rapid AC-online bounce). Crash #2 at 17:21:58 PDT — only 34 seconds into the recovery boot, killed by termstart's own self-launching processes pushing CPU pkg power past ~38 W. Both deaths at the same pkg threshold (sustained ~30 W, peak ~38 W); no thermal, GPU, or IO component. Surfaced two new signals: (a) Haven has been logging ~18 spurious AC-online transitions per day for a week (vs. user's actual ~6/day plug-cycle), pointing at flaky AC adapter/cable/jack; (b) the crash threshold has dropped low enough that a routine boot's own activity can cross it. Three mitigations applied: termstart de-burst (sleeps between parallel launches), RAPL package-power cap (PL1=20W / PL2=27W on intel-rapl:0, written from termstart), and new `ac-mode` tool (`common/bin/ac-mode`) for localizing the AC anomaly across charging methods (office-ac / office-usb / office-both / den-ac). Initial den-ac data point: zero AC events in first 10 minutes (vs. 0.75/hr office-ac baseline) — too small to conclude but qualitatively favors office-side flakiness. Hardware intervention (battery + repaste + cap inspection) still pending; RAPL cap is the bandage until then.
- `summary:haven-may17-timeshift-snapshot-crash.md` - May 17 2026 (with May 23 follow-up section appended): silent power-off at 05:00:33 PDT after ~3.5-day uptime, overnight unattended, plugged in, no NoMachine. First crash investigation in the May series where the post-May-13 viv-mon instrumentation and journalctl together identify a specific proximate trigger: the daily Timeshift snapshot fired by the hourly `--check` cron at 05:00:01. viv-mon data cleanly rules out thermal (peak 61°C), GPU (rc6 rose through failure, gfreq returned to 300MHz after a one-sample blip), and user activity (tp=off, load=0.25 right up to the trigger). 02:00/03:00/04:00 lightweight `--check` fires all survived with ~1-second bursts; 05:00 was the daily-snapshot fire (heavier rsync). Existing exclusions already cover `/home/buddy/**`, `/root/**`, and `/export/**` (separate filesystem). Two live-config mitigations attempted (cron `nice/ionice` wrapper + JSON exclusion rework to bring `~/` into snapshots) **both failed silently** — the cron edit was reverted by an unknown actor 12 minutes later, and the exclusion rework had zero practical effect because Timeshift's RSYNC mode has hardcoded `/home/*` defaults that override the user `exclude` array. Both findings documented in the May 23 follow-up section; the crash analysis itself still stands. Neither failure has bitten us because the May 22 RAPL cap covers the original crash risk independently. Bigger lever still pending: hardware intervention.
- `summary:haven-may13-vivmon-fix-and-nomachine-profile.md` - May 13 2026: another silent power-off, this time during a workspace switch onto a fullscreen video with NoMachine active. Three takeaways. (a) `viv-mon`'s `pkg=` and `gpu=` columns have been silently zero for the entire May 11→13 window — RAPL energy counters are root-only by default (PLATYPUS / CVE‑2020‑8694) and `rd()` swallowed the failure. Fixed: termstart now `chmod a+r`s them at boot; `viv-mon` rewritten to pick RAPL subdomains by name, add `gfreq=cur/act` and `rc6=Δms` columns from `/sys/class/drm/card1/`, add `tp=on/off` touchpad-state column and a periodic `BROWSERS` snapshot line listing distinct browser profiles, and rename the misleading `gpu=` field to `unc=`. (b) Captured the user's full NoMachine usage profile (servers, fullscreen-only, sound-on-Avalir, both clipboard modes; the per-host switching hotkeys are MATE+`show-desktop`, NOT a NoMachine feature) and assessed `xpra shadow` as a possible replacement — covers the functional surface, but the assessment ends with a **defer recommendation**: the crash data doesn't actually point at NoMachine, crashes happen without it, real root cause is hardware, switching cost is non-trivial. Revisit only if the next crash's new viv-mon data shows GPU climbing + RC6 collapsing in the final seconds. (c) Mystery: intermittent ~1-sec truncated audio clip the user has been chasing for weeks; logged for future correlation.
- `summary:haven-may11-monitor-relocation-and-mitigation-hardening.md` - May 11 2026: another silent power-off after 3-day uptime (longest since May 8); the May 8 limp-along config is working but had to be made *persistent and idempotent* via `termstart`; forensic monitor relocated from lost `/tmp/viv-mon2.sh` to `~/local/bin/viv-mon` with log rotation; `bin/vivaldi-guard` now injects `--disable-gpu` on Haven; touchpad applet got `off`/`on` startup modes; new variable to watch is the NoMachine 8→9 upgrade on May 9
- `summary:vivaldi-7.9-upgrade-and-haven-instability.md` - May 2026: Vivaldi 6.1→7.9 upgrade + Haven crashes now triggered by routine load (not just GPU bursts); MV2 extension recovery; CSS-modding migrated to chrome://flags + Custom UI Modifications folder
- `summary:haven-kernel-upgrade-and-gpu-fix.md` - Kernel upgrade that resolved the i915 driver bugs causing Haven crashes (February 2026)
- `summary:haven-fstab-uuid-and-vivaldi-guard.md` - April 2026 follow-up: NVMe enumeration flip broke `/export` mount (fixed with UUID in fstab); Vivaldi + NoMachine combo still crashes Haven post-kernel-fix (guarded by `~/common/bin/vivaldi-guard` wrapper)
- `summary:ec2-syncthing.html` - Syncthing configuration for EC2 servers
- `summary:haven-crash-diagnosis-summary.md` - *(Superseded)* Earlier diagnosis of Haven system crashes
- `summary:haven-thermal-diagnosis-and-resolution.md` - *(Partially superseded)* Haven thermal issue resolution
- `summary:intermittent-shutdowns-diagnosis.md` - *(Historical)* Analysis of system shutdown problems
- `summary:intermittent-shutdowns.html` - *(Historical)* HTML version of shutdown diagnostics

## EC2 Sandbox ("Quin") Connection Details

**⚠️ IMPORTANT FOR AI AGENTS**: Read this section whenever the user mentions their "quin", "quin terminal", or EC2 sandbox — including connectivity issues, terminal lockups, or debugging remote sessions.

### Building a replacement quin

**[quin-rebuild-checklist.md](quin-rebuild-checklist.md) is the checklist for
standing up a new quin**, covering everything `$CHEOPSROOT/launch-ec2/quin`
does not: Tailscale, Syncthing (v1.30.0 specifically, auto-upgrade off, rescan
600), swap, the journald cap, and the `/var/npm` prefix. Note the ordering trap
it opens with: most config deploys itself through the `~/common` Syncthing
share, but that share does not exist until Tailscale and Syncthing are up by
hand, so "it just syncs" is false for the whole of Phase 1. Corollary for
anyone fixing a quin problem: **if the fix can live in the `~/common` repo, put
it there and a rebuilt quin inherits it for free.**

### How the User Connects to the Quin

The quin is an **EC2 instance** (not a local Vagrant VM — do not confuse with the local Vagrant sandbox on 127.0.0.1:2222). Connection details:

- **Platform**: Ubuntu 22.04 LTS (jammy), x86_64, glibc 2.35 — every quin is
  built from this image, and will be until the host class upgrades past jammy
  (a long way off as of June 2026). Safe to assume when picking prebuilt
  binaries / release assets. Provisioning lives in
  `$CHEOPSROOT/launch-ec2/control-instance/build` (work repo).
- **Script**: `local/avalir/bin/term-quin` launches the terminal window
- **The local Vagrant dev sandbox is NOT required** (since 2026-08-17). `term-quin` locates the quin from `tailscale status` via `bin/sandbox-ssh-target`, and only needs `$SANDBOX` if Tailscale is unreachable and it has to fall back to SSM; `bin/sandbox-id` resolves that (`quin-i-<instance-id>`) over Tailscale too. The old guard died up front on a missing or malformed `$SANDBOX`, complaining about AWS creds that were in fact fine. If you see that, you are on a pre-fix copy: see the "Vagrant Decoupling" section of `term-quin-logging.md`.
- **Method**: SSH over **Tailscale VPN on port 8822** (not port 22)
- **Username**: `$CE_REMOTE_USERNAME` (currently `bburden`) — NOT `vagrant`, NOT `buddy`
- **Tailscale hostname**: Check `tailscale status` output for `quin-*` entry
- **Connection log**: `/tmp/term-quin.log` (verbose SSH debug output, check tail for recent events)
- **Session multiplexing**: GNU Screen runs inside the SSH session with many windows (tcsh shells)
- **Keepalive**: `ServerAliveInterval=60`, `ServerAliveCountMax=3`

To SSH to the quin from Avalir:
```bash
ssh -p 8822 bburden@<tailscale-hostname-or-ip>
```

### Known Connectivity Issues

- The Tailscale connection may go through a **DERP relay** (check `tailscale status` for "relay" in the output). Relay connections can cause intermittent freezes/lockups.
- Previous incidents show `tcsetattr: Input/output error` in the connection log when the connection path degrades.
- **Recurring "wedge" failure mode**: the SSH session can lock up entirely (no Ctrl-C, no Ctrl-A, no keystroke gets through) while TCP keepalives continue to round-trip normally — `ServerAliveInterval`/`CountMax` won't catch it because the keepalives *are* succeeding. Diagnostic signature: `ss -tnpi` shows `lastsnd`/`lastrcv` cycling at the keepalive interval, ssh sleeping in `do_poll`, `/tmp/term-quin.log` (the `-v` output) silent for hours. Suspected cause: WireGuard/Tailscale state desync that black-holes data-channel traffic but lets SSH-level keepalive control messages through. Tightening keepalive timing **does not** fix this; the keepalives are working.

### Agent Forwarding Constraints (CRITICAL for any reconnect-based fix)

The user's quin workflow has hard constraints around SSH agent forwarding that rule out several "obvious" solutions. Any AI agent proposing transport-level fixes must respect these:

- **Agent forwarding is non-negotiable.** The user uses a forwarded ssh-agent on quin for (a) GitHub access via `git`/`gh` and (b) SSH'ing from quin to other work machines. Removing agent forwarding stops development cold.
- **Keys cannot live on quin.** Don't suggest "just put the keys on the EC2 instance and run a local agent there" as a general solution. Treat it as off-limits unless the user explicitly raises it.
- **20–30 screen windows hold cached `SSH_AUTH_SOCK` values.** Each tcsh shell inside the remote screen session captured the agent socket path at the moment the SSH session was first established. A naïve reconnect with `ssh -A` allocates a *new* socket path, instantly invalidating every cached value. Schemes like plain `autossh` are non-starters in that form.
- **Solutions must use a stable agent socket path.** The right pattern is `RemoteForward /home/bburden/.ssh/agent.sock $SSH_AUTH_SOCK` on the client + `StreamLocalBindUnlink yes` in sshd + `setenv SSH_AUTH_SOCK /home/bburden/.ssh/agent.sock` in `~/.tcshrc`. Reconnects re-bind the same path, existing shells continue to work.
- **`mosh` does not forward ssh-agent.** Plain mosh is therefore a non-starter. Mosh-based solutions need a separate, dedicated ssh side-channel (with the stable socket-path setup above) whose only job is agent forwarding.

### Companion Failure: Screen IPC Wedge ("`sr` hangs on reattach")

The user has a *separate* recurring quin issue that often shows up at the same time as the SSH wedge: after relaunching `term-quin`, the `sr` alias (`screen -x`) hangs. The user's standard fix is `screen-cleanup`, then `sr` works.

What's actually going on (verified, not speculation):

- A long-running screen master on quin (uptime measured in *months* — last seen at 226 days) is the parent SCREEN session. There is **only ever one** screen session; the user's 20–30 "windows" are all inside it.
- Cron has `10 * * * * $HOME/bin/launch-perl screen-bufsave -Aq` — an hourly buffer save that calls `screen-windowlist`, which calls `screen -X msgwait 0` and `screen -p N -Q title` for windows 0..50.
- When something wedges screen's IPC (the master ends up blocked in `unix_stream_data_wait` reading a partial request from a previous client), every subsequent `screen -X` / `screen -Q` hangs forever. The hourly cron then **stacks one new zombie per hour** indefinitely.
- New `screen -x` attaches block in `unix_wait_for_peer` — they're trying to connect to a master whose accept loop isn't running.
- `screen-cleanup` (`~/common/bin/screen-cleanup`) `kill TERM`s all the zombie `screen-windowlist` / `screen-bufsave` / `msgwait` / `screen ... -Q` processes; the master then drains its queue and starts accepting again.

Diagnostic shortcut: `ps -eo pid,stat,etime,cmd | grep -E 'screen -X msgwait|screen -p .*-Q'` — if you see a clean arithmetic progression of `etime` values one hour apart, you're looking at this.

The `screen-bufsave` script already has a `-C` flag that runs `screen-cleanup` when ≥20 stale screen procs exist. **The cron line does not pass it** — that's the easy fix. A second cron entry running `screen-cleanup` unconditionally on a tighter cadence is even more robust.

**Identified trigger (Apr 2026):** the screen IPC wedge correlates strongly with `claude` usage because the user's `claude` wrapper at `bin/claude` runs `screen -X msgwait 0`, `screen -Q info`, `screen -X msgwait 3` on every invocation (to capture terminal size). Under load, that `screen -Q info` occasionally leaves the screen master stuck in `recvmsg()` on the client connection, which deadlocks IPC for everything downstream (including the hourly `screen-bufsave` cron). This explains the Avalir+quin (heavy claude usage) vs Haven (rare claude usage) asymmetry.

**Mitigation:** wrap the IPC call with `timeout 2 screen -Q info` so a wedged query self-clears (kill closes the socket → master gets EOF → master proceeds). Better long-term: replace with `tput cols` / `tput lines` / `$COLUMNS` / `stty size` and stop using screen IPC for terminal sizing.

Possible (but unproven) link to the SSH wedge: a stuck `claude` output stream inside screen could fill the per-window buffer, blocking screen's main select loop, which then doesn't service IPC; meanwhile the same backpressure could contribute to the SSH data-channel collapse. Treat this as a hypothesis, not established fact. What *is* established: both wedges are aggravated by very-long-uptime sessions accumulating exotic state.

**2026-09-17: this wedge also got the screen master OOM-killed, not just `sr` hanging.** The 14-month master died to the OOM killer, confirmed from `journalctl -k`, **not** to the `screen-cleanup` run that followed hours later against an already-dead master. `screen` was the box's largest resident process (533 MB of `defscrollback 100000`) on a quin with zero swap. quin and haven now pass `-C`; swap and a journal cap are in place. Full writeup: [summary:quin-screen-oom-kill.md](summary:quin-screen-oom-kill.md).

### Possible Causes Worth Investigating Before Transport-Level Fixes

The wedge correlates with `claude` activity, but the actual mechanism appears to be **heavy ssh-agent-forwarding traffic** — the connection log routinely shows thousands of `auth-agent@openssh.com` channel opens (~1 per 100 seconds, sustained for days). That polling pattern is suspicious; it suggests *something* on quin is hammering the agent unnecessarily. Candidates to investigate before papering over the symptom:

- A tmux/screen status bar or shell prompt running `git` on every refresh
- A backgrounded watcher / language server / IDE plugin doing periodic git operations
- An MCP server (configured via project-scoped `.mcp.json`) polling git or gh
- A cron job using forwarded keys

Diagnostic approach (when the session is healthy): `lsof -U +c0 | grep "$SSH_AUTH_SOCK"` sampled a few times, or interpose a logging `socat` in front of the agent socket and watch what connects.

## EC2 Sandbox Sync Integration

**⚠️ IMPORTANT FOR AI AGENTS**: Only read this section if the user specifically mentions EC2 sandboxes, syncing with EC2, or working with "quin" instances. Otherwise, skip this section.

### Overview
EC2 sandboxes ("quin" instances) can be configured for bidirectional file sync with Avalir (desktop) using Tailscale VPN and Syncthing. This allows seamless development with automatic sync of `~/common`, `~/work`, and `~/CE` directories.

### Key Documentation Files (When Working on EC2 Sync)
- **[EC2-sync.md](EC2-sync.md)**: How the sync works: architecture, the live folder table, installation (v1.30.0 pinning), secrets, and automation options that were designed but never built. Consolidated 2026-09-18 from three now-deleted docs whose stale claims it flags inline, so don't resurrect those from git history.
- **[syncthing-troubleshooting.md](syncthing-troubleshooting.md)**: Troubleshooting guide for Syncthing sync issues
- **[ec2-sync-bootstrap.sh](ec2-sync-bootstrap.sh)**: Bootstrap script for new EC2 instances
- **[/export/proj/common/bin/sandbox-setup](/export/proj/common/bin/sandbox-setup)**: Local script to setup tunnels

### Private Files (When Needed)
- **[private/ec2-sync-credentials.md](private/ec2-sync-credentials.md)**: Current EC2 instance ID, Tailscale auth key, device IDs

### Quick Start for AI Agents

**Building a NEW quin? Stop and use [quin-rebuild-checklist.md](quin-rebuild-checklist.md)
instead of this list.** That checklist owns the new-instance path (Tailscale,
Syncthing, swap, journal cap, npm prefix) and points back at the tooling here.
The steps below are for working with an *existing* quin's sync.

If user asks about EC2 sandbox sync:
1. Read `EC2-sync.md` for how the sync is set up and what is verified current
2. Check `private/ec2-sync-credentials.md` for instance ID
3. Run `sandbox-setup <instance-id>` to establish connections
4. Access Syncthing UI at http://localhost:8388
5. If sync issues occur, consult `syncthing-troubleshooting.md` for diagnosis and solutions
6. For Claude Code: MCP servers are configured via project-scoped `.mcp.json` files
   - After initial sync, restart Claude Code to load the configuration
   - Authenticate with `/mcp` command if using OAuth services
7. New-instance setup (rescan interval, version baseline, and the rest) has
   moved to [quin-rebuild-checklist.md](quin-rebuild-checklist.md). Do not
   re-add it here: one home for that, so it cannot drift.

## Current Status

- **Haven crashed again (September 27 2026), full battery, loading WebGL map
  sites in ungoogled-chromium:** silent power-off at 23:21:11 PDT (last
  viv-mon line) after ~27 days up. From browser history against viv-mon:
  Here WeGo, opened in ungoogled-chromium at 23:17:49 after failing in
  Vivaldi, drove `pkg=` to **50.4W over ~6 s** and was survived; MapQuest,
  opened there at **23:21:04**, burst to 42W and the log stops 7 s later.
  Ungoogled-chromium has no `--disable-gpu` guard, so these sites get real
  WebGL. Strong correlation, not deterministic: MapQuest loaded fine at 23:45
  after the reboot. The battery was 100% and idle, which rules out the
  bulk-charge (June 10) and depletion (Aug 31) legs. Mitigation under trial:
  a 25W PL2 cap, see the dated item at the top of [TODO.md](TODO.md).
  Findings along the way:
  - **viv-mon's log survives a crash**: it appends, so the pre-crash data sits
    right above the `=== Monitor PID=... started` line of the next boot.
  - **The 400MHz GPU cap is set but leaks:** `gt_max`/`gt_boost` read 400,
    yet `gfreq=` shows `act` at 600MHz in ~23% of active samples. Cause
    unverified; GuC SLPC holding its efficient frequency is the obvious
    suspect.
  - **There are two RAPL interfaces**, `intel-rapl:0` (MSR) and
    `intel-rapl-mmio:0`, and `summary:haven-rapl-cap-not-holding.md` looked
    only at the MSR one. thermald `--adaptive` manages PL1 on the MMIO side
    (10 – 15W live), so an MSR PL1 of 200W is not an exposure by itself.
  - Expect Vivaldi's stuck-splash symptom after a crash like this one (see
    "If Haven just crashed" #5): `vivaldi-media` was left at
    `exit_type: CrashedOnlyOnce`.

- **Phone SSH (ConnectBot) to Avalir failed, and toggling Tailscale on the phone
  fixed it (2026-09-25):** the ConnectBot entry is `buddy@<avalir-tailscale-ip>:8822`
  (Avalir's Tailscale IP). It failed with `connect failed: ECONNABORTED
  (Software caused connection abort)` from source `/::`. That is Android
  aborting the socket locally: Avalir's sshd and UFW logged nothing from the
  phone, while `tailscale ping pixel-4a` answered from Haven and Avalir, direct
  via `<pixel-lan-ip>`. Only that one peer was affected: the phone reached Haven
  over Tailscale (`<haven-tailscale-ip>:8822`) at the same moment. Likely stale
  per-peer state in the phone's Tailscale (consistent, not proven).
  **Next time, try the Tailscale toggle first.** LAN fallback: `<avalir-lan-ip>:8822`
  while on Karass (the home WiFi).
  - **Trap: "password rejected" on a hand-typed ConnectBot entry was really a bad
    username.** sshd logged `Invalid user buddy  from ...` (note the double
    space): the keyboard had appended a trailing space to `buddy`. Check sshd's
    log for `Invalid user` before suspecting the password. Password auth itself
    is enabled on both boxes (`PasswordAuthentication yes`).

- **KDE Connect clipboard sharing now works Avalir <-> Haven; the blocker was
  Avalir's firewall (2026-09-09):** Avalir showed **no devices at all** while
  Haven had worked with the phone for ages. `kdeconnectd` was healthy on both
  (listening UDP+TCP **1716**, `DISPLAY=:0` under MATE/X11); the entire
  difference was UFW. Haven had `1714:1764/tcp`+`/udp` open, Avalir had **no
  rule for the range at all**, so default-deny-incoming dropped every discovery
  broadcast before `kdeconnectd` ever saw it. Fixed with `ufw allow
  1714:1764/tcp` + `/udp` on Avalir, scoped `Anywhere` to match Haven. Verified
  functionally rather than from config: a sentinel copied on one box appeared on
  the other within ~4 s, both directions.
  - **`private/network-details.md`'s firewall section was stale in BOTH
    directions**, which is what made this look like a firewall non-issue at
    first. Re-verify with `ufw status verbose` rather than trusting it.
  - **Trap: `xclip` over `ssh` hangs the session.** It forks and keeps running
    to own the X selection, holding stdout open, so
    `ssh host '... | xclip -selection clipboard'` never returns and looks like a
    KDE Connect failure. Redirect the remote side (`>/dev/null 2>&1 &`).
  - **Phone -> desktop clipboard is NOT automatic, and that is Android, not a
    misconfiguration:** Android 10+ forbids background clipboard reads, so the
    user taps "Send clipboard" on the phone. Desktop -> phone is automatic.
    (Known platform restriction, not verified here.)
  - **Zadash is deliberately not a peer:** `kdeconnect` is installed but
    `kdeconnectd` is not running, and per the user (2026-09-10) it is only a
    file-versioning server now, so there is never a reason to send a clipboard
    there. Do not "fix" it. Haven's stale pairing for the old Pixel 4a
    (`65703ee7...`) was unpaired 2026-09-10.

- **ISP is Flume fiber, not Spectrum, and the house is double-NATted
  (2026-09-02):** Docs said "Spectrum ... via coax" for an unknown length of time;
  it is **Flume fiber** now. Also established: the Flume gateway's router
  (`192.168.1.254`) **is** in the path, with the Eero holding a private WAN lease
  (`<eero-wan-ip>`) behind it, so there are two layers of NAT. The user believed
  the Flume router was unused, so do not take that framing at face value.
  IPv6 is ULA-only with **no default route**, i.e. not actually working despite
  older "IPv6 enabled" wording. Corrected in
  [home-network-description.md](home-network-description.md).
- **House-wide "sites partially load then stall", traced to Cogent transit
  (2026-09-02):** Not a local fault, and **not something a router or modem reset
  can fix**: 60 – 90% packet loss to any destination routed via Cogent's
  `154.54.x.x` backbone, while the LAN and the first external hops were clean at
  0% loss. Flume rides directly on Cogent. Full diagnosis, the reusable
  working-vs-failing `mtr` comparison method, and the trap of misreading
  intermediate-hop ICMP loss as real: `summary:flume-cogent-transit-loss.md`.
  Recheck/report item in `TODO.md`.
- **Avalir subwoofer bass tamed; the control was hardware all along (2026-08-30):**
  Bass was felt through the structure even when the music was inaudible, and no
  software layer owns the knob: the ALSA codec, the volume applet, and a
  subwoofer channel are all dead ends (evidence in the Audio entry above and in
  the summary; do not re-investigate them). The control is the **Logitech Z407's
  wireless dial**, which had flat batteries; fixed by replacing them and cutting
  bass a notch. Sub is on an interim cardboard box; the durable isolation build
  is captured in `TODO.md`. See `summary:avalir-subwoofer-bass.md`.
- **`$DATAPRINTERRC` is now set in every interactive tcsh (2026-08-05):** there is
  no `~/.dataprinter` any more. `rc/dataprinter` moved to `conf/dataprinter-1.x`
  and the pre-1.0 format came back as `conf/dataprinter-0.x`; `rc/tcshrc` sets the
  1.x file as the default and `local/avalir/rc/tcshrc.local` repoints it at the
  0.x file when cwd is `$CEROOT` or below. This fixed a ~2.7-year-old warning
  from every CE Perl script. **If you are touching `rc/tcshrc`, `tcshrc.local`,
  or makeln's `rc/` loop, know that the ordering is load-bearing** (default
  early, repoint later via the `.tcshrc.local` source) and that DP 0.x rejects a
  symlinked, group-writable, or not-owned-by-you rc file with three *different*
  warnings. Details, plus the `$SHELL`/`vc shell-complete` trap that broke shell
  startup mid-session: `summary:dataprinter-rc-version-split.md`.
- **Haven notification popups silently dead for 31 hours; guard reworked into a
  self-heal (2026-07-29):** Avalir was blinking but no zenity alert fired on
  Haven. Cause: an alert popup created 2026-07-27 18:35 never got its
  always-on-top/all-workspaces pinning, so it sat **invisible** on a non-current
  workspace (marco unmaps those) while still matching the crontab's
  `xdotool search --name URGENT` don't-stack guard, which short-circuited the
  check every minute thereafter. **The fingerprint is an `URGENT` window with an
  empty `_NET_WM_STATE`**; one `xprop` identifies a recurrence instantly. The
  pinning lost a race only tens of milliseconds wide (`wmctrl` sees only
  `_NET_CLIENT_LIST`, which lags the raw X tree `xdotool` walks) on a night when
  zenity took 2.9 s merely to exec against a hardcoded `sleep 1`; nothing was
  logged because `PerlX::bash` does not die on nonzero exit without `-e`, and
  `wmctrl -i -r` returns 0 even for a dead window id. Fixed in
  `bin/monitor-notifications`: the guard moved out of the crontab into the script
  where it **re-pins an existing alert every tick** (so invisibility lasts <=60 s),
  the window is awaited via the WM client list instead of a fixed sleep, and
  pinning is applied **by window id** and **verified** with retries (a latent
  first-match bug also fixed: `wmctrl -r <title>` hits only the first match while
  `xdotool search` hits all). Full post-mortem, reusable diagnostics, and the
  testing traps: `summary:claude-notify-system.md`.
- **Avalir xdg-desktop-portal 7 GB swap blowup traced to a marco respawn loop
  (2026-06-23):** A low-memory episode showed `xdg-desktop-portal` (PID 3867,
  ~200-day uptime) holding **~7 GB of swap** -- a process the user had never seen
  on `topswap` in ~7 years. Root cause was NOT the portal (binary unchanged since
  2022): a **marco respawn loop firing ~18x/sec** flooded the session D-Bus with
  connect/disconnect churn (`NameOwnerChanged`), and the portal -- which tracks
  every client connection -- leaked a sliver per event, compounding to ~7 GB. The
  loop: the "Reset Window Manager" panel launcher ran a bare `marco --replace`,
  creating an unmanaged WM that fights mate-session's managed WM slot; each
  mate-session relaunch exits *cleanly* ("already has a window manager"), so the
  crash-throttle never trips and it loops. Dormant for months, it ignited
  ~2026-05-29 after a marco crash (coredump in `meta_display_set_cursor_theme`).
  Collateral: `~/.xsession-errors` had grown to **15.4 GB** (~567 MB/day). Fixes:
  restarted the portal (reclaimed ~7 GB swap); `pkill -x marco` to break the loop
  (the SIGTERM trips mate-session's throttle so it backs off -- note mate-session
  does NOT auto-respawn marco, which is why the manual launcher exists at all);
  truncated the 15.4 GB log (~15 GB disk back). Durable fix: new **`fix-wm`**
  (`root/sbin/fix-wm` -> `/usr/local/sbin/fix-wm`) does signal-kill-then-replace
  so it never hands mate-session a clean exit to chase; the panel launcher and
  `bin/dtop-gaming` both repointed at it. See
  `summary:avalir-marco-respawn-loop.md`.
- **Avalir trackball lag diagnosed to the 2.4GHz link (June 10-17 2026):**
  The MX Ergo trackball intermittently freezes then jumps "halfway across the
  screen." It is a Logitech **Unifying** (2.4GHz proprietary radio) device, NOT
  Bluetooth despite the "USB receiver" framing. Confirmed the fault is on the
  wireless link the receiver hides from the OS: during live episodes solaar
  read the device `offline` while actively in use, the kernel logged zero
  USB/HID events across 186 days uptime, the receiver never autosuspended, and
  battery is healthy (90%). Buffered-then-flushed motion = the jump. **Monitor
  PROVEN: `~/oneoff/trackball-mon` caught its first full episode 2026-06-17**
  (15:24-~15:29, signature reconfirmed). That episode cleared two suspects:
  **Bluetooth** (lag recurred with BT soft-blocked -> exonerated, BT re-enabled
  2026-06-17) and **Avalir's own WiFi** (radio off). A `powertop --auto-tune`
  udev storm seen during episodes is a symptom (a 2023 Juno rule firing on the
  trackball's `hidpp_battery_0` power_supply device), not a cause. Root cause
  still open and now narrowed: the user confirms NOTHING changed on Avalir's
  side ~Jun 9-10 and the Haven-trackball arrangement is long-standing, so the
  trigger is likely external RF or intermittent link-hardware degradation.
  **Haven-mouse test COMPLETE 2026-07-07: M570 EXONERATED** -- with Haven's M570
  permanently moved to the den (3-4 rooms away) since 2026-06-17, trackball-mon
  still caught a full signature-confirmed JUMP cluster on 2026-06-23, so the jumps
  recur without it. Root cause remains open, now down to two hypotheses: external
  RF interference or Avalir's own Unifying link-hardware degrading. See
  `summary:avalir-trackball-lag.md` and TODO.md.
- **Haven crashed again (June 10 2026):** Silent power-off at 14:53 PDT after
  ~6 days uptime, during video playback (vivaldi-media) over NoMachine on
  office-ac. **Three legs stacked** (remove any one and it likely doesn't crash):
  (1) battery was at **16% discharging** when plugged in at 14:26, triggering a
  hard ~21W constant bulk-charge that ran through the crash; (2) video-over-
  NoMachine sustained CPU+iGPU load (pkg peaked 27.86W >PL2); (3) the known-flaky
  office-ac adapter couldn't supply the ~48W combined draw. Sustained-load crash,
  NOT the June-4 sub-ms GPU transient. **Key correction (user caught my first-pass
  error):** vivaldi-guard worked correctly -- vivaldi-media DOES route through it
  (panel launcher, with --disable-gpu injected) and ran continuously for days (no
  restart; the "07:33 launch" was a viv-mon log rotation). The GPU load is NOT the
  browser (its GPU was disabled) but the display path --disable-gpu can't touch:
  **marco compositing (on) + NoMachine nxnode capturing/encoding the framebuffer
  at realtime priority**, recompositing the video region every frame. Mitigations
  (best leverage first): switch office charging to **office-usb** (avoids suspect
  adapter, lower bulk-charge wattage); don't run battery to ~16% before plugging
  in; TLP GPU freq cap for AC-event durability; hardware fix (battery is leg #1)
  remains the real lever. See `summary:haven-jun10-video-crash.md`.
- **Haven crashed (June 4 2026):** Silent power-off at 17:00:43 PDT after
  ~12d 13h uptime. GPU ramp (300→1083MHz) triggered by ungoogled-chromium restart
  during video call setup -- a light profile; workload size is irrelevant, any
  GPU wake-from-idle ramp now crashes the box. RAPL cap was in place but can't
  catch it: pkg peaked at only ~24W (within PL2); the killer is the sub-ms GPU
  inrush transient. Mitigation: GPU frequency cap (`gt_max_freq_mhz` +
  `gt_boost_freq_mhz` = 400) in termstart -- VERIFIED holding 2026-06-09, ~5
  days up with no crash; kept at 400 (no sluggishness reported). NOTE after June 10
  crash: gfreq=600/600 readings during ACTIVE GPU work are real, not just RC6
  artifacts -- the 600/0 RC6-idle readings are still artifacts but active-decode
  600/600 readings require attention. Side findings: May 17 cron-revert mystery
  solved (timeshift rewrites its own cron files); keymap mechanism #2 = ECOXGEAR
  Bluetooth connects (on-demand reproducer now available). Hardware intervention
  (battery + repaste + cap inspection) remains the real fix -- 2026-08-03 re-check.
  See `summary:haven-jun4-gpu-ramp-crash.md`.
- **`show-desktop` duplicate-session heisenbug diagnosed + fixed** (May 28 2026):
  The intermittent bug where `Ctrl+Alt+Up/Down` would *sometimes* launch a new
  NoMachine session instead of focusing the existing one (no discernible pattern;
  "3 times in a row then fine then again") was root-caused to `xdotool search
  --name` aborting on a **fatal `BadWindow` X error**. `xdotool search` walks the
  whole X window tree; if any transient window is destroyed mid-walk, it exits
  with empty output, which `show-desktop` misread as "no existing session" →
  duplicate launch. Reproduced live at ~50% failure; `wmctrl -l` found the same
  window 10/10. Fixed by switching existing-session detection from `xdotool
  search` to the `wmctrl -l` list the script already fetches (reads
  `_NET_CLIENT_LIST`, no tree walk, race-immune). The temporary decision-logging
  instrumentation (`dbg()` to `~/local/log/show-desktop.log`, host-local) confirmed
  the fix (405 invocations over 3 weeks, zero spurious `NO MATCH`) and was REMOVED
  2026-06-18 alongside the sibling `pidgin_restore` fix for the same race; the
  `wmctrl` detection stays. NOT the same as the
  May 11 NoMachine-9.x title-order fix (`c49dbed`), which addressed an *every-time*
  failure. See `desktop-switching-shortcuts.md`.
- **Phone music + ordered playlist sync working** (May 27 2026): Established a
  reusable workflow for pushing music to the Pixel 4a's "Music Player" app
  (`mp3.music.download.player.music.search`) over `adb`: `adb push` into
  `/sdcard/Music/<sub>/` then `content call ... scan_volume` to index (titles from
  ID3 tags). Replicated `/export/music/tracklists/gaming/peaceful.m3u` (21 tracks)
  as an in-app playlist. The app keeps playlists in a root-only private DB (no m3u
  import, ignores MediaStore playlists); all non-root DB-write paths are dead on
  Android 13 (`run-as` not debuggable, `adb backup` returns an empty archive, no
  exported provider). It worked anyway because the playlist's track ORDER had been
  cloud-restored into the app's DB from the old phone — "select all → add to
  playlist" landed the songs in the remembered order. New playlists (not on the old
  phone) still need a workaround. See `summary:phone-music-playlist-sync.md` + TODO.
- **Keypad-colon mapping investigation** (May 26 2026; stopgap PROVEN, durable fix
  DEFERRED 2026-06-09): Haven's Shift+keypad-`.` = colon mapping intermittently
  reverts to default. Root keycode confirmed as **91** (`<KPDL>`, standard) — *not*
  the long-assumed 129 that derailed earlier work. Mechanism #2 is identified (every
  ECOXGEAR Bluetooth connect recompiles the keymap); the silent mechanism #1 is still
  unknown. The `keymap-mon` self-heal stopgap (auto-reapplies `xmodmap` on a detected
  wipe) **caught and fixed a real wipe on 2026-06-06 in ~1s**, so the durable
  TWO_LEVEL/XKB fix is deferred until the wipe recurs *despite* the stopgap or NumLock
  fragility starts biting. **If Haven just crashed, the watcher died — restart it**
  (see [keypad-colon-investigation.md](keypad-colon-investigation.md)). Boot-time
  loading is already handled by `termstart-common` (commit `75cea2a`).
- **Avalir Vivaldi 6.1 → 7.9 upgrade complete** (May 26 2026): Mirrored Haven's
  upgrade — `vivaldi-stable` 6.1.3035.302 → **7.9.3970.67**, `apt-mark hold`ed to
  avoid drifting to the new **8.0** "Unified" redesign (deferred; revisit via a
  throwaway profile/`vivaldi-snapshot`). Vivaldi Sync had already carried Haven's
  theme + tab position + the CSS-mods folder pointer, but **not** the per-device
  `chrome://flags/#vivaldi-css-mods` enable flag (flipped manually; CSS was
  effectively already loading via the in-place upgrade's pre-7.7 carryover).
  Caught & fixed a latent bug affecting **both** machines: a stale `custom.css`
  rule painted the bookmark bar dark (`--colorBg`) under "color behind tabs" —
  now unified with the purple chrome (Haven gets it on next restart). No hardware
  mitigations needed (desktop). Tabs Backup & Restore here is intact-but-disabled
  (not pruned like Haven). Pre-upgrade profile snapshot was kept at
  `~/.config/vivaldi.bak.pre-7.9` (4.1 GB); **relocated 2026-06-03** into the
  synced backup share at `/export/backup/snapshots/config/avalir-pre-7.9-20260526/vivaldi/`
  (Haven's own pre-7.9 snapshot likewise moved to `.../config/haven-pre-7.9-20260508/vivaldi/`).
  See `summary:vivaldi-7.9-upgrade-and-haven-instability.md` ("Avalir
  Upgrade — Outcome" and "Post-Upgrade Tab-Stacking Behavior Changes").
- **Phone replaced; SwiftKey downgraded** (May 25 2026): New Pixel 4a (same model — `sunfish`) replaces previous unit. Tailscale node renamed `google-pixel-4a` → `pixel-4a`, IP `<old-pixel-tailscale-ip>` → `<pixel-tailscale-ip>`. Old node still in admin console pending manual removal (see TODO). USB debugging authorized for Haven, so `adb` workflows are available going forward. SwiftKey downgraded from Microsoft-era 9.12.29.12 to pre-acquisition **7.0.0.15** via adb sideload (APK at `/var/install/`); installer registered as `null` to block Play Store auto-update. Note: Pixel 4a is past Google's EOL (final firmware `TQ3A.230805.001.S2`, security patch 2023-08-05) — no further OS updates available. Full reinstall procedure in `private/network-details.md`.
- **Automox-on-Linux push deflected; personal credentials vault established** (May 20–22 2026): Ops asked the user to run an Automox endpoint-management installer on Avalir. Analysis (artifacts at `/var/install/`) showed the agent runs as root with zero systemd sandboxing, bundles Meta's `osqueryi` for full-OS introspection, executes cloud-pushed "DCU" remediation scripts as root, and (crucially) gains lateral-movement capability via Avalir's stored personal SSH/GPG keys and Tailscale tailnet membership. After conversation, ops scoped the install to MacOS-only and excluded Linux boxes. Independent of the install decision, plaintext personal credentials in `/export/personal/Dropbox/sensitive/` (Syncthing-replicated for years) were migrated into an age-encrypted vault at `/export/personal/crypt/` using the identity-file pattern (single prompt per session for decrypt; re-encrypt is non-interactive via recipient pubkey). Original `Dropbox/sensitive/` plaintext tree wiped after diff verification; Syncthing propagated the deletion across personal nodes. Avalir is on a trajectory to **work-only**; Haven becoming personal-primary. Remaining: B2 cloud leg for `crypt/` (separate bucket + key to avoid circular dependency), credential rotation, migrate personal SSH/GPG identity off Avalir. See `summary:automox-deflect-and-crypt-vault.md`.
- **Fire-evac cloud backup complete** (May 19–23 2026): During a shelter-in-place fire warning, triggered a comprehensive B2 backup of all at-risk machines; all queues drained by May 23. Avalir (~450 GB), Nakama (~650 GB incl. /share/archive), Zadash (.stversions ~200 GB + camera-bak ~56 GB). New bucket `barefoot-encrypted` holds rclone-crypt credentials. B2 keys + crypt passphrase in `/export/personal/Dropbox/sensitive/` (Syncthing-replicated to Haven). Recovery procedure: [fire-evac-recovery.md](fire-evac-recovery.md). Nightly `~/.purple` snapshot to `nakama:/share/incrementals/avalir/purple/YYYY-MM-DD/` configured (cron in `conf/crontab/avalir.cron`, script `bin/purple-snapshot`). Remaining: Nakama→B2 nightly rclone cron, `~/.config/` cleanup, remaining survey gaps — see TODO.
- **NAS Migration Complete**: QNAP Nakama (TS-364) deployed and operational (August 2025)
  - Single 4TB disk configuration with snapshot support
  - SSH/rsync access configured with key-based authentication
  - Backup directories created at `/share/backup`, `/share/archive`, `/share/personal`, `/share/proj`, `/share/work`
  - Daily IHM (IronWolf Health Management) scans running at 03:29 AM
- **EC2 Sandbox Sync**: Operational with Tailscale + Syncthing (September 2025)
  - Proof-of-concept complete, semi-automated setup available
  - See EC2 Sandbox Sync Integration section if working on this
- **Haven GPU/Crash Issues Resolved** (February 2026): Kernel upgrade from 6.1-oem to 6.8-generic fixed the i915 GPU driver bugs causing crashes. Haven now runs modesetting + iris + glamor with proper hardware acceleration. See `summary:haven-kernel-upgrade-and-gpu-fix.md` for details.
- **Haven NoMachine + Vivaldi Combo Still Crashes** (April 2026): Kernel fix raised the crash threshold but didn't eliminate it — running Vivaldi's heavy GPU load while NoMachine streams the display is still beyond this hardware's margin. Mitigated by `~/common/bin/vivaldi-guard` wrapper on Haven's Vivaldi panel launchers, which refuses to launch Vivaldi when a NoMachine session is active. Same session fixed an unrelated `/export` mount failure caused by NVMe probe-order flip vs. hardcoded device paths in fstab. See `summary:haven-fstab-uuid-and-vivaldi-guard.md`.
- **Haven Crashes Now on Routine Load** (May 2026): Crash threshold has dropped further — Vivaldi 7.9 launches and even bare `termstart` now trigger silent power-offs without GPU bursts or NoMachine. Pattern points to mainboard component aging (VRMs/decoupling caps). Hardware intervention (battery replacement + CPU/GPU repaste + visual cap inspection) pending. Limp-along: Vivaldi must launch from terminal with `--disable-gpu`; Docker/Insync disabled; CPU governor on powersave; suspend rather than reboot. Same session: Vivaldi 6.1→7.9 upgrade succeeded; CSS modding migrated from `/opt/vivaldi/`-patch style to the official `chrome://flags/#vivaldi-css-mods` + Custom UI Modifications folder approach pointing at `~/common/vivaldi-patch/`. See `summary:vivaldi-7.9-upgrade-and-haven-instability.md`.
- **Haven Limp-Along Made Persistent** (May 11 2026): Another silent power-off after a 3-day uptime — the longest since May 8, confirming the limp-along config works. Made persistent and idempotent: forensic monitor relocated from lost `/tmp/viv-mon2.sh` to `~/local/bin/viv-mon` with 50 MB log rotation; `termstart` now sets the powersave governor and auto-starts the monitor (gated by pidfile); the touchpad applet got `off`/`on` startup modes and `termstart` passes `off`; `bin/vivaldi-guard` now injects `--disable-gpu` automatically on Haven. Only new software variable since May 8: NoMachine self-updated `8.22.1→9.5.7` on May 9 — flagged for watch, not yet downgrading. See `summary:haven-may11-monitor-relocation-and-mitigation-hardening.md`.
- **Haven Crash Triggered by Daily Timeshift Snapshot** (May 17 2026; May 23 follow-up: both live-config mitigations failed silently): Silent power-off at 05:00:33 PDT after a 3.5-day uptime. First crash in the May series where post-May-13 viv-mon data + journalctl together identify a *specific* proximate cause: the daily Timeshift snapshot creation fired by the hourly `--check` cron at 05:00:01. Crash signature cleanly rules out thermal (peak tz4 = 61°C), GPU (rc6 *rose* through failure, gfreq returned to 300MHz after a one-sample blip), and user activity (tp=off, load=0.25 just before the trigger). viv-mon's own poll cadence stretched from 264ms to 2.9s over the final 30 seconds — CPU/IO starvation, not thermal. The 02:00/03:00/04:00 lightweight `--check` fires all produced ~1-second bursts and recovered cleanly; 05:00 was where the daily-snapshot logic actually creates a new rsync copy. **Crash analysis still stands. Both live-config mitigations did not.** (a) The `ionice -c3 nice -n 19` wrapper added to `/etc/cron.d/timeshift-hourly` at 13:48 PDT on May 17 was reverted by an unknown actor 12 minutes later (file mtime is 14:00 PDT, byte-identical to the pre-edit backup; user confirms no manual revert; apt-history shows no timeshift package action). (b) The `/etc/timeshift/timeshift.json` exclusion rework that removed `/home/buddy/**` and added 26 targeted excludes is still in place but had **zero effect on snapshot contents** — Timeshift's RSYNC mode has hardcoded `/home/*` and `/root/*` excludes that override the user-supplied list. May 23 audit confirmed the latest snapshot's `/home/buddy/` is an empty directory and total snapshot size is unchanged at ~30 G. The `~/local/` + `~/.claude/` backup gap I claimed had been closed is still open. Neither failure has bitten us because the May 22 RAPL cap (PL1=20W, PL2=27W) covers the original crash risk independently. See `summary:haven-may17-timeshift-snapshot-crash.md` (now includes a "May 23 Follow-Up" section documenting these findings) and project `TODO.md` (three new entries for cron-revert investigation, `~/` inclusion path decision, and dead-exclusion cleanup). Hardware intervention (battery + repaste + cap inspection) remains the pending big lever.
- **Haven Suspend Drain + s2idle→S3 Fix** (May 18–23 2026): Haven went dead on battery during travel despite having been explicitly suspended before packing. UPower history showed steady 9–12W draw from 11:09 to 14:15 — the system was fully awake the whole time. Root cause: suspend entered `s2idle` at 11:08:54; the user closed the lid 36 seconds later while packing; `LID0` was armed as a wake source, so the lid-close interrupt woke s2idle immediately; MATE's lid-close action is `blank` (deliberately — carrying the laptop between rooms), so nothing re-suspended. Battery (then-40%-health, ~30Wh effective) drained in ~3h, critical-battery shutdown at 14:15, dead on arrival. Battery health is 40.5% of design capacity (3884/9600 mAh). Fix applied to `local/haven/bin/termstart`: `mem_sleep` forced to `deep` (S3) on session start, and `LID0` toggled disabled (idempotent guard). Also applied live. Both changes committed `67111d8`. **The "critical-battery shutdown" in this entry was itself a bug, diagnosed 2026-08-31**: UPower was set to `HybridSleep` but silently fell back to `PowerOff` because hibernation was impossible (980 MiB swap against 62 GiB RAM, plus Ubuntu's polkit vendor rule disabling hibernate). Fixed then; see `summary:haven-aug31-critical-battery-poweroff.md`.
- **Haven Critical-Battery Poweroff, and Hibernation Enabled** (Aug 31 2026): Battery ran flat; the machine powered off rather than suspending, and AC restored ~3 seconds into the shutdown could not stop it. Root cause was **two** stacked blockers: no hibernation-capable swap, and `com.ubuntu.desktop.pkla` disabling hibernate by polkit (which is why fixing the swap moved `CanHibernate` from `na` to `no`, not to `yes`). Fixed with **no reboot** by writing `/sys/power/resume{,_offset}` live while staging grub/initramfs for the next boot: 32 GiB `/swapfile` at `pri=100`, `resume_offset=72689664`, plus a `50-local.d` polkit override. `GetCriticalAction` now returns `HybridSleep`. UPower warning thresholds raised 20/5/2 → **35/20/12** (~9 min / 4 min / 2.5 min of real warning instead of 21 seconds), and a new `battery-warn-mon` watcher warns on minutes-remaining every 20 s. Battery health is now **31.2%** (2997/9600 mAh), down from 40.5% in May; replacement deliberately deferred. **Verified the same day by a full hibernate/resume round trip** from the Mint Menu: perfect restore (same desktop, tabs, a paused video still on its frame), proven a true resume rather than a cold boot by an unbroken boot ID and uptime across it. That test also established that **hibernating looks like a hang**: the screen darkens, the machine comes back on showing the frozen desktop and dead to input while it writes the image, then darkens again for real. So `termstart` now caps `/sys/power/image_size` at 8 GiB. See `summary:haven-aug31-critical-battery-poweroff.md`.
- **Haven Hibernation Validated in the Field, and a Double-Sleep Fixed** (Sep 1 2026): The whole chain ran **unattended** for the first time. UPower fired `hybrid-sleep` at the 12% threshold exactly as configured, and `battery-warn-mon` proved accurate in the field: it predicted 19.7 minutes at 21% and ran ~1.3 minutes optimistic. The `image_size` cap measured **~62 s**, not the ~30 s estimated. **Bug found and fixed:** the machine slept *twice*, because UPower and mate-power-manager both act at UPower's ACTION level without coordinating. Aug 31 had "fixed" that race by making MATE's action match UPower's, which does nothing since they both still act; MATE is now set to `nothing` in the new `local/haven/dconf-load-custom-overrides`. See `summary:haven-aug31-critical-battery-poweroff.md`.
- **Haven Double-Sleep Fix Confirmed, Second Unattended Field Test** (Sep 9 2026): A loose AC cord drained the battery; UPower fired `hybrid-sleep` at 17:53, the box slept in S3 ~3 hours, and charging resumed ~20:55 with an instant wake and **no LUKS passphrase**. Exactly **one** `hibernation entry`, so the Sep 1 double-sleep did not recur and MATE's `action-critical-battery=nothing` is holding; boot ID unchanged since 2026-08-31 proves resume rather than reboot; `GetCriticalAction` still `HybridSleep`. Image write ~65 s, matching Sep 1's ~62 s. The wake logged one new, self-recovered `xhci_hcd ... xHC error in resume, USBSTS 0x401, Reinit`, not investigated since nothing else misbehaved. Diagnosing it also produced the journal-timestamp trap now recorded under "Haven's battery" above.
- **Haven Double Crash + RAPL Bandage + AC-Mode Tracking** (May 22 2026): **Two silent power-offs in 15 minutes** — one at 17:07:23 after a 3 d 19 h uptime (browser-over-NoMachine), and one at 17:21:58, only 34 seconds into the recovery boot during termstart's own self-launching. Both deaths at the same threshold: CPU package power sustained ~30 W with peaks ~38 W, no thermal/GPU/IO component. Two new signals surfaced: (a) Haven has been firing ~18 spurious AC-online udev transitions per day for a week (user's actual plug-cycle rate is ~6/day), with three of them landing in the crash second of crash #1 — points at flaky AC adapter/cable/jack physical path; (b) crash threshold has dropped low enough that a routine boot's own activity crosses it. Three mitigations applied this session: termstart de-burst (~3.6 s of staggering sleeps between parallel launches); RAPL package-power cap (PL1=20W, PL2=27W on `intel-rapl:0`, written idempotently from termstart, vs. stock 200W/61W); new `ac-mode` tool (`common/bin/ac-mode`) with tcsh tab completion (`rc/tcshrc`) for tracking AC-event rate across charging methods (labels: office-ac / office-usb / office-both / den-ac). Initial den-ac measurement: zero AC events in first 10 minutes (vs. 0.75/hr office-ac baseline), too small to conclude but qualitatively favors office-side flakiness. Hardware intervention (battery + repaste + cap inspection) targeted for weekend if possible; RAPL cap is the bandage until then. See `summary:haven-may22-double-crash.md`.
- **Haven viv-mon Made Functional + NoMachine Profile Captured** (May 13 2026): Another silent power-off (workspace switch onto fullscreen video with NoMachine active). Investigation discovered that `viv-mon`'s `pkg=` and `gpu=` columns had been logging zeros the entire May 11→13 window — RAPL energy counters default to `0400 root` (PLATYPUS / CVE‑2020‑8694 mitigation) and the script silently fell back to 0. Fix: `termstart` now `sudo chmod a+r`s `/sys/class/powercap/intel-rapl*/energy_uj` at boot, and `viv-mon` was rewritten to pick RAPL subdomains by name (Raptor Lake has no GPU-only domain — `gpu=` was always `uncore=`, now renamed accordingly), probe the i915 DRM card path (`card1` because `simpledrm` claimed `card0`), add `gfreq=cur/act` + `rc6=Δms` columns from `/sys/class/drm/card1/`, add a `tp=on/off` touchpad-state column (via `xinput`), and emit a periodic `BROWSERS` snapshot line listing distinct browser profiles by their `--user-data-dir` basenames. Same session: full NoMachine usage profile captured and `xpra shadow` mode assessed as a possible replacement — assessment concludes **defer the swap** (crash data doesn't actually point at NoMachine, crashes happen without it, real root cause is hardware degradation, switching cost is non-trivial); revisit only if the next crash's new viv-mon data implicates the framebuffer-capture path. Open mystery: intermittent ~1-sec truncated audio for weeks, possibly correlated with browser sessions, probably unrelated but logged for future tracking. See `summary:haven-may13-vivmon-fix-and-nomachine-profile.md`.
- **Graymoor Setup In Progress** (April 2026): New headless server (Debian 13.2) to replace Zadash
  - OS installed; not yet connected to network
  - IP-KVM purchased: Sipeed NanoKVM Lite (E variant), pending assembly
    - 3D-printed case planned (Bambu Lab A1 printer available)
  - Next steps: assemble NanoKVM, flash SD, connect to office hub, configure SSH/Tailscale/Syncthing
- **Network Stability**: Core infrastructure stable with Tailscale VPN and Eero mesh WiFi

## Tools and Scripts

### qnap-mail-check
`aidoc/projects/home-network/qnap-mail-check` (Perl, core-only) -- summarizes
NEW QNAP/Nakama emails since the last check, so you don't re-read the whole
backlog each time. Reads the PERSONAL Gmail account through the Haven-only
`gmail-personal` CLI (see "Email Access" above); if run off Haven it re-execs
itself on Haven over ssh, so the creds never leave Haven. It drops the routine
noise (the daily IronWolf "IHM" disk-health scans and QNAP marketing) and
surfaces the actionable buckets: company **security advisories**, device
**Critical Log Alert**s, **storage** threshold alerts, **network** link drops,
and **power/reboot** events. The last-check time is tracked in
`private/qnap-mail-last-check` (gitignored, Syncthing-synced, so the pointer is
shared across boxes). Flags: `--no-update`/`-n` (report without advancing the
pointer -- the safe/read-only mode, put it first), `--all`/`-a` (also show the
suppressed noise), `--since DATE` (override the start; YYYY-MM-DD or epoch),
`--help`. Run bare (`qnap-mail-check`) for the routine "what's new" check. Could
be wired to cron later (core-only, so plain `perl` works -- no `launch-perl`
needed); for now it's run on demand.

### fix-wm
`root/sbin/fix-wm` (deploys to `/usr/local/sbin/fix-wm` via root's
`psync`+`makeln`, alongside the other `fix-*` scripts) -- safely restarts the
MATE window manager (marco). It does `pkill -x marco` (SIGTERM) **first**, then
`marco --replace`. The signal-kill is the whole point: an abnormal marco death
trips mate-session's crash-throttle so it backs off, instead of the runaway
~18/sec respawn loop a bare `marco --replace` triggers (which leaked
`xdg-desktop-portal` to 7 GB swap on 2026-06-23 -- see that Current Status entry
and `summary:avalir-marco-respawn-loop.md`). Guards on `$DISPLAY` (won't kill the
WM if it can't relaunch it) and verifies a WM returned. The "Reset Window Manager"
panel launcher and `bin/dtop-gaming` both call it. Note: mate-session does NOT
reliably respawn marco on its own, so `fix-wm` always relaunches it rather than
trusting mate-session to.

### bulk-charge-mon
Haven-local watcher (`local/haven/bin/bulk-charge-mon`, Perl, core-only) that
fires a desktop notification (via the D-Bus `Notify` method on `:0`, visible
locally and over NoMachine) when the battery starts **bulk-charging** -- drawing high charge
current, the load that stacked with video-over-NoMachine to crash the box on
2026-06-10. A near-flat then-40%-health pack bulk-charges at a constant ~20W; that
on top of the display load pushed the flaky office-ac adapter over its limit.

- **Detects**: `status=Charging` AND charge power >= 15 W (computed from
  `current_now * voltage_now` on `/sys/class/power_supply/BAT0`). Hysteresis:
  clears below 10 W (taper) -- prevents notification flapping.
- **Notifies**: a **persistent** critical-urgency bubble at onset (`expire_timeout
  0`, so it stays up the whole time it's bulk-charging -- you can't miss it by
  glancing late); its battery %/watts **refresh in place** as the pack climbs
  (re-`Notify` with the same `replaces_id` whenever the integer % moves, ~once a
  minute -- mate updates a same-id bubble quietly, with no re-pop, verified
  2026-06-11); when it tapers, that same bubble is replaced in place (the onset's
  notification id fed back as `replaces_id`) with a transient normal-urgency
  all-clear.
- **Why gdbus, not notify-send**: Haven's `notify-send` is libnotify **0.7.9**,
  which has neither `--print-id` (to capture the id) nor `--replace-id` (to
  replace a bubble in place) -- the two things the persistent-then-replace design
  needs. So the script calls the `org.freedesktop.Notifications` `Notify` method
  via `gdbus` instead (which returns the id and takes `replaces_id`). The first
  cut used notify-send and silently fired NOTHING -- every call died on `Unknown
  option --print-id` before sending -- so no bubble ever appeared until this was
  found and fixed 2026-06-11. Any other Haven desktop-notification code that
  needs an id or replace-in-place must use gdbus for the same reason.
- **Manual check**: `bulk-charge-mon status` prints a one-shot snapshot
  (`battery=.. status=.. charge=..W bulk-charging=YES/no`) using the same
  threshold; `tail ~/local/log/bulk-charge-mon.log` shows the on/off history.
- **Lifecycle**: launched pidfile-guarded from `termstart` (like viv-mon); dies
  on crash, restarted next session. Log: `~/local/log/bulk-charge-mon.log`.
- Polls every 20 s (bulk charge lasts many minutes, so onset latency <= 20 s).

### battery-warn-mon
Haven-local watcher (`local/haven/bin/battery-warn-mon`, Perl, core-only) that
gives real warning before the battery runs out. Built after the 2026-08-31
poweroff, where UPower's 2-minute poll skipped straight from 22% to 10% and left
2m24s of total notice.

- **Warns on minutes remaining, not percentage.** On a pack at ~31% health the
  gauge tracks down to ~25% and then collapses: the last 24% went in 5 minutes
  (13 s/point) against ~48 s/point higher up. Time-to-empty is computed from
  `charge_now / current_now` on `/sys/class/power_supply/BAT0`.
- **Thresholds**: warn at <=20 min, clear above 25 min (hysteresis, because the
  estimate is noisy as Haven's draw swings ~15 W idle to ~28 W under video).
- **Notifies**: persistent critical bubble (`expire_timeout 0`) whose countdown
  **refreshes in place** as minutes tick down, replaced by a transient all-clear
  on AC. Uses `gdbus` rather than `notify-send` for the same libnotify-0.7.9
  reason as `bulk-charge-mon`.
- **Manual check**: `battery-warn-mon status` prints a one-shot snapshot using
  the same threshold. Log: `~/local/log/battery-warn-mon.log`.
- **Lifecycle**: pidfile-guarded launch from `termstart`; polls every 20 s.
- Its `$ACTION_PCT` quotes what UPower will do; **keep it in sync with
  `PercentageAction` in `/etc/UPower/UPower.conf`** (currently 12).

### ac-mode
Tracks Haven's AC charging method against journalctl's `AC: Process` udev
events, to localize the ~18 spurious AC transitions/day surfaced by the
May 22 crash investigation.

**Status (2026-06-29): routine marking RETIRED.** The investigation this tool
existed for is closed -- the verdict is in (old office adapter confirmed flaky;
new DTK adapter clean at the floor; see the `spare-ac` note below). You no longer
mark every adapter switch. The tool stays for exactly one future case: **vetting
a genuinely new/unknown adapter** (e.g. `spare-ac` pressed back into service, or a
newly bought brick). To do that, drop a fresh mark, charge normally on it for
~1 week, then `ac-mode report '<mark timestamp>'` and read the new unit's row
against the den-ac control. Outside that, leave it alone: with no marking, events
just attribute to the last label, which is harmless since nothing reads the log
(no cron, no alert -- it was always manual).

**Usage:**
```bash
ac-mode <label>                 # shortcut for `ac-mode mark <label>`
ac-mode mark <label> [at <iso>] # explicit form (supports backdating)
ac-mode report [since]          # events/hr per mode, with in/out/bounce
ac-mode tail [N]                # recent events with mode annotation
ac-mode modes                   # dump full mode log
ac-mode labels                  # list valid labels
```

Valid labels: `office-ac`, `office-usb`, `office-both`, `den-ac`, `spare-ac`.
Each is a distinct physical unit fixed at its location (office barrel adapter /
office USB-C / both / den barrel adapter), except `spare-ac`: the old office
adapter retired 2026-06-15 (a Chicony, a different unit from den-ac), kept as a
roaming low-load spare and given its own label so any pinch-use never pollutes
the new office-ac adapter's data. **The 2026-06-15 swap test reached its verdict
2026-06-29: that old adapter is CONFIRMED flaky** -- after the swap, office-ac's
AC-transition rate fell from 19.9/day to 14.6/day (back to the common floor)
while the den-ac control held steady, so `spare-ac` is now a known-marginal
low-load/emergency spare ONLY (never for high-draw office video-over-NoMachine
or bulk-charging a low battery). See the "Adapter-swap verdict (2026-06-29)"
section of `summary:haven-may22-double-crash.md`.
Mode log lives at `~/local/log/ac-mode.log` (host-local, not synced).
Marking mechanics (for a vetting test per Status above): run `ac-mode <label>`
*immediately before* the plug action -- the mark defines the active mode for any
AC events that follow it. No need to mark anything when unplugging (the unplug
event correctly attributes to the prior mode, and no events fire during transit).

### mdless
Terminal markdown viewer (`bin/mdless`): thin wrapper around `mdcat`, chosen
over `glow` in the 2026-06 viewer trial (full diagnosis in the TODO Done
entry for 2026-06-04). The wrapper pins `--columns` to the real terminal
width (mdcat can't detect it through a pipe), filters out mdcat's
space-inside-italics bug, and pages via `$PAGER`.

`mdcat` itself is at `/usr/local/bin` on Avalir, Haven, and the quin;
install procedure for new machines is in `setup/local-packages.setup`
(tarball stashed in `/var/install/`), and new quins get it from the cheops
build script. Known cosmetic limitation: under GNU screen 4.x, italics
render as reverse video (screen translates SGR 3 → SGR 7; fixed in screen
5.0, so it goes away whenever the distro catches up).

Note: mdcat upstream (swsnr/mdcat) is archived/unmaintained as of 2025-01-10;
2.7.1 is the final release. So the pinned version is permanent (no upgrades
coming), the space-before-italics bug `mdless` filters will never be fixed
upstream, and if a future glibc ever bit-rots the binary we'd switch viewers
(glow is the fallback). Full detail in the TODO Done entry for 2026-06-08.

### splatmoji-extra-emoji
`bin/splatmoji-extra-emoji` (Perl, core-only) regenerates
`conf/splatmoji/extra.tsv`, the supplemental emoji database for the **splatmoji**
picker bound to `Super`+keypad-`+` on Haven and Avalir (MATE custom keybinding
`custom5`, action `/bin/splatmoji copypaste`).

**Why it exists:** splatmoji's bundled `en.tsv` is frozen at **Emoji 12.0
(2019)** and upstream has stopped releasing (the installed 1.2.0 came from a
hand-installed .deb, no repo behind it, so `apt` offers no upgrade). Everything
added since was simply unreachable from the picker. The generated file adds the
**934** missing emoji, built from Unicode's `emoji-test.txt` plus the CLDR
annotation data.

**Deployment**: `makeln` symlinks the whole `conf/splatmoji` directory in as
`~/.local/share/splatmoji/data/custom`, so the file is committed once and both
boxes get it through Syncthing. Verified live on both 2026-08-09.

**Recently-used list length** is `history_length` in
`conf/splatmoji/splatmoji.config`, which `makeln` links to
`~/.config/splatmoji/splatmoji.config` (the first place splatmoji looks, ahead of
`/etc/xdg/splatmoji/splatmoji.config`). Raised from the package default of **5**
to **25** on 2026-09-23; the history itself lives in
`~/.local/state/splatmoji/history`.

**Two traps worth remembering:**
- **A `.tsv` directly in `~/.local/share/splatmoji/data/` is silently ignored.**
  `/usr/bin/splatmoji` globs that directory as `data/**/*.tsv` but sets only
  `shopt -s nullglob`, never `globstar`, so `**` degrades to a plain `*` and the
  pattern really means `data/*/*.tsv`. Files must sit one directory down, which
  is the entire reason makeln links the directory in as `custom/` rather than
  linking the files into `data/`.
- **splatmoji concatenates its data files without deduplicating**, so anything
  present in both the bundled and the supplemental database shows up twice in
  the picker. The generator excludes the bundled set by default for exactly this
  reason; run it on a box that has splatmoji installed so that comparison is
  real. (The picker's history file duplicates entries too, but that is by
  design: recently-used pins to the top.)

**Known gap**: 74 of the 934 reference glyphs `fonts-noto-color-emoji` **2.038**
lacks and so render as boxes: Emoji 16.0/17.0 additions (🫆 fingerprint, 🪾
leafless tree, 🫩 face with bags under eyes) plus the 60 skin-tone permutations
of E17.0's "people wrestling". Font gap, not a data problem, and jammy-updates
carries **2.047** which should light most of them up (see TODO). The entries were
left in deliberately so a font upgrade fixes them with no regeneration.

Full detail, including the file format for hand-adding your own entries
(kaomoji, ASCII art, canned strings), is in `conf/splatmoji/README.md`.

### parse-nakama-alerts.pl
Parses QNAP Nakama email alerts to extract the actual alert messages from MIME-encoded emails.

**Usage:**
```bash
# Parse individual alert emails
./parse-nakama-alerts.pl "/path/to/alert-email.eml"

# Parse multiple emails
./parse-nakama-alerts.pl email1.eml email2.eml

# Verbose mode for debugging
./parse-nakama-alerts.pl --verbose email.eml

# Show summary of alert types (when processing multiple files)
./parse-nakama-alerts.pl --all *.eml
```

**Common Alert Types:**
- `[Storage & Snapshots] [IHM]` - IronWolf Health Management disk checks (daily at 03:29-03:30)
- `[Critical Log Alert]` - System critical events

## Key Network Details

- **ISP**: Flume fiber, transiting via Cogent (public IP is Cogent address space)
- **IP Range**: LAN is `192.168.4.0/22`, Eero at `192.168.4.1` (DHCP managed by Eero)
- **Double NAT**: Eero's WAN is a private `192.168.1.x` lease from the Flume
  gateway router at `192.168.1.254`. Both layers are live; the Flume router is
  not bridged or bypassed.
- **VPN Network**: Tailscale subnet for secure remote access
- **Primary User**: [see private/credentials.md] across all Linux systems
- **Security**: UFW firewalls on Linux systems, no external port forwarding
