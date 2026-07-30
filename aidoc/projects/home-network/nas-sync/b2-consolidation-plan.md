# B2 Consolidation Plan (Phase 4 prep)

**Status: COMPLETE 2026-07-29.** All four stages executed. **1,982 GB permanently
reclaimed**; bucket measured at **3,031.8 GB / ~$18.2 per month**, from 3,877 GB /
~$23.3 at the start. Every stage verified 0 skipped with survivors confirmed intact.
Remaining work is tracked in [TODO.md](TODO.md): ~313G of Case B pairs, the `sync_hist`
live-mirror cleanup, and `archive/synology/sync_hist/`.

Two notes for anyone reading this later:
- **The bill rose before it fell** (~$23.3 -> ~$30.1 -> ~$18.2). Consolidating required
  promoting ~1,137G of copies before the originals could be retired. Say so up front:
  it looks alarming for several days otherwise.
- **A prefix-wide `cleanup-hidden` would have destroyed 171.27G of unrelated version
  history** in `sync_hist/`. The per-object purge (`--phase B2`) exists for that, and
  the history was measured intact afterward.

The end goal is roadmap **[Phase 4](roadmap.md)**: a scheduled job on Nakama that
keeps everything on the NAS synced to B2. This document plans the cleanup that has
to happen *first*, so that when the job is switched on it does the right thing.

Companion doc: **[b2-dedup-verification.md](b2-dedup-verification.md)** owns the
standard of proof and mechanism for any B2 *deletion*. This doc owns **what goes
where**. Read that one before deleting anything.

---

## The reframing that drives everything

The intended job is `rclone sync` (per README "B2 policy"), and **`sync` makes the
destination match the source.** So on the first run, *anything in the destination
that is not on Nakama gets removed.*

That turns the cleanup from "find duplicates" into a sharper question:

> For every byte in B2: is it on Nakama? If not, does it need to be, or is it
> content we are consciously letting go?

This is the whole plan. Duplicate pruning is just the easy half.

It also means the cutover is the dangerous moment, not the deletions. A misaimed
first sync could sweep ~466G of content that exists only in B2. The mitigation is
in "Safety gates" below, and it is cheap: **`--backup-dir` makes the first runs
non-destructive by construction.**

---

## Target layout (decision D1, recommended)

**One tree, flat, mirroring Nakama's share root.** The `nakama/` prefix is
eliminated entirely.

### Synced region: `rclone sync` targets, one per share

| Nakama source | B2 destination |
|---|---|
| `/share/CACHEDEV1_DATA/music` | `b2:barefoot-common/music` |
| `.../personal` | `b2:barefoot-common/personal` |
| `.../proj` | `b2:barefoot-common/proj` |
| `.../rpg` | `b2:barefoot-common/rpg` |
| `.../work` | `b2:barefoot-common/work` |
| `.../backup` | `b2:barefoot-common/backup` |
| `.../camera` | `b2:barefoot-common/camera` |
| `.../archive` | `b2:barefoot-common/archive` |
| `.../homes` | `b2:barefoot-common/homes` |
| `.../incrementals` | `b2:barefoot-common/incrementals` |
| `.../sync_hist` | `b2:barefoot-common/sync_hist` |

### Non-synced region: never a sync destination, so `sync` cannot touch it

| Path | What | Disposition |
|---|---|---|
| `barefoot-common/avalir/` (72.1G) | Avalir host-unique `$HOME` state | leave as-is for now (D6) |
| `barefoot-common/zadash/` (55.5G) | Zadash-unique | leave as-is for now (D6) |
| `barefoot-common/synology/` (0B, 1 obj) | legacy Synology Cloud Sync stub | delete, it is empty |
| `barefoot-common/_attic/` | **new**: content deliberately kept that is not on Nakama | created only if D2/D3 say to keep something |
| `barefoot-caemlyn`, `b2-snapshots-*` | legacy / Backblaze-managed | ignore, per DR doc |
| `barefoot-encrypted` (`b2-crypt:`) | the encrypted remote | out of scope entirely |

**Why flat top-level rather than keeping `nakama/`:**

- It is what `fire-evac-recovery.md` already documents as the primary restore
  path (`rclone copy b2:barefoot-common/personal /export/personal`, etc.). Under
  duress you want the doc to be right.
- Once Nakama is the single source, a `nakama/` prefix is actively misleading: it
  implies "Nakama's copy, as opposed to some other copy", which is precisely the
  mental model that produced this mess.
- Per-share sync targets mean the non-synced prefixes above are structurally
  safe: no sync command ever names them.

The cost of this choice is that `archive` and `homes` (whose good copies live
under `nakama/`) must move. That is ~$13 of server-side copies: see D7.

---

## Current state, three ways

**Nakama is the target truth.** Inventoried 2026-07-25 by
`.b2-audit/inventory.sh` on the NAS (BusyBox `find -exec stat`, excluding
`@Recycle` / `@Recently-Snapshot` / `.@__thumb`).

| Share | Nakama (truth) | B2 top-level | B2 `nakama/` |
|---|---|---|---|
| `archive` | *inventory running* | 74,051 / 227.9G | 3,279,637 / 1.1T |
| `sync_hist` | 388,756 / 510.0G | 1,445,730 / 858.8G | 388,757 / 510.0G |
| `music` | 27,021 / 156.1G | 28,712 / 157.4G | absent |
| `homes` | 108,517 / 156.1G | absent | 108,518 / 156.1G |
| `personal` | 3,489 / **135.0G** | 6,037 / 11.0G | 2,873 / 7.6G |
| `backup` | 567,702 / 91.9G | 711,554 / 100.9G | 287,965 / 38.8G |
| `camera` | 10,732 / 68.3G | 306,115 / 74.1G | absent |
| `rpg` | 11,428 / 32.9G | 12,901 / 33.0G | absent |
| `incrementals` | 2,829,858 / 18.9G | absent | absent |
| `work` | 2,649 / 4.8G | 3,739 / 8.0G | 2,947 / 6.8G |
| `proj` | 38,706 / 0.9G | 61,736 / 2.1G | 36,512 / 886.7M |
| `Public` | 2 / 0.0G | absent | 4 / 4.0M |

Bucket totals today: **1.6T top-level + 1.8T under `nakama/` = ~3.4T (~$21/mo).**
Nakama holds ~1.17T excluding `archive`, so the steady-state mirror lands near
**~2.3T**, plus 127.6G of non-synced host-unique data.

### Corrections to previously-recorded beliefs

- **`personal` is now 135.0G, not ~9G.** `mst3k/Gizmoplex/` alone is 126.65G in
  147 video files, added since the docs were written. **B2 is missing ~124G of
  `personal`**, which the first sync must upload.
- **`incrementals` is 2,829,858 files** (18.9G) and is **absent from B2
  entirely**. It is nightly *full* copies of `~/.purple` from `purple-snapshot`,
  accumulating tens of thousands of files per night. See D4.
- **The "music/camera/rpg B2 sweep" TODO is obsolete.** B2 already holds
  `music/Christy` (1,044 objects vs Nakama's 973) and is a superset of Nakama in
  every music subdir. Nothing is missing; the extra objects are `.bzEmpty`
  markers.
- **Much of the object-count gap is cruft, not data:** `camera/.sync/` is 294,874
  objects (Resilio Sync metadata, 0.4G) that `review-dir-listings` already
  classifies as not worth backing up; `.bzEmpty` dir markers number **213,493**
  bucket-wide at 0 bytes; `.sync-conflict` files are 5,515 objects / 2.32G. All
  are absent from Nakama, so the sync sweeps them, which is the correct outcome.
- **`nakama/sync_hist` is an exact match for Nakama's** `sync_hist` (388,757 vs
  388,756 objects, both 510.0G; the difference is one `.bzEmpty`). The top-level
  copy is the odd one out, carrying 1.06M extra objects / 379.9G. See D2.

---

## The work, in three buckets

### 1. DELETE: proven duplicates (~741G)

Where the same file sits at both `<share>/rel` and `nakama/<share>/rel`. Measured
by `bin/b2-dup-report`; **must be re-proved by SHA1** per
[b2-dedup-verification.md](b2-dedup-verification.md) before any deletion.

| Share | duplicated | side to delete |
|---|---|---|
| `sync_hist` | 478.6G | `nakama/` |
| `archive` | 211.5G | `nakama/` (but see D7: its unique 886.4G must move first) |
| `backup` | 38.6G | `nakama/` |
| `personal` | 7.1G | `nakama/` |
| `work` | 4.8G | `nakama/` |
| `proj` | 882.2M | `nakama/` |

With the flat-top-level target, **the deletion side is always `nakama/`**, which
is a simpler and safer rule than the per-share direction the dedup doc arrived at
in isolation: once `nakama/`'s unique content is moved out (bucket 2), the whole
`nakama/` prefix becomes deletable.

### 2. MOVE: content whose only good copy is in the wrong place (~1,043G)

Server-side copy within the bucket (no egress, no re-upload from home):

| From | To | Volume |
|---|---|---|
| `nakama/archive` unique | `archive/` | 886.4G / ~3.23M objects |
| `nakama/homes` | `homes/` | 156.1G / 108,518 objects |
| `nakama/sync_hist` unique | `sync_hist/` | 30.7G / 17,114 objects |
| `nakama/work` unique | `work/` | 2.0G / 311 objects |
| `nakama/personal` unique | `personal/` | 149.4M / 59 objects |
| `nakama/proj` unique | `proj/` | 3.0M / 217 objects |
| `nakama/backup` unique | `backup/` | 243B / 3 objects |

**Caveat:** "unique" here means unique *within B2*. Some of it is also on Nakama,
in which case the sync would upload it anyway and the move is merely an
optimization that saves days of home upstream. The rest is *only* in B2, and for
that the move is the difference between keeping and losing it. The triage in
bucket 3 tells them apart.

### 3. TRIAGE: in B2, not on Nakama (~466G top-level plus the `nakama/` remainder)

The decision set. Each item is either **restored to Nakama** (so the sync keeps
it), **moved to `_attic/`** (kept in B2, outside sync scope), or **abandoned**
(let the sync sweep it).

| Item | Volume | Note |
|---|---|---|
| `sync_hist/` extra | 379.9G / 1.06M obj | biggest single decision: D2 |
| `backup/` extra | 62.0G | some may now be on Nakama (its `backup` grew to 91.9G) |
| `archive/` extra | 16.4G | small legacy remnant |
| `work/` extra | 3.2G | **the clickout-logs class**: deleted from live, B2 is sole custodian |
| `personal/` extra | 3.0G | expected: moved Taxes, ballot files, the purged `Dropbox/sensitive` |
| `proj/` extra | 1.3G | likely cruft plus deleted content |
| cruft (`.sync`, `.bzEmpty`, `.sync-conflict`) | ~3G / ~514K obj | abandon: not data |
| `avalir/`, `zadash/` | 127.6G | out of sync scope anyway (D6) |

---

## The cross-share correction (2026-07-25) -- triage collapses from ~211G to ~5.2G

`b2-reconcile` compares each share only against **its own** Nakama share, so content
that was reorganized into a *different* share was reported as "absent from Nakama"
when it was simply somewhere else. Re-checking every absent set against **all**
Nakama shares by `size|basename` (759,565 distinct keys) changes the picture
completely:

| Share | absent, but duplicated elsewhere on Nakama | genuinely unique |
|---|---|---|
| `sync_hist` | 112,931 f / 185.88G | 1,719 f / **5.22G** |
| `backup` | 21,543 f / 12.82G | **0** |
| `work` | 621 f / 4.02G | 2 f / ~0 |
| `personal` | 1,833 f / 1.78G | 4 f / ~0 |
| `music` | 30 f / 0.78G | 1 f / 0.09G |
| `archive` | 12 f / 0.11G | **0** |
| `proj` | 737 f / 0.02G | 130 f / ~0 |
| `camera` | 3 f | 27 f / 0.05G |
| `rpg` | 0 | 1 f / 0.04G |
| **TOTAL** | **~137,710 f / ~205G** | **~1,884 f / ~5.4G** |

Two user-designated "must rescue into `archive`" items turn out to **already be
there**, needing no action at all:

- **`backup/machine/absalom-old`** (21,543 files / 12.82G): every file is already at
  `archive/machine/absalom-old/`, which is exactly where `archive/machine/` keeps
  retired hosts (`absalom`, `braavos-old`, `caemlyn-old`, `zadash-old`, ...).
- **The `work` clickout logs** (621 files / 4.02G): present at byte-identical sizes
  under `archive/snapshots/work/work-20230122/clickout/`, and
  `access_log.20210210.xz` exists in **three** places on Nakama. The Phase 3 doc's
  "deleted from live, preserved only in B2" was incomplete: `archive` has them.

### What is actually unique: ~5.2G of thinned-out version history

The genuinely-unique remainder is almost entirely `.stversions` content:

| Path | Volume |
|---|---|
| `personal/.stversions/thunderbird` | 2,108.36 MB / 188 f |
| `music/.stversions/{cddb,for-tagging,incoming,Albums,mixes,tracklists}` | ~2,645 MB / 1,033 f |
| `work/.stversions/{timer,ce}` | ~406 MB / 170 f |
| `proj/.stversions/common` | 45.22 MB / 215 f |
| `rpg/.stversions/Heroscape` | 37.15 MB / 11 f |
| `personal/technical/nas-xfer` | 85.83 MB / 1 f (regenerable evidence: abandon) |

**This is irreplaceable, not redundant.** Zadash uses *staggered* versioning, which
thins older versions as they age, so these are versions captured by the May 2026
fire-evac upload that Zadash has since thinned away. B2 genuinely holds the last
copy. At 5.2G it is cheap to keep, and Nakama has 556G free.

**Recommended home:** `archive/machine/zadash/sync_hist-20260519/`, preserving the
internal `<folder>/.stversions/...` structure. That matches the existing
`archive/machine/<host>/` convention and the `archive/synology/sync_hist/`
precedent, and dates the snapshot to the fire-evac upload it came from.

> **Caveat:** `size|basename` matching is strong evidence, not proof. Before deleting
> anything on the strength of "it is duplicated elsewhere on Nakama", hash-verify a
> sample (and all of the larger items) per
> [b2-dedup-verification.md](b2-dedup-verification.md).

**Nakama disk note:** now at **80% used (2.2T of 2.8T, 556G free)**, which is exactly
the alert threshold in the README. Irrelevant for a 5.2G rescue, but it means any
future plan to pull large volumes back onto the NAS needs a space conversation first,
and the RAID-1 second drive is the documented lever.

## Decisions

**Status as of 2026-07-25: D1-D4 and D7 settled by the user; D5 pending a nod; D6
deferred by design.** The write-ups below record each decision and its rationale.

- **D1. Target layout. SETTLED:** flat top-level, `nakama/` eliminated, as above.
  Executing (see step 4).
- **D2. SETTLED:** "kill the dups, keep the uniques." Concretely: delete the 185.88G
  that is duplicated elsewhere on Nakama, and **keep the ~5.2G of thinned-out
  `.stversions` history exactly where it already is**, per **D8** below. (An earlier
  revision proposed rehoming those uniques to
  `archive/machine/zadash/sync_hist-20260519/`; D8's `copy` semantics make that
  unnecessary, so it is withdrawn.) The 85.83M `nas-xfer` listing is abandoned as
  regenerable.
- **D3. SETTLED:** `absalom-old` and the clickout logs to live in `archive` (both
  already do: no action). `personal`'s 1.8G is abandoned as duplicated elsewhere:
  it is 1,833 of 1,837 files, being old `Dropbox/` content (`Camera Uploads`
  1,635.12M/305 f, `machine` 166.31M/24 f, `DropboxAdmin` 13.32M/25 f, `music`
  2.53M/1,462 f) plus 6 `blog` files and vim `.notes.sv*` swap cruft. **Security
  check: zero `sensitive` files in that set**, so the crypt-vault purge held.
- **D4. SETTLED:** add an `incrementals` retention window and tar each night's
  snapshot, shrinking Nakama and B2 permanently. Tracked in [TODO.md](TODO.md).
- **D7. SETTLED:** server-side copy, for the reasons below.
- **D9. Sync mode is decided PER SHARE, not globally. SETTLED 2026-07-26**, prompted
  by the user asking whether a no-`--delete` copy would remove the need for excludes
  (it does), and whether we would ever want `--delete` at all (for some shares, yes).

  | Shares | Mode | Rationale |
  |---|---|---|
  | `music`, `personal`, `proj`, `rpg`, `work`, `camera`, `backup` | **`sync`** | Real churn, so a clean mirror is what makes a DR restore correct |
  | `sync_hist` | **`copy`** | Accumulation is the point (D8) |
  | `archive`, `homes` | **`copy`** | Deep archival / frozen, so near-zero churn; also makes B2-only content safe with no exclude |
  | `incrementals` | **`copy`** | Append-only by nature, and D4's Nakama-side retention means B2 *should* keep more history than Nakama |

  **Why not `copy` everywhere** (which would be simpler and need no excludes at
  all): `copy` never removes anything, so every rename leaves its old path in B2
  forever, visible and indistinguishable from live data. That is not hypothetical
  here -- this project measured **425** renames in `camera`, **528** in `personal`,
  **11,531** in `proj`, **184,597** in `backup`. The decisive consequence is
  **disaster recovery**: restoring a `copy`-only share resurrects every file ever
  deleted plus both halves of every rename. Restoring `personal` would bring back the
  plaintext `Dropbox/sensitive/` tree that was deliberately purged, the deleted
  clickout logs, and the old `Taxes-20XX` layout. A backup that silently undoes your
  deletions (including security-motivated ones) is worse than one that does not.

  **Why `sync` does not violate invariant #3:** deletions become *hidden versions*,
  retained indefinitely by the keep-all lifecycle (confirmed empty on both buckets =
  keep-all). The live view mirrors Nakama; history accumulates underneath. **This is
  precisely why bucket-wide `cleanup-hidden` is catastrophic** -- see the warning in
  [b2-dedup-verification.md](b2-dedup-verification.md).

- **D8. `sync_hist` uses `copy`, not `sync`. SETTLED 2026-07-25 (user's design
  call), and it supersedes D2's rescue plan.**

  The user's requirement: version history should end up "in the places where they
  would have been had everything already been set up properly": Zadash (later
  Graymoor) may thin old versions locally, but had B2 been syncing nightly all
  along, those versions "would just live on in B2, in those same dirs where they
  originally were."

  That is achieved by using **`rclone copy` for the `sync_hist` share** while every
  other share uses `rclone sync`. `copy` never deletes at the destination, so once a
  version reaches B2 it stays at its original path forever, regardless of Zadash
  thinning it away later. B2 becomes the **permanent, complete accumulator** of
  version history, which is exactly the stated ideal.

  **This eliminates the rescue step entirely.** The ~5.2G of thinned-out
  `.stversions` content is *already* at its original paths in B2
  (`sync_hist/personal/.stversions/thunderbird/...` and friends). Nothing needs
  moving to `archive/machine/zadash/...`; it only needs the sync to stop wanting to
  delete it. So the earlier proposal to rehome it is **withdrawn as unnecessary** and
  the 556G-free pressure on Nakama is avoided.

  Why not `sync` plus B2 versioning? Because with `sync` the thinned files become
  *hidden* versions: still retained and recoverable via `--b2-versions`, but no
  longer visible when browsing `sync_hist/.../.stversions/`. For a history store you
  want them visible at their original paths, which is what `copy` gives.

  Consequences to accept:
  - **`sync_hist` in B2 grows without bound** (currently 889.5G after the move).
    That is inherent to "keep every version forever" and is the point. Worth a
    Phase 5 size watch so growth is observed rather than discovered.
  - Live (non-`.stversions`) files deleted on the cluster also linger in
    `sync_hist/<folder>/` rather than disappearing. Harmless, and arguably correct
    for a history store.
  - The one-time cleanup of the 185.88G duplicated-elsewhere content is still worth
    doing (D2), and under `copy` semantics it is permanent: nothing re-uploads it,
    because it is not on Nakama's `sync_hist` to begin with.
- **D2. Top-level `sync_hist`: 191.1G / 114,650 files exist nowhere on Nakama.**
  Now characterized, and it is **not** what the name suggests: only **7,843 files
  are actual `.stversions` version history**; 106,807 are *live* file copies. It
  breaks into three very different piles:

  | Pile | Volume | What it is | Recommendation |
  |---|---|---|---|
  | `sync_hist/backup/` legacy | **119.47G / 101,745 files** | pre-2026 CloudBerry/Synology-era backup data: `local/NX-logs/*.bz2`, `local/chatgpt/archer-*` exports (2023), old machine backups. **Cross-checked against Nakama's `backup` share: genuinely absent.** | **attic** (see below) |
  | already-covered subset | 11.78G / 5,059 files | same tree, but these paths *do* exist in Nakama's `backup` share | abandon: redundant |
  | real `.stversions` history | ~54.7G / 7,843 files | genuine old Syncthing versions, e.g. `personal/.stversions/Dropbox/machine/caemlyn/thunderbird/...` from 2023 | attic or abandon: historical only |

  **Recommendation: attic the 119.47G rather than abandon it.** It is the only
  copy of a decade of backup-tool output, it costs ~$0.72/month to keep, and
  moving it to `_attic/` is a server-side operation that takes it out of the
  sync's path permanently. The 11.78G redundant subset and the `.stversions`
  history are both reasonable to abandon, but neither is urgent: attic is cheap
  and reversible, deletion is not.

- **D3. Per-share triage of the smaller "only in B2" sets.** All now enumerated:

  | Share | Absent | What it is | Recommendation |
  |---|---|---|---|
  | `backup` | 12.8G / 21,543 | `machine/absalom-old/...`: retired-host backups incl. git internals | attic |
  | `work` | 4.0G / 623 | **confirmed the clickout logs**: `ce/clickout-2022/apache-feb10/*` (165M + 190M apache logs). Also one file literally named `'` | **attic: known must-keep** |
  | `personal` | 1.8G / 1,837 | moved Taxes, ballot files, purged `Dropbox/sensitive` remnants | attic the real, abandon the rest |
  | `music` | 897.1M / 31 | 876M of `incoming/*.zip`, **verified unpacked on Nakama** | abandon |
  | `archive` | 108.8M / 12 | small legacy remnant | abandon |
  | `camera` | 54.1M / 30 | remainder after 425 renames | abandon |
  | `rpg` | 38.9M / 1 | single file | abandon |
  | `proj` | 27.1M / 867 | cruft plus deleted content | abandon |
- **D4. `incrementals` retention.** 2.83M files growing nightly, because
  `purple-snapshot` writes a full copy each night. Sync it as-is (cheap in
  storage, ugly in object count), add a retention window, or tar each night into
  one file? Recommend a retention window plus tarring: it shrinks both Nakama and
  B2 permanently.
- **D5. `Public`. SETTLED (user: "useless"):** exclude from the sync entirely and
  delete the 4 stale objects under `nakama/Public`. It is QNAP's default public
  share, holding 2 machine-generated IHM disk-health files
  (`ihm_health_*.sm2`, `ihm_statistics_*.log`). Not user data.
- **D6. `avalir/` + `zadash/` (127.6G).** These are **top-level prefixes in the
  bucket, not shares and not directories inside any share**: the fire-evac upload
  put each machine's non-share data under its own hostname prefix. Investigated
  2026-07-25, and the two are nothing alike:

  | Prefix | Contents | Verdict |
  |---|---|---|
  | **`avalir/`** 72.1G | Avalir's `$HOME` state that lives in no share: `VirtualBox-VMs/` **60.34G**, `local/data` 8.41G, `vivaldi/` browser profile 3.07G, plus `thunderbird`, `mozilla`, `workproj/archer-boot-host` | **genuinely unique**: keep. Nothing on Nakama corresponds to it |
  | **`zadash/`** 55.5G | **only** `camera-bak/`: a whole-share backup of `camera` | **pure duplication**: deletable |

  **`zadash/camera-bak` is a complete duplicate of the `camera` share.** Of its
  8,149 objects: **8,121 are SHA1-identical** to `camera/` (39.90G), 28 are
  same-path/same-size but unverifiable (15.60G, missing hash on one side: Case B),
  **0 differ in content, and 0 paths are unique.** So the whole 55.5G prefix can go
  once the 28 are resolved, making it the cheapest large win available after the
  `nakama/` dedup.

  **`zadash/` disposition: SETTLED 2026-07-25 (user):** delete the whole prefix.

  **`avalir/` disposition (user's rule):** content that exists on Nakama goes to
  `backup/snapshots/avalir/<YYYYMMDD>/`; content that does not goes to
  `archive/snapshots/avalir/<YYYYMMDD>/`. Measured split:

  | | Files | Volume | Largest components |
  |---|---|---|---|
  | **exists on Nakama** | 54,241 | **~7.94G** | matches at `backup:snapshots/screen-buflog` (5.01G/6,133 f), `backup:snapshots/config` (2.46G/18,782 f), `archive:local/vivaldi` (0.33G/21,887 f), `archive:local/thunderbird` (0.06G/159 f) |
  | **unique to B2** | 4,477 | **~64.13G** | `VirtualBox-VMs/cheops_ce-dev-sandbox_1691306679737_41191` **60.34G in 7 files** (a dev sandbox VM, epoch-stamped Aug 2023); then `local` 3.40G, `vivaldi` 0.35G |

  The on-Nakama matches are **real, not coincidental**: they cluster into sensible
  destinations rather than scattering, which is what a false size+basename match
  would do.

  **Date:** the documented fire-evac push is **2026-05-19**; B2's own object stamps
  say `d20260520` (UTC), consistent with an upload running overnight 05-19 into
  05-20 local. Using **20260519** to match the documented event.

  **Path convention note:** the existing Nakama trees use a *flat* `<host>-<date>`
  form (`backup/snapshots/caemlyn-20260224`,
  `archive/snapshots/unknown-mach-20220227`), not the nested `avalir/<date>` the
  user specified. Following the user's explicit path; worth a nod if they would
  rather match the existing convention (`avalir-20260519`).

  ### `avalir/` disposition: SETTLED 2026-07-25 (user)

  - **The ~7.94G that exists on Nakama: DELETE** from `avalir/`, "as long as we're
    following the same protocol" -- i.e. **Case C** of
    [b2-dedup-verification.md](b2-dedup-verification.md), so each victim needs a
    *hash-proven* survivor, not a size+basename match. The survivors are already in
    existing Nakama snapshot dirs, so Phase 4 mirrors them to B2 on its own.
  - **The ~64.13G unique (incl. the 60.34G VM): keep, B2-only.** User: "I honestly
    don't know if the virt *is* rebuildable from the image, but I guess keep it: B2
    only -- no need to clog up the NAS." **Do not pull it back down to Nakama.**
  - **Destination: `archive/snapshots/avalir-fire-evac/`**, using the flat
    `<host>-<label>` form that matches the existing trees
    (`archive/snapshots/caemlyn-pre-decommission`,
    `backup/snapshots/caemlyn-20260224`). The user offered either this or
    `backup/snapshots/avalir-<YYYYMMDD>/`; `archive` + the `fire-evac` label fits,
    since what remains is archival, dateless in character, and deliberately
    B2-only. Server-side copy, no egress, no Nakama space.

  ### Case C verification result: the heuristic was wrong about 1,339 files

  Ran `bin/b2-verify-survivor` over the whole `avalir/` prefix (58,718 objects /
  72.1G) on 2026-07-25, proving each candidate victim against a *hash-matched*
  survivor at a path Nakama actually holds. It took 72s and 352MB RSS. The result
  splits four ways, and materially revises the earlier size+basename estimate:

  | Class | Files | Bytes | Meaning and disposition |
  |---|---|---|---|
  | `proven` | 38,570 | **6.2G** | SHA1-proven twin exists in B2 at a Nakama-held path: **delete** (Phase A -> soak -> purge) |
  | `unproven_survivor_absent` | 14,332 | 1.7G | survivor is on Nakama but **not yet uploaded to B2**: **defer**, re-verify after Phase 4's first sync, then delete |
  | `unproven_hash_mismatch` | 1,339 | 86.8M | size+basename matched but **content differs**: NOT duplicates, treat as unique -> **move** |
  | `unproven_no_candidate` | 4,477 | 64.1G | genuinely unique (the 60.34G VM and friends): **move** |

  **The headline: 1,339 objects would have been wrongly deleted** had we trusted the
  `size|basename` heuristic, and the "exists on Nakama" figure shrank from 7.94G to a
  provable 6.2G. This is the concrete justification for Case C's insistence on hash
  proof, and the same discipline must be applied to the ~205G of cross-share
  duplication elsewhere: **expect that estimate to shrink too.**

  So the move set is `unproven_no_candidate` + `unproven_hash_mismatch` =
  **5,816 objects / ~64.2G** to `archive/snapshots/avalir-fire-evac/`, and the
  delete set is 38,570 objects / 6.2G now plus 14,332 / 1.7G after the first sync.

  ### No exclude needed, because `archive` syncs with `copy` (see D9)

  An earlier revision of this doc required an `archive/snapshots/avalir-fire-evac/**`
  exclude, on the assumption that `archive` would use `rclone sync`. **D9 settles
  that `archive` uses `copy` instead**, so B2-only content under it is safe by
  construction and the exclude (and the fragility that came with it) is gone.
- **D7. Move mechanism.** Server-side copy (~$13 total in class C transactions,
  fast, keeps the offsite copy intact throughout) versus deleting and letting
  Nakama re-upload (free, but ~1TB over home upstream taking days, and it opens a
  window where B2 has no copy). **Strongly recommend server-side copy.**

---

## Execution sequence

Each step is gated; nothing after step 3 happens without an explicit go-ahead.

1. ~~**Finish the Nakama inventory.**~~ **DONE 2026-07-25:** 7,268,495 files /
   2,272.8 GB across 12 shares, zero errors.
2. **Three-way reconciliation** per share via **`bin/b2-reconcile`** (built
   2026-07-25): Nakama vs B2-top vs B2-`nakama/`, classifying every path into one
   of eight classes and reporting **SHA1-proven** reclaimable bytes rather than
   the size-only upper bound. Produces the triage list that answers D2 and D3.
   *Read-only.* Needs a hash listing of the bucket (`--format hsp --hash SHA-1`,
   same API cost as the size listing, since B2 returns the SHA1 in the same
   response).

   The eight classes, and what each implies:

   | Class | Meaning | Action |
   |---|---|---|
   | `ok_in_place` | on Nakama, present top-level | nothing |
   | `upload_from_nakama` | on Nakama, absent from B2 | the sync uploads it |
   | `move_to_toplevel` | on Nakama, only under `nakama/` | move server-side (or let the sync upload) |
   | `dup_delete_nakama` | on Nakama, in **both** B2 places | delete the `nakama/` copy |
   | `orphan_toplevel` | **not** on Nakama, only top-level | **triage** |
   | `orphan_nakama` | **not** on Nakama, only under `nakama/` | **triage** |
   | `orphan_both` | **not** on Nakama, in both | **triage**, then dedup |
   | `cruft` | `.sync/`, `.bzEmpty`, `.sync-conflict`, `@eaDir` | abandon |

   `b2-reconcile` streams through an external `sort` rather than building hashes,
   so memory is flat: necessary, since `archive` alone is ~6.5M records and Avalir
   had only ~5G free. Measured: ~6s and 12MB RSS for `camera`.

   **A path-orphan is not necessarily a content-orphan.** A file renamed or moved
   on the live cluster shows up as an orphan at its old B2 path, which looks like
   data loss and is not. So `b2-reconcile` also splits every orphan by whether its
   byte count still exists *somewhere* on Nakama:

   - `renamed_likely`: the size matches something on Nakama, so the content was
     reorganized rather than lost. Safe to abandon.
   - `absent_from_nakama`: no size match at all, so **B2 may hold the last copy.**
     This is the only set that needs real human judgement.

   This collapses the triage surface enormously. Worked example, `camera`: 455
   orphan files totalling 5.4G looks frightening, but 425 of them (5.4G) are
   renames and only 30 files (54.1M) are genuinely absent.

### Full reconciliation results (2026-07-25)

All 12 shares, against the complete SHA-1 listing (7,581,671 objects / 6,824,622
files, no errors, **281 objects lacking a SHA1**) and the complete Nakama
inventory (7,268,495 files / 2,272.8 GB).

| Share | ok in place | upload | move to top | dup (size) | **dup (SHA1-proven)** | orphans: renamed | **orphans: absent** | cruft |
|---|---|---|---|---|---|---|---|---|
| `sync_hist` | 0 | 0 | 17,113 / 30.7G | 479.4G | **445.7G** | 812,626 / 180.6G | **114,650 / 191.1G** | 146,812 / 8.1G |
| `archive` | 0 | 0 | 3,228,810 / 886.4G | 211.5G | **66.0G** | 3,330 / 16.2G | **12 / 108.8M** | 19,886 / 665.6K |
| `backup` | 178,374 / 45.3G | 101,366 / 7.8G | 0 | 38.8G | **38.0G** | 184,597 / 3.9G | **21,543 / 12.8G** | 39,081 / 180B |
| `homes` | 0 | 0 | 108,517 / 156.1G | 0 | 0 | 0 | 0 | 1 / 78B |
| `personal` | 533 / 1.2G | 216 / **125.7G** | 0 | 7.5G | **6.3G** | 528 / 186.3M | **1,837 / 1.8G** | 458 / 5.9M |
| `music` | 26,977 / 155.8G | 44 / 388.9M | 0 | 0 | 0 | 32 / 243.6M | **31 / 897.1M** | 1,672 / 487.0M |
| `camera` | 10,728 / 68.3G | 4 / 11.0M | 0 | 0 | 0 | 425 / 5.4G | **30 / 54.1M** | 294,898 / 413.4M |
| `rpg` | 11,417 / 32.9G | 11 / 15.8M | 0 | 0 | 0 | 2 / 46.7M | **1 / 38.9M** | 1,481 / 0B |
| `work` | 8 / 3.1M | 7 / 129.6K | 0 | 4.8G | **4.3G** | 436 / 1.2G | **623 / 4.0G** | 349 / 2.4K |
| `proj` | 825 / 10.8M | 2,143 / 7.9M | 0 | 883.0M | **882.1M** | 11,531 / 15.8M | **867 / 27.1M** | 12,992 / 1.2G |
| `incrementals` | 0 | 2,829,858 / 18.9G | 0 | 0 | 0 | 0 | 0 | 0 |
| `Public` | 0 | 0 | 2 / 4.0M | 0 | 0 | 0 | 0 | 2 / 180B |
| **TOTAL** | | **~152.8G** | **~1,073G / 3.35M** | **~742.9G** | **~561.2G** | **~207G** | **~139,594 / ~210.8G** | **~516K / ~9.8G** |

### What the SHA1 pass changed

- **Proven reclaimable is ~561G, not the ~742G size-only estimate.** The dedup
  doc flagged its figure as an upper bound, and the shortfall has a single
  identifiable cause.
- **`archive` is the outlier: only 66.0G of its 211.5G duplication is
  hash-provable.** 145.5G sits in **51 large files with no SHA1 at all**;
  `sync_hist` has the same in 62 files / 32.3G. Per the standard of proof these are
  **disqualified from automatic deletion.**
  - **CORRECTION 2026-07-25:** an earlier revision of this doc claimed a modern
    rclone would unlock that ~180G. **It will not.** Tested directly: v1.74.4 is
    no more able to hash those objects than v1.53.3, because the
    `large_file_sha1` metadata was never stored. See
    [b2-dedup-verification.md](b2-dedup-verification.md) for the remedy, which is
    to stream the keeper and hash it locally rather than to upgrade anything.
- **The triage surface is ~211G, not the ~466G first estimated.** Most apparent
  orphans are renames or cruft. `homes` is the cleanest illustration: it went from
  an apparent 407-file discrepancy in both directions to **zero** once a grouping
  bug was fixed.
- **Caveat on `sync_hist`'s rename detection.** Size-matching is weaker evidence
  inside `.stversions` trees, where many small files share byte counts, so its
  "812,626 renamed" figure should be treated as less reliable than the same
  classification elsewhere. Its 191.1G `absent_from_nakama` is the number that
  matters for D2, and it wants a closer look before any decision.

### `music` and `camera` are fully resolved

**Nothing in either needs preserving that is not already on Nakama.** `music`'s
897.1M of absent orphans is 876M of 8 `incoming/*.zip` album archives, and the
Phase 3 doc's claim that those were unpacked and filed was **verified**: every one
has its unpacked tracks on Nakama (10 to 76 files each). The rest is `.bak`/`.m3u`
tracklist cruft plus ~14M of loose singles. `camera`'s 5.4G of orphans is 425
renames, leaving 54.1M.

### A bug worth knowing about

The first run of `b2-reconcile` reported the *same path* as both
`upload_from_nakama` and `orphan_nakama`. Cause: the external `sort` ran under a
UTF-8 locale, and locale collation ignores punctuation and control characters at
the primary level, so `<path>\x01K` and `<path>\x01N` could be separated by an
unrelated `<path>-other\x01T`, splitting one file's records into two groups. **Any
tool that groups records by an external sort needs `LC_ALL=C`.** The script now
forces it and asserts that the input never sorts backwards, so a regression fails
loudly instead of quietly producing plausible wrong numbers.
   **DONE 2026-07-25** for all 12 shares; results and per-share triage above.
3. **Present the triage list and settle D2 through D7.** *No mutation.*
   **Triage characterized 2026-07-25; awaiting the user's decisions.**
4. **Execute the moves** (bucket 2). Additive and therefore safe: server-side
   copy, then verify by SHA1, and only then let the source be deletable.

   **STARTED 2026-07-25 04:08 via `.b2-dedup-20260725/do-moves.sh` on Avalir**
   (`rclone copy --ignore-existing`, so it can only add objects and never
   overwrites a top-level keeper). Verified by re-measuring the destination:

   | Share | before | after | delta | status |
   |---|---|---|---|---|
   | `sync_hist` | 1,445,730 / 858.8G | 1,462,844 / 889.512G | **+17,114 / +30.7G** | **DONE** 07-25 04:18 (10.5 min) |
   | `homes` | absent | 108,518 / 156.069G | **+108,518 / +156.1G** | **DONE** 07-25 05:07 (49 min) |
   | `archive` | 74,051 / 227.9G | **3,302,863 / 1.088 TiB** | **+3,228,812 / +860.2G** | **DONE** 07-26 03:44 (22.6 hr) |
   | `avalir/` unique -> `archive/snapshots/avalir-fire-evac/` | absent | **5,816 / 64.227 GiB** | **+5,816 / +64.2G** | **DONE** 07-26 04:11 (8.7 min) |

   **STEP 4 IS COMPLETE.** ~1,137G promoted, nothing deleted. Every count was
   predicted in advance and matched:

   - `sync_hist` +17,114 against `b2-reconcile`'s 17,113 + 1 dir marker, and the
     dry-run's independent 17,114.
   - `homes` 108,518 against 108,517 + 1 marker.
   - `archive` 3,302,863 against 74,051 + 3,228,810 = 3,302,861 + 2 markers.
   - `avalir` 5,816 against the Case C move-set of exactly 5,816, dry-run
     confirmed, with the 60.34 GiB VM disk image intact at the destination.

   Three independent derivations (reconcile, dry-run, post-hoc `rclone size`)
   agreeing on every share is the strongest completeness evidence available short of
   a full re-listing.

   **"Move" here means copy: every source still exists.** These were `rclone copy`
   operations, so `nakama/{sync_hist,homes,archive}` and the `avalir/` originals are
   all still in place, and that content is now deliberately duplicated. Retiring the
   sources is the *deletion* work (steps 5 onward) and is separately gated. So the
   bucket is temporarily **larger**, not smaller, and no saving has been realized
   yet: that is the intended, safe ordering (prove the destination before touching
   the source), not an oversight.

   **Second lesson on logging.** The `avalir` run added `-v --stats-log-level
   NOTICE`, and the difference is stark: a real `copied=5816` count and visible
   progress lines, versus the earlier runs' empty logs and misleading `copied=0`. Also
   beware grepping logs for `ERROR|Failed`: this repo contains a file literally named
   `errors` (`workproj/archer-boot-host/lib/bash/errors`), which matched twice and
   looked like a failure both times. Anchor such greps to the log's severity field.

   **Lesson: log with `-v`.** These runs used default verbosity, at which rclone
   logs **nothing** for a successful copy, and periodic `--stats` output is
   INFO-level and therefore also suppressed. The logs came out **0 bytes** and a
   `grep -c Copied` gave 0, which looks exactly like total failure. Don't diagnose
   from the log: verify with `rclone size <destination>` against the expected
   count. Add `-v --stats-log-level NOTICE` next time.

   Throughput note: ~37 objects/sec at `--transfers 16`, so per-object API latency
   dominates and the millions-of-small-files shares are the slow ones, not the big
   ones. `archive`'s large files finished early; its tail is ~2M small objects.
5. **Execute the duplicate deletions** (bucket 1) via the two-phase mechanism in
   the dedup doc: hide, 30-day soak, then purge versions. This is the step that
   needs invariant #3's exception written into the README.
6. **Stand up the sync, `--dry-run` first**, per share, and **require the
   proposed deletion list to be empty or fully explained** before any real run.
   This dry-run is also the proof that steps 4 and 5 were correct.
7. **First real runs with `--backup-dir`** (see gates below), then review what
   landed there.
8. **Install the cron** on Nakama (`/etc/config/crontab`, not makeln), with the
   script version-controlled under `conf/crontab/`, plus the Phase 5 monitoring
   so a failed or missed run is noticed.

## Is the cleanup one-time? (asked 2026-07-26) -- mostly, but not entirely

Worth stating precisely, because the answer differs depending on what "deleted"
means:

- **Irreversible byte-destruction: YES, one-time.** The invariant-#3 exception covers
  a bounded, manifest-driven set: the `nakama/` prefix, the `zadash/` prefix, and the
  `avalir/` proven dups. Once Phase B purges those versions, that work is finished and
  the exception is spent. Nothing in the steady state destroys bytes.
- **Live-view deletions: NO, those continue every run, by design.** For the seven
  `sync`-mode shares (D9), every run removes from B2's live view anything that is no
  longer on Nakama. Those become **hidden versions**, retained indefinitely, so they
  are recoverable and do not breach invariant #3 -- but it would be wrong to think
  "nothing is ever removed again." Something is removed from the live view every time
  a file is deleted or renamed on Nakama.
- The four `copy`-mode shares (`sync_hist`, `archive`, `homes`, `incrementals`) never
  delete anything, ever.

### The two things that actually deserve ongoing worry

1. **A Nakama-side loss propagates to B2's live view.** The classic sync hazard: a
   drive failure, an accidental `rm`, or a bad Syncthing "Revert Local Changes"
   removes files on Nakama, and the next run dutifully removes them from B2's live
   view too. The bytes survive as hidden versions, but the mirror silently degrades.
   **Mitigation (adopt these on every `sync`-mode run):**
   - **`--max-delete N`** and/or **`--max-delete-size SIZE`**: rclone aborts the whole
     sync rather than proceeding if it would delete more than the threshold. A
     catastrophe on Nakama then produces a failed job and an alert instead of a
     faithfully-mirrored disaster. Pick a threshold from observed normal churn.
   - **`--track-renames --track-renames-strategy hash`**: a renamed file becomes a
     **server-side move** instead of delete-plus-reupload. That means no hidden
     version is created and no bytes are re-uploaded. Given the measured rename
     volumes (184,597 in `backup` alone), this materially reduces both cost and
     version-history noise. It is the single best flag on this list.
   - Phase 5 monitoring should alert on a *failed or aborted* run, not just a missed
     one, since `--max-delete` works by failing.

2. **Hidden versions bill forever, so the bill grows with churn.** "Never delete from
   B2" plus `sync` semantics means storage rises monotonically with how much you
   change. That is the intended trade, but it creates a **scheduled temptation**: at
   some future point the bill will look worth trimming, and the obvious-looking way to
   trim it is the one command documented as catastrophic
   (`cleanup-hidden` at bucket or share root). The defense is that the guardrail lives
   in `b2-dup-prune` (which must refuse those arguments) rather than in whoever
   happens to be looking at the bill that day.

**Measured 2026-07-26** with a full `--b2-versions` listing (12,241,056 entries vs
7,581,671 live):

| | Objects | Volume |
|---|---|---|
| current versions | 10,185,027 | **4,557.02 GB** |
| superseded (hidden) versions | 711,623 | **458.40 GB** |
| **bucket total** | **10,896,650** | **5,015.41 GB (4.90 TiB)** |

So ~458G, about **$2.75/month**, already goes on retained history. Where it sits is
instructive: `backup` **206.03G across 634,666 versions** and `sync_hist` 171.31G
across 50,703, then `music` 32.75G, `archive` 23.05G, `camera` 19.95G. That matches
where churn actually happens, and it is the growth curve the `--track-renames`
recommendation above is meant to flatten.

**Crucially, the `nakama/` prefix has ZERO superseded versions** (it appears nowhere
in that breakdown): fire-evac wrote it once and nothing ever overwrote it. That makes
retiring it clean -- a Phase B purge there removes exactly what Phase A hid, with no
accumulated history caught in the blast radius. The prefixes where old versions *are*
concentrated are precisely the ones a scoped purge must never be pointed at.

That same pass settled the open security TODO: no `Dropbox/sensitive` path survives at
any version. See [TODO.md](TODO.md) for the positive control that makes the empty
result meaningful.

## Phase A totals as of 2026-07-27 (all hidden, none purged)

| Prefix | Objects hidden | Volume |
|---|---|---|
| `nakama/archive` | 3,279,399 | 976.6G |
| `nakama/sync_hist` | 387,818 | 474.0G |
| `nakama/homes` | 108,282 | 153.9G |
| `avalir/` | 46,925 | 70.4G |
| `zadash/` | 8,094 | 40.8G |
| `nakama/backup` | 287,945 | 37.9G |
| `nakama/personal` | 2,790 | 6.5G |
| `nakama/work` | 2,578 | 4.3G |
| `nakama/proj` | 35,479 | 881.4M |
| `sync_hist/` orphans (stage 4) | 916,058 | 218.3G |
| `nakama/Public` (D5 outright) | 4 | 4.0M |
| **TOTAL** | **5,075,372** | **~1,983G (~1.94 TiB)** |

Every share reported **0 skipped**. **~177G is deliberately deferred** as unprovable:
`archive` 121.3G (38 unhashed-survivor files + 198 no-candidate), `sync_hist` 36.1G,
`zadash` 14.7G, `avalir` 1.6G, `homes` 2.2G, `backup` 0.9G, plus `nakama/Public`'s 4
objects.

> **The bill has not changed yet, and will not until Phase B.** Everything above is
> *hidden*, which in B2 means retained as a version and still billed. Storage drops only
> when the versions are purged on/after **2026-08-26**. The bucket is in fact slightly
> *larger* than when this started, because the ~1,137G of moves added copies whose
> sources are now hidden rather than gone.

## Phase B: what was actually reclaimed (2026-07-28 onward)

**Corrected savings estimate.** An earlier revision of this doc claimed ~$140/year. That
was wrong: it counted the full ~1.95 TiB of duplication as savings, but ~1,137G of it had
to be **copied** to the top level before the originals could go, so eliminating the
duplication required temporarily creating a duplicate. Measured figures:

| Point | Live | Versions | Total billed |
|---|---|---|---|
| Project start (07-25) | 3,418.9G | 458.4G | **3,877G ≈ $23.3/mo** |
| Peak (after moves, before purging) | ~4,556G | 458.4G | **~5,014G ≈ $30.1/mo** |
| Target (after all Phase B) | ~2,573G | ~458G | **~3,031G ≈ $18.2/mo** |

So the honest net is **~846G / ~$5.1/month (~$61/year)**, plus whatever the deferred
~313G of Case B eventually yields. Note the bill *rose* to ~$30/mo mid-project and only
drops below the starting point once `archive` is purged: that overhang is inherent to
consolidate-then-delete, and is worth stating up front next time.

**Purge results, per prefix (billed = live + all versions):**

| Prefix | Before | After | Reclaimed |
|---|---|---|---|
| `nakama/archive` | 1,097.9G | 121.30G | **976.60G** |
| `nakama/sync_hist` | 510.04G | 36.08G | **473.96G** |
| `nakama/homes` | 156.07G | 2.22G | **153.85G** |
| `zadash/` | 55.50G | 14.66G | **40.84G** |
| `nakama/backup` | 38.84G | 0.90G | **37.94G** |
| `nakama/personal` | 7.64G | 1.19G | **6.45G** |
| `nakama/work` | 6.78G | 2.50G | **4.28G** |
| `nakama/proj` | 0.87G | 0.01G | **0.86G** |

All completed with `rc=0`, survivors verified intact. What remains in each prefix is
exactly the deferred Case B material the protocol refused.

**PHASE B FOR `nakama/` AND `zadash/` COMPLETE 2026-07-29 03:51.** The whole `nakama/`
prefix went from 1,818.13G to **164.19G billed (2,922 entries)**, so **1,653.94G
reclaimed** there, plus 40.84G from `zadash/`: **1,694.78G permanently gone**, against a
projection of ~1,695G. `archive` alone took 20.3 hours for its 3.28M versions.

Bucket position, **measured directly** on 2026-07-29 04:15 with a full `--b2-versions`
pass rather than inferred: **6,784,265 entries / 3,320.6G**, i.e. **~$19.9/mo**, down from
~5,014G / ~$30.1/mo at peak and below the ~3,877G / ~$23.3/mo it started at. That is
within 1.6G of the per-prefix arithmetic, so the two methods agree.

Two purges remain to reach the ~3,031G target: `avalir/` (70.4G, Phase A done) and
stage 4's `sync_hist/` orphans (218.3G, blocked on scoping).

**Purge throughput is ~44 versions/sec**, slower than the ~80/sec of plain deletes, and
`--transfers 32` made no measurable difference: `cleanup-hidden` is a backend command and
evidently ignores it. Budget accordingly: `archive`'s 3.28M versions take ~21 hours.

### "Are we done with deletions after stage 4?" -- no, and it is worth being precise

Finishing stage 4 completes the **hiding**. Three things remain after it, and the
largest is the one that actually reclaims anything:

1. **Phase B purges (on/after 2026-08-26).** The irreversible removal of ~1.72 TiB of
   hidden versions across nine prefixes. At the measured ~80 objects/sec this is ~12
   hours for `archive` alone, so it must run detached. **This is the step that changes
   the bill.**
2. **The deferred Case B set (~177G).** Not resolved, only deferred: pairs whose
   surviving copy has no SHA1 in B2, needing the hash-on-Nakama or stream-and-hash
   verification. User deferred this "possibly much later".
3. **`avalir/`'s 1.6G**, which should resolve itself once the first Phase 4 sync uploads
   the survivors that are on Nakama but not yet in B2. Re-verify then; do not force it.

So the honest state after stage 4 is: **everything provable is hidden, nothing is
reclaimed.**

## The space-savings pass: staged, per-target, resumable

The user's constraint (2026-07-27): this will span hours or days across sessions, so
**list only what is about to be deleted**, delete it, then move to the next target.
No more bucket-wide listings. Each stage is therefore self-contained and picks up
cleanly in a later session.

Per-stage recipe: scoped hash listing -> `b2-verify-survivor` -> manifest ->
`b2-dup-prune --noaction` -> Phase A hide -> record soak date in
[TODO.md](TODO.md) -> Phase B purge after 30 days.

| # | Target | Volume | Status |
|---|---|---|---|
| 1 | `zadash/` (duplicate of `camera`) | 40.8G proven | **Phase A DONE 2026-07-27**; purge due 2026-08-26 |
| 2 | `avalir/` (dups + originals of the promoted uniques) | **70.4G proven** | **Phase A DONE 2026-07-27**; purge due 2026-08-26 |
| 3 | `nakama/` per share, smallest first | **1,818.13G** | **IN PROGRESS 2026-07-27**: `proj`/`work`/`personal` done attended; `homes`/`backup`/`sync_hist`/`archive` launched unattended |
| 4 | `sync_hist` cross-share dups | **218.3G proven** | **Phase A DONE 2026-07-28 00:58**; purge due 2026-08-27 |

### Stage 3 breakdown and running order

The survivor for `nakama/<share>/<rel>` is simply `<share>/<rel>`, which Nakama holds
by definition, so **no `--survivor-prefix` is needed** and each share is independent.
Scope each run to `nakama/<share>` + `<share>` only. Smallest first, so the cheap ones
shake out any surprises before the expensive ones:

| Order | Share | Objects | Volume | Listing scope (both sides) |
|---|---|---|---|---|
| 1 | `nakama/Public` | 4 | ~0 | trivial |
| 2 | `nakama/proj` | 36,512 | 0.87G | ~100K objects, seconds |
| 3 | `nakama/work` | 2,947 | 6.78G | ~7K, seconds |
| 4 | `nakama/personal` | 2,873 | 7.64G | ~9K, seconds |
| 5 | `nakama/backup` | 287,965 | 38.84G | ~1.0M, ~5 min |
| 6 | `nakama/homes` | 108,518 | 156.07G | ~217K, ~1 min |
| 7 | `nakama/sync_hist` | 388,757 | 510.04G | ~1.85M, ~9 min |
| 8 | `nakama/archive` | 3,279,637 | 1,097.89G | ~6.6M, ~31 min |

**Expect `nakama/archive` to fall short of its full 1,097.89G.** Its survivors at
top-level `archive/` include the 51 unhashed objects (145.5G) from the 281-object Case
B set, and a pair cannot be hash-compared when the *survivor* has no hash. So roughly
145G of that share should come back `unproven_survivor_unhashed` and defer, leaving
~950G retirable. Same effect, much smaller, on `sync_hist` (62 files / 32.3G).

**Also worth checking during step 8:** whether the server-side promotion *created* new
unhashed objects. B2 preserves `contentSha1` on a copy under the 4G cutoff but a
multipart copy may not, and 6 files in `archive` exceed 4G. If the promoted copies of
those lost their hashes, they will surface as `unproven_survivor_unhashed` too.

**The double-listing fix is DONE (2026-07-27):** use
`b2-dup-prune --preview-then-run` for every stage-3 share, so the preview and the
deletion share one fresh listing instead of paying ~31 min twice on `archive` alone.
**Pass `--max-skip` explicitly on the big shares** -- the default `max(10, 5%)` would
let a 3.28M-row manifest skip 163,981 rows before aborting, which is no alarm at all.
Something like `--max-skip 1000` is a real tripwire.

Per-share command shape for stage 3:

```console
# scoped listing: just this share, both sides
rclone lsf -R --format hsp --separator '|' --hash SHA-1 b2:barefoot-common/nakama/<share>
rclone lsf -R --format hsp --separator '|' --hash SHA-1 b2:barefoot-common/<share>
# (prefix each with its path, as stage 1/2 did, then concatenate)

b2-verify-survivor --victim-prefix nakama/<share>/ --b2 stage3-<share>.lsf \
    --nakama-inv 'nakama-<share>.inv' --detail-out <share>.detail
# build manifest from the 'proven' rows, bucket-qualified
b2-dup-prune --preview-then-run --phase A --max-skip 1000 \
    --manifest <share>.manifest --allow-prefix barefoot-common/nakama/<share>
```

### Stage 1 result (`zadash/`, 2026-07-27) -- the first deletion under the exception

Scoped listing of just `zadash/` + `camera/` (314,276 entries, ~3 min) rather than the
whole bucket. `b2-verify-survivor` proved **8,094 of 8,149 objects** against
hash-matched survivors in `camera/`; `b2-dup-prune` re-listed both prefixes at delete
time and re-verified all 8,094 with **0 skipped**.

Verified after:

| Check | Result |
|---|---|
| `zadash/` live view | 55 objects / 14.663 GiB (was 8,149 / 55.5G) |
| `zadash/` with `--b2-versions` | 8,162 entries: **every hidden object retained** |
| survivor `camera/` | 306,081 files / 74.112 GiB, **untouched** |

**55 objects / 14.7G deliberately survive:** 26 whose survivor in `camera/` has no
SHA1 (Case B) and 29 with no survivor Nakama actually holds. The tool refused them
rather than guessing, which is the protocol working as intended.

Storage has **not** dropped yet: Phase A only hides. That is the soak.

### Stage 2 result (`avalir/`, 2026-07-27)

Scoped listing of `avalir/` + `backup/` + `archive/` (4,605,340 entries, ~12 min),
because this prefix's survivors are scattered rather than in one tree. With
`--survivor-prefix archive/snapshots/avalir-fire-evac` nominating the deliberately
B2-only tree, **46,925 of 58,718 objects (70.4G) proved out**; the dry-run and the
real run each re-listed 4,078,951 objects independently and both verified all 46,925
with **0 skipped**.

| Check | Result |
|---|---|
| `avalir/` live view | 11,793 objects / 1.649 GiB (was 58,718 / 72.1G) |
| `avalir/` with `--b2-versions` | 67,411 entries: **every hidden object retained** |
| survivor `archive/` | 3,308,679 / 1.151 TiB, untouched |

**A measurement trap worth remembering:** `archive/` reads as *larger* than the
3,302,863 / 1.088 TiB recorded after the moves, which looks alarming on a page about
deletion. It is exactly `+5,816` objects and `+64.227 GiB`, i.e. the
`avalir-fire-evac` copy that landed after that earlier figure was taken
(1196408949954 + 68963405751 = 1265372355705 bytes, matching to the byte). When a
survivor's size changes, do the arithmetic before concluding anything.

**Running total hidden and soaking: 111.2G** (40.8G + 70.4G), both due for purge
2026-08-26.

### Stage 3 progress (`nakama/` per share)

Driver: **`.b2-dedup-20260725/stage3-share.sh <share> [max-skip] [transfers]`** on
Avalir, which does the scoped listing, verification, manifest, and Phase A for one
share. One share per invocation, so this is resumable across sessions.

| Share | Hidden | Notes |
|---|---|---|
| `Public` | 4 (outright) | The dedup protocol correctly refused these: no top-level `Public/` exists to survive against. Cleared **2026-07-27** as the D5 outright-delete of machine-generated QNAP telemetry (`ihm_health_*.sm2`, `ihm_statistics_*.log`, 2 `desktop.ini`), which Nakama regenerates -- its copies were re-stamped the same day. Done with a plain `rclone delete` rather than `b2-dup-prune`, deliberately: there is no survivor to prove, so it is a decision, not a proof. Still a hide, so still reversible |
| `proj` | 35,479 / 881.4M | 0 skipped |
| `work` | 2,578 / 4.3G | 0 skipped |
| `personal` | 2,790 / 6.5G | 0 skipped |
| `homes` | 108,282 / **153.9G** | 0 skipped; live remainder 236 obj / 2.219 GiB |
| `backup` | 287,945 / **37.9G** | 0 skipped; live remainder 20 obj / 922.574 MiB |
| `sync_hist` | 387,818 / **474.0G** | 0 skipped; live remainder 939 obj / 36.080 GiB |
| `archive` | 3,279,399 / **976.6G** | 0 skipped; live remainder 238 obj / 121.297 GiB |

**STAGE 3 COMPLETE 2026-07-27 20:30.** The `nakama/` prefix went from ~4.1M objects /
1,818.13G down to **2,922 objects / 164.190 GiB** live. `archive`'s delete phase alone
ran 08:31:59 to 20:26:53, just under 12 hours for 3,279,399 objects (**76/sec**, in line
with the ~80/sec ceiling).

`archive`'s verification landed close to the advance prediction: **976.6G proven**,
with **38 files / 120.6G** deferred as `unproven_survivor_unhashed` (predicted ~145G)
and 198 files / 755.0M as `unproven_no_candidate`. **Memory was not a problem** despite
the concern above: it listed 7,485,813 entries and held 3.28M victims without trouble,
so no chunking was needed.

**Delete throughput tops out around 80 objects/sec.** Measured 51/sec at rclone's
default 4 transfers, 79/sec at 16, and **81/sec at 32** -- so raising parallelism past
~16 buys nothing, because B2 is rate-limiting rather than the client being idle. Budget
Phase B at the same pace: roughly 11 hours for `archive` alone.

**Delete throughput is the bottleneck, and it is latency-bound.** Measured: **51
objects/sec** at rclone's default 4 transfers (which is what stages 1-2 unknowingly
used), **79/sec** at 16. Deletes are one API call each, so parallelism is the only
lever; correctness is unaffected because each delete is idempotent and already
re-verified. `archive`'s 3.28M objects are ~11.5 hours at 79/sec, less if 32 helps.

**Watch for a memory ceiling on `archive`.** `b2-verify-survivor` holds every victim in
memory (387MB for `avalir`'s 58,718). At 3.28M victims that could reach several GB
against ~6G available, so it may need chunking by top-level subdirectory the way the
Nakama inventory did. The driver logs available memory before each share, and a failure
there is isolated: the overnight script logs it and moves on rather than aborting.

**Progress lives in `.b2-dedup-20260725/stage3-overnight.log`**, with per-share output in
`stage3-<share>.out`.

### Stage 4 result (`sync_hist` cross-share orphans, 2026-07-28)

**218.33G / 916,058 objects hidden, 0 skipped.** The plan estimated 185.88G; the proven
figure came out **larger**, and the reason is a deliberate scope choice worth recording:
instead of pre-filtering to the `absent_from_nakama` subset the old estimate used, all
**927,276** `orphan_toplevel` objects were fed to `b2-verify-survivor --victim-list` and
hash proof decided. That caught real duplicates inside the 812,626 "renamed_likely" set,
which the subset analysis had never examined.

So the `size|basename` heuristic was wrong in **both** directions: it over-claimed on
files whose content actually differed (the `avalir` case, 1,339 files) and under-counted
genuine duplicates here.

| Class | Files | Bytes | Disposition |
|---|---|---|---|
| `proven` | 916,058 | **218.3G** | hidden |
| `case_b_no_victim_hash` | 120 | 136.2G | refused: victim has no SHA1 (Case B) |
| `unproven_no_candidate` | 11,049 | 17.2G | refused: no survivor -- **this is the unique history that D2 protects** |
| `unproven_hash_mismatch` | 49 | 61.4M | refused: content genuinely differs |

Verified after: `sync_hist` live went 1,462,844 -> **546,786 objects**, exactly
1,462,844 - 916,058. Survivors were concentrated in `archive/` (910,233 of them), with
zero overlap between the victim and survivor sets, and `archive/` measured **byte-for-byte
unchanged** afterward (3,308,679 objects / 1,265,372,355,705 bytes, identical to its
pre-stage-4 figure).

**Consequence to understand:** these were stale entries in the *version-history* tree, so
`sync_hist/` now has holes where they were. No content is lost -- the bytes survive at
their `archive/` (etc.) paths -- but the tree is less complete to browse. That follows
D2's "kill the dups, keep the uniques", and the 11,049 genuinely-unique thinned versions
were refused and remain. Flagged to the user before execution and accepted.

**Memory note:** the verification peaked at **3.98 GB** against ~6-7G available, the
closest this project has come to the ceiling. A materially larger victim set would need
chunking.

### Safety gates

- **`--backup-dir` makes the cutover non-destructive.** Run the first syncs as
  `rclone sync ... --backup-dir b2:barefoot-common/_attic/swept-<date>/<share>`.
  Anything the sync would delete is *moved* there instead (server-side, within
  the bucket), so a wrong assumption costs a review pass rather than data. Drain
  the attic once confident. `_attic/` is outside every sync destination, so it is
  never itself swept.
- **`--dry-run` first, always**, per the repo command-safety convention: the flag
  goes first in the argument list.
- **Excludes** on every sync: `@Recycle/**`, `@Recently-Snapshot/**`,
  `.@__thumb/**`, `.qpkg/**`, and the Resilio `.sync/**` metadata.
- **A modern rclone on Nakama** is a prerequisite (existing TODO). v1.53 cannot
  read `large_file_sha1`, so multipart-uploaded files report no hash at all,
  which the verification standard needs.
- **Never delete a `nakama/` tree until its unique content is verified present at
  the destination**, by SHA1, not by size.

---

## Operational notes for whoever runs this

Hard-won on 2026-07-25; all of it cost real time.

- **On Nakama, detached background jobs get killed almost immediately.**
  `nohup cmd &` and even `setsid nohup cmd &` launched from an `ssh` heredoc die
  within seconds of the session closing (silently: no OOM, no stderr). A long scan
  appeared to work twice and then died partway, which is worse than failing
  outright. **Use `screen`, which is present at `/usr/sbin/screen`:**
  `screen -dmS <name> /path/to/script`, then poll a progress log. Alternatively
  hold the connection open from the calling side.
- **Make NAS-side scans chunked and resumable.** `.b2-audit/inv-archive.sh` walks
  `archive` one top-level subdir at a time and drops a `.done` marker per chunk,
  so an interrupted scan resumes instead of restarting. With ~3.2M files under
  `archive`, restarting from zero repeatedly is untenable.
- **Nakama has BusyBox coreutils and `/bin/bash` is a symlink to `sh`.** So
  `bash -s` heredocs actually execute under a POSIX shell: no bashisms. BusyBox
  `find` has **no `-printf`**; use `find ... -type f -exec stat -c '%s|%n' {} +`,
  which does work.
- **Beware logs that impersonate failure: it happened three times in one session.**
  Each looked exactly like a total loss and each was an artifact.
  1. *rclone logs nothing on success at default verbosity*, and `--stats` output is
     INFO-level so it is suppressed too. The move logs came out **0 bytes** and a
     `grep -c Copied` gave 0. Fix: `-v --stats-log-level NOTICE`.
  2. *This repo contains a file literally named `errors`*
     (`workproj/archer-boot-host/lib/bash/errors`), so `grep -E 'ERROR|Failed'` matched
     an ordinary success line. Anchor such greps to the log's severity field.
  3. *The stage-3 driver filtered `: Deleted` lines out of a log and the overnight
     script then grepped that same log for them*, so every share reported "0 hidden"
     after successfully hiding hundreds of thousands of objects. Fix: count and filter
     in one pass and have the caller read that number:
     `awk '/: Deleted$/ { n++; next } { print; fflush() } END { print "HIDDEN_COUNT=" n+0 }'`.
     **The `fflush()` matters:** awk buffers when stdout is a file rather than a
     terminal, so without it the filtered progress is invisible until the run ends --
     which cost the ability to watch stage 4 mid-flight and had to be measured with
     `rclone size` instead.

  The general rule this session kept re-learning: **verify an operation against its
  target, not against its log.** `rclone size` on the destination settled every one of
  these in seconds.
- **Editing a running shell script: what actually matters is the INODE, not bash.**
  Tested directly 2026-07-27, because the usual folklore ("bash slurps the whole script
  into memory, so editing is harmless") is wrong in its reasoning even though it often
  gives the right answer.

  **Bash does not read the script into memory.** It reads incrementally and resumes by
  **byte offset**, and picks up in-place changes even in a 48KB script, well past any
  read buffer. Two failure modes, both demonstrated:

  | Change | Where the saved offset lands | Result |
  |---|---|---|
  | replacement **shorter** | past EOF | **silently skips every remaining command, exits `Done`** |
  | replacement **4 bytes longer** | mid-line | executes the fragment: `line 2004: p: command not found` |

  The first is the dangerous one: a clean exit status while quietly doing nothing.

  **But the running process is only exposed if the edit reuses the same inode:**

  | Mechanism | Inode | Running script |
  |---|---|---|
  | `cat > file`, `>>`, any truncating write | same | **corrupts** |
  | `mv new file`, most editors, `sed -i` | new | **unaffected** -- keeps the original open |

  So "just overwrite it, it's fine" is usually true in practice, because editors and
  `sed -i` rename a new file over the old one and POSIX keeps the original inode alive
  for the running process. It is *not* true for a heredoc `cat > script`, which is
  exactly how the drivers here are written -- hence writing them to `.new` and swapping
  after the run. Using `mv` would have been equally safe and simpler.
- **Avalir's rclone needs `--hash SHA-1` explicitly.** `lsf --format h` defaults to
  MD5, which B2 does not support, and you get a `hash type not supported` error per
  file rather than a hash.
- **`rclone lsf` emits directory entries with `size=-1`.** Filter them or byte
  totals come out wrong. Also, rclone v1.53's `lsd`/`lsjson` sometimes lists a
  top-level directory twice (a B2 pagination artifact, and the repeat moves
  between calls): not a real duplicate path, don't chase it.
- **Working files:** Nakama inventory in `/share/CACHEDEV1_DATA/.b2-audit/`
  (a dot-dir, deliberately not inside any share, so it is never synced); B2
  listings in `/var/tmp/b2-dedup-20260725/` on Avalir (the size-only listing is
  961M). All regenerable; none of it belongs in git.

---

## Cost

- Today: ~3.4T in `barefoot-common`, roughly **$21/month**.
- Steady state: ~2.3T mirror plus 127.6G non-synced, so roughly **$15/month**,
  falling to ~$13 if D2 abandons the 379.9G.
- One-time: ~**$13** in server-side copy transactions (D7); deletes are class A
  and free; listings are pennies. Uploading the missing ~124G of `personal` and
  the 18.9G of `incrementals` costs nothing but time (B2 ingress is free).

So the consolidation is worth roughly **$70 to $95/year**, materially more than
the ~$53 the duplicate pruning alone would save, because it also retires the
cruft and the abandoned trees.
