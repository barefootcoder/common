# Scenario: Timeshift space audit

**Run every few weeks, or whenever a box is uncomfortably full.** Snapshots
live on the **same filesystem as `/`** on both boxes, so Timeshift growth is
directly root-disk pressure.

## TL;DR

```bash
sudo ~/common/bin/timeshift-hogs --by-dir     # where the weight is
sudo ~/common/bin/timeshift-hogs              # which files specifically
sudo ~/common/bin/timeshift-hogs --new        # only what no exclude rule covers
```

Run on **Haven** and **Avalir** only.

## Why `du` cannot answer this

Timeshift's rsync mode hardlinks unchanged files forward from the previous
snapshot, so `du` bills every shared inode to whichever snapshot it walks
first. What matters is, per path, **how many distinct inodes** exist across
the snapshots: a file that changes gets a fresh inode per run, and that is
what the report's GROWING section ranks.

Consequences:

1. **Reclaiming a shared-inode path frees nothing until it is gone from every
   snapshot holding it.** Deleting it from one just drops the link count.
2. A snapshot's real worth is the sum of its files with link count 1.
   `timeshift-hogs` prints exactly that, as `frees N if deleted`.

## Procedure

1. **Measure.** Run the tool on each active host.
2. **Triage, with the user.** What does not deserve to be in a backup is a
   judgement call, never mechanical. Propose a shortlist and get approval item
   by item.
3. **Exclude first.** Add patterns to the host's Timeshift config.
4. **Then reclaim.** Delete the approved paths from every snapshot.
5. **Verify.** Re-run the tool and check `df`.
6. **Record.** Append to the results log at the bottom of this file.

**Step 3 must precede step 4.** Reclaim first and the next scheduled run
re-copies everything you just deleted, at full price, because there is no
longer a link-dest target to hang it on.

### Editing the exclude list

Patterns are rsync filter syntax: `/path/***` for a whole tree, a bare path
for one file, and a leading `+ ` for an include rule (first match wins, so
order matters when rules overlap). Back the config up first, and confirm the
result is still valid JSON.

### The reclaim step

Deliberately a hand loop and **not** a packaged script: it is irreversible
deletion, and whoever runs it should have to read it first.

```bash
for snap in /timeshift/snapshots/*/
do
    for rel in var/log/journal var/cache/apt var/lib/apt/lists
    do
        t="$snap/localhost/$rel"
        [ -e "$t" ] && sudo rm -rf "$t"
    done
done
```

For pattern-based exclusions (`*.iso`), match them the same way the rule does:

```bash
sudo find /timeshift/snapshots/*/localhost/var/install -maxdepth 1 -name '*.iso' -delete
```

To drop a whole snapshot, use Timeshift rather than `rm -rf`, so its own
bookkeeping stays consistent:

```bash
sudo timeshift --delete --snapshot '2023-09-02_23-33-15' --yes
```

## Per-host facts

| Host | Config | Snapshots | Status |
|---|---|---|---|
| Haven | `/etc/timeshift/timeshift.json` | `/timeshift/snapshots` | active |
| Avalir | `/etc/timeshift/timeshift.json` | `/timeshift/snapshots` | active |
| Zadash | **`/etc/timeshift.json`** (older path) | none | deliberately off |

**Zadash is off on purpose and should stay that way for now.**
`/srv/sync_hist` (640 GB, 86% of the box) is already excluded, so a snapshot
would back up nothing but a secondary box's OS: judged "much hassle, minimal
gain" by the user, 2026-09-10.

## Standing decisions

Excluded on both boxes as of 2026-09-10: `/var/log/journal/***`,
`/var/cache/apt/***`, `/var/lib/apt/lists/***`, `/var/lib/plocate/***`,
`/var/lib/clamav/***`, `/var/install/*.iso`. All either regenerate on demand
or re-download.

**`/var/tmp` is NOT blanket-excludable on these machines**, however obvious
the rule looks. User, 2026-09-10: *"ostensibly `/var/tmp/` should be 'temp by
definition' ... but, sadly, it ain't."* Real data lives there
(`braavos-backup`, `compare`, `fire-backup`, `vagrant-repo-backup`,
`launch-projects`, `quarantine`). Exclude **specific subdirectories** only,
never the parent.

**`/var/install`: ISOs only.** The test is recoverability, not size: an ISO is
easy to re-download, while the debs, tarballs and archives are the ones likely
to be forgotten.

## Traps

- **An `EXCL` row still costs space.** Anything the report lists is present in
  a snapshot right now. `EXCL` means prevention is done and reclamation is
  still outstanding.
- **Timeshift's RSYNC mode hardcodes a `/home/*` exclusion** that overrides the
  user `exclude` array, so the ~26 `/home/buddy/...` entries in Haven's config
  are no-ops. Home really is absent from snapshots (8.0K). Don't add more.
- **Deleting files out of a snapshot makes it incomplete for a bare-metal
  restore.** Fine by design for caches, logs and temp. Think before anything
  else.
- **Check for credentials while you are in there.** The 2026-09-10 run found a
  2022 AWS access key pair in snapshots.

## Results log

**2026-09-10 (first run).** Haven 20.4 GB to **8.4 GB** in files >= 20 MB,
11.54 GB reclaimed from snapshots, root 53% to 50%. Avalir 32.8 GB to **8.7
GB**, 20.94 GB reclaimed plus 8.0 GB from deleting a three-year-old
`2023-09-02` snapshot, root 83% to 79%.

Still outstanding from that run:

- `/var/tmp/sandbox-test-aws` held a 2022 AWS key pair plus STS role caches
  naming work accounts, purged from disk and from every snapshot. Deleting a
  key is not revoking it: the IAM question is tracked in `TODO.md`.
- Avalir's `/var/tmp/b2-dedup-20260725` (working directory of a completed job)
  is excluded and purged from snapshots; the 13 GB live copy is the nas-sync
  subproject's call, tracked in `nas-sync/TODO.md`.
