# B2 Duplicate Verification and Pruning (design)

**Status: EXECUTED AND COMPLETE 2026-07-29.** Approved by the user 2026-07-25 (the
invariant-#3 exception plus a 30-day soak, which the user then compressed to ~1 day on
the strength of the verification results). **~1,982 GB was permanently deleted from B2
under this protocol**, across eleven prefixes, every stage reporting 0 skipped with
survivors confirmed intact afterward. Results in
[b2-consolidation-plan.md](b2-consolidation-plan.md).

The protocol below is therefore a *record of what was done* as well as the standard for
any future deletion. Case B (missing-hash pairs, ~313G) remains **deferred and not
authorized** -- it stayed out of every manifest.

The [B2 dedup cleanup](TODO.md) task wants to stop paying to store the same bytes
twice in `b2:barefoot-common`. Doing that means deliberately excepting **safety
invariant #3, "Never delete from B2"** ([README](README.md)). This document is
the price of that exception: the standard of proof a file must meet before we
delete it, the mechanism that enforces the standard, and the rollback window that
keeps a mistake survivable.

The governing idea: **we are not deleting content, we are deleting a redundant
path.** Every deletion therefore carries a proof obligation, namely that the
identical bytes remain at a named surviving path. Anything that cannot meet that
obligation does not get deleted, no matter how obviously redundant it looks.

---

## Findings that shape the design

Established by read-only probing on 2026-07-25 (from Avalir, which holds the `b2`
remote). Several correct the previous assumptions in `TODO.md`.

- **The documented "~250G of media duplication" is wrong.**
  `barefoot-common/nakama/` contains no `music`, `camera`, or `rpg` at all. The
  real overlap between the top level and `nakama/` is **archive, backup,
  personal, proj, sync_hist, work**. Measured volume is **~741G, about 3x the
  original estimate**, and it is not media at all: see the table below.
- **B2 stores a SHA1 per file and rclone can read it** with
  `--format hsp --hash SHA-1`. It arrives in the same `b2_list_file_names`
  response as the size, so **hash verification costs no extra API calls**. This
  is what makes a rigorous check affordable at bucket scale.
- **281 objects have no retrievable SHA1, and no rclone version can fix that.**
  Files uploaded via B2's large-file (multipart) API carry `contentSha1: none`.
  **Tested empirically 2026-07-25: neither v1.53.3 nor v1.74.4 can produce a hash
  for them**, so the `large_file_sha1` metadata was never written by whatever
  uploaded them. The bytes are the only remaining source of truth.
  - **All 281 are top-level objects; all 4,107,213 objects under `nakama/` are
    hashed.** Since the flat-top-level target makes `nakama/` the delete side, the
    *victim* always has a B2-attested hash: it is the surviving *keeper* whose
    hash is unknown.
  - Therefore the fix is **not an upgrade** but a one-off end-to-end check:
    stream the keeper and hash it locally (`rclone cat <path> | sha1sum`, no disk
    needed) and compare against the victim's stored SHA1. Only ~115 of the 281 are
    actually in a duplicate pair, ~180G total, and B2 egress is free within the
    3x-storage allowance.
- **Avalir's rclone is v1.53.3-DEV (2020)** and its b2 backend has no `backend`
  subcommands, so there is no `cleanup-hidden`. Phase 4 needs a persistent rclone
  on Nakama anyway; that should be a **current** rclone, and this work wants one
  too.
- **`hard_delete` is not set in `rclone.conf`.** So a plain `rclone delete`
  against this bucket only writes a *hide marker*: every version persists and
  keeps billing. **A naive dedup pass would incur all of the risk and save
  nothing.** This single fact dictates the two-phase design below.
- **The bucket is big:** over 1.37M objects (still enumerating at time of
  writing), far more than the docs implied.
- **Minor gotcha:** rclone v1.53's `lsd`/`lsjson` occasionally emits a top-level
  directory *twice* (the repeat moved between calls), an artifact of B2 list
  pagination rather than a real duplicate path. Don't chase it. Relatedly,
  `lsf` lists directories with `size=-1`; filter them or they corrupt byte totals.
- **B2 economics:** `b2_delete_file_version` is a class A transaction, i.e. free.
  Listing is class C at $0.004/1000 (2500/day free), so pennies. Storage is
  ~$0.006/GB/month, so **reclaiming 250G saves ~$1.50/month; 1TB saves ~$6.00.**
  Worth knowing before deciding how much risk this is worth.

---

## Measured overlap (2026-07-25, size+path matched)

From a full read-only `rclone lsf -R` pass over the bucket (7,581,671 objects,
~25 min) analyzed with `bin/b2-dup-report`. **Bucket totals: 1.6T at the top
level plus 1.8T under `nakama/`, so ~3.4T, roughly $21/month.**

| Share | identical | same path, diff size | only top-level | only under `nakama/` |
|---|---|---|---|---|
| `sync_hist` | **478.6G** | 411.1M | 379.9G | 30.7G |
| `archive` | **211.5G** | 0 | 16.4G | 886.4G |
| `backup` | **38.6G** | 252.4M | 62.0G | 243B |
| `personal` | **7.1G** | 952.7M | 3.0G | 149.4M |
| `work` | **4.8G** | 6.8M | 3.2G | 2.0G |
| `proj` | **882.2M** | 2.4M | 1.3G | 3.0M |
| **total** | **~741.5G** | ~1.6G | 465.8G | 919.3G |

**This is an upper bound, not a verified figure:** it matches on path and size
only, which is why the hash pass in the sequence below exists. Actual eligible
volume will be that minus whatever fails hash comparison or lacks a SHA1.

Reclaiming ~741G saves **~$4.45/month, about $53/year**, and cuts this bucket's
bill by roughly a fifth.

### The direction differs per share (important)

The "only" columns settle open decision 1 below, and not in favor of a single
global answer:

- **`archive`: `nakama/` is by far the fuller copy** (886.4G exists only there,
  against 16.4G only at the top level). Top-level `archive` is essentially a
  211.5G duplicate subset plus 16.4G of its own. Here the **top-level copy is the
  prunable side.**
- **`sync_hist`: the top level is the fuller copy** (379.9G only there, against
  30.7G only under `nakama/`). Here **`nakama/` is the prunable side.**
- `backup`, `personal`, `proj`, `work`: the top level is fuller in each case, so
  `nakama/` is the prunable side.

So the tooling must take the keeper direction **per share**, not once globally,
and neither side can be blanket-trusted as canonical.

---

## The standard of proof

A file is eligible for deletion only if **all** of these hold. Any failure
disqualifies it: disqualified files are reported, never deleted.

1. **Paired by relative path.** The victim `nakama/<share>/<rel>` is matched to
   the keeper `<share>/<rel>` (or vice versa, per the chosen direction). Pairing
   by path (not by content alone) keeps the audit trail legible and preserves the
   restore paths documented in `fire-evac-recovery.md`. It is deliberately
   conservative: a file that moved on the cluster simply fails to pair and
   survives.
2. **SHA1 equality.** Both sides present a well-formed 40-hex SHA1 from B2
   metadata, and they are equal. **Size equality is additionally required** as
   defense in depth against a metadata mismatch.
3. **Both hashes are known.** If either side lacks a SHA1 (the large-file case),
   the pair is disqualified and routed to the manual bucket. It is never assumed
   identical on the strength of size and name.
4. **Keeper liveness at delete time.** Immediately before deleting, the keeper's
   metadata is re-fetched and confirmed to still exist with the same SHA1. The
   analysis pass may be hours old by then; this closes that window.

### The last-copy classification (the part that actually matters)

Proof of a surviving twin is necessary but not sufficient, because *how many
copies remain* depends on whether the file also lives outside B2. Each candidate
is therefore classified by a **third-copy check** against Nakama:

- **Third copy present** (same relative path, same SHA1, on Nakama's disk today):
  pruning one B2 path leaves **Nakama + B2 keeper = 2 copies.** Routine.
- **No third copy:** B2 is the file's only home, so pruning leaves exactly **1
  copy.** This is not hypothetical: the 2021 `work/ce/clickout-2022/` logs were
  deleted from the live cluster and survive *only* in B2
  ([reference/nakama-syncthing-mirror-setup.md](reference/nakama-syncthing-mirror-setup.md)).
  These require an explicit `--accept-last-b2-copy` acknowledgement, are counted
  and reported separately, and are logged loudly.

This mirrors `nas-reclaim`'s clean-vs-caveated target distinction: a documented
reduction in redundancy must never be incurred silently.

### Trust model: is B2's stored SHA1 good enough?

Mostly, with one gap worth closing cheaply.

The SHA1 is computed by the uploader and **verified by B2 on receipt** (a
mismatched upload is rejected), so it faithfully attests the bytes B2 accepted.
What it does *not* prove is that the object is still intact and *retrievable*
today: a listing can describe an object you would fail to download.

So before pruning any share, **sample end-to-end**: download a random sample of
keepers (say the larger of 20 files or 1% of the set), re-hash locally, and
require a 100% match. Download is $0.01/GB with a 3x-storage free allowance, so
this is nearly free, and it converts "B2 says the twin exists" into "we have
actually retrieved the twin and it hashes correctly."

For the no-SHA1 large files, the same technique is the remedy if we ever care to
prune them: download both copies and compare digests directly. Given how few
there are, leaving them alone is also a perfectly good answer.

---

## The sign-off protocol: three cases, three standards of proof

This is the section to read before authorizing the invariant-#3 exception. Every
candidate deletion falls into exactly one of three cases, distinguished by **what
evidence is available that the bytes survive elsewhere.** The rule is the same
throughout: *no deletion without a named survivor whose content is proven, and
proven by hash rather than by size or name.*

### Case A: SHA1 present on both sides (the ~561G main event)

The easy, strong case. All **4,107,213** objects under `nakama/` carry a
B2-attested SHA1, so any pair where both sides are hashed is provable outright.

1. **Pair by relative path**, victim `nakama/<share>/<rel>` to keeper
   `<share>/<rel>`. Path-pairing is deliberately conservative: a file that moved
   fails to pair and therefore survives.
2. **Require both SHA1s well-formed (40 hex) and equal, and sizes equal too.**
   Size equality adds nothing cryptographically; it is there to catch a metadata
   mismatch or a parsing bug.
3. **Third-copy check against Nakama.** If the file is also on Nakama, pruning
   leaves Nakama + B2 keeper = 2 copies (routine). If not, B2 is the sole
   custodian and pruning leaves 1: requires `--accept-last-b2-copy` and is
   counted and logged separately.
4. **Re-verify the keeper immediately before deleting** (exists, same SHA1). The
   manifest may be hours old by then; this closes that window.
5. **Sampled end-to-end proof per share:** download max(20 files, 1%) of the
   keepers, re-hash locally, require 100% match. This converts "B2's listing says
   the twin is fine" into "we retrieved the twin and it hashes correctly."
6. **Hide (Phase A), soak 30 days, then purge versions (Phase B).**

### Case B: SHA1 missing (281 objects, ~115 in pairs, ~180G)

**281 objects have no SHA1 in B2 and no rclone version can produce one**
(v1.53.3 and v1.74.4 both tested: 0 of 12 recoverable). B2 simply never stored
`large_file_sha1` for them.

The saving grace is the distribution: **all 281 are top-level; every `nakama/`
object is hashed.** So in a duplicate pair the *victim* always has an attested
hash and only the *keeper* is unverifiable.

**Therefore, for these pairs only, invert the direction** (user-approved):
delete the unhashed top-level copy and **promote the hashed `nakama/` copy** into
its path. The survivor then carries a real attested hash, which is strictly
better forensics than today.

Proof obligation, in preference order:

1. **Hash on Nakama, the authority.** `sha1sum` the file on the NAS and compare
   to the `nakama/` B2 copy's attested SHA1. A match proves that B2 copy is a
   faithful copy of the real source, which makes the unhashed top-level copy
   redundant regardless of its own missing metadata. ~180G read locally, no
   network transfer, no egress, ~30 min.
2. **Stream-compare the two B2 copies.** `rclone cat <unhashed copy> | sha1sum`
   and compare to the other side's stored SHA1. No disk needed; egress is free
   within the 3x-storage allowance.
3. **If neither is possible, do not delete.** Keeping ~180G costs ~$1.08/month.
   Never downgrade to "same size and name, ship it."

Deferred by the user ("possibly much later"), so **Case B pairs stay out of the
manifest until someone does the work.** Same protocol applies to the 28
`zadash/camera-bak` files (15.60G) that are same-size but unverifiable.

### Case C: cross-share duplication (~205G) -- the weakest evidence, treat with most care

The cross-share pass found ~137,710 files (~205G) that are absent from their own
share on Nakama but appear to exist elsewhere on it (typically under `archive/`).
**That match was made on `size|basename`, which is a heuristic, not proof.** Two
different files can share a size and a name; `.stversions` trees are full of
small files with colliding sizes.

So before any Case C deletion:

1. **Re-pair by content, not by name**, using **`bin/b2-verify-survivor`**. For each
   candidate it locates the claimed survivor at a path Nakama holds and compares
   **SHA1s**, classifying anything it cannot prove as not-deletable. Where the B2
   object has no hash, that is a Case B problem too and waits.

   **This is not a formality: the first real run disproved 1,339 matches.** Over the
   `avalir/` prefix, `size|basename` claimed 7.94G of duplication; hash proof
   reduced it to 6.2G, found 1,339 objects (86.8M) whose content genuinely
   *differed* despite identical size and name, and flagged another 14,332 (1.7G)
   whose survivor is on Nakama but not yet uploaded to B2. Deleting on the
   heuristic would have destroyed 1,339 unique files.

   A useful sub-case fell out of it: **`unproven_survivor_absent`** means the
   survivor exists on Nakama but has not reached B2 yet, so the victim *will* become
   provably redundant once Phase 4 uploads it. Correct handling is to defer, let the
   first sync run, then re-verify: not to delete on the promise.

   **That deferral is not theoretical -- it paid off within a day.** Re-running the
   `avalir/` verification after the moves (2026-07-27, against a fresh listing)
   moved 2,777 rows from `unproven_survivor_absent` to `proven`, because the
   promoted content had meanwhile landed in `archive/`: 38,570 proven became
   **41,347**. Re-verifying after each structural change is worth doing rather than
   trusting a stale analysis.

### A known gap in the survivor rule: deliberately-B2-only survivors

The rule "a survivor must live at a path Nakama holds" is right in general, because a
B2-only survivor could itself be swept by a future `sync`. But it is **wrong for
content we deliberately placed B2-only under a `copy`-mode share**, and that case now
exists: the 4,477 objects / 64.1G of `avalir/` unique content were promoted to
`archive/snapshots/avalir-fire-evac/`, which is B2-only by design and safe from
sweeping because `archive` uses `copy` (D9).

So `b2-verify-survivor` reports those 4,477 as `unproven_no_candidate` and refuses
them, even though a perfectly good copy exists a few paths away. That is the tool
being conservative in the right direction, but it means the `avalir/` originals cannot
be retired by this code path.

**Resolved 2026-07-27 with `--survivor-prefix`** (user-approved). The flag names a
specific B2 tree as an acceptable survivor, per invocation, instead of loosening the
Nakama-held rule globally: that rule still applies to everything not explicitly
nominated, so a soon-to-be-swept object can never be accepted by accident. Only
nominate a tree that something guarantees will persist, which in practice means one
under a `copy`-mode share (D9).

The effect on `avalir/` was larger than expected:

| | without the flag | with `--survivor-prefix archive/snapshots/avalir-fire-evac` |
|---|---|---|
| `proven` | 41,347 / 6.2G | **46,925 / 70.4G** |
| `unproven_no_candidate` | 4,477 / 64.1G | **0** |
| `unproven_hash_mismatch` | 1,455 / 95.6M | 354 / 11.5M |
| `unproven_survivor_absent` | 11,439 / 1.6G | 11,439 / 1.6G |

It resolved the intended 4,477 **and** 1,101 of the apparent hash-mismatches, which
had been mismatching only because the sole candidate the tool could see was a
different file that happened to share a size and name. Giving it the right candidate
turned them into clean matches. Net: **97.7% of the `avalir/` prefix is provably
deletable**, with 1.6G left (survivors on Nakama not yet uploaded, so they resolve
themselves after the first Phase 4 sync).
2. **Hash-verify 100% of items above a size threshold** (say 100MB) rather than
   sampling: these are few and individually valuable.
3. **Prefer abandoning to deleting.** Most of this volume is content the Phase 4
   sync will sweep on its own, and with `--backup-dir` on the first runs it lands
   in `_attic/` for review rather than vanishing. Letting the sync surface it is
   safer than a bespoke delete pass.
4. Two Case C items are already **fully resolved and need no deletion at all**,
   because the survivors were located exactly:
   - `backup/machine/absalom-old` (21,543 files / 12.82G) is present at
     `archive/machine/absalom-old/`.
   - The `work` clickout logs (621 files / 4.02G) are at
     `archive/snapshots/work/work-20230122/clickout/`, and
     `access_log.20210210.xz` exists in three places on Nakama.

### The structural guarantees, restated

These hold across all three cases and are what make the exception safe:

- **Nothing is deleted that the sync would re-upload**, and nothing is deleted
  whose survivor has not been *named and hash-checked*.
- **The tool never decides.** A read-only pass writes a manifest; a human reviews
  it; `b2-dup-prune` executes only manifest rows and refuses anything else.
- **Phase A is reversible.** Hiding is undoable for 30 days; only Phase B is
  final, and it only ever touches paths already in a reviewed, soaked manifest.
- **`--backup-dir` on the first sync runs** means even a wrong assumption about
  the sync's scope costs a review pass, not data.
- **B2 keeps all versions** (lifecycle confirmed empty = keep-all on both
  buckets), so every Phase A deletion is recoverable until Phase B.

---

## Deletion mechanics: the versioning trap, and the two-phase answer

Because `hard_delete` is off, an ordinary delete hides rather than removes, and
hidden versions still bill. Reclaiming space therefore requires an *irreversible*
purge of versions. That is exactly the thing invariant #3 exists to prevent, so
we split it in two and put a soak period in the middle:

- **Phase A (reversible): hide.** `rclone delete` with no hard-delete flag. The
  live view stops showing the duplicate; every byte remains recoverable from
  version history. **Storage cost does not drop yet.** Record everything in the
  manifest.
- **Soak (proposed 30 days).** Normal life continues: restores, Phase 4 sync
  work, DR spot checks. If anything turns out to have depended on a hidden path,
  it is trivially restorable and we learn the pairing logic was wrong before any
  data is actually gone.
- **Phase B (irreversible): purge versions.** Only for paths in Phase A's
  manifest, only after the soak, and only after re-verifying each keeper once
  more. This is where the money is actually saved.

Phase B uses `rclone backend cleanup-hidden` (available from v1.74.4, installed
2026-07-25; the old v1.53.3 had no b2 backend commands at all). **Prefer that over a
bucket lifecycle rule**: a lifecycle rule applies bucket-wide and would silently
revoke keep-all-versions for everything else in `barefoot-common`, which is a much
larger policy change than this task asked for.

### Phase B semantics: two bugs the pilot caught (2026-07-28)

Phase B was piloted on `zadash/` (40.8G, the smallest and cleanest prefix) specifically
because it had never executed. It didn't work, in two ways that would both have been
expensive on `archive`'s 976G:

1. **Phase B reused Phase A's verification, which requires the victim to be LIVE.** But
   Phase A's whole job is to hide the victim, so by Phase B every row failed with
   "victim already gone", `@go` came out empty, and the tool exited 0 reporting "nothing
   verified deletable". **A silent no-op that looks like success** -- the worst possible
   failure shape. The phases now differ: Phase A requires the victim live and unchanged;
   Phase B requires it *already hidden* and refuses a row that is still live with
   "run phase A first".
2. **The collateral-safety check was over-broad.** It compared *every*
   `--b2-versions` entry against the manifest, but that listing shows current versions
   under their plain names alongside older ones carrying a `-v<timestamp>` suffix. So
   the legitimately-live objects looked like unexplained collateral and would have
   refused the purge outright. It now examines only the suffixed entries, which is
   precisely what `cleanup-hidden` removes.

In both phases the **survivor check is the invariant**: never finalize a deletion unless
the named survivor is still present with the expected SHA1. That is what actually
protects the data; the victim-state check only distinguishes which phase is legitimate.

**Pilot result:** `zadash/` went from 8,149 entries / 55.50 GB billed to 55 entries /
14.66 GB, so **40.84 GB permanently reclaimed in 3 minutes**, with the survivor `camera/`
verified byte-for-byte unchanged. Purge rate ~45 versions/sec, slower than plain deletes.

### ⚠⚠ The most dangerous command in this project

Because the active shares sync with **`rclone sync`** semantics, **hidden versions
are the entire mechanism by which "never delete from B2" is honored**: every file
ever deleted or renamed on Nakama survives *only* as a hidden version. Phase B's job
is to purge hidden versions. Those two facts combine badly:

```console
rclone backend cleanup-hidden b2:barefoot-common      # NEVER. Destroys the safety net.
```

Run bucket-wide, that purges every superseded version in the bucket: years of
deleted and renamed files, irreversibly, while looking like routine cleanup. It
would defeat invariant #3 far more thoroughly than the deletions this exception was
granted for.

**Rules for Phase B, without exception:**

1. **Scope to specific manifest paths.** `cleanup-hidden` accepts
   `b2:bucket/path/to/dir`, so always name the narrowest prefix that covers the
   manifest rows, ideally per-path.
2. **`--dry-run` first, every time** (it is supported), and diff the output against
   the manifest before running for real.
3. **`b2-dup-prune` must refuse a bare bucket or share-root argument outright**, the
   same way `nas-reclaim` refuses an unvetted path. This is a guardrail, not a
   convention.
4. **Never purge a prefix that active-share syncing writes to** unless every hidden
   version under it is accounted for in the manifest. The safe targets are the
   prefixes being retired wholesale (`nakama/`, `zadash/`), where hidden versions
   are by definition part of what we are deleting.

---

## The manifest: a reviewed receipt, not a live decision

The structural safety property is that **the deleting tool never decides what to
delete.** A read-only pass produces a manifest; a human reviews it; the delete
tool executes only what the manifest names, re-verifying as it goes, and refuses
anything absent from it.

Each manifest row records: victim path, keeper path, shared SHA1, size,
third-copy status, and the decision (eligible / disqualified-with-reason). That
same file is the audit receipt afterward: if something is ever found missing, it
answers "was it deleted, and where is its twin?" definitively.

Manifests are bulky and regenerable, so they belong in the evidence dir
(`/export/personal/technical/nas-xfer/`, per the README's "Where things live"),
with only summary counts recorded in the project docs.

---

## Tooling shape

Three small tools, following the `nas-reclaim` conventions (allowlisted scope,
`--noaction` as the *first* argument, re-verify at action time, log everything):

| Tool | Role | Mutates? |
|---|---|---|
| `bin/b2-dup-report` | Quantify overlap per share from an `lsf` listing: "how much is actually duplicated?" | no (built 2026-07-25) |
| `bin/b2-reconcile` | Three-way per-share classification (Nakama vs `<share>/` vs `nakama/<share>/`), with SHA1-proven dup totals | no (built 2026-07-25) |
| `bin/b2-verify-survivor` | **Case C prover:** for every object under a prefix, find a *hash-matched* survivor at a path Nakama holds; refuses to call anything deletable without one | no (built 2026-07-25) |
| `bin/b2-dup-manifest` | Apply the standard of proof; emit the reviewed candidate manifest, including disqualifications and third-copy status | no |
| `bin/b2-dup-prune` | Execute a manifest: re-verify each pair live, delete only the redundant side, Phase A or Phase B, append to the audit log | **yes** (built 2026-07-27) |

**`--preview-then-run` (added 2026-07-27).** Normally the `--noaction` preview and the
real run are separate invocations, and each re-lists everything independently. That is
correct but pays the listing twice: ~31 min apiece for `archive`'s 6.6M objects. This
flag does both in one invocation against a **single fresh listing**.

It does not weaken the at-delete-time freshness guarantee: the listing is seconds old
when deletion starts, rather than however long ago a separate preview ran. What it gives
up is the human pause between preview and execution, which is acceptable because **the
reviewed artifact is the manifest, not the preview** -- the tool still refuses anything
the manifest does not name and anything that fails to re-verify.

**`--max-skip N` replaces that pause.** A stale manifest shows up as an unusual number
of failed re-verifications, and unattended that should stop the job rather than quietly
delete whichever subset still proves out. Default is `max(10, 5% of rows)`.

> **Set `--max-skip` explicitly on the large shares.** At 5%, a 3.28M-row manifest
> tolerates **163,981** skips before tripping, which is too loose to be a useful alarm.
> Something like `--max-skip 1000` gives a real tripwire. (A high threshold is not
> *unsafe* -- skipped rows are never deleted -- it just forfeits the early warning.)

**Known test gap:** the `--max-skip` abort branch has not been exercised end-to-end,
because by the time it existed every available manifest had already been executed, so
runs hit the earlier "nothing verified deletable" guard first. Its failure mode is
benign in the safe direction: failing to abort merely proceeds to delete the rows that
*did* verify. Worth covering by the `--self-test` against a throwaway prefix.

`b2-dup-prune` guardrails, all refusals rather than warnings:

- **Direction is explicit and enforced.** The keeper prefix is never a deletion
  target; a manifest row whose victim falls under the keeper prefix is refused.
- **Scope allowlist.** Refuses any path outside the specific
  `<bucket>/<prefix>/<share>/` trees named for this job, and refuses a bucket
  root outright.
- **`--noaction` first** (repo command-safety convention): prints the pairs, the
  verification results, and the totals; deletes nothing. Safe to allowlist.
- **`--accept-last-b2-copy`** required before touching any no-third-copy file.
- **`--phase A|B`**, with B additionally requiring the soak date to have passed
  and a modern rclone to be present.
- **Self-test** against a throwaway bucket prefix, exercising every refusal
  branch plus a real delete, in the spirit of `nas-reclaim --self-test`.

A sibling tool is cleaner than extending `nas-reclaim`, whose allowlist table is
built around local filesystem paths; but it should share the audit-log format so
reclamation history stays in one place.

---

## Open decisions (data-dependent, not yet made)

1. **Which side is the keeper?** Now measured, and the answer is **per share**
   (see "The direction differs per share"): prune the **top-level** copy for
   `archive`, and the **`nakama/`** copy for `sync_hist`, `backup`, `personal`,
   `proj`, and `work`. The suspicion that a single global direction would do was
   wrong: `nakama/archive` holds 886.4G that exists nowhere else in the bucket.
   Still to settle: whether the surviving trees get consolidated into one layout
   afterward (via **server-side copy**, no egress) so Phase 4 has a single
   obvious destination, or whether `nakama/` simply persists for NAS-unique
   content (`archive`, `homes`, `Public`). Note that pruning top-level `archive`
   does contradict the DR doc's current restore path for it, so
   `fire-evac-recovery.md` must be updated in the same change.
2. **Is it worth it at all?** ~741G upper bound, so **~$4.45/month (~$53/year)**,
   roughly a fifth of this bucket's ~$21/month. The user's call whether that
   justifies excepting invariant #3.
3. **Soak length.** 30 days proposed.
4. **What about the 465.8G "only top-level" and 919.3G "only under `nakama/`"?**
   Out of scope here (this design only prunes proven duplicates), but worth a
   look eventually: some of it is legacy pre-2026 CloudBerry/Synology Cloud Sync
   data that `fire-evac-recovery.md` already flags as stale, and some is content
   deleted from the live cluster that B2 is now the sole custodian of.

---

## Sequence, once the direction is chosen

1. Full hash listing of the bucket (read-only, one pass, no extra API cost).
2. `b2-dup-report` for the volume per share, then decide 1 and 2 above.
3. Third-copy check against Nakama for the candidate set.
4. `b2-dup-manifest`, then **review it by hand.**
5. Sampled end-to-end keeper verification (download and re-hash).
6. `b2-dup-prune --noaction`, review, then Phase A.
7. Soak. Record the Phase B due date in `TODO.md`.
8. Modern rclone in place, then Phase B, then re-measure bucket size to confirm
   the saving was actually realized.

Steps 1 through 5 mutate nothing and can proceed on their own; **step 6 is the
first point that needs explicit user go-ahead**, and it is also the point at
which invariant #3's exception should be written into the README rather than
living only here.
