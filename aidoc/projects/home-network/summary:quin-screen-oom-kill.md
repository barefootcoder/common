# quin: OOM killer took out the 14-month screen master (2026-09-17)

## What happened

At 2026-09-17T00:58:55-0700 the kernel OOM-killed PID 2841394, the screen
master alive since **2025-07-15**. At 533 MB RSS it was **the single largest
resident-memory process on the box** (`claude` shows 5.4 GB of mostly-unused
virtual address space but only 254 MB RSS: a red herring if you sum `total_vm`
instead of `rss`). Total RSS was 7839 MB against ~7.66 GB "managed" memory, and
**quin has 0 bytes of swap**.

## `screen-cleanup` did NOT kill a live session

The user's first theory was that `screen-cleanup` had killed a live session.
It hadn't: `screen` (PID 2841394) had already been dead for hours by the time
`screen-cleanup` ran later that day; its `screen -wipe` step removed the two
stale sockets. The `sr`/`screen -x` hang just beforehand is the
expected symptom of attaching to a stale socket
(`unix_wait_for_peer` against an accept loop that no longer exists).

## Why `screen` itself was carrying 533 MB

`~/.screenrc` (`rc/screenrc` in the repo) sets `defscrollback 100000`: 100k
lines held in memory per window, for every window, for the life of the
session. At 20-30 windows over 14 months, 533 MB is the steady-state cost of
that config, not a leak.

## The screen-buflog gap (2026-09-10 22:10 to 2026-09-17 23:10)

`~/local/data/screen-buflog/` has no `2026-09-11` through `2026-09-16`
directories: a full week where the hourly `screen-bufsave` cron produced
nothing, resuming only once the user created a new screen session on
2026-09-17 14:25:44. The timeline fits the **already-documented** "Companion
Failure: Screen IPC Wedge" in this file's README, but that is unproven: the
evidence is gone. What is confirmed: **the cron line never passed `-C`**
(auto-run `screen-cleanup` when stale-proc count is high).

## What was done (2026-09-18)

- **`-C` added to quin's and haven's cron lines** (`screen-bufsave -ACq`);
  Avalir had it all along. Caveat: `-C` only fires `screen-cleanup` at ≥20
  stale screen procs, so at one zombie per hour that is ~20 hours of latency,
  not immediate.
- **4 GB `/swapfile` plus an fstab entry**, and **journald capped at
  `SystemMaxUse=1G`** (~15 days of retention, down from an uncapped 3.8 GB).
  Verified recipes for both are in
  [quin-rebuild-checklist.md](quin-rebuild-checklist.md).

`defscrollback 100000` was deliberately left alone: with swap present the cold
pages can finally be evicted, and `screen-bufsave` already persists that history
to disk.

Also cleared: a single **5.0 GB** runaway file
(`/tmp/claude-1538/-var-local-CE-src/.../tasks/bmkloas6f.output`), where a
`schema-change-run` background task hit its confirm prompt with no tty and
looped forever on `Use of uninitialized value $continue`. That tool will do
this again to any agent that runs it as a background task: it is a CE-repo
bug, unfixed.

Still open in [TODO.md](TODO.md): S3 archival of the buflog (a blocker for
replacing the quin), the `ai-*` collapse problem in `screen-bufcmp`, and
automating `screen-bufcmp` on a cron once that collapse problem is understood.
