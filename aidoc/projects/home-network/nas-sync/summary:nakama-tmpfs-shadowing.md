# Nakama `/share/incrementals` shadowed onto the tmpfs

**Found**: 2026-08-12, by the session diagnosing an unrelated Pidgin
notification-sound question on Avalir. `~/.purple` snapshots on Nakama were the
natural place to diff a historical `prefs.xml` from, and the snapshots turned
out to be missing every file that changes.

**Fixed**: 2026-08-12, same day, by the follow-up session.
**Severity**: silent backup loss, 2026-06-20 through 2026-08-12 (7 weeks).
**Data actually lost**: one day's version of Pidgin's `accounts.xml`. Nothing else.

This started life as a handoff doc; it was converted to a summary once the fix
landed. Everything below is verified, not planned.

---

## TL;DR

`purple-snapshot` wrote nightly backups into a **16 MB RAM disk** for seven
weeks. The destination filled up, so the runs failed; and because rsync died
partway through, the only files that ever landed were the static ones nobody
needs.

The fix was one symlink. The reason it mattered more than that: the failure was
**completely silent**, and the mechanism that caused it **re-arms after every
Nakama reboot**.

---

## Background: the `/share` tmpfs trap

On Nakama (QNAP TS-364), `/share` is a **16 MB tmpfs**. Real storage is
`/share/CACHEDEV1_DATA/`. Every visible top-level "share" is a *relative
symlink* into `CACHEDEV1_DATA/<name>`:

```
lrwxrwxrwx  /share/personal -> CACHEDEV1_DATA/personal
```

Create a directory at `/share/<name>` with plain `mkdir -p` and you get a real
directory **in RAM**. It looks fine, accepts small writes, and then produces a
baffling `No space left on device (28)` while `df` on the data volume shows
hundreds of GB free.

### Why this share, and only this share, broke

The tmpfs is wiped by every reboot, so *all* the share symlinks die at every
boot. QTS rebuilds them on the way up: but **only for shares it knows about**,
i.e. those registered in `/etc/config/smb.conf`.

`incrementals` was created by hand (`mkdir` on the data volume plus `ln -s`), so
QTS has no record of it and never rebuilt its symlink. Verified 2026-08-12:
`grep incrementals /etc/config/smb.conf` returns nothing, while `personal` and
every other working share is there with a `path = /share/CACHEDEV1_DATA/<name>`
stanza.

**That is the root cause, and it is the thing to remember.** A hand-made share
root on this NAS is a time bomb with a reboot as its trigger.

---

## What was wrong

```
drwxr-xr-x 3 nami everyone 4096 May 23 19:33 /share/CACHEDEV1_DATA/incrementals
drwxr-xr-x 3 nami everyone   60 Jun 20 03:00 /share/incrementals      <- tmpfs
```

`/share/incrementals` was a real directory on the tmpfs (Jun 20), shadowing the
correct one on the data volume (May 23). `df` showed `/share` at 16.0M/16.0M,
100% full, while the data volume had 555.8G free.

### Consequence 1: the runs failed, silently

`~/.logs/purple-snapshot-2026-08.log`, every night since ~2026-08-09:

```
rsync: write failed on ".../2026-08-12/accels": No space left on device (28)
purple-snapshot: FAILED rc=12
```

`purple-snapshot` logged the failure and exited nonzero, but it was a cron job
whose output went only to that logfile. **Nothing alerted.** That is the part
that turned a one-night bug into a seven-week one.

### Consequence 2: the snapshots were never usable anyway

rsync died partway through, so the transfer never reached the files that matter.
A tmpfs-era snapshot contained 748 static files (of 104,825) last modified
between 2014 and 2020, and none of `prefs.xml`, `accounts.xml`, `blist.xml`,
`accels`: precisely the four files that change.

The one exception was `2026-06-20`, the only run with no `--link-dest` target
and therefore a full copy. It got 756 files including all four before dying.

### Consequence 3: it was all in RAM

Nakama's uptime at diagnosis was 53d16h, putting its boot at 2026-06-20 ~02:00
and confirming nothing had been lost yet. Every snapshot from 2026-06-20 onward
would have evaporated on the next reboot: likely soon, given the pending
firmware update.

**Snapshots from 2026-05-23 through 2026-06-19 were on `CACHEDEV1_DATA`, real,
and complete.** That history was never at risk, and it is what let the Pidgin
session prove what had changed in its config.

---

## Timeline

1. **2026-05-23**: `/share/CACHEDEV1_DATA/incrementals` created by hand, plus the
   `/share/incrementals` symlink. Snapshots work correctly.
2. **2026-06-20 ~02:00**: the QTS firmware update attempt (5.2.7 to 5.2.9.3499)
   rebooted Nakama. That attempt **failed and reverted**, and is still an open
   item in the parent project's TODO. The reboot reset the tmpfs, destroying the
   symlink, and QTS did not rebuild it (see above).
3. **2026-06-20 03:00**: `purple-snapshot` ran. Its setup step was
   `ssh $dest_host "mkdir -p $dest_base"`, which cheerfully recreated
   `/share/incrementals` as a bare tmpfs directory. The directory timestamp
   matched this run exactly.
4. **2026-06-20 to ~2026-08-08**: snapshots accumulate in RAM, slowly filling
   16 MB. `--link-dest` hardlinking kept them small enough to go unnoticed.
5. **~2026-08-09 onward**: tmpfs full; every run fails.
6. **2026-08-12**: found, diagnosed, fixed.

---

## What was done (2026-08-12)

### Salvage

Contrary to the initial diagnosis, the RAM tree was not *entirely* worthless,
but nearly so. md5 comparison against the last good on-disk snapshot showed the
whole 16 MB contained exactly **one** byte-unique artifact: `accounts.xml` from
`2026-06-20`. `prefs.xml`, `blist.xml` and `accels` from that date were all
identical to `2026-06-19`'s, and everything else was duplicate static content.

That one file was preserved to
`incrementals/avalir/purple/2026-06-20.PARTIAL/` (with a `NOTE.txt` explaining
what it is, since it is deliberately *not* named like a snapshot). The other 53
directories were discarded, as they would otherwise sit in the series looking
like real snapshots to a future restore.

### The fix itself

```bash
rm -rf /share/incrementals
ln -s CACHEDEV1_DATA/incrementals /share/incrementals
```

Verified after: `/share` back to 0% used, 27 real snapshots plus the partial
visible through the symlink.

### Blast-radius sweep: clean

All 12 other shares (`music`, `personal`, `proj`, `rpg`, `work`, `camera`,
`backup`, `archive`, `homes`, `sync_hist`, `Public`, `Container`) still had
correct relative symlinks. `incrementals` was the only casualty.

**`/share/external` is not a shadowed destination.** It is QNAP's own stock
USB-mount tree: 17 empty `sda`-`sdq` stubs dated 2005/2006 from the factory
image, owned by `admin:administrators`. Leave it alone. (This was an open
question in the handoff version of this doc; it is now closed.)

### First post-fix run

Full copy (its `--link-dest` target was in the deleted RAM tree, exactly as
predicted), 29 seconds, 1010M, 104,858 files, all four changing files present,
on the data volume. Self-corrects to hardlinked deltas from the next night.

Incidental observation: `prefs.xml` is now 27 KB, against 12 MB on 2026-06-19.
That 12 MB file is most of why a 16 MB tmpfs filled at all. The shrink is
presumably a side effect of the Pidgin config work that found this bug.

---

## Prevention added

Three layers, because the symlink alone would just wait for the next reboot.

1. **`bin/purple-snapshot` no longer re-arms the trap.** The blind
   `mkdir -p $dest_base` was replaced by an assertion, run on *every* invocation
   rather than at setup, that the share root sits on the data volume:

   ```bash
   mount_point=$(ssh -n -p $dest_port $dest_host "df -P $dest_share 2>/dev/null | sed -n '2s/.* //p'")
   [[ $mount_point == /share/CACHEDEV1_DATA ]] || bail ...
   ```

   It aborts before touching Nakama. Tested against a bogus destination: bails
   correctly and creates nothing. All three of the script's control `ssh` calls
   also gained `-n` (see the stdin trap at the bottom of this doc); rsync's own
   `-e "ssh ..."` transport must *not* have it.

2. **`bin/nakama-share-check`** (new, in this project's `bin/`): sweeps *every*
   share rather than just this one, so the next casualty is caught whether or not
   anything is backing up to it. It derives the expected list from the data
   volume itself, so a new share is covered automatically; it also flags stray
   tmpfs directories with nothing behind them. Silent when healthy. Runs from
   Avalir's crontab every 4 hours (`conf/crontab/avalir.cron`).

3. **Failures are now visible.** Both scripts drop a notification marker that
   `bin/monitor-notifications` turns into the cross-host URGENT popup, and clear
   it when the condition goes away. That required generalizing
   `monitor-notifications`: it previously checked one hardcoded
   `/tmp/webcapture-notification-<host>.json`, and now globs
   `/tmp/*-notification-<host>.json`, so **any** producer can raise the popup by
   dropping a file with a `"message"` field. Backward-compatible with webcapture.

Detail stays in the logfile; the popup line is kept short, since it renders as a
single blinking line.

---

## Root cause closed: share registered (2026-08-12)

The user registered `incrementals` as a real QNAP shared folder through the web
UI the same day, pointed at the existing `CACHEDEV1_DATA/incrementals`. Verified
afterward:

- `/etc/config/smb.conf` now carries an `[incrementals]` stanza with
  `path = /share/CACHEDEV1_DATA/incrementals`, `recycle bin = no`, guest denied,
  and `nami` on the write list.
- All 29 snapshot dirs and 3.5G survived; `nami` can still write.
- QTS normalized the folder to `drwxrwxrwx nami:everyone` and added an
  `@Recently-Snapshot` entry, which is **exactly** what `personal`, `proj` and
  `archive` look like. Not a red flag: it is the registration taking effect.

### The evidence that registration is what matters

Symlink timestamps under `/share` make the boot-time rebuild visible. Nakama
booted 2026-06-20 ~02:00, and ten share symlinks share an identical
**2026-06-20 02:09** timestamp: created as a batch nine minutes into boot.
Every one of those ten is registered in `smb.conf`. `incrementals`, which was
not registered, is the one that did not come back.

So `incrementals` now sits in the same registry that demonstrably produced that
batch. **This is strong correlational evidence, not direct observation**: we
have not yet watched QTS create this particular symlink. The next reboot is the
real test, and `nakama-share-check` reports the answer within 4 hours either
way. Tracked in `TODO.md`.

**CONFIRMED by direct observation, 2026-08-27.** The 2026-08-26 20:31:46 power
loss rebooted Nakama, and `ls -l --time-style=+%F_%T /share` afterward shows
**twelve** share symlinks created in one batch at **2026-08-26 20:33:31**,
`incrementals` among them. So registration is indeed what matters, QTS rebuilds
from the registry `incrementals` was added to, and the "some other registry"
thread does not need pulling.

### Loose end noticed while verifying

`homes` has a `/share/homes` symlink but **no** `smb.conf` stanza: it is the
Samba home-directory root (`template homedir = /share/homes/DOMAIN=%D/%U`),
maintained by QNAP's home-folders feature through some other path. Its symlink
was refreshed at 2026-08-12 19:07 during the registration session. It is
currently correct and nothing needs doing, but it is a share whose survival
across reboots rests on a mechanism we have not identified. This is precisely
why the sweep checks *every* share rather than only the ones with a known
guardian.

**RESOLVED 2026-08-27: there is no such mechanism.** In the boot batch above,
`homes` is the *only* share missing: every other one carries the 20:33:31 boot
timestamp, while `homes` had to be recreated by hand at 2026-08-27 04:24:32 via
`../nakama-firmware-fix`. So `homes` is the one share QTS does **not** rebuild,
and because `~/.ssh/authorized_keys` lives under it, **every Nakama reboot
locks out SSH key auth** until someone restores the symlink interactively with a
password. That is the same failure previously filed under
`nakama-firmware-update-fixes.md` Issue 1 and blamed on firmware updates: the
firmware update was never the cause, the *reboot* was.

The lockout is self-masking, too: it takes out `nakama-share-check` (which treats
an unreachable NAS as non-alerting) and makes `purple-snapshot` mis-report the
cause, so the sweep cannot tell you what happened. Making `homes` survive a
reboot -- or moving `authorized_keys` somewhere QTS does not wipe -- is the real
fix, and is not yet done.

---

## Traps and things not to do

- **Do not `mkdir -p /share/<anything>` on Nakama.** That is the whole bug.
- **Use a relative symlink target** (`CACHEDEV1_DATA/incrementals`, not
  `/share/CACHEDEV1_DATA/incrementals`): it matches what QNAP itself produces.
- **`/share` at 100% full is expected to look alarming and is not, by itself, a
  storage problem.** It is a 16 MB RAM disk. Check the data volume separately
  before concluding anything about disk pressure.
- **Do not conflate this with the parent project's "Nakama 80% storage alert"
  TODO.** Different filesystem, different problem; fixing one does nothing for
  the other.
- The ssh target is `nami@nakama` on **port 2322** (already in `~/.ssh/config`,
  so a bare `ssh nakama` works). The remote login shell quoting rules from the
  parent `CLAUDE.md` apply: use a `bash -s` heredoc for anything with a pipe,
  semicolon or redirect.
- **`ssh` inside such a heredoc eats the rest of it.** Bit this session during
  testing: an inner `ssh` with no `-n` consumed the outer heredoc's remaining
  lines and they silently never ran. Use `ssh -n` for any ssh whose stdin you
  do not intend to feed.
