# NAS Sync -- Outstanding Tasks

Deferred work for the [nas-sync](README.md) subproject. **The master sequence
is [roadmap.md](roadmap.md); run `bin/whats-next` to see the next action.**
This file holds items that don't slot cleanly into the phase order, plus dated
items.

This TODO is deliberately separate from `home-network/TODO.md` so NAS-sync work
doesn't churn that hot, multi-agent file. **Put new NAS-sync deferred work
here, not there.**

## Outstanding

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

- **anytime** -- Add `--victim-list FILE` to `bin/b2-verify-survivor`. It currently takes
  a whole `--victim-prefix`, which is right for `avalir/`/`zadash/` but wrong for the
  ~205G of cross-share duplication *inside* a share: there the victims are only the
  objects a `b2-reconcile` run classified `orphan_toplevel`, and feeding the whole prefix
  conflates "legitimately mirrored" with "unique orphan". Feed it the paths from
  `<share>.detail` instead. Needed before the `sync_hist` 185.88G question (D2) can be
  answered to the Case C standard. _(added 2026-07-25)_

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

- **NEXT** -- B2 deduplication cleanup (real recurring cost). Fire-evac backed up each
  machine independently, so synced shares sit in B2 twice: `barefoot-common/<share>`
  (Avalir) + `barefoot-common/nakama/<share>` (Nakama). Mind B2 versioning (hidden
  versions also bill). Run from Avalir (`b2` remote). **Design + verification standard:
  [b2-dedup-verification.md](b2-dedup-verification.md)** (written 2026-07-25); it also
  corrects the original framing of this item, which was wrong in two ways:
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
