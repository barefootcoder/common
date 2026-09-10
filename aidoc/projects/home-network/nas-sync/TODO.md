# NAS Sync -- Outstanding Tasks

Deferred work for the [nas-sync](README.md) subproject. **The master sequence
is [roadmap.md](roadmap.md); run `bin/whats-next` to see the next action.**
This file holds items that don't slot cleanly into the phase order, plus dated
items.

This TODO is deliberately separate from `home-network/TODO.md` so NAS-sync work
doesn't churn that hot, multi-agent file. **Put new NAS-sync deferred work
here, not there.**

## NEXT GOAL: roadmap P4, the Nakama -> B2 sync

Chosen by the user 2026-09-09: **when they next say "let's work on the next todo" for
this project, this is it.**

It matters most because **there is no ongoing offsite backup at all right now**: the
fire-evac upload was one-time, so everything changed on Nakama since exists only on that
single non-RAID drive.

**Start with the blocker, not the cron.** The ⛔ item below is only half solved: Zadash
now ships **only** `.stversions`, so no *new* live mirror arrives, but the **~307G
already in Nakama's `sync_hist` is untouched** and a naive `rclone sync` would ship all
of it offsite. Clear that first (it also buys back ~307G on a volume at 81%), then
install the cron with a filter that keeps B2's `sync_hist` pure history by construction.

Settle two things before the first run: the per-share `sync` vs `copy` decision (D9 in
[b2-consolidation-plan.md](b2-consolidation-plan.md)), and tiering asymmetry, since
`rclone sync` would delete anything deliberately made B2-only.

## Outstanding

- **anytime**: **Decide the fate of `/var/tmp/b2-dedup-20260725` on Avalir (13 GB
  live).** Raised by the 2026-09-10 Timeshift space audit, which found it also
  costing 12.2 GB inside the snapshots. **The Timeshift half is handled**: the path
  is now excluded on Avalir and purged from every snapshot. What remains is whether
  the live copy stays, which is this subproject's call rather than the auditor's.

  The job itself is done: [b2-consolidation-plan.md](b2-consolidation-plan.md) opens
  with *"Status: COMPLETE 2026-07-29. All four stages executed. 1,982 GB permanently
  reclaimed"*, bucket re-measured at 3,031.8 GB afterward.

  **These files cannot serve as inputs to anything.** The `.lsf` / `.inv` /
  `.detail` / `.manifest` listings are point-in-time views of a bucket that this
  very operation then changed by ~2 TB, so follow-on work (the ~313G of Case B
  pairs, the `sync_hist` cleanup) has to re-list regardless. Their only value now is
  as an audit trail, and that is cheap to keep:

  | | files | size |
  |---|---|---|
  | bulk listings (`.lsf`, `.inv`, `.detail`, `.manifest`) | 63 | **12.3 GB** |
  | scripts + logs (`.sh`, `.log`, `.out`) | 44 | **9.5 MB** |

  **Recommendation: keep the scripts and logs, delete the listings**, which buys
  back 12.3 GB for a ten-megabyte record. Confirm with the user, and check nothing
  in the Case B work wants a specific manifest first.
  _(added 2026-09-10 by the home-network Timeshift space audit; see
  [scenario:timeshift-space-audit.md](../scenario:timeshift-space-audit.md))_

- **anytime (small)**: **`bin/whats-next` now takes ~16s, up from ~5s.** Its probe
  timeout had to go to 20s because Zadash's ssh handshake takes ~10.5s and the old
  `timeout 8` reported it DOWN every time. Correct beats fast, so the fix stands, but
  the five probes run **sequentially**: running them in parallel would make the total
  the slowest host rather than the sum, putting this back near 11s at no cost in
  accuracy. Worth doing if the wait grates. _(added 2026-09-09)_

- **⛔ URGENT (found 2026-09-08): the Zadash -> NAS version-history rsync has been dead
  for ~18 months, silently.** `local/zadash/bin/sync-hist-to-nas` still targets
  `taaveren:/volume1/sync_hist` (<taaveren-lan-ip>), the decommissioned Synology. It runs
  nightly at 01:37 per `conf/crontab/zadash.cron`, fails in ~3 seconds with `No route to
  host`, and writes that into `/var/log/rsync/` where nobody looks. **444 failed runs;
  last success 2025-03-17.** Nakama's `/share/sync_hist` is frozen to match: its
  top-level folders are stamped 2023 to 2025.

  **Why this outranks everything else open here:** all file version history now exists on
  **exactly one box**, and that box is the one the README calls unreliable hardware, at
  88% full (112G avail). `sync_hist`'s documented redundancy (authority + Nakama + B2)
  has been a single copy since 2025-03-17. It also means the B2 dedup work and the "make
  `sync_hist` be ONE thing" item below were both reasoning from Nakama and B2 figures
  that are really an 18-month-old snapshot.

  **Measured 2026-09-08.** Zadash `/srv/sync_hist` is 649G, of which `.stversions` is
  ~215G: `backup` 94502M, `personal` 65031M, `work` 37024M, `music` 21589M, `rpg` 1216M,
  `proj` 712M, `camera` 22M. The remaining ~434G is live mirror, i.e. precisely what the
  item below wants to stop shipping. Nakama has 554.7G free.

  **The fix is the design already agreed 2026-07-29**, so do it as one change:
  1. Repoint the script at `nakama:/share/CACHEDEV1_DATA/sync_hist`, port 2322, user
     `nami`. Verified 2026-09-08 that Zadash's own key authenticates there under
     `IdentityAgent=none`, i.e. the way cron will, so no key work is needed.
  2. Send **only** the `.stversions` subtrees (~215G, against ~202G already on Nakama),
     never the live mirror.
  3. **Make failure loud.** A silent 3-second failure into an unread log is the real root
     cause of an 18-month outage; a job that cannot reach its destination should alert
     the way `bin/purple-snapshot` and `bin/nakama-share-check` do.

  **RESOLVED 2026-09-08: version history reaches the NAS again.**
  `local/zadash/bin/sync-hist-to-nas` now targets Nakama, ships only `.stversions`, and
  takes `-n` for a dry run. The catch-up moved **14,362 files / 25.02 GB in 37 minutes**
  at ~11.3 MB/s, matching the 10.4 MB/s measured beforehand; Nakama went 554.7G to
  531.3G free. `backup` needed nothing, already identical at 41,142 files.

  **A property worth keeping:** post-transfer, Nakama holds at or above Zadash's file
  count in every folder (`personal` 11,203 vs 10,518, and so on). The surplus is correct
  and **must not be "fixed"**: the job never passes `--delete`, so Nakama accumulates
  every version Zadash ever wrote, including ones its *staggered* versioning has since
  thinned (staggered thins by density even at `maxAge=0`). That makes the NAS copy a
  strict superset of the authority box's own history. **Never add `--delete` here.**

  **Alerting, done 2026-09-09.** Migrated to the
  [ai-alerts](../ai-alerts/README.md) channel and registered in `jobs.conf` as
  `zadash`/`26h`, so it is covered on both axes: a run that fails alerts itself, and a
  run that stops happening at all goes stale and gets raised by the monitor.

  Proven rather than assumed, by pointing it at an unreachable NAS and watching the
  alert appear, then clear itself on the next real run. A dry run deliberately does
  **not** stamp the heartbeat, so `-n` cannot mark the job healthy on the strength of a
  test.

  **This supersedes the earlier plan to add a `monitor-notifications zadash` line** to
  `conf/crontab/haven.cron`: Haven never needs to poll Zadash for markers now. Do not do
  both.
  _(added 2026-09-08 while looking for the next-most-pressing task; alerting 2026-09-09)_

- **anytime**: **Finish roadmap P2b: Haven's `/var/tmp` is down to 14 G, not the
  target < 5 G.** The 60 G `synology-camera` chunk was reclaimed 2026-08-31 (see
  Done below), which took `/var` from 91 G to 32 G. What remains under
  `/var/tmp`: `avalir-backup` 3.9 G, `sandbox-test` 3.3 G, `nas-backup` 3.3 G,
  `braavos-backup` 2.2 G, plus smaller. All were flagged "deletable-after-review"
  in `roadmap.md` back in 2026-06, but **none has a `nas-reclaim` target**, so
  none has a written verification proving its contents are safe elsewhere. That
  is the actual work here: decide whether each is genuinely redundant and, if so,
  add it to `nas-reclaim`'s allowlist with a `verify_*` function rather than
  deleting by hand. Note `sandbox-test` and `braavos-backup` may be plain cruft
  rather than data (cf. the existing "both are cruft, not data" entry below).
  _(added 2026-08-31 after reclaiming the camera staging dir)_

- **⛔ BLOCKS ROADMAP P4 (the B2 sync cron) -- GOAL: make `sync_hist` be ONE thing** --
  **Do this BEFORE switching on the Phase 4 sync.** User's reasoning, 2026-07-29: if the
  cron runs first it ships ~307G of live-mirror duplicates to B2, which then have to be
  deleted -- and this mini-project established that deleting from B2 is slow, delicate,
  and requires a signed-off exception to a safety invariant. Cheaper by far to not send
  it. The user's stated ideal (2026-07-29):
  `sync_hist` should be *only* version history from syncing, and should live in one place.
  It currently isn't, and measurement shows why:

  | | `.stversions` (true history) | live mirror of the shares |
  |---|---|---|
  | B2 `sync_hist/` | 106,648 files / 270.66G | **1,356,196 files / 618.85G** |
  | Nakama `sync_hist` | 82,325 files / 202.35G | **306,431 files / 307.69G** |

  **This is structural, not a mistake:** Zadash is a Syncthing peer, so it must hold live
  copies of each folder, and `.stversions` is a byproduct of having them. The rsync to
  Nakama carried both. So it cannot be fixed at the source.

  **But neither B2 nor Nakama need mirror it.** Of the live-mirror portion, **343,281
  files / 263.46G are SHA1-identical to the corresponding share** (`music/`, `personal/`,
  `backup/`, ...), so both tiers are storing them twice. Plan agreed with the user
  2026-07-29, to be done later since the saving is modest:
  1. **Stop it at Nakama, not just B2.** Only `.stversions/` should reach the NAS in the
     first place -- it is at 80% capacity, so ~307.69G of live mirror there is the more
     valuable reclaim of the two. That means narrowing the Zadash -> Nakama rsync of
     `/srv/sync_hist` to the `.stversions` subtrees.
  2. **Phase 4 config:** sync only `sync_hist/**/.stversions/**`, so B2's `sync_hist/`
     *is* pure version history by construction.
  3. **One-time cleanup:** retire the 263.46G already duplicated in B2, and the
     corresponding live mirror on Nakama, via the usual Case C proof. ~$1.58/mo in B2
     plus ~307G of NAS headroom.

  **Handle with care:** 1,012,167 files / 204.91G of the live mirror is **not** in any
  share. That is presumably content deleted from the cluster since Zadash last synced,
  which makes it arguably the most valuable material in the tree -- the thing
  `.stversions` is meant to capture but which the live mirror caught instead. Do NOT
  sweep it as "not in the share". _(added 2026-07-29)_

- **anytime** -- `sync_hist` also still exists in more than one place besides the intended
  Zadash/Nakama/B2 chain: `archive/synology/sync_hist/` is a legacy copy (45,601 of the
  stage-4 survivors were found there). Part of the user's "should only live in one place"
  goal. _(added 2026-07-29)_

- ~~superseded~~ -- Phase A details for the stage-3 shares, retained for reference: hid
  **4,104,291 objects / ~1,654G** under `nakama/` on 2026-07-27.
  Per-share: `archive` 3,279,399 / 976.6G, `sync_hist` 387,818 / 474.0G, `homes`
  108,282 / 153.9G, `backup` 287,945 / 37.9G, `proj` 35,479 / 881.4M, `personal` 2,790
  / 6.5G, `work` 2,578 / 4.3G. All reported **0 skipped**. Purge each with its own
  manifest at `/var/tmp/b2-dedup-20260725/stage3-<share>.manifest`:
  ```
  b2-dup-prune --noaction --phase B --manifest <d>/stage3-<share>.manifest --allow-prefix barefoot-common/nakama/<share>
  ```
  `nakama/` had **zero** superseded versions beforehand, so everything hidden under it is
  ours and the purge cannot take collateral history.

  **Budget the time:** deletes run at ~80 objects/sec regardless of parallelism (B2
  rate-limits; 51/sec at 4 transfers, 79 at 16, 81 at 32). `archive`'s Phase A took just
  under 12 hours, so expect Phase B to be comparable. Run it detached, not in a session.
  _(added 2026-07-27)_

- **anytime** -- `nakama/Public`: 4 objects that the dedup protocol correctly refuses,
  because no top-level `Public/` exists for them to survive against. Per D5 these are an
  outright delete of machine-generated QNAP IHM telemetry, needing a decision rather than
  a proof. Trivial, but it is the one thing standing between `nakama/` and being fully
  retired. _(added 2026-07-27)_

- **anytime (DISASTER-RECOVERY RISK, found 2026-07-25)** -- Break the B2 recovery
  circular dependency. The recovery secrets (B2 keys, crypt passphrase) now live only
  inside `/export/personal/crypt/`, and that vault reaches B2 only
  *inside* `barefoot-common/personal/crypt/` -- the very bucket whose access key is
  sealed in the vault. So if no machine survives, **B2 is unreachable and the whole
  offsite backup is inaccessible.** `crypt/README.md` "Backup expectations" point 3
  explicitly prescribes the fix: put the bundle in a **separate bucket with its own
  independent application key**. Options: (a) do that, (b) also write the QNAP-NAS
  application key onto the offline backup alongside the passphrase, or (c) both. Also
  note the plaintext `Dropbox/sensitive/` tree the old procedure depended on is gone,
  so `fire-evac-recovery.md` step 0 was broken until corrected 2026-07-25.
  _(added 2026-07-25 during B2 dedup design)_

- **anytime (deferred by the user 2026-07-25: "possibly much later")** -- Resolve the
  ~115 duplicate pairs whose surviving copy has **no SHA1 in B2** (~180G: `archive` 51
  files/145.5G, `sync_hist` 62/32.3G, plus one each in `backup`/`personal`/`work`). No
  rclone version can recover those hashes (v1.74.4 tested and fails exactly as v1.53.3
  does), because `large_file_sha1` was never stored. **Approach agreed with the user:**
  since all 281 unhashed objects are top-level while **all 4,107,213 `nakama/` objects
  are hashed**, delete the unhashed "right place" copy and **promote the hashed "wrong
  place" copy** into its path, so the survivor carries an attested hash.
  Verification fallback, in preference order:
  1. **On Nakama** (the authority), `sha1sum` the source file and compare to the
     `nakama/` B2 copy's attested SHA1. ~180G read locally, no egress, ~30 min.
  2. `rclone cat <unhashed B2 copy> | sha1sum` to compare the two B2 copies directly:
     streams 180G, no disk needed, egress free within the 3x-storage allowance.
  Worth ~$1.08/month, so genuinely optional. See
  [b2-dedup-verification.md](b2-dedup-verification.md). _(added 2026-07-25)_

- **anytime (SECURITY, found 2026-07-25)** -- A config file on Nakama sits inside a synced
  share, so it reaches B2 along with everything else, and it carries credentials for more
  than one service. Needs relocating out of the share and one credential rotated; the
  Phase 4 cron must then point at the new path. **Details deliberately kept out of this
  tracked file** (`common` is pushed to a public GitHub repo, so naming the object and what
  it unlocks would be a pointer for anyone who gained read access another way): see
  `private/credential-exposure.md`. _(added 2026-07-25; specifics moved to `private/`
  2026-07-30)_

- **2026-06-22** -- Deep-archival B2 change-scan cost (part of roadmap P4): once
  the Nakama->B2 rclone job exists, measure how long an `archive` (~1.1TB)
  change-scan takes. Cheap -> nightly; slow enough to crowd active syncs ->
  weekly/monthly. _(added 2026-06-19)_

- **anytime** -- `incrementals` retention policy. `/share/incrementals/avalir/purple/`
  holds **2,829,858 files (18.9G)** because `bin/purple-snapshot` writes a *full* copy
  of `~/.purple` every night, so file count grows by tens of thousands nightly and
  never shrinks. It is absent from B2 today, so consolidation would newly push all
  2.83M objects. Recommend a retention window (keep N days) plus tarring each night's
  snapshot into a single file: that shrinks Nakama and B2 permanently. Decision D4 in
  [b2-consolidation-plan.md](b2-consolidation-plan.md). _(added 2026-07-25)_

- **anytime** -- Add `--survivor-prefix PREFIX` to `bin/b2-verify-survivor`, so a
  deliberately-B2-only tree can be named as an acceptable survivor. Needed to retire the
  **4,477 objects / 64.1G** of `avalir/` originals whose copies now live at
  `archive/snapshots/avalir-fire-evac/`: that tree is B2-only by design and safe from
  sweeping (D9 puts `archive` on `copy`), but the tool's "survivor must be Nakama-held"
  rule refuses it, so those rows come back `unproven_no_candidate`. Do NOT loosen the
  rule globally -- it is what stops a soon-to-be-swept object being accepted as a
  survivor. See [b2-dedup-verification.md](b2-dedup-verification.md) "A known gap".
  _(added 2026-07-27)_

- ~~**DONE 2026-07-27**~~ -- `b2-dup-prune --preview-then-run` reuses one fresh listing
  across the preview and the execution, instead of the `--noaction` pass and the real
  pass each re-listing independently (~22 min apiece for stage 2's 4.6M objects, ~31 min
  for stage 3's `archive`). Freshness is preserved, since the listing is seconds old at
  delete time; the human pause is replaced by `--max-skip N`, which aborts when an
  unusual number of rows fail re-verification (default `max(10, 5%)`). **Use it for
  stage 3, and pass `--max-skip` explicitly on the big shares**: the 5% default lets a
  3.28M-row manifest skip 163,981 before tripping, which is too loose to be an alarm.
  _(added and completed 2026-07-27)_

- **anytime** -- Add `--self-test` to `b2-dup-prune`, exercising every refusal branch plus
  a real delete against a throwaway B2 prefix, in the spirit of `nas-reclaim --self-test`.
  Specifically needed for the **`--max-skip` abort branch, which is currently untested
  end-to-end**: by the time it was written, every available manifest had already been
  executed, so test runs hit the earlier "nothing verified deletable" guard first. Its
  failure mode is benign (failing to abort just proceeds to delete the rows that did
  verify), but it guards a 1.8T operation and deserves coverage. _(added 2026-07-27)_

- ~~**DONE 2026-07-27**~~ -- `bin/b2-verify-survivor --victim-list FILE` takes an explicit
  set of bucket-relative victim paths instead of a whole `--victim-prefix`. Needed for
  stage 4, where the victims are only the objects `b2-reconcile` classified
  `orphan_toplevel`: feeding the whole `sync_hist/` prefix would treat its
  legitimately-mirrored objects as deletion candidates alongside the orphans. Feed it the
  paths from `<share>.detail`. The survivor-cannot-also-be-a-victim rule holds in both
  modes, and the tool reports when a listed path matches nothing in the bucket (usually a
  stale list). _(added 2026-07-25, completed 2026-07-27)_

- **anytime** -- Implement `bin/b2-dup-manifest` and `bin/b2-dup-prune` per
  [b2-dedup-verification.md](b2-dedup-verification.md) "Tooling shape", then run the
  sequence at the end of that doc. `bin/b2-dup-report` (the read-only quantifier)
  already exists. **Nothing has been deleted from B2**; steps 1-5 of that sequence
  mutate nothing, step 6 needs an explicit go-ahead plus writing the invariant-#3
  exception into the README. _(added 2026-07-25)_

- **anytime** -- Toolchain debt in `bin/`: `verify-copies` is still wired for the
  dead Taaveren topology (rewrite for Nakama-centric, or retire in favor of
  per-share `review-dir-listings`); `df-mon` still pings decommissioned Caemlyn
  (drop it, add Graymoor when up); `dir-listing` doesn't know Nakama's SSH port
  2322 (add support or document the workaround). _(added 2026-06-19)_

- **anytime** -- Decide archival-share versioning: Zadash versions `camera` but
  not `backup`. When Graymoor is built, decide whether to add `backup` to the
  staggered-versioning set (cheap -- it changes rarely -- and protective).
  _(added 2026-06-19)_

- **anytime** -- Confirm the Linux-mesh cadence for archival shares
  (`backup`,`camera`): leave them continuous Syncthing (current, ~free when
  idle) or set them periodic (fsWatcher off + long rescan) to match the tier
  spec literally. README "Sync mechanisms" flags this as the user's call.
  _(added 2026-06-19)_

- **anytime** -- Evidence-dir cleanup at `/export/personal/technical/nas-xfer/`:
  `new` (504M) is a stale listing of the dead Taaveren Synology -- safe to delete
  or gzip to keep the historical record small; `.tester.swp` is a stray vim swap
  (disposable). Both are cruft, not data. Route through `nas-reclaim` or hand to
  the user (auto-mode can't `rm`). _(added 2026-06-19)_

- **blocked on Graymoor** -- Read Graymoor's disk capacity (the gating unknown
  for Phase 6): it must hold the important + camera shares live plus the full
  `sync_hist` version history (504G+ and growing). Can't be checked until it's
  on the network. _(added 2026-06-19)_

### Migrated from home-network/TODO.md (2026-06-20)

Full entries moved here from the hot file so main-project agents don't contend
over them.

- **anytime** -- Nightly rclone cron Nakama -> B2 (`barefoot-common/nakama/...`).
  Approach agreed: rclone + QNAP `/etc/config/crontab` (NOT makeln). Script +
  cron entry version-controlled under `conf/crontab/`, plus a one-time manual
  install on Nakama. Excludes `**/@Recently-Snapshot/**`, `**/.@__thumb/**`,
  `**/.qpkg/**`. rclone.conf already on Nakama (fire-evac-recovery.md). **==
  roadmap P4.** _(added 2026-05-24 fire-evac; migrated 2026-06-20)_

- **anytime (opened by the user 2026-07-25)** -- Nakama is at **80% used (2.2T of 2.8T,
  556G free)**, exactly the README's alert threshold. Once everything is properly
  mirrored to B2, review what could become **B2-only** (i.e. deleted from Nakama and
  kept solely offsite) to buy headroom until a second drive is purchased. Almost
  certainly `archive` content. **Note this deliberately breaks the placement invariant**
  ("every non-deep share on >=2 nodes"), though `archive` is *deep* archival, whose
  documented redundancy is already just Nakama-disk + B2: so going B2-only takes it from
  2 copies to 1. Weigh per-directory rather than wholesale, and record the exception in
  the README. The RAID-1 second drive is the real fix. _(added 2026-07-25)_

  **2026-09-06, the user's framing: the hard part is not choosing what to evict,
  it is making the sync tolerate asymmetry.** Once a path is B2-only the two
  sides legitimately disagree forever, and every tool here defaults to reading
  "absent on one side" as "delete the other". This gates the whole idea:
  - **rclone (roadmap P4's nightly cron)**: `rclone sync` would **delete the
    tiered objects from B2** on its first run, the exact disaster this is meant
    to prevent. Either the job becomes `rclone copy` (never deletes, so B2 grows
    without bound) or tiered paths get an explicit filter file. Pick one, and
    make the choice impossible to forget.
  - **Syncthing**: for any share on the mesh, deleting from Nakama propagates
    everywhere. Tiering is only safe for shares that are not Syncthing-managed,
    or the path must be excluded there too. Verify rather than assume.
  - **A manifest is required**: a recorded list of intentionally-tiered paths,
    so a future agent can tell "deliberately B2-only" from "went missing and
    nobody noticed". Without it the tiering is indistinguishable from data loss.

  **Measured 2026-09-05** (the volume crossed its 80% alert again): 2.8 T total,
  2.2 T used, **554.7 GB free, 81%**. By share: `archive` **1108 GB**,
  `sync_hist` **511 GB**, `music` 157, `homes` 156, `personal` 135, `backup` 93,
  `camera` 68, `rpg` 33, rest under 5. Those sum to ~2.27 T, i.e. all the used
  space, so **snapshots are not a hidden consumer**. `sync_hist` is recoverable
  version history rather than primary data, so it may be a cheaper target than
  tiering `archive` offsite at all: but it is entangled with the "make
  `sync_hist` be ONE thing" item above. _(extended 2026-09-06)_

- **anytime** -- `b2:barefoot-common/zadash/` (55.5G) is **entirely deletable
  duplication**: its only content is `camera-bak/`, a whole-share backup of `camera`,
  of which **8,121 of 8,149 objects are SHA1-identical to `camera/`, 0 differ, and 0
  paths are unique**. The remaining 28 (15.60G) are same-path/same-size but lack a
  hash on one side, so they fall under the Case B protocol in
  [b2-dedup-verification.md](b2-dedup-verification.md). Cheapest large win after the
  `nakama/` dedup itself. _(added 2026-07-25)_

- **anytime** -- Back up remaining Avalir survey gaps (identified 2026-05-22):
  `~/.config/` (minus vivaldi), `~/.local/` (1.8 GB), `~/Downloads/`,
  `~/.thunderbird-fresh/`, `/root/`, `/etc/`, Haven host-unique (`~/Insync/`
  35 GB, `~/local/`, `~/.ssh/`, `~/.mozilla/`), `/var/lib/docker/` if unique.
  `~/.purple/` already done. Sources that should reach Nakama then B2. **== P4
  scope.** _(added 2026-05-24 fire-evac; migrated 2026-06-20)_

- **anytime** -- `~/.config/` cleanup: delete `vivaldi-install/` (115 MB, 2023,
  defunct), likely-safe `chromium-crippled/` (464 MB), borderline
  `google-chrome/` (176 MB); user confirms before deletion. A reclamation
  candidate -- could become a `nas-reclaim` target. _(added 2026-05-24 fire-evac;
  migrated 2026-06-20)_

- ~~**OBSOLETE 2026-07-25**~~ -- Nakama `/share/{music,camera,rpg}` B2 sweep: extra
  subdirs on Nakama (`music/{Christy,Danny,Dreamtime}`) not on Avalir, so not yet
  uploaded. **No longer true:** B2 already holds `music/Christy` (1,044 objects vs
  Nakama's 973) and is a superset of Nakama in every music subdir; `camera` and `rpg`
  likewise. The surplus B2 objects are `.bzEmpty` markers and `.sync` metadata, which
  the Phase-4 sync will sweep. Nothing to upload. _(added 2026-05-24 fire-evac;
  migrated 2026-06-20; disproved 2026-07-25)_

- **anytime** -- Nakama firmware update to 5.2.9.3499 (build 20260514) is FAILING:
  it reverts to 5.2.7 on reboot but still breaks the `/share/homes` symlink (full
  key-auth lockout) on each attempt. NOT blocking Phase 3 -- Container Station
  installs to the data volume and runs fine on 5.2.7. Before retrying: read
  QuLog Center -> System Event Log for the failure reason and free space on
  `/mnt/ext` (was 92% full). Full writeup: home-network
  `nakama-firmware-update-fixes.md` Issue 3. _(added 2026-06-20 during Container
  Station prep)_

### Phase 3 (Nakama receive-only Syncthing mirror) -- COMPLETE 2026-06-25

**Phase 3 is DONE.** Container Station (QTS 5.2.7) + official Syncthing **v1.30.0**
container is up on Nakama: host network, receive-only, `PUID/PGID=0`, mounts
`/share/CACHEDEV1_DATA`->`/shares` and `.../.syncthing`->`/var/syncthing`,
`restart: unless-stopped`; joined to Haven + Avalir; GUI `http://nakama:8384`
(password set). All **7 shares** (music, personal, proj, rpg, work, backup, camera)
are added Receive Only at `/shares/<name>`, Ignore Permissions on, ignores `@Recycle`
/ `@Recently-Snapshot` / `.@__thumb` -- and **all 7 are now clean Up-to-Date
receive-only mirrors (0 local additions, 0 errors).** Full writeup:
[reference/nakama-syncthing-mirror-setup.md](reference/nakama-syncthing-mirror-setup.md).

The per-folder reconcile pattern that got us there (add ignores; characterize the
receive-only "local additions" as cruft vs real; **VERIFY before reverting** anything
real -- `work` held real 2021 clickout logs, only safe to drop because they're in B2;
then "Revert Local Changes" or a targeted `rm` to match the cluster) and every key
finding -- including the security finding about the unencrypted `Dropbox/sensitive/`
tree lingering on Nakama and in the B2 cleartext bucket -- are recorded in the
reference doc. The follow-ups it surfaced are the items below.

#### Phase 3 follow-ups + Phase 4 prep

- ~~**DONE 2026-07-29**~~ -- **B2 deduplication cleanup. COMPLETE.**
  **1,982 GB permanently reclaimed** across eleven prefixes; bucket measured at
  **3,031.8 GB (5,820,870 entries) = ~$18.2/month**, down from **3,877 GB / ~$23.3/month**
  at the start (it peaked at ~5,014 GB / ~$30.1 mid-project, because consolidating
  required promoting ~1,137G of copies before the originals could go).
  **Net saving ~845 GB / ~$5.1 per month (~$61/year.)**

  | Prefix | Reclaimed | | Prefix | Reclaimed |
  |---|---|---|---|---|
  | `nakama/archive` | 976.60G | | `zadash/` | 40.84G |
  | `nakama/sync_hist` | 473.96G | | `nakama/backup` | 37.94G |
  | `sync_hist/` orphans | 218.30G | | `nakama/personal` | 6.45G |
  | `nakama/homes` | 153.85G | | `nakama/work` | 4.28G |
  | `avalir/` | 70.45G | | `nakama/proj` | 0.86G |

  Every stage verified **0 skipped**, every survivor confirmed intact afterward. Tools
  built: `b2-dup-report`, `b2-reconcile`, `b2-verify-survivor`, `b2-dup-prune`. Full
  record in [b2-consolidation-plan.md](b2-consolidation-plan.md); standard of proof in
  [b2-dedup-verification.md](b2-dedup-verification.md).

  **Still outstanding (separate items above/below):** ~313G of Case B pairs whose
  surviving copy has no SHA1 in B2; the `sync_hist` live-mirror cleanup (263.46G in B2
  plus ~307G on Nakama); `archive/synology/sync_hist/` as a duplicate copy.

  Original framing of this item, retained because it was wrong in instructive ways:
  - **It is not the media shares.** `barefoot-common/nakama/` holds no `music`,
    `camera`, or `rpg` at all. The actual overlap is **archive, backup, personal,
    proj, sync_hist, work**, and the measured duplicate volume is **~741G (3x the
    "~250G" estimate)**, dominated by `sync_hist` 478.6G and `archive` 211.5G.
    Worth **~$4.45/month (~$53/yr)** against this bucket's ~$21/month.
  - **The prune direction differs per share.** Prune *top-level* `archive` (its
    `nakama/` copy holds 886.4G that exists nowhere else) but prune *`nakama/`*
    for the other five. No single global direction is correct.
  - **A plain `rclone delete` would save nothing.** `hard_delete` is off, so deletes
    only write hide markers and every version keeps billing. Reclaiming space needs
    an irreversible version purge, hence the two-phase (hide, soak, purge) design.
  _(added 2026-06-20; substantially revised 2026-07-25)_

- ~~**DONE 2026-07-25**~~ -- Install rclone **persistently** on Nakama for the Phase-4 B2
  sync, and upgrade Avalir's. Both now run **v1.74.4** (was v1.53.3-DEV from 2020, whose
  b2 backend had **no** `backend` subcommands at all; v1.74.4 adds `lifecycle`,
  `cleanup`, and `cleanup-hidden`, the last being what actually reclaims space by purging
  hidden versions, so it gates Phase B of the dedup deletions).
  - **Avalir:** `/usr/local/bin/rclone`, which precedes `/bin` in `PATH` and so shadows
    the distro package; that package is deliberately left intact as a fallback. Do **not**
    install to `~/bin`: it is a symlink to `/export/proj/common/bin`, so a 70MB binary
    would land in git and sync everywhere.
  - **Nakama:** `/share/CACHEDEV1_DATA/.opt/bin/rclone`. On the **data volume** so it
    survives the firmware rebuild that wiped the previous RAM-disk-root copy, and in a
    dot-dir outside every share so it is never synced to B2 or the cluster. Verified by
    sha256 after transfer; runs as `qts 5.2.7 (64 bit)` and reaches B2 using the config
    file that survived on the data volume (**whose location is itself a problem: see the
    security item above**).
  - Binary provenance: official `linux-amd64` build, sha256 checked against the published
    `SHA256SUMS` for v1.74.4.
  - **Note:** the upgrade does NOT recover the missing `large_file_sha1` hashes (v1.74.4
  tested, same result as v1.53.3); that was an earlier mistaken claim of mine.
  _(added 2026-06-20; completed 2026-07-25)_

- Phase 4: back up Nakama->B2 as the **single source** (not per-machine) to stop
  re-creating the duplication. _(added 2026-06-20)_

- ~~**DONE 2026-07-26 (security)**~~ -- Verified the B2 plaintext `Dropbox/sensitive`
  purge removed **all versions**, not just current. Checked
  `barefoot-common/personal/Dropbox` and `barefoot-common/nakama/personal/Dropbox` with
  `rclone lsf -R --b2-versions` (v1.74.4): **no `sensitive` path survives in either, at
  any version.** A positive control confirms the check was real rather than vacuously
  empty: the same command returns 2,569 entries vs 2,564 live for that prefix and shows
  `-v<timestamp>` versioned names, so hidden versions *are* being surfaced; and a
  `--dirs-only` listing of `personal/Dropbox` shows only `Camera Uploads`,
  `DropboxAdmin`, `machine`, `moz-plugins`, `music`, `org` -- no `sensitive/`.
  The intended encrypted copy at `b2-crypt:personal-dropbox-sensitive` is **intact**
  (48 objects, 5.980 MiB). Corroborating evidence from the same session: the `personal`
  Case C pass found **zero** `sensitive` files among its absent-from-Nakama set.
  _(added 2026-06-20, completed 2026-07-26)_

- Clean the ~211 cluster-resident `.sync-conflict` files on the **source** shares
  (Avalir/Haven). These are years of Haven<->Avalir conflict cruft living on the live
  `personal` share (so they ride along to Nakama + B2); a source-side cleanup, not a
  Nakama issue. _(added 2026-06-25)_

- Relocate the `nas-xfer` migration-evidence dir (~600M incl. the 527M `new` file) out of
  the synced `personal` share into `backup/`/`archive/`. As long as it lives in `personal`
  it rides to Nakama + B2 -- bulky regenerable tooling that doesn't belong there. (See also
  the older "Evidence-dir cleanup" item above for the per-file cruft within it.)
  _(added 2026-06-25)_

- Audit "what else went missing from the live shares?" -- the receive-only mirror surfaces
  deleted/moved content (clickout logs [in B2], Taxes [moved, fine], ballot/drafts files
  [moved], Skyrim soundtrack [renamed], incoming zips [unpacked+filed], Dropbox/sensitive
  [intentional]); everything found so far was explainable, but confirm nothing important
  was actually lost from live. _(added 2026-06-20)_

- Optional: normalize Nakama share ownership (music/camera admin-owned vs rest nami;
  cosmetic migration artifact, harmless). _(added 2026-06-20)_

## Done

- ~~2026-07-29~~: **Phase B for the stage-4 `sync_hist/` orphans: done, by per-object
  purge rather than `cleanup-hidden`.** The worry recorded here was real: `sync_hist/`
  was not a clean prefix (~171G of pre-existing superseded versions), so a prefix-wide
  `cleanup-hidden` would have taken collateral history, and `b2-dup-prune` correctly
  refuses that. The answer was a `phase=B2` per-object purge driving `rclone delete
  --b2-versions --b2-hard-delete --files-from <explicit list>`, which can only touch the
  manifest's own versions: `seen=966773 ours=916470 mismatch=151 nohash=0`, run
  2026-07-29 17:41 to 21:02.

  **Verified against live B2 2026-09-08:** `sync_hist/` is 546,786 obj / 671.18 GiB live
  and 597,089 obj / 842.50 GiB with versions, so 50,303 obj / **171.3 GiB** of hidden
  versions remain. That is exactly the pre-existing residue this entry warned about,
  untouched, while the 218.3G Phase A batch is gone. Collateral history preserved as
  intended. _(added 2026-07-28, completed 2026-07-29, verified 2026-09-08)_

- ~~2026-07-29~~: **Phase B purge complete for `nakama/`, `zadash/`, and `avalir/`:
  1,765G permanently reclaimed.** The soak was compressed from 30 days to ~1 day by
  user decision, on the strength of the evidence (0 skipped across all 5,075,372
  objects, every survivor verified). `nakama/` 1,818.13G -> 164.19G, `zadash/` 55.50G
  -> 14.66G, and `avalir/`'s 70.4G of hidden versions purged in a 29-minute run.
  Bucket ~$30.1/mo -> ~$19.9/mo. `archive` took 20.3 hours at ~44 versions/sec. A Phase
  B pilot on `zadash/` first was what caught two bugs that would otherwise have bitten
  on `archive`: see [b2-dedup-verification.md](b2-dedup-verification.md) "Phase B
  semantics".

  **Verified against live B2 2026-09-08**, because three separate entries in this file
  still carried it as pending. `rclone size` and `rclone size --b2-versions` return
  *identical* figures for both prefixes, so no hidden versions remain: `avalir/` 11,793
  obj / 1.649 GiB, `zadash/` 55 obj / 14.663 GiB. Both match the documented
  "deliberately left behind" residue exactly, so nothing was over- or under-purged.

  **`avalir/`'s 1.6G remainder should still resolve itself:** those survivors are on
  Nakama but not yet uploaded to B2, so re-verifying after the first Phase 4 sync
  should promote them to `proven`. Don't force them.

  **Why this sat here looking undone:** `avalir-phaseb.out` ends with
  `PURGED_COUNT=0`, which reads as a silent no-op. It is only the awk counter looking
  for `: Deleted$` lines that `rclone backend cleanup-hidden` never emits; every
  `nakama/` share logged the same 0 while reclaiming 1,694G. **Trust `prune.log`'s
  `phase B complete for <prefix>` line, not that counter.**
  _(added 2026-07-27, completed 2026-07-29, verified 2026-09-08)_

- ~~2026-09-06~~: **Nakama's `/share/homes` survives a reboot now, via a
  self-healing cron.** The problem, established 2026-08-27
  (see [summary:nakama-tmpfs-shadowing.md](summary:nakama-tmpfs-shadowing.md)):
  `/share` is a 16 MB tmpfs, QTS rebuilds share symlinks at boot only for shares
  in its registry, and `homes` is the one share not in it. So **every** Nakama
  reboot drops `/share/homes`, which takes `~/.ssh/authorized_keys` with it and
  locks out key auth until someone logs in with a password and runs
  `../nakama-firmware-fix`. Four occurrences so far (Nov 2025, 2026-06-20,
  2026-08-26, 2026-09-05). It is also self-masking: the lockout disables
  `bin/nakama-share-check`, the very thing that would report it.

  **Fixed and verified against a controlled reboot.** Timeline:

      00:34:41  boot
      00:35:17  QTS rebuilds the 12 registry symlinks (+36s)
      00:39:00  our cron restores `homes` (+4m19s)
      00:39:03  key auth works again

  The lockout now self-heals with no human involvement, but the window is
  **~4.3 minutes, not 60 s**, because `crond` starts late in the QTS boot. That
  is inside every consumer of the NAS (`purple-snapshot` at 03:00,
  `nakama-share-check` every 4 h), so it is fine: just do not call it instant.

  1. **Self-heal cron (primary, CONFIRMED WORKING).** In the persistent
     `/etc/config/crontab`:

         * * * * * [ -L /share/homes ] || [ -e /share/homes ] || /bin/ln -s CACHEDEV1_DATA/homes /share/homes

     The `-e` arm refuses to act if something real (a tmpfs directory) is
     squatting the path, leaving that case to `bin/nakama-share-check` rather
     than nesting a symlink inside it. Reload with
     `crontab /etc/config/crontab && /etc/init.d/crond.sh restart`.
  2. **Key auth decoupled from `/share/homes`: TRIED, DOES NOT WORK, do not
     retry this route.** `/etc/config/ssh/authorized_keys/nami` holds a
     root-owned key copy and that path **does** authenticate (proven with a
     throwaway sshd on port 2323 reading keys only from there), but an
     `AuthorizedKeysFile` directive added to `sshd_user_config` was still absent
     from the assembled `/etc/config/ssh/sshd_config` after the reboot: QTS's
     boot-time assembly honours only `AllowUsers`. Leftovers are inert.

  **`/etc/ssh/sshd_config` is a decoy**: the live daemon runs
  `/usr/sbin/sshd -f /etc/config/ssh/sshd_config -p 2322`. `/etc` is a ramdisk;
  `/etc/config` symlinks to the persistent `/mnt/HDA_ROOT/.config`, so anything
  written under `/etc/config` survives. The registry that drives the boot-time
  rebuild is `/etc/config/smb.conf`'s share stanzas: 12 stanzas, 12 rebuilt
  symlinks, and `homes` has none. The home-folders feature appears simply off
  (`grep -i home` over `uLinux.conf` returns nothing).

  **Passwordless sudo can never persist, and Issue 2 was misfiled the same way.**
  `/usr/etc/sudoers` is on `/`, a ramdisk, so every reboot reverts it to
  `%administrators ALL=(ALL) ALL`. Now also self-healing via
  `/etc/config/nakama-sudoers-selfheal.sh`, a second crontab line, verified by
  reverting `sudoers` by hand and watching cron restore it in ~5 s. **Why a
  script and not an inline command: cron treats an unescaped `%` as a newline**
  and would mangle `%administrators`. Remaining exposure is a firmware update
  rewriting `/etc/config/crontab`; `bin/nakama-share-check` is the backstop.

  **Trap that produced a confidently wrong theory:** Syncthing's `connection
  reset by peer` timestamps do **not** mark when a peer went away. An abrupt
  power loss sends no FIN, so peers' sockets sit open unaware; what they log is
  the RST from the returning box's fresh TCP stack rejecting the stale
  connection. The reset marks the peer's **return**. Get `uptime` from the box
  instead.

  Baseline, so it is not re-investigated as a suspicious change: firmware is
  **5.2.7 / 20251024** and sshd greets as **`OpenSSH_10.0p2`**, which is what
  QTS 5.2.7 ships.

  Candidates below are superseded by the fix above, kept for the reasoning:
  1. **Register `homes` the way `incrementals` was registered** (2026-08-12, and
     confirmed working through the 2026-08-26 reboot). Tempting, but `homes` is
     not an ordinary share: it is the Samba home root
     (`template homedir = /share/homes/DOMAIN=%D/%U`), so it may not be
     registerable through the same web-UI path, and forcing it could confuse
     QNAP's home-folders feature. Look first at whether the **home-folders feature
     is simply switched off**, since that would explain why nothing rebuilds it.
  2. **Move `authorized_keys` out of the home directory**: sshd's
     `AuthorizedKeysFile /etc/ssh/authorized_keys/%u`. Removes the dependency
     entirely, but QTS regenerates `/etc/` from its config partition at boot, so
     this may not survive either -- and if it survives a reboot but not a firmware
     update, we have traded one recurrence for a rarer, more confusing one. Verify
     persistence across an actual reboot before trusting it.
  3. **Recreate the symlink at boot from outside**: a QNAP autorun script
     (`/mnt/HDA_ROOT/autorun.sh`, which QTS does run at boot and does persist), or
     failing that a short retry loop on Avalir that fixes it via a password-less
     path. Ugly, but it is the option that does not depend on QTS cooperating.
  4. **Accept it and make it cheap**: leave the lockout, but make it *loud and
     self-explaining* rather than a misattributed popup. Partly done already by
     the monitoring fixes in this file's sibling item, so the residual cost is one
     interactive password run per reboot. Given Nakama reboots roughly a few times
     a year, this may honestly be the right answer.

  Three sessions diagnosed this from scratch before it was fixed, twice
  blaming firmware updates, which is why the full reasoning is kept above.
  _(added 2026-08-27, completed 2026-09-06)_

- ~~2026-08-31~~: **Reclaimed `/var/tmp/synology-camera` on Haven, 60 G.** The
  first real use of `bin/nas-reclaim` against a live target. Verification passed
  on its own terms (camera share live on the mesh; Nakama's copy 71639644KB
  against the staging copy's 62097032KB) and was independently corroborated the
  same day: Nakama's `/share/CACHEDEV1_DATA/camera` is 69 G with the full
  2011 – 2026 year set, and Haven's live `/export/camera` Syncthing share is
  69 G / 10,730 files, a superset of the 60 G / 8,759-file staging copy. Result:
  `/` free went 151 G to 211 G, `/var` 91 G to 32 G. This was Taaveren migration
  staging, stale since 2025-02. This directory was briefly mis-flagged in the
  parent project's TODO as unbacked personal photos, on the reasoning that
  `rsync-exclude.txt` excludes `/var/tmp/`. That inference was wrong: the
  exclusion only means the *staging path* is not backed up, not the data, which
  reaches B2 via the `camera` share. **Check whether content lives elsewhere
  before calling anything unprotected.**
  _(added 2026-08-31, completed 2026-08-31)_

- ~~2026-08-12~~: `nakama-share-check`'s cron line is live on Avalir. Confirmed
  2026-08-27: `crontab -l` carries `0 */4 * * *` for it, byte-identical to
  `conf/crontab/avalir.cron`, so makeln has picked it up.
  _(added 2026-08-12, completed 2026-08-27)_

- ~~2026-08-27~~: **the two monitoring gaps the lockout exposed, both fixed.**
  1. `bin/purple-snapshot`'s data-volume guard now checks ssh's exit status
     separately instead of inferring everything from an empty `$mount_point`,
     which is how a key-auth lockout came to alert as
     `dest not on data volume ('nothing')`. Four distinct messages now:
     `cannot reach <host> (ssh rc=N)`, `<share> missing on <host>`,
     `dest not on data volume ('<real mount point>')`, and success. All four
     verified, plus the happy path.
  2. `bin/nakama-share-check` now sorts persistent SSH failures out of transient
     ones. It captures ssh's stderr and, on `Permission denied` /
     `Too many authentication failures` / `Host key verification failed`, exits
     **3** and drops the marker (`<host> refused our SSH key`) instead of exiting
     2 in silence. A timeout or an unresolvable host still exits 2 quietly, as
     designed. `--help` documents exit 3 and points at the fix. Both branches
     verified.

  _(added 2026-08-27, completed 2026-08-27)_

- ~~2026-08-27~~: **Nakama SSH key-auth lockout after the 2026-08-26 unclean
  reboot.** The Internet UPS failed to hold through a 20:31:46 utility
  disturbance (that half is still open, in [../TODO.md](../TODO.md)); Nakama
  cold-booted at 20:35:52, and the tmpfs reboot wiped `/share/homes`, so sshd
  could not read `/share/homes/nami/.ssh/authorized_keys` and key auth was
  refused with `Permission denied (publickey,password,keyboard-interactive)`.
  `purple-snapshot`'s 03:00 run therefore bailed, and because its data-volume
  guard captures the output of `ssh ... df -P /share` without checking ssh's exit
  status, it reported the misleading `dest not on data volume ('nothing')` and
  raised that as the URGENT popup.

  Fixed by running `../nakama-firmware-fix` interactively (the user, since key
  auth was the thing down). Then verified: key auth back; `bin/nakama-share-check
  -v` reports all 13 shares `ok`; `purple-snapshot` re-run by hand caught up the
  missed `2026-08-27/` snapshot (104,864 files / 1010M, matching the prior two
  nights), which cleared its own marker and stopped the popup respawning.
  _(added 2026-08-27, completed 2026-08-27)_

- ~~2026-08-27~~: **"next Nakama reboot" confirmation: the registration WORKED.**
  The 2026-08-12 registration of `incrementals` as a real QNAP share was expected
  to make QTS rebuild its `/share/incrementals` symlink at boot, but that was an
  inference from symlink timestamps, not an observation. The 2026-08-26 reboot
  settled it, **directly**: `ls -l /share` shows 12 share symlinks created in one
  batch at **2026-08-26 20:33:31** (boot), `incrementals` among them, against
  `homes` alone stamped 2026-08-27 04:24:32 by the repair script. So QTS does
  rebuild from the registry `incrementals` was added to, and the thread about
  "some other registry" does not need pulling.

  It also resolves, by exclusion, the loose end
  [summary:nakama-tmpfs-shadowing.md](summary:nakama-tmpfs-shadowing.md) left
  open: `homes` had a symlink but no `smb.conf` stanza, and its survival across
  reboots "rests on a mechanism we have not identified". There is no such
  mechanism: `homes` is the one share QTS does **not** rebuild.
  _(added 2026-08-12, completed 2026-08-27)_

- ~~2026-08-12~~: Nakama `/share/incrementals` tmpfs shadowing, found and fixed
  the same day. `purple-snapshot` had been backing up into a 16 MB RAM disk since
  the failed 2026-06-20 firmware-update reboot, silently, for seven weeks. Actual
  loss: one day's `accounts.xml`; the pre-2026-06-20 snapshots were never at risk
  and the one salvageable file was preserved as `2026-06-20.PARTIAL/`. Sweep of
  the other 12 shares came back clean, and `/share/external` turned out to be
  QNAP's stock USB-mount tree rather than another casualty. Prevention added:
  `purple-snapshot` now asserts its destination is on the data volume instead of
  blindly `mkdir -p`-ing it, the new `bin/nakama-share-check` sweeps every share
  from Avalir's crontab every 4 hours, and both raise the URGENT popup via a
  generalized marker glob in `bin/monitor-notifications`. Root-cause fix (QNAP
  share registration) is still open above. Full write-up:
  [summary:nakama-tmpfs-shadowing.md](summary:nakama-tmpfs-shadowing.md).
  _(added 2026-08-12, completed 2026-08-12)_

- ~~2026-06-20~~ -- Build + allowlist `bin/nas-reclaim`, the verified-deletion tool
  (roadmap P2-pre): allowlisted targets only, re-verifies at delete time,
  `--noaction` first, `--self-test`, logs everything; allowlisted by absolute path
  in `conf/ai/claude/settings.json`. This was the gate on executing Phase 2
  deletions in auto mode; they now await only user approval. See README "Verified
  deletion". _(added 2026-06-19, completed 2026-06-20, recorded 2026-07-25)_

- ~~2026-07-25~~ -- P1a + P1b (Nakama `backup/snapshots`, `backup/git`,
  `backup/proj`) closed themselves: Phase 3's live receive-only Syncthing peer
  carried the ~54G snapshots gap and the missing dirs across, so no manual
  transfer was ever needed. Confirmed by probe; roadmap Readings updated.
  _(added 2026-06-19, observed complete 2026-07-25)_

- ~~2026-06-19~~ -- Establish the nas-sync subproject: end-state architecture
  (README), phased roadmap (roadmap.md), the `whats-next` probe (hybrid model),
  this TODO, toolchain copied to `bin/`, reference snapshots preserved. Replaces
  the one-off `/export/personal/technical/nas-xfer/` workspace (now demoted to a
  non-versioned evidence dir). _(added + completed 2026-06-19)_
