# AI Alerts (`ai-alerts`)

**Status**: design agreed 2026-09-08, implementation starting.
**Parent project**: [home-network](../README.md).

A second notification channel, aimed at **AI agents** rather than at the user.

## Why a separate channel

The house's existing channel is a marker file at
`/tmp/<tag>-notification-<host>.json`, which `monitor-notifications` (cron'd every
minute on Haven) turns into a bold always-on-top URGENT popup, deliberately
obnoxious because its job is the user acting immediately. Agent-work items need the
opposite: an interrupt cost of about zero and a lifetime that can span hours of agent
work.

## Design

**Delivery at `claude` launch**, and an alert **persists across launches until
resolved**, so it cannot be forgotten without nagging in between. Alerts carry enough
context to warm-start the agent (e.g. "load the `nas-sync` project").

**Alert on absence of success, not on failure.** Producers record **heartbeats** (a
job succeeded, just now). A checker compares each heartbeat's age against its declared
cadence and raises an alert when one goes stale. Alerting on failure asks the broken
thing to successfully report its own brokenness, and so cannot catch "the job never
ran": the class that hid `sync-hist-to-nas` failing **444 consecutive nightly runs
over ~18 months**, logging every failure to a log nothing read.

**Self-clearing.** An alert is cleared by **the check that raised it passing again**,
never by a human or an agent declaring victory. `nakama-share-check` already works
this way and is the migration reference.

**The read path is presence-only.** All evaluation happens in cron, never at launch. A
file existing in `alerts/` **is** the alert.

## Storage

A dedicated **`ops` Syncthing share**, Send & Receive on every node, holding two
sibling directories:

```
/export/ops/alerts/<host>/<check>.json        problems currently active
/export/ops/heartbeats/<host>/<job>.json      last-success records
```

Paths per host: `/export/ops` on Haven and Avalir, `/srv/ops` on Zadash,
`/share/CACHEDEV1_DATA/ops` on Nakama, TBD on Graymoor.

A synced share rather than a central collector because **Syncthing writes are
local-first**: raising an alert must never depend on reaching another machine, and
"could not reach another machine" is a leading cause of alerts.

Per-host subdirectories mean no two writers ever touch the same path, so
`.sync-conflict-*` files are structurally impossible in the one directory that must
stay clean.

The identity is `(host, check)`, not a timestamp: re-raising is idempotent
(overwrite), clearing is `rm`, and "how long has this been broken" is answered by a
`first_seen` field inside the file. That field is what escalation runs off.

Not git-tracked: too much churn for a repo other agents are committing to all day.

## The registry: [jobs.conf](jobs.conf)

Cadence lives in the git-tracked registry, not in the heartbeat files, and jobs are
keyed **by job, with host as an attribute**: the expectation must outlive a dead host
while the heartbeat must die with it, so they cannot be the same file. Re-homing is a
one-line edit (`zadash` to `graymoor`), after which the monitor immediately reports
that the new host has never reported for that job, so `jobs.conf` *is* the
machine-migration checklist. It also closes the hole self-declaring cannot: a job that
has **never** run is invisible when the heartbeat is the registration.

- **Orphan detection.** A heartbeat with no registry line usually means a job moved
  hosts and `jobs.conf` did not catch up.
- **A misconfigured registry is loud.** A missing registry, an unparseable `max_age`,
  or the monitor running on a host the registry disagrees with all raise alerts.

## Watching the watcher

If the checker dies, heartbeats quietly stop being evaluated and nothing notices, so
the checker writes **its own heartbeat** and the launch check `stat`s that one file.
This is the single evaluation worth paying for at launch, and it terminates the
recursion.

The launch check finds it by **globbing** `heartbeats/*/ai-alert-monitor.json` rather
than naming the monitor's host: hardcoding that host would silently report a broken
channel forever the day the monitor moves boxes. More than one match means two hosts
are running the monitor, which it warns about.

That sentinel also disambiguates a trap: **an empty `alerts/` and a share that is not
there look identical**, and both read as "nothing wrong". Three states from that one
`stat`:

| Sentinel state | Meaning |
|---|---|
| **absent** | the channel itself is broken: share not synced, wrong path, never set up |
| **stale** | the checker is dead; heartbeats are not being evaluated, so trust nothing |
| **fresh** | the evaluator is alive, therefore an empty `alerts/` genuinely means all clear |

The launch check also takes **`-d`**, which reports whether `/export/ops/alerts/`
exists at all: useful when bringing a new box online.

## Escalation

The producer picks the channel at write time, before anyone knows how bad it will get,
so a misrouted human-alert would otherwise sit silently in the AI channel until the
next `claude` launch, which could be days. So escalation by age:

1. **AI alert** (launch-time), immediately. **Implemented.**
2. **Human alert**, the existing URGENT popup, once unresolved past `escalate_after`
   (default **3d**). **Implemented** in `ai-alert-monitor`, which drops that same
   marker file and de-escalates on its own when the alert clears. Tailscale keeps
   Haven connected while travelling, so this rung still works away from home.
3. **Email** to the user's joint address past a longer age, for "not looking at Haven
   either": his partner will notice even if he does not. **Not built, and blocked on a
   real send path.**

Haven runs postfix and delivers locally (`/var/mail/buddy`), but `relayhost` is
**empty**, so outbound mail would be attempted direct-to-MX from a residential IP with
a `*.ts.net` HELO. Gmail will reject or spam-file that, which is worse than no
escalation: it looks like it works. The `gmail-personal` CLI cannot help either, being
read-only. Three real options, all needing a decision and a credential:

- point postfix at a smarthost with an app password (most general, one secret to store);
- have Nakama send it, since the QNAP demonstrably delivers mail already;
- widen `gmail-personal`'s OAuth scope to include send.

Do not build this rung until one of those is chosen and a test message is confirmed to
**arrive**.

## Back-pressure

The failure mode here is a launch banner carrying 15 stale lines that gets skimmed
past. Three mechanisms keep stale-unresolved alerts more prominent rather than less:
`ai-alert-check` sorts by `first_seen`, so the alert ignored longest leads the list;
age is visible (`[2d]` at a day, `[UNRESOLVED 9d]` at a week); and past
`escalate_after` it becomes a popup.

Nothing caps the list length or forces triage. If it ever does accrete, that is the
signal to add one, not to raise the escalation age.

## Components

| Script | Runs | Job |
|---|---|---|
| `bin/ai-alert` | any producer, any host | raise or clear one alert |
| `bin/ai-heartbeat` | any producer, any host | record a success |
| `bin/ai-alert-check` | the `claude` wrapper, at launch | glob + sentinel stat, print, exit |
| `bin/ai-alert-monitor` | cron on **Avalir**, every 15m | evaluate heartbeats, raise/clear staleness, detect orphans, write own heartbeat |
| [`jobs.conf`](jobs.conf) | read by the monitor | what should be running, and where: the migration checklist |
| `bin/ai-ops-dir` | sourced by all four tools | finds this host's `ops` path by its `.stfolder` marker |
| `/x-alerts` skill | invoked by the user in a session | hands a pending alert to the agent, with its context hint |

Paths in that table are relative to this project directory: these are subsystem
internals, invoked by absolute path, not via `$PATH`.

Bash throughout: the launch path is hot several times a day, and bash plus `find` costs
~5ms where perl's interpreter startup is 20 to 30ms.

**One designated checker host (Avalir, on uptime grounds).** Every host running it
would mean several observers racing to write the same alert path.

The launch check must be **time-bounded and fail visibly**: a hard timeout so a wedged
filesystem cannot hang `claude`, but an unreadable `alerts/` prints its own one-liner
rather than being treated as "no alerts".

## Pointers

- The failure that motivated this: [../nas-sync/TODO.md](../nas-sync/TODO.md), the
  `sync-hist-to-nas` entry
- Existing human-alert system: `bin/monitor-notifications` (Haven cron, polls Avalir)
- Self-clearing reference implementation: `aidoc/projects/home-network/nas-sync/bin/nakama-share-check`
