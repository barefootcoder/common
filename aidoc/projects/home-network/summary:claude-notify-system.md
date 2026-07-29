# Claude Code Notification System (opt-in, per-host)

Built 2026-06-09. Lets the user opt in -- per host -- to being told when a Claude
Code session is waiting for input, with all notifications surfacing on **Avalir**
(the hub) as short blinking lines like `Claude [haven:common]` in the existing
"Notifications" window, and the loud Haven zenity popup still firing whenever
Avalir is "blinking".

## What problem it solves

The old behavior: Avalir's Notifications window showed *its own* local Claude
markers unconditionally (no control), and Claude on Haven or quin couldn't notify
at all. The user wanted **opt-in** (nothing notifies until you ask), **per-host**
control, notifications from *any* host shown on Avalir, and shorter lines that
name the host and project dir.

## Mental model: Avalir is the hub and the sole connection initiator

Everything hangs off one principle: **Avalir reaches OUT; nothing reaches back
in.** Avalir holds the subscription registry, polls subscribed hosts for their
markers, renders the window, and answers the Haven cron's "is anything pending?"
check. The ephemeral EC2 sandbox (quin) is *never* asked to connect back to the
home network -- that would be fragile (quin is relaunched with new identity) and
poor security posture (no standing cloud->home SSH path).

## The subscription registry

- Lives on the hub: `~/.claude/notify-enabled/` (one empty file per enabled
  host). Empty dir / no dir = the default = **nothing notifies anywhere**.
- It is **host-local runtime state, NOT in the repo** -- do not expect it under
  version control, and it has no bearing on commits.
- Managed by `claude-notify` (below).

## Components

### `bin/claude-notify` (bash)
- `claude-notify [on]` (bare = `on`), `off`, `status`, and internal `emit`.
- `on`/`off` take an optional host arg; default is this host's friendly name.
- Routing by where it runs:
  - **On the hub (avalir):** edits `~/.claude/notify-enabled/` directly.
  - **On a persistent home box** (one listed by `friendly-hosts`, e.g. haven):
    re-invokes itself on the hub over ssh with `BatchMode=yes` (fail fast, never
    a password prompt) -- these boxes have key auth to Avalir.
  - **On the sandbox (quin)** (NOT in `friendly-hosts`): it has no ssh path back
    in, so it prints guidance ("manage it from avalir: `claude-notify on quin`")
    and exits non-zero. **You manage quin's subscription from the hub**, e.g.
    `claude-notify on quin` typed on Avalir. (You're never physically at quin
    anyway -- you reach it via a terminal from Avalir.)
- `emit` is purely local: prints one `basename(cwd)` line per pending marker
  (`/tmp/claude-code-notification-*.json`). It is what the monitor runs on each
  enabled host to pull its waiting-session list. No hub interaction; safe to run
  anywhere (incl. quin, over ssh).

### `bin/monitor-notifications` (perl, myperl::Pxb) -- reworked
- **Display mode** (what Avalir's `watch -tc monitor-notifications` runs): keeps
  the Pidgin urgency check and webcapture check **unconditional** (always-on),
  and replaces the old local-only Claude block with an **opt-in aggregation**:
  read the registry; for each enabled host, gather its pending markers via
  `claude-notify emit` -- run locally if the host is us, else pulled over ssh --
  and print one `Claude [host:projdir]` line per waiting session. `host` is the
  registry/friendly name; `projdir` is `basename(cwd)` from the marker.
- **Pull transport:** `capture()` fork-execs (no shell, so the literal `~` in the
  remote command reaches the far shell unexpanded and expands against the *remote*
  home) and redirects the child's STDERR to `/dev/null` (so ssh chatter -- a raced
  control socket, a timeout -- can never pollute the window). autodie is off in
  `capture()` so a down host yields no lines instead of killing the tick.
- **ssh options** for pulls: `BatchMode=yes`, `ConnectTimeout=2`, ServerAlive
  keepalives, and `ControlMaster=auto`/`ControlPersist=30` for cheap connection
  reuse (kind to fragile Haven). Concurrent invocations (a watch tick racing the
  Haven cron's hub-check) can collide on the control socket and "disable
  multiplexing" -- harmless, and now silent thanks to the stderr redirect.
- **Routing** (which ssh target for an enabled remote host): if the host is in
  `friendly-hosts` -> plain `ssh <host>`; otherwise it's the sandbox -> use
  `sandbox-ssh-target <host>`. Skip the host this tick if the target can't be
  resolved/reached.
- **Popup branch** (`monitor-notifications <remote>`): the Haven cron runs
  `monitor-notifications avalir`, which sshes Avalir and runs
  `monitor-notifications -q` there; non-empty output (Pidgin OR any subscribed
  Claude, as aggregated on Avalir) means "Avalir is blinking" -> pop the URGENT
  zenity on Haven. Because the `-q` aggregation is now opt-in-aware, the popup
  automatically covers exactly what the window shows. No recursion: the pull runs
  `claude-notify emit` on the remote, not the monitor. **Reworked 2026-07-29**
  (see the incident section below): the don't-stack guard moved out of the
  crontab and into this branch, where it doubles as a self-heal, and the popup's
  pinning is now applied by window id and verified rather than fired blind.

### `bin/sandbox-ssh-target` (bash)
Resolves the current EC2 sandbox's ssh target via Tailscale (`tailscale status`
-> `<name>-<launchid>` -> `-p 8822 $CE_REMOTE_USERNAME@<ip>`), the same mechanism
term-quin uses. Prints the target args, or exits non-zero if the sandbox isn't up
(caller skips it). Extracted from term-quin so there's one definition of "how to
reach the current sandbox". (Deferred: point term-quin itself at this -- see
TODO.)

### `bin/friendly-hosts` (bash, pre-existing WIP, now in use)
Lists the persistent home boxes by enumerating `local/<host>/` dirs. Used as the
**routing oracle**: a host in this list is a normal box (plain ssh); a host NOT in
it (the sandbox) needs the Tailscale target. Note it deliberately does NOT list
quin (sandboxes have no `local/<host>/` dir) -- that absence is the signal.

### `root/lbin/localhostname` -- gained a `-f`/`--friendly` flag
`-f` trims an EC2 sandbox instance suffix (`quin-i-05db6a...` -> `quin`). WITHOUT
the flag the raw name is unchanged, **on purpose**: makeln keys sandbox detection
off the full `$LOCALHOSTNAME == "quin-"*` form and would misclassify quin if this
trimmed by default. The trim now lives in exactly one place; callers that want the
friendly name pass `-f` (claude-notify, monitor-notifications). NB: `$LOCALHOSTNAME`
the env var is only set by interactive tcsh, so cron-safe code must call the
`localhostname` script, not read the var.

### `rc/tcshrc` -- `ack-claude` alias fixed
Was hardcoded to `rm /tmp/claude-code-notification-avalir-*` (only worked on
Avalir). Now `rm -f /tmp/claude-code-notification-*` -- inherently local to
whatever host you run it on (each host only ever holds its own markers; the pull
reads remote markers over ssh, never copies them). This is the **per-notification
dismissal** (clears the marker), distinct from `claude-notify off` (per-host
subscription toggle; leaves the marker, so re-subscribing shows it again).

### `conf/crontab/haven.cron` -- popup check via launch-perl
The minute cron now runs `launch-perl monitor-notifications avalir` (per the
launch-perl doctrine for cron). Applies on Haven at its next makeln.

**2026-07-29:** the line used to be prefixed with a don't-stack guard,
`xdotool search --name URGENT >/dev/null || ...`, so the script only ran when no
alert was already up. That guard is **gone from the crontab**; the equivalent
test now lives inside the script (`alert_windows()`), where it can also re-pin a
broken alert instead of merely suppressing work. Do not reintroduce it here: a
crontab-level guard cannot self-heal, which is precisely what caused the 31-hour
outage below. Note the cost of dropping it is small: the in-script guard returns
before the ssh, and perl was already spawning on ~69% of ticks anyway.

## Marker lifecycle (unchanged, shared across all hosts)

The Claude Code hooks in the synced `~/.claude/settings.json` (symlinked into the
repo, identical on every host) write `/tmp/claude-code-notification-<hostname>-<session>.json`
on the `Notification` event and remove it on `UserPromptSubmit`/`SessionEnd`/
`PostToolUse`. Verified present + functional on avalir, haven, AND quin. The
`Notification` event fires immediately on a permission prompt, but only after
**~60s idle** for a plain "waiting for your input" -- so a Claude that *just*
finished a turn won't show for up to a minute (not a bug).

## How to use

- `claude-notify on <host>` (on Avalir) / `claude-notify on` (on a home box) to
  subscribe; `off` to unsubscribe; `status` to list.
- Manage **quin from Avalir**: `claude-notify on quin`.
- `ack-claude` (on the host with the waiting Claude) to silence one notification
  you've seen but aren't answering yet.

## Key gotchas (recorded so the next agent doesn't relearn)

- **tcsh quoting:** remote commands are invoked as bare full paths
  (`~/common/bin/claude-notify emit`) with no shell metacharacters, so the remote
  tcsh can't mangle them. For anything with pipes/redirects/loops, use a
  `bash -s` heredoc (see the README "Shell Environment" section).
- **No reverse SSH from quin** -- by design. Subscriptions for quin are managed
  on the hub.
- **quin's `hostname -s`** is the long `quin-i-<id>`; display/registry use the
  friendly `quin` via `localhostname -f`. The monitor labels remote markers with
  the *registry key*, so quin's ugly hostname never reaches the window.
- **stderr discipline:** the monitor must never let a subprocess's stderr reach
  the watch window; `capture()` enforces this.

## 2026-07-27 incident: one stale popup silently killed all notifications for 31 hours

**Symptom as reported:** Avalir's Notifications window was blinking but no zenity
alert appeared on Haven. Nothing was logged, nothing errored, and the user could
not pin down when it started.

**FIRST THING TO CHECK if this recurs** (it takes one command):

```bash
DISPLAY=:0 xprop -id $(DISPLAY=:0 xdotool search --name URGENT | head -1) _NET_WM_STATE
```

An alert window whose `_NET_WM_STATE` is **empty** is the fingerprint: it never
got pinned, so it is sitting invisible on whatever workspace you have since left,
while still counting as "an alert is up". Everything downstream stays silent.

**What actually happened.** At 18:35 on 2026-07-27 the cron fired an alert
normally, but the `wmctrl` call that pins it never took effect. Unpinned, the
popup stayed on desktop 1 ("Media"), and marco unmaps windows on non-current
workspaces, so it went invisible the moment the user switched to "Main". The
crontab's `xdotool search --name URGENT` guard, however, searches the raw X tree
and happily matched that invisible window every minute thereafter,
short-circuiting the script. Notifications were dead from 18:35 Jul 27 until
02:00-ish Jul 29, with exactly one unexplained run getting through at 07:23
Jul 28.

**Diagnostic trail worth reusing.** `launch-perl` writes a `set -x` trace per
invocation to `/tmp/launch-perl/<pid>.error` and prunes at 7 days, which makes it
a complete 7-day run log. Bucketing those traces by hour showed ~60 runs/hour
until Jul 27 18:35 and then a cliff: that is what dated the outage. To rebuild
it:

```bash
cd /tmp/launch-perl && grep -l monitor-notifications *.error \
    | xargs -r stat -c '%y' | sort | awk '{print $1" "substr($2,1,2)}' | uniq -c
```

**Why the pinning failed.** `wmctrl -r <title>` only sees windows already in
`_NET_CLIENT_LIST`, whereas `xdotool search` walks the raw X tree; the client
list lags by ~13ms measured idle, and much more under load. The old code ran
`xdotool ... windowmove` and then `wmctrl ... -b add,above,sticky` back to back,
so the margin between them was a single process spawn (~20-40ms). That night the
box was crawling: zenity took **2.9 seconds** merely to exec (perl started
18:35:02.549, zenity exec'd 18:35:05.45) against a hardcoded `sleep 1`, and the
race was lost. The window's moved position proved `xdotool` had succeeded while
the empty `_NET_WM_STATE` proved `wmctrl` had not. Note the magnitude here is
inference: the mechanism and both endpoints are measured, but the failure was
never reproduced.

**Why nothing was logged.** `PerlX::bash`'s `bash` does **not** die on a nonzero
exit unless you pass `-e`, so `use autodie ':all'` never applied to those calls.
Both commands' failures were discarded. Worse, `wmctrl -i -r <id>` exits **0 even
for a window id that no longer exists**, so its status is worthless as a success
signal: reading the state back is the only trustworthy check.

**Ruled out along the way** (recorded so nobody re-walks these): a marco restart
clearing window state (marco came up Jul 23, before the popup); the iconified
state blocking `wmctrl` (it does not, since applying `add,above,sticky` to the
stuck iconic window worked and marco un-iconified it); and two coexisting popups
stealing the target (the run history shows only one alert existed at 18:35).

**A real latent bug found and fixed in passing.** `wmctrl -r <title>` acts on
only the **first** title match while `xdotool search --name` acts on **all** of
them. Verified with two windows sharing a title substring: the first got
`ABOVE, STICKY`, the second got nothing. So whenever two alerts coexisted, the
second was born unpinnable: the same failure by a different route. This is why
the new code targets window **ids**, never titles.

**The fix** (`bin/monitor-notifications`, `conf/crontab/haven.cron`):

- The don't-stack guard moved from the crontab into the popup branch, where an
  alert that is already up gets **re-pinned every tick** instead of just
  suppressing work. A popup can therefore be invisible for at most ~60 seconds.
- `await_alert_window()` polls the WM's client list (bounded, 10s) instead of
  guessing at `sleep 1`, so the adoption race cannot be lost.
- `pin_window()` applies `add,above,sticky` **by window id** and then **verifies
  `_NET_WM_STATE`**, retrying up to 5 times, because wmctrl's exit status lies.
- Position is set **only at creation**, never on the self-heal path, so nudging
  the alert aside to read what is under it survives the next tick.
- The popup branch's ssh gained `BatchMode`/`ConnectTimeout`/ServerAlive
  keepalives (the pull path already had them), so a hung ssh cannot overrun the
  once-a-minute slot and let two runs stack.

**Verified live 2026-07-29** (see the verification section below).

## Deferred work (in TODO.md)

- Add a "delay before popup" option (escalate a subscribed Claude to the Haven
  popup only after it's been waiting > ~30-60s; uses the marker `timestamp`).
- DRY up `bin/term-quin` to use `bin/sandbox-ssh-target` (it still has its own
  inline copy of the Tailscale lookup).

## Verification done (2026-06-09, live across all three hosts)

- `claude-notify` on/off/status/emit on the hub; emit pulled over ssh from haven
  (plain) and quin (sandbox target); registration from haven (BatchMode ssh);
  graceful guidance (no password prompt) from quin.
- Monitor: empty registry -> nothing (no ssh); enabled hosts aggregate as
  `Claude [host:projdir]`; `off` drops a host's line on the next tick while its
  marker persists, `on` restores it; ssh stderr noise confirmed suppressed across
  runs racing the live watch.

## Verification done (2026-07-29, popup-branch rework)

Exercised on Haven against a temporary marker planted on Avalir
(`/tmp/claude-code-notification-TESTPIN.json`, `{"cwd": "/tmp/pintest"}`, removed
afterward), which is the cheap way to force a pending state on demand:

- **Creation:** one run produced exactly one alert, pinned on the first attempt
  (`_NET_WM_STATE_ABOVE` + `_NET_WM_STATE_STICKY`, `_NET_WM_DESKTOP` =
  4294967295 = all workspaces).
- **No duplication:** three back-to-back runs left the count at 1, all three
  completing inside the same second because the guard returns before the ssh.
- **Self-heal:** stripping the pinning by hand
  (`wmctrl -i -r <id> -b remove,above,sticky`, leaving state empty and the window
  back on desktop 0) and running once restored both bits fully.
- **End-to-end through the real minute cron** (not a manual invocation): three
  consecutive ticks each produced an alert already pinned to all workspaces on
  arrival.
- **Positioning by window id:** `xdotool windowmove <hex-id> 1550 50` verified to
  work with the hex id `wmctrl -l` reports (xdotool parses the `0x` prefix), moving
  a dialog from its centered default to the intended top-right corner. The real
  alert is 403px wide so marco clamps it flush to the right screen edge at x=1515;
  that clamping is expected, and was itself the evidence that `xdotool` had
  succeeded on 2026-07-27 while `wmctrl` had not.
- Display mode re-checked for regressions; `perl -c` clean.

**Two traps that wasted time in testing, for whoever tests this next:**

- The minute cron races your manual runs. An early "the guard is broken, it
  duplicated" reading was actually a cron tick at 02:48:02 and a manual run at
  02:48:04 each legitimately creating an alert before either window existed.
  Check `/tmp/launch-perl` trace timestamps against `ps -o lstart` on the zenity
  procs before believing a duplicate.
- `pkill -f 'zenity --warning --title URGENT'` **matches your own shell's command
  line** and kills your session mid-script (exit 144, no output). Use the bracket
  trick: `pgrep -f 'zenity --warning --title URG[E]NT'`.
