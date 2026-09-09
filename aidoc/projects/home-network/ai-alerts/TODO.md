# AI Alerts: Outstanding Tasks

Deferred work for the [ai-alerts](README.md) subproject. The `x-aidoc-project`
skill scans this file on load and surfaces due/pending items.

## Outstanding

- **anytime (parked by the user 2026-09-09; needs a credential)**: **the email rung** of
  the escalation ladder (rung 3, README's Escalation section).

  **The user's lean: let Nakama send it**, but find out how the QNAP's mail is
  configured before committing to it.

  **If Nakama is itself what is down**, the fallback is **quin**, the EC2 sandbox: it
  can probably send mail and there should always be one running. Emergency-only, never
  a general-purpose sender.

  quin is not a Syncthing peer for `ops`, so it cannot *see* the alert state to decide
  anything. Prefer having quin join the `ops` share over making escalation a push to
  quin: a box that is down cannot ask for help.
  _(added 2026-09-08, blocker diagnosed and approach parked 2026-09-09)_

## Done

- ~~2026-09-09~~: **`nas-sync/bin/whats-next` was reporting `zadash=DOWN`**: the probe's
  `timeout 8` was shorter than Zadash's ~10.5s ssh handshake.
  _(added 2026-09-08, completed 2026-09-09)_

- ~~2026-09-09~~: **escalation rungs 1 and 2, and the back-pressure mechanics** (README).
  _(added 2026-09-08, completed 2026-09-09)_

- ~~2026-09-09~~: **`nakama-share-check` migrated** and registered in `jobs.conf`.
  _(added 2026-09-08, completed 2026-09-09)_

- ~~2026-09-09~~: **the `/x-alerts` skill.** _(added 2026-09-08, completed 2026-09-09)_

- ~~2026-09-08~~: **`sync-hist-to-nas` is the first migrated producer, and it is
  registered.** _(added 2026-09-08, completed 2026-09-08)_

- ~~2026-09-08~~: **`bin/ai-ops-dir`**: the four tools resolve this host's `ops` path
  themselves, by `.stfolder` marker rather than mere existence, and fail loudly when
  nothing resolves. _(added 2026-09-08, completed 2026-09-08)_

- ~~2026-09-08~~: **the monitor is live on Avalir and verified under cron.**
  _(added 2026-09-08, completed 2026-09-08)_

- ~~2026-09-08~~: **the registry decision** (README), **plus `bin/ai-heartbeat`,
  `bin/ai-alert-monitor`, and the launch hook in `bin/claude`.**
  _(added 2026-09-08, completed 2026-09-08)_

- ~~2026-09-08~~: **machine-setup agents will now find the `ops` share**, via
  `setup/syncthing.setup`. _(added 2026-09-08, completed 2026-09-08)_

- ~~2026-09-08~~: **the `ops` share is live on all four nodes**, and **deletes propagate,
  not just writes**. _(added 2026-09-08, completed 2026-09-08)_

- ~~2026-09-08~~: **`bin/ai-alert` and `bin/ai-alert-check` written.**
  _(added 2026-09-08, completed 2026-09-08)_

## Setup gotchas (2026-09-08)

1. **The GUI defaults an accepted folder's path to `~/<id>`.** After accepting a share,
   verify the path: `syncthing cli config folders <id> path get`.
2. **Repointing a folder's path needs the `.stfolder` marker created by hand.** Syncthing
   refuses a folder whose marker is missing (`folder marker missing`). Fix:
   `mkdir /path/.stfolder`, then force a rescan with
   `conf/ai/devtools/syncthing-rescan <folder-id>` **run on that host** (it is
   local-only). Stale errors linger in `syncthing cli errors show` after the fix;
   `syncthing cli errors clear` empties them.
3. **The whole share can be set up over `ssh` with no GUI at all**, with the JSON for
   `syncthing cli config folders add-json` passed as an **argument**, not on stdin.


## Migration gotcha (2026-09-09): migrating a producer orphans its old marker

Switching a producer from the human channel to the AI channel leaves any
`/tmp/<tag>-notification-<host>.json` it had **already** dropped stranded forever, and
the URGENT popup stays up claiming a problem that is fixed.

**So: when migrating a producer, delete its old marker as part of the migration**, on
the host that produced it. And note that `monitor-notifications` has no auto-close
logic: removing the marker stops the popup coming back, but a popup already on screen
still needs dismissing by hand.

Do not "fix" this with a shim that clears the legacy marker on a clean run: that is a
permanent wart for a one-time-per-producer problem.
