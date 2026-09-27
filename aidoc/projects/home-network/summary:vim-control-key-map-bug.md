# Vim Control-Key Mapping Heisenbug — Investigation & Instrumentation

**Date:** 2026-05-27 (root cause identified 2026-07-19; workaround disproved and
vim 9.2 trial deployed 2026-07-31)
**Status:** ROOT CAUSE IDENTIFIED (2026-07-19): vim's `seenModifyOtherKeys`
sticky-flag bug -- vim/vim#9014 / #11403, Ubuntu #1956062. **Fixed upstream by
patch 9.0.0930**, which added the `'keyprotocol'` option. (CORRECTION 2026-07-31:
earlier notes here cited "PR #11413 / ~patch 9.0.0954" -- wrong on both counts.
PR #11413 was **closed unmerged**; Bram rejected its "inspect `t_TI` to guess"
approach as unreliable and gave the user explicit control via `'keyprotocol'`
instead.) Both boxes run 8.2.3995, which predates that option entirely. **The 2026-07-19 `t_TI`/`t_TE` config workaround is DISPROVED
(2026-07-31): GNU screen silently drops `CSI > 4 ; 0 m`, so it never reached the
terminal -- measured, not inferred. `apt upgrade` is also ruled out (jammy's vim
is CVE-patches-only). Upgrading past 9.0.0930 is the only known cure; restart is
the only in-the-moment fix.**
**WIDENED TO ALL VIMS, BOTH BOXES (2026-09-27):** every `vim`/`vi`/`$EDITOR`/
`vimS`/`vim-session`/`timer` launch now gets 9.2.0881 via `/usr/local/bin/vim`; see
the last section. Declare-cured verdict due 2026-10-04.
**ON TRIAL (from 2026-07-31 17:50):** a vim **9.2.0881 AppImage** at
`~/local/vim/vim`, wired in via the `timer` alias in `rc/tcshrc` -- deliberately
**Avalir-only and timer-only**, with everything else left on distro 8.2 so a
recurrence still carries information. Instrumentation stays installed. Verdict due
**2026-08-21** (see `TODO.md`). Read the 2026-07-19 section for the mechanism (and
why the May "ruled out modifyOtherKeys" call was wrong), then the 2026-07-31
sections for the disproof, the costed routes, what was deployed, and why the keylog
can never show the trigger.

## Symptom (precise signature)

In a long-running vim session (observed on a ~7-day-old `vi -u ~/.vim-timer
timer-new` session), **all `<C-x>` (control-byte) mappings silently stop
firing**. Distinguishing features, all confirmed live this session:

- Printable single-key maps (`g`→`G`, `Y`→`y$`) still work.
- `<Esc>`-led / Alt maps (`<Esc>n`, `<Esc>c`, and by extension function keys)
  still work.
- **No** control-key map works — including non-prefix ones like `<C-Y>`→`:files`.
- Redefining a control map (`:map` *or* `:nnoremap`) does **not** restore it.
- Exiting and restarting vim fixes it completely.

## What it is NOT (ruled out this session)

- **Not `paste` mode.** `:set paste?` = `nopaste`. (The original hypothesis;
  led to the `pastetoggle=<Ins>` + `ruler` additions in commit `3d3fbbf` —
  still worth keeping as general safety, but not this bug.)
- **Not terminal / modifyOtherKeys / CSI-u re-encoding.** `:echo getchar()`
  then Ctrl-T returns **20** (0x14) — vim receives the *raw* control byte, not
  an escape sequence. `^V^T` inserts a literal `^T`; insert-mode `i_CTRL-T`
  (built-in indent) works.
- **Not the RHS.** `%` (mapped to `:up<CR>:!fake_timerchk %<CR>` — the *same*
  `:up`+shell-out pattern as the broken control maps) works perfectly.
  `fake_timer` resolves on vim's `$PATH` (`/home/buddy/bin/fake_timer`).
- **Not the remap path.** A fresh `:nnoremap <C-K>` beeps as if unmapped, same
  as `:nmap <C-K>`. Both flavors fail identically.
- **Not stuck-interrupt state.** Mashing `<C-C>` then retrying a control map:
  no change.
- **Not timeout/prefix-hang.** `timeout` on, `timeoutlen=1000`; non-prefix
  control maps fail too.
- **Map table is intact.** `:map` lists every control map correctly; no
  autocommand does `mapclear`/`unmap`. `langmap=`, `keymap=` empty;
  `iminsert=0`; `cpoptions=aABceFs` (default).

## Mechanism (best available explanation, unconfirmed)

The byte arrives, the built-in fires, the map table is intact, yet **both**
`:map` and `:nnoremap` fail to fire for control bytes. The only thing
consistent with all of that is that **typed control bytes are entering vim's
typeahead buffer flagged "do not remap"** (`RM_NONE` internally) — vim then
skips map lookup entirely for them and runs the built-in. Printable and
`<Esc>`-led keys keep their normal mappable flag, so they're unaffected. ESC
(0x1b) is spared because it's the lead byte for key-code/termcode parsing,
which is below the remap layer.

This is a **vim-internal runtime state**, not config — which is exactly why
config-level fixes (redefine, re-source) can't touch it, and only restart
cures it. The trigger is unknown; it manifests after long uptime + heavy
control-key + `:!` shell-out usage (the timer workflow).

## Why we can't just gdb it

Running binary is `/usr/bin/vim.basic`, **stripped** (no named globals like
`no_mapping`/`RM_*`), and `ptrace_scope=1` (attaching to a non-child needs
root). Even with sudo, reading internals from a stripped binary isn't
practical without matching debug symbols. So live introspection is out — hence
the keystroke/event capture approach below.

## Instrumentation installed (2026-05-27) — TEMPORARY

Scope: **timer vim only** (where it reproduces — most `<C-x>` usage). All logs
land in `~/local/log/vimkeys/` (host-local, unsynced, like `ac-mode.log`).

1. **Keystroke log** -- `-W ~/local/log/vimkeys/timer.keys` added to the `timer`
   alias (`rc/tcshrc`) and, pointlessly, `local/tyr/rc/screenrc.timer`.
   **CORRECTION 2026-07-31: `local/tyr/` is a LEGACY host and that file is not used
   on Avalir.** Avalir's `local/avalir/rc/screenrc.base` merely does
   `stuff "timer\015"`, i.e. it invokes the `timer` alias, so **`rc/tcshrc` is the
   single source of truth** for how the timer vim launches. Do not edit the tyr copy
   expecting an effect. Records every typed
   key for the session (overwrites per launch; the alias rotates the prior
   session to `timer.keys.prev` first, so a restart-without-capture still keeps
   the just-broken session's trail).
2. **Event log** — autocmds in `rc/vim-timer` (`TimerTrace` augroup → `TLog()`)
   append timestamped lines to `timer-events.log` for async events the keylog
   can't see: `VimEnter`/`VimLeave`, `VimResized`, `Focus{Gained,Lost}`,
   `Vim{Suspend,Resume}`, `ShellCmdPost` (with the command).
3. **One-key state dump** — `\d` (and `:TimerDump`) in `rc/vim-timer` snapshot
   `:map`/`:map!`/`:set all`/`:scriptnames` to `broken-<ts>.txt` and copy the
   live keylog to `broken-<ts>.keys`. `\d` is a **printable** sequence
   (backslash leader) so it survives the bug; `:TimerDump` is the always-works
   fallback (command line is never affected).

## When the bug next trips — DO THIS

1. **Don't restart yet.** Press `\d` (or type `:TimerDump`). Note the wall time.
2. That writes `~/local/log/vimkeys/broken-<ts>.txt` (full `:map`/`:set`/state,
   written unbuffered) and `broken-<ts>.keys` (keystroke trail). **Caveat:**
   vim's `-W` scriptout is stdio-buffered, so `broken-<ts>.keys` may lag the
   last few KB of keystrokes. The **complete** keystroke trail lands in
   `timer.keys.prev` after step 4 (exit flushes the full file; the next `timer`
   launch rotates it to `.prev` before truncating). `timer-events.log` is also
   unbuffered (each `writefile(...,'a')` flushes), so events are always current.
3. Restart vim to clear it (this is what produces the complete `timer.keys.prev`).
4. Analyze: replay with `vim -s timer.keys.prev -u ~/.vim-timer <scratch>` to try
   to reproduce deterministically, and correlate the tail against
   `timer-events.log` around the noted time to spot the triggering operation
   (resize? focus? a specific `:!`?). A clean repro → file an upstream vim bug.

## Activating the keylog

The `timer` alias change only takes effect in a **fresh tcsh** -- or, more simply,
just run **`resrc`**, which re-sources the rc files in the shell you are already in
(this is what the user actually does; 2026-07-31). The `rc/vim-timer` changes (`\d`,
`:TimerDump`, event log) take effect on the **next vim launch** regardless of shell.

## Removing it once caught

Delete the `TimerTrace`/`TLog`/`TimerDump`/`\d` block at the end of
`rc/vim-timer`, revert the `timer` alias in `rc/tcshrc`, and (optionally) remove the
`~/local/log/vimkeys/` tree. (Earlier versions of this doc also said to revert two
`stuff` lines in `local/tyr/rc/screenrc.timer` -- ignore that, tyr is a legacy host
and the file is dead; see the correction above.) **Do not remove any of this while
the vim 9.2 trial is still open** -- see the 2026-07-31 sections.

## 2026-05-29 update — first real capture; instrumentation hardened

The bug recurred on 2026-05-29 in the same long-uptime session.  `\d` captured
state (`broken-20260529T161007.txt`); on restart, the 47-hour keystroke log
flushed to `timer.keys.prev` (1437 bytes — sparse but complete).  Findings:

- **The map table and `TimerTrace` augroup were 100% intact at break-time**;
  `eventignore=` was empty.  Static state during the bug looks identical to
  normal — consistent with the `RM_NONE`-on-typed-control-bytes hypothesis
  (the entry exists, the lookup is being skipped).
- **The bug-onset window is narrow.**  Cross-referencing keylog vs.
  `fake_timer daybreak today` (which shows real successful timer ops), the
  last known-good Ctrl-mapping was `<C-T>` starting `timer-fixes` at 15:57:53.
  Between that and the first failing `<C-L>` a few keystrokes later, the only
  activity was a manual screen-pasted `pto` entry (timestamps + ", Summer
  Fridays" + a stray UTF-8 `»`) and a second `i<timestamps>,<Esc>` insertion.
  **No bracketed-paste markers (`\e[200~`/`\e[201~`) anywhere in the keylog**
  — screen is sending plain bytes, so a bracketed-paste-handler bug is ruled
  out.
- **A deterministic replay does NOT reproduce.**  Running
  `vim -u ~/.vim-timer -s timer.keys.prev <copy>` plus a Ctrl-K-map probe at
  the end yields `fire=42` — the map fired normally.  So the trigger is
  **not** a pure function of the typed bytes; it requires at least one of:
  long-running session state accumulation, real-tty terminal state
  (modifyOtherKeys / kitty keyboard protocol negotiation that `-s` skips),
  or inter-byte timing.  An upstream bug report will need a long-uptime
  real-tty repro.

### Instrumentation gaps caught this round (now fixed)

- **`ShellCmdPost` doesn't fire for `:%!filter` commands** (only for `:!cmd`).
  Your `<C-T>`/`<C-F>`/`<C-P>` mappings all use `:%!fake_timer ...`, so all
  start/pause/half operations were invisible to the event log.  The entire
  31-hour 5/27→5/29 "gap" was a logging blind spot, *not* bug evidence.
  **Fix:** added `CmdlineLeave :` autocmd that logs `'Cmd ' . getcmdline()`
  for every non-aborted `:` command, mapped or typed, filter or bang.
- **`TimerDump` originally missed autocmds.**  The first `\d` dump didn't
  include `:autocmd`, so we couldn't verify the augroup was intact without
  appending via `:redir >>` manually.  **Fix:** TimerDump now also captures
  `:autocmd`, `:verbose nmap <C-T>`, `:verbose imap <C-T>`, `:set
  eventignore?`, `mode()`, `state()`, `&t_BE/&t_TI/&t_TE`, `getreg(':')`,
  and the last 10 messages.
- **Idle heartbeat added.**  `CursorHold,CursorHoldI → TimerHeartbeat()`
  with a 60-second throttle.  CursorHold fires only *once* per idle period
  (not periodically while idle), so absence of heartbeats over an active
  workday would directly prove autocmds weren't firing.
- **`-W` scriptout is stdio-buffered and never flushes mid-session.**  The
  live `\d`'s keylog snapshot is therefore near-empty when the bug hits.
  The complete trail is only available after exit, when the alias rotates
  it to `timer.keys.prev`.  Documented; no clean fix from vimscript.

### Wild-goose chase findings (worth recording so we don't re-chase)

After the user pointed out that `fake_timer daybreak yesterday` proved
Ctrl-mappings were firing through 5/28 (the "gap" was the filter-vs-bang
ShellCmdPost blind spot, not bug-evidence), the bug-onset window narrowed
dramatically: between `<C-T>` starting `timer-fixes` at **5/29 15:57:53**
(last known-good Ctrl-map) and the first failing `<C-L>` a few keystrokes
later — call it the 13 minutes before `\d` fired at 16:10:07.  The suspect
keystrokes in between are visible in `timer.keys.prev`:

```
^_pto^MA1780081200-1780102800,^[nA, Summer Fridays^[<UTF8 0xC2 0xBB>:w^M{bbi1780081200-1780110000,^[^L^L^L^L^L^B
```

That stray `M-BM-;` (UTF-8 `»` = `0xC2 0xBB`) lands in *normal* mode (after
the `<Esc>` post-`Summer Fridays`).  Looked like a "burnt matchhead near
an arson investigation" per the user.  Hypotheses checked:

- **`~/.screenrc` paste wrapping.**  `register [/]` defines a
  `<Esc>:se paste<CR>a<paste><Esc>:se nopaste<CR>a` wrap bound to
  `<C-A><C-]>`; plain `<C-A>]` is screen's unwrapped paste.  The keylog
  around the pto entry shows **no `:se paste` wrap**, so the wrapped form
  was *not* used here.  Either typed or plain-pasted.  Not the trigger.
- **`»` triggering vim state corruption.**  Tested
  `<Esc>U+00BB<Ctrl-K>` in isolation against `rc/vim-timer` — Ctrl-K map
  fires (`fire=42`).  Not a trigger by itself.
- **`0xFF`** (the other unusual high byte in the keylog) — same test
  shape, `fire=42`.  Not a trigger.
- **`»` not actually inserted into `timer-new`.**  Confirmed by `grep`.
  In normal mode, `»` is an unmapped command → no-op → no buffer effect.
  Whatever its source in the screen paste buffer (a Vivaldi tab title
  fragment, a UI breadcrumb), it was harmless.
- **Bracketed-paste markers**: still zero (`\e[200~`/`\e[201~`) in the
  entire keylog.

So the trigger really does seem to need something beyond typed bytes —
plausibly long-running session state, real-tty terminal-protocol state,
or inter-byte timing.  Standalone replay can't get there.  **Conclusion:
the byte sequence alone is a wild goose.  Wait for the next occurrence
with the now-much-better instrumentation (CmdlineLeave will capture every
`:` command — mapped, typed, filter, or bang — so the next break's keylog
+ events.log will let us see *exactly* the operation that went sideways).**

### Bugfix to the CmdlineLeave autocmd

Initial form was `if !v:event.abort` — but `v:event` doesn't always have
the `abort` key on this vim, raising `E716: Key not present in Dictionary`.
Replaced with `if !get(v:event,'abort',0)` (safe default to "not aborted").

## 2026-07-19 -- ROOT CAUSE IDENTIFIED: the modifyOtherKeys / seenModifyOtherKeys bug

The bug recurred on **2026-07-18** in a timer vim with **15-day uptime**
(started Jul 4 20:45).  This time the `CmdlineLeave` event log pinned the
window precisely, a second (non-timer) vim broke in parallel, and the
still-broken session was captured live -- and together those cracked it.
It is **vim/vim#9014** ("Ctrl shortcuts stop working after Ctrl-;") /
**#11403** / Ubuntu **#1956062** ("vim mis-manages modifyOtherKeys on
xterms"): vim's internal **`seenModifyOtherKeys`** flag.

### The mechanism (now confirmed, not a guess)

`seenModifyOtherKeys` defaults FALSE.  The **first** time vim receives a
modifyOtherKeys escape (`CSI 27 ; {mod} ; {code} ~`) from **any** modified
keypress, it flips TRUE -- and stays TRUE for the life of the process (only
restart clears it).  Once set, vim expects control keys in the
modifyOtherKeys encoding and **stops firing mappings bound to the legacy raw
control bytes**.  Printable and `<Esc>`-led maps are untouched (they never
depended on that encoding).  That is our exact signature.

The trigger is a single modifyOtherKeys sighting.  modifyOtherKeys **level
1** (the common case) only encodes keys that lack a traditional C0 code --
`<C-;>`, `<C-Space>`, `<C-/>`, shifted function/arrow keys, etc.  Pressing
ONE of those (or a screen paste / app that injects a `CSI 27` or toggles
modifyOtherKeys) flips the flag.  It can happen at any time, including while
idle -- you only notice on the NEXT raw `<C-x>` press.  That is why the
Jul 18 break landed in a ~75-min idle gap (last good `<C-P>` at 19:34:52,
discovered broken ~20:50) rather than during heavy control-key use, and why
a plain long-uptime `vim -S` on Haven broke identically -- it is not
timer-specific at all.

### Why May WRONGLY ruled this out (the key correction)

The 2026-05-27 notes dismissed "modifyOtherKeys / CSI-u re-encoding" because
`:echo getchar()` on `<C-T>` returned **20** (raw 0x14), concluding "vim
receives the raw byte, not an escape sequence."  **That inference was
wrong.**  Under modifyOtherKeys **level 1**, ordinary Ctrl+letter combos
(which have C0 codes) are STILL sent raw -- so `getchar()` correctly returns
20 even while the bug is fully active.  getchar()=20 does NOT rule out
modifyOtherKeys; it is exactly what level-1 modifyOtherKeys looks like.  We
reconfirmed `getchar()`=20 on BOTH the avalir timer vim and the Haven
`vim -S` on 2026-07-19 -- consistent with the bug, not against it.

### Evidence from the live capture (`broken-20260719T211335.txt`)

- Map table 100% intact; `verbose nmap <C-T>` shows the map present, "Last
  set from ~/.vim-timer line 10" -- present but not firing (lookup skipped).
- `mode=n state=S`, `eventignore=` empty -- nothing wedged in typeahead;
  static state looks normal (as expected -- the flag is not queryable).
- `t_BE/t_TI/t_TE` all empty, but a FRESH `vim -u ~/.vim-timer` shows the
  same empties -- so that is normal for `term=screen`, not corruption.  (It
  also means vim is not the one ENABLING modifyOtherKeys via t_TI; the
  `CSI 27` reaches it from the outer terminal through screen.)
- The messages log caught the failure in the act: nine repetitions of
  "Type :qa! and press <Enter> to abandon all changes and exit Vim" -- the
  nag vim prints on a bare `<C-C>` (interrupt) over a modified buffer,
  i.e. the `<C-C>` map fell through to the built-in.

### The fix (pending decision -- see TODO)

Ranked:
1. **Upgrade vim past the fix** (PR #11413 / ~9.0.0954; current is 9.1).
   Real cure.  Both boxes are 8.2.3995 via the distro (jammy tops out at
   8.2); needs a PPA/snap/source build, NOT a plain `apt upgrade`.  Check
   first whether the `-1ubuntu2.34` package (Haven has `.8`) backported the
   modifyOtherKeys fix in its changelog -- if so, a package update is the
   easy win.
2. **Disable modifyOtherKeys so vim never trips the flag.**  Documented
   workaround is `let &t_TI = "" | let &t_TE = ""` -- BUT those are already
   empty here (vim is not enabling it; the outer terminal is), so the plain
   recipe likely will not help.  The reliable config lever is to have vim
   actively send the DISABLE sequence (`CSI > 4 ; 0 m`) at startup, or to
   turn modifyOtherKeys off at the **outer terminal emulator** (still TBD
   which emulator wraps the screen session).  Needs testing.
3. Live no-restart workaround: NONE found.  `:!`-shell-outs do NOT *cure* an
   already-set flag (the timer maps shell out constantly and the bug
   persisted), and a `:set term=screen` re-detect was tested live on
   2026-07-19 and also did NOT clear it.  Restart remains the only known cure
   once the flag is set (which is why the fix has to *prevent* the flag from
   being set in the first place).

### APPLIED 2026-07-19 -- config workaround (option 2, active-disable form)

Added to `rc/vim-timer` (right after the `:se` block), synced via the repo:

    :let &t_TI = "\e[>4;0m"
    :let &t_TE = "\e[>4;0m"

`t_TI`/`t_TE` are vim's modifyOtherKeys enable/disable hooks (uppercase, so
NO alt-screen side effect -- that is lowercase `t_ti`).  The timer vim runs
`term=screen` so its `t_TI` was empty (pure receiver); setting it to the
DISABLE sequence `CSI > 4 ; 0 m` makes the timer vim actively turn
modifyOtherKeys OFF at the terminal on entering raw mode.  Bonus: `t_TI` is
re-sent after every `:!` shell-out, and the timer maps shell out to
`fake_timer` on essentially every operation, so the disable is
*re-asserted constantly* -- it should hold even if another window re-enables
modifyOtherKeys on the shared outer terminal.  Verified it sources cleanly
and sets `t_TI`=`^[[>4;0m`.

**Effectiveness is pending real-world verification**: the open question is
whether `CSI > 4 ; 0 m` from inside a `term=screen` app actually propagates
through GNU screen to the outer terminal.  The instrumentation STAYS
installed to confirm (non-)recurrence.  Escalation if it recurs: disable
modifyOtherKeys at the screen/emulator level, or upgrade vim past 9.0.0954.

**Still uncovered:** the plain long-uptime `vim -S` (vim-session) case on
Haven -- there is no `~/.vimrc` on either box (normal vims run on vim
defaults), so there is no synced home for the same tweak yet.  Options if we
want to cover it: a minimal repo-synced `~/.vimrc` that `source`s
`defaults.vim` then disables modifyOtherKeys, or a per-host
`/etc/vim/vimrc.local`.  Deferred pending whether the timer fix holds.

Instrumentation stays installed until the fix is confirmed in the wild.

## 2026-07-31 -- RECURRENCE: the `t_TI` workaround is DEAD (screen eats the sequence)

The bug recurred on **2026-07-31** in the timer vim started Jul 19 22:24:45
(pid 2143370, 11d17h uptime) -- i.e. the very session that was supposed to be
verifying the Jul 19 `t_TI`/`t_TE` fix.  Captured as
`broken-20260731T160325.txt`.  The verification scheduled for 2026-08-16 is
therefore answered two weeks early, and the answer is **negative**.

### Timeline

- Last proven-good Ctrl map: **15:47:46** (`Cmd up` + `Cmd %!fake_timer pause
  <cWORD>` in `timer-events.log` -- the `<C-P>` signature).
- After that, only `Heartbeat` at 15:57:18 and 16:01:37, and zero `Cmd` lines.
  Two heartbeats means two distinct idle periods, so there *was* keyboard
  activity between them that produced no `:` command at all -- the shape of Ctrl
  presses falling through.  (Soft evidence: plain navigation also logs nothing.
  Treat 15:47:46 as last-proven-good, not as the break instant.)
- User noticed ~16:01; `\d` fired at 16:03:25.

As on Jul 18, the flag flipped during an **idle** stretch, not under heavy
control-key use.

### The fix WAS live -- and screen was discarding it

Line 465 of `broken-20260731T160325.txt` confirms the running process had it:

    t_BE='' t_TI='^[[>4;0m' t_TE='^[[>4;0m'

So vim was emitting `CSI > 4 ; 0 m` on entering raw mode and after every `:!`
shell-out, exactly as designed.  **GNU screen drops it.**  Measured directly:

    TERM=xterm-kitty script -q -f -c \
      "screen -c /dev/null -m bash -c 'printf \"\033[>4;0mMARKER\"; sleep 1'" scr.log

`MARKER` reaches the outer pty; `4;0m` appears **zero** times in the capture.
Screen parses the private-mode CSI and does not forward it.  The Jul 19 note
listed "whether `CSI > 4 ; 0 m` propagates through GNU screen" as the open
question: **it does not.**  Option 2 was never going to work.

**Second, independent reason it could not work:** screen sends the outer
terminal's init string only on **attach**, and this `base` session has been
attached since **2025-12-05**.  So even a screen-level `termcapinfo ... is=`
variant of the same idea (emitting the disable from screen, which *would* reach
the emulator) fires approximately never in this workflow.  Don't reach for it
thinking it is the easy win.

### Terminal stack identified (this was marked TBD)

`SCREEN -S base` is pid 7666 with **PPID 1** -- a detached daemon, so there is no
fixed "outer emulator"; it is whatever happens to be attached.  Currently **two**
displays (multi-attach):

- **Local**: kitty **0.21.2** on Avalir (pid 2475023) -> `screen -x base` -> tcsh
  -> the timer vim.
- **Remote**: **Haven** (<haven-lan-ip>) over SSH since 2026-06-15,
  `TERM=xterm-256color`, -> `screen -A -U -x base`.

Either display's terminal can feed a `CSI 27 ; ... ~` / CSI-u sequence to the one
shared vim, so "disable it at the emulator" means doing it in two places, in two
different emulators, one of them remote.  (Note: the `XM`/`xm` capabilities in
`xterm-256color`/`xterm` terminfo are SGR **mouse** extensions, NOT
modifyOtherKeys -- don't mistake them for evidence either way.  `xterm-kitty` has
neither.)

### `apt upgrade` will NOT fix it -- checked and ruled out

The Jul 19 note said to check whether the `-1ubuntu2.34` package backported the
modifyOtherKeys fix.  **It did not.**  The full `apt-get changelog vim` (10,014
lines) mentions modifyOtherKeys exactly twice, both from **8.1.2261** (2019, an
unrelated `noesckeys` change); issue numbers **9014 / 11403 / 11413 appear
nowhere**.  Every `-1ubuntu2.x` entry is CVE-only -- Ubuntu backports security
patches to vim in stable, not bugfixes.  Avalir is on `.11`, candidate `.34`,
both base 8.2.3995.  Upgrading the package is still worth doing for the CVEs, but
it is **not** a fix for this bug.

### Where that leaves the fix

1. **Get vim >= 9.0.0930** (the `'keyprotocol'` patch) -- the real cure, and now
   the *only* known one.  jammy tops out at 8.2.3995 and there is **no snap** on
   Avalir, so this means a PPA or a source build, on **both** boxes.  See the
   "upgrade routes" section below for the costed comparison.
2. **Reduce the cost instead of curing the bug** (not previously considered).
   The bug spares printable and leader-led maps -- `\d` has kept working during
   every single occurrence, including this one.  Adding backslash-led duplicates
   of the timer maps (`\t`/`\f`/`\p`/`\l`/`\b`/...) *alongside* the existing
   `<C-x>` ones would make the next occurrence cost **nothing** instead of
   forcing a restart of a multi-week session.  Doesn't cure it; removes the pain.
   Cheap, purely additive, entirely within our control.
3. The `t_TI`/`t_TE` lines at `rc/vim-timer` lines 12-13 are now **known-inert**.
   Harmless, but do not trust or cite them as a mitigation.

Restart remains the only cure once the flag is set.

### Upgrade routes, costed (researched 2026-07-31)

**What the fix actually is.**  Patch **9.0.0930** added `'keyprotocol'`, whose
default is `kitty:kitty,foot:kitty,wezterm:kitty,xterm:mok2` (9.1.0969 later added
`ghostty:kitty`).  The pattern is matched against vim's **`'term'`** option.  The
timer vim runs **`term=screen`**, which matches *none* of those, so on vim >=
9.0.0930 no keyboard protocol is requested and raw control bytes map normally.
Setting `:set keyprotocol=` (empty) in `rc/vim-timer` would make that explicit and
immune to future default changes.
**Residual uncertainty (be honest about this):** it is NOT confirmed from the docs
whether 9.x still flips `seenModifyOtherKeys` on an *unsolicited* `CSI 27;..~` /
CSI-u sequence arriving when no protocol was requested.  Bram explicitly rejected
"detect whether we asked" as unreliable.  So treat the upgrade as very likely the
cure, not proven -- which is another reason the instrumentation stays installed.

**Environment facts gathered (so nobody re-measures):**
- Avalir vim `2:8.2.3995-1ubuntu2.11`, Haven `...2.8`; both candidate `.34`; both
  Ubuntu 22.04.  Feature set both boxes: Huge without GUI, `+python3` (dynamic
  against libpython3.10), `+terminal +job +channel +timers +cscope`,
  `-perl -lua -ruby -X11 -clipboard`.
- Build tooling: Avalir has gcc 11.4 / make / git / libncurses-dev / pkg-config
  all present.  **Haven is missing `libncurses-dev`** (one apt install).
- Disk free: Avalir `/` 155G, Haven `/` 183G.  A vim build is trivial against that.
- Current upstream release: **v9.2.0888**.
- **`vi` is NOT the binary.**  `alias vi "fe_vi"` -> `~/bin/fe_vi` (Perl wrapper)
  -> `exec "vim", @ARGV`, i.e. bare `vim` resolved via `$PATH`.  And `$PATH` has
  `/usr/local/bin` **ahead of** `/bin` and `/usr/bin`.  Consequence: a
  `/usr/local` install is picked up by the `timer` alias and by
  `local/tyr/rc/screenrc.timer` with **zero** alias/config edits.

**Route 1 -- `ppa:jonathonf/vim-daily`.**  Has a jammy build at
`9.0.0749+really.v9.0.2153` (Dec 2023), which IS past 9.0.0930.  Two minutes per
box, apt-managed, dpkg keeps the `vi` alternatives wiring intact.  But: the PPA's
automated builds have been **failing since ~2023**, so it pins you to a 2.5-year-old
snapshot; and because the PPA package supersedes the distro one, **you stop
receiving Ubuntu's vim CVE backports** -- non-trivial, since `.34` alone carried
three (CVE-2026-59856/57/58, two of them command execution).
**TRAP: the plain `ppa:jonathonf/vim` PPA is useless here** -- its newest jammy
build is `9.0.0749`, which is *before* 9.0.0930.  It looks like a big upgrade and
lands short of the fix.  Do not grab it by reflex.

**Route 2 -- source build into `/usr/local` (RECOMMENDED).**  Clone vim, configure
to match the distro feature set (`--with-features=huge --enable-python3interp=dynamic
--enable-cscope --enable-terminal --disable-gui --without-x`), `make && sudo make
install` -> `/usr/local/bin/vim`.  Why this wins here:
- The distro vim stays installed and untouched, so `/usr/bin/vi`, `sudoedit`, root
  contexts and the **Ubuntu CVE stream** all keep working as-is.
- PATH + `fe_vi` (above) means the timer picks up the new binary automatically.
- Gets v9.2.x rather than a 2023 snapshot.
- Reversible by deleting `/usr/local/bin/vim*` and `/usr/local/share/vim`.
- Cost: ~10 min per box, plus `libncurses-dev` on Haven.  Manual re-run to update.
- **Caveat:** this jumps 8.2 -> 9.2, four years of changes.  Fallback is always
  explicit `/usr/bin/vim`.  (An earlier draft of this section warned that ordinary
  vims would start picking up the **new** `defaults.vim`; **that was wrong** -- see
  the coverage map below.  `~/.exrc` satisfies vim's vimrc search, so
  `defaults.vim` is not loaded now and will not be after an upgrade.  Verified via
  `:scriptnames` on 2026-07-31: only stock plugins plus `9: ~/.exrc`.)

**Route 3 -- rebuild the Debian 8.2.3995 package with the fix backported.**
**Not viable.**  The fix is a new *option* (`'keyprotocol'`) plus its machinery,
not a small self-contained diff, so there is nothing clean to cherry-pick onto
8.2.3995.  (This is exactly why PR #11413's minimal-patch approach was rejected.)

**Route 4 -- do nothing structural.**  Recurrence interval so far: 2026-05-29 ->
2026-07-18 -> 2026-07-31, i.e. roughly every 2 weeks lately, cost = restarting a
multi-week vim session.  Per the user (2026-07-31) that cost is **annoying, not
tragic**: `vim-session`/`vimS` exist precisely to restore files, maps, functions
and settings across a restart, and the only real loss is marks.  So this bug does
not warrant a heroic fix -- weigh routes on low effort and low blast radius, not
on guaranteeing a cure.

### THIS IS NOT A TIMER-ONLY BUG -- the fix must be global

Correcting a scoping error made earlier in the 2026-07-31 session (it initially
analysed only the timer vim).  Ctrl-key macros are all over the user's configs,
**including the plain/vanilla one**:

- **`~/.exrc` -> `common/rc/exrc` (repo-synced) is the GLOBAL vim config**, and it
  is full of control maps: `map <C-Y> :files<CR>` (line 58), `map <C-P> <C-A>`,
  and a `<C-C><C-H>/<C-I>/<C-M>/<C-K>/<C-N>` clgrep family.
- **It is `.exrc`, NOT `.vimrc` -- and that matters.**  Vim uses the *first* init
  file it finds, so **creating a `~/.vimrc` would silently shadow and disable
  `~/.exrc`.**  Any global vim setting therefore belongs in **`rc/exrc`**.  This
  also means `defaults.vim` is NOT loaded (verified via `:scriptnames`), which
  retires the "new defaults.vim would change ordinary vims" worry.
- Other `-u` configs in the repo: `rc/vim-timer`, `rc/vim-help`, `rc/vim-genhtml`,
  `rc/vim-vroom`.  Anything launched with `-u` skips `exrc`, so a global setting
  placed in `exrc` does **not** reach them; `rc/vim-timer` needs its own copy.

### Coverage map: everything resolves bare `vim` through `$PATH`

This is the lever, and it is entirely under our control (all of these are repo
files):

- `alias vi "fe_vi"` **and** `setenv EDITOR \`which fe_vi\`` (both `rc/tcshrc`), so
  interactive `vi` *and* `$EDITOR` (git, `crontab -e`, ...) go through
  `~/bin/fe_vi`, which ends in `exec "vim", @ARGV` -- a **bare** name.
- `~/bin/vimS` runs `vim -S $sessionfile ...` -- bare name.
- `~/bin/vim-session` runs `sh vim => ...` and `exec vim => $file` -- bare name.

So **one shadow binary earlier in `$PATH` covers every launcher and every config
at once**, with no per-script edits.  PATH positions (measured):
`/usr/local/bin` is **#3**, ahead of `/bin` (#4) and `/usr/bin` (#5) -- but
`~/bin` is **#9** and `~/local/bin` is **#10**, i.e. *after* `/usr/bin`, so
**neither of those can shadow the system vim.**  `/usr/local/bin` is the only
usable drop point (passwordless sudo makes that free).
And because `fe_vi` is ours, it can be pointed at an explicit path to trial a
candidate binary for `vi`/`$EDITOR` **only**, leaving `vimS`/`vim-session` and the
system on old vim -- a real A/B with no system change.

**Route 5 -- prebuilt vim 9.2 AppImage (LOWEST EFFORT, recommended 2026-07-31).**
`Vim-v9.2.0881.glibc2.34-x86_64.AppImage` from the `vim/vim-appimage` releases.
Avalir/Haven run **glibc 2.35** (>= 2.34, compatible), have **libfuse2 present**
and a world-rw `/dev/fuse`, so it runs natively with no extraction.  Download one
file, `chmod +x`, symlink `/usr/local/bin/vim` at it.  No build, so Haven's missing
`libncurses-dev` becomes irrelevant; distro package untouched so the **CVE stream
keeps flowing** and `/usr/bin/vim` stays as the fallback; and it carries *more*
interpreters than the distro build (Perl 5.30 / Python 3.8+ / Ruby 2.7 / Lua 5.3
vs the distro's `-perl -lua -ruby`).  Reversible by deleting one symlink.
Watch-outs: it mounts a squashfs per launch, so there is a small startup cost that
may be noticeable for `$EDITOR` on every git commit (cure: `--appimage-extract`
once and point at the extracted binary); and binaries are host-local, so this is
done per box, which means anything in the repo pointing at an explicit path must
fall back to plain `vim` where the file is absent.

### APPLIED 2026-07-31 -- vim 9.2 AppImage, timer-only, Avalir-only

Chosen approach: Route 5, deliberately scoped to the **timer vim on Avalir only**,
because that is the highest-frequency Ctrl-macro path (touched several times a day,
5-6 days a week, nearly always via a Ctrl map) and therefore the most sensitive
detector -- while everything else stays on distro 8.2, so a recurrence in the timer
still means something.  What was done:

1. `Vim-v9.2.0881.glibc2.34-x86_64.AppImage` (18.8 MB) downloaded to
   **`~/local/vim/`** on Avalir, `chmod +x`, with a stable symlink
   `~/local/vim/vim` -> the versioned file (so config references survive a version
   bump).  `~/local` is host-local/unsynced, which is correct for a binary.
2. **`rc/tcshrc`**: the `timer` alias now invokes `~/local/vim/vim` explicitly
   instead of `vi`.  Bypassing `fe_vi` costs nothing here -- for `timer-new` it
   falls through to a bare `exec "vim", @ARGV` (no HTML / METAx / commit-separator
   match).  Revert = put `vi` back.  Caveat: `rc/tcshrc` IS synced, so on any other
   box this alias will simply not find the binary; acceptable because `timer` is
   used on Avalir only.
3. **`rc/vim-timer`**: added `:let g:nogx = 1` -- see the regression below.
4. **Instrumentation deliberately LEFT IN PLACE** (`-W` keylog, `TimerTrace`
   augroup, `\d`/`:TimerDump`) so there is something to read if this does not work.
   The now-inert `t_TI`/`t_TE` lines were also left alone (harmless).

**Verified before deploying** (all against scratch copies, with the event-log paths
redirected so the real `timer-events.log` was not polluted):
- The AppImage uses its **bundled** runtime (`VIMRUNTIME=/tmp/.mount_*/usr/share/
  vim/vim92`), NOT `/usr/share/vim/vim82` -- so no 9.2-binary/8.2-runtime mismatch,
  despite what `vim --version`'s "fall-back for $VIM" line suggests.
- `keyprotocol=kitty:kitty,foot:kitty,ghostty:kitty,wezterm:kitty,xterm:mok2` is
  present (so this build is >= 9.0.0930) and `term=screen` matches **none** of it.
- The timer config loads with **zero errors**; every Ctrl map and the whole
  `TimerTrace` augroup come up intact.
- `~/.exrc` still loads in plain 9.2 vims with `<C-Y>` -> `:files` live.
  **WRONG (found 2026-09-27):** a false pass; see the 2026-09-27 regression section.
- glibc 2.35 >= the image's 2.34; `libfuse2` present and `/dev/fuse` world-rw, so
  it runs natively with no extraction.

**REGRESSION CAUGHT AND FIXED PRE-DEPLOY: vim 9.2's `gx` vs our `g` map.**
vim 9.2 ships a new stock `plugin/openPlugin.vim` that maps **`gx`** in normal AND
visual mode.  Both `rc/vim-timer` (line 14) and `rc/exrc` (line 34) map bare
**`g`** to `G`.  A `gx` mapping makes `g` a mapping *prefix*, so every bare `g`
would stall for `'timeoutlen'` (1000ms here) waiting to see if an `x` follows.
Fix: `:let g:nogx = 1` in `rc/vim-timer` -- the plugin's own documented opt-out
(`const no_gx = get(g:, "nogx", get(g:, "netrw_nogx", false))`), which suppresses
only the two `gx` maps and leaves `:Open`/`:Launch`/`:URLOpen` working.  Verified
after the change: `maparg('gx','n')` and `maparg('gx','x')` both empty, `g` still
`G`, `:Open` still defined.  It is a **no-op on vim 8.2**, so the config stays
usable with either binary.
**CORRECTED 2026-09-27:** this paragraph used to say plain vims escape `gx` because
`~/.exrc` leaves vim in compatible mode.  That was only true of the *AppImage*, which
skips Debian's `/etc/vim/vimrc`; on distro 8.2, `debian.vim` sets `nocompatible`.
Once the system vimrc was restored, plain vims got `gx` too, and `rc/exrc` now sets
`g:nogx` as well.
**So if this is ever widened to `fe_vi` or `/usr/local/bin`, re-check `gx`** for
every `-u` config that maps `g` (`rc/vim-help`, `rc/vim-genhtml`, `rc/vim-vroom`)
and add `g:nogx` where needed.

Widening later is one edit each: `fe_vi` hardcodes bare `"vim"` in **6** places, so
give it a single `$vim` variable rather than six edits.

**TRIAL CONFIRMED STARTED 2026-07-31 17:50.**  User bounced the timer via `resrc`
(no fresh tcsh needed -- `resrc` re-sources the rc files, so the new alias took
effect in the existing shell).  Old session logged `VimLeave` 17:50:27, new one
`VimEnter pid=514482` at 17:50:42, so autocmds fire fine under 9.2.  The 12-day
broken session's keystroke trail rotated correctly to `timer.keys.prev` (266 bytes).
**How to check the running vim is the new one:** an AppImage shows up as **two**
processes -- the launcher (`/home/buddy/local/vim/vim ...`) *and* the real binary at
`/tmp/.mount_vim*/usr/bin/vim ...` -- plus a `fuse.Vim-*.AppImage` mount on
`/tmp/.mount_vim*`.  So do NOT expect a single tidy `~/local/vim/vim` line from
`ps`; seeing the `.mount_vim*` path is the positive signal, not a red flag.

### The `-W` keylog CANNOT show the trigger sequence -- stop mining it

Worth recording because three separate rounds (5/29, 7/19, 7/31) have gone hunting
for the triggering byte sequence in `timer.keys.prev` and come back empty, and now
we know that was structurally doomed.  Binary analysis of the 266-byte 12-day trail:

- **Zero** raw `ESC [` sequences in the whole file (4 bare `ESC` bytes, which are
  the user's own `<Esc>` presses).  Over 12 days that is impossible if raw terminal
  bytes were being logged -- any arrow or function key would show one.
- 13 `0x80` (K_SPECIAL) bytes: **7 x `0x80 FD 60`** and **6 x `0x80 'k' 'b'`**.
  The latter is vim's *internal termcap* encoding of **Backspace** (not the raw 0x7F
  /0x08 the terminal sends).  The former is a KS_EXTRA pseudo-key appearing exactly
  where the idle `Heartbeat` lines are, i.e. **K_CURSORHOLD** -- a key that never
  comes from a terminal at all.

So the scriptout records keys **after** termcode translation, not raw input.  A
modifyOtherKeys `CSI 27 ; .. ~` is precisely a sequence vim 8.2 *recognises* (that
is the entire bug), so it would be logged in decoded internal form and never as
`\e[27`.  **The absence of `\e[27` in the keylog is therefore not evidence of
absence** -- and no amount of further keylog archaeology will surface the trigger.
(Confidence: high.  Two independent proofs that the log is post-translation.)
Implication: the keylog remains useful for *timing* (what was typed when, and the
last-good-Ctrl-map boundary) but is the wrong instrument for identifying the
trigger.  If we ever genuinely need the raw byte stream, it would take something
outside vim -- a pty tap between screen and the terminal.

**IMPORTANT about validating any of these:** a trial proves *compatibility*, not
the *cure*.  Recurrence runs ~2 weeks, so only non-recurrence over several weeks
is evidence, and the residual doubt about whether 9.x still flips the flag on an
*unsolicited* sequence stays open until then.  **Keep the instrumentation.**  If it
does recur on 9.x, the next lever is `set keyprotocol=` in **`rc/exrc`** (global)
plus **`rc/vim-timer`** (because `-u` skips exrc).

## 2026-09-27: WIDENED to every vim on both boxes

Trigger: the bug hit a plain `vim-session election` on **Haven** (never covered by
the trial, still 8.2, ~7 days' uptime), while the Avalir timer on 9.2 was at
**41 d 18 h** and ~58 days' cumulative clean exposure (no `broken-*` since
2026-07-31). At the pre-trial rate of 1 break per 21.7 days that is a ~7%
coincidence, ~1.5 sigma. The user chose to widen now rather than wait for the
2026-10-04 p<0.05 mark: widening is cheap and reversible, and the 8.2 control group
had just told us the one thing it could. "Declare cured" and removing the
instrumentation stay gated on 2026-10-04.

**Mechanism chosen: `/usr/local/bin/vim` -> `~/local/vim/current/AppRun`**, not a
`$vim` variable in `fe_vi`. Today's break came through `vim-session`, which never
touches `fe_vi`; `/usr/local/bin` precedes `/usr/bin` in `$PATH`, so one symlink
covers `vi`, `$EDITOR`, `vimS` and `vim-session`.

- **Extracted, not the raw AppImage** (`--appimage-extract` into
  `~/local/vim/vim-9.2.0881`, `current` symlink to it): no squashfs mount per
  launch, so `$EDITOR` starts instantly (measured ~9 ms).
- **Point at `AppRun`, NOT at `usr/bin/vim`.** The bare binary falls back to its
  compiled-in `/usr/share/vim`, i.e. the distro 8.2 runtime tree. `AppRun` sets
  `VIMRUNTIME` from its own `readlink -f` location, which survives the symlink
  chain. Its exporting `VIMRUNTIME` to children is not a new leak: stock 8.2 already
  exports `VIM`/`VIMRUNTIME` to every `:!` child (measured).
- **`gx` audit:** `rc/vim-help` and `rc/vim-genhtml` are `-s` keystroke scripts, not
  `-u` configs, so they load `~/.exrc` and are covered by its `g:nogx`.
  `rc/vim-vroom` maps `g` and is `-u`, so it gained its own `let g:nogx = 1` (no-op
  on 8.2). `~/.vim-wikify` is a dangling symlink.
- **Testing traps**, all hit this session: `vim -es` skips init files; `maparg()`
  is a false pass whenever `cpoptions` contains `<` (see the regression section);
  and `script -c "VAR=x cmd"` fails on Avalir, whose `$SHELL` is tcsh (use `env`).
  The only trustworthy check is real keystrokes into a pty, as in the regression
  section.

**DONE 2026-09-27 16:14:** `/usr/local/bin/vim ->
/home/buddy/local/vim/current/AppRun` on **both** boxes, and the `timer` alias in
`rc/tcshrc` back to plain `vi`, so nothing references the mounted AppImage any more. Verified in a fresh tcsh on each box: `which vim` is `/usr/local/bin/vim`,
`vim --version` says 9.2, and `vi` (via `fe_vi`) comes up as 9020881 (the "`<C-Y>`
live" part of that check was a false pass: see below). Already-running vims stay 8.2
(or, for the timer pid 21425, the mounted AppImage) until restarted.
**To bump the version later**, on each box: extract the new image to
`~/local/vim/vim-<ver>`, recreate the two Debian symlinks inside it (`usr/share/vim/vimrc
-> /etc/vim/vimrc` and `usr/share/vim/vim9X/debian.vim ->
/usr/share/vim/vim82/debian.vim`), and only then repoint `current`.  Skipping the
symlinks brings back the regression below. The raw `Vim-v9.2.0881...AppImage` and the old
`~/local/vim/vim` symlink are now unused, but keep them until the timer vim has been
restarted: it is still running off that mount.
Revert: `sudo rm /usr/local/bin/vim`; `/usr/bin/vim` (8.2) is always the fallback.

### REGRESSION 2026-09-27 16:22, fixed 16:30: plain 9.2 vims ignored EVERY Ctrl map

Minutes after the widening, a restarted `vims election` on Haven had no working
`<C-x>` maps at all, and restarting did not help (the old bug always cleared on
restart). **Cause: the AppImage never reads Debian's `/etc/vim/vimrc`.** Its system
vimrc is `$VIM/vimrc` inside the image, which did not exist. On the distro 8.2 that
file does `runtime! debian.vim`, which sets `nocompatible` (plus `syntax on`,
`nomodeline`, `backspace=indent,eol,start`, `history=50`, `ruler`, `suffixes`).
Without it, anything loading `~/.exrc` started in full vi-compatible mode, whose
`cpoptions` contains `<`, so `:map <C-C> ...` bound the literal five characters
`<C-C>`, not Ctrl-C. `-u` configs skip the system vimrc, which is why the timer trial
never showed it.

**Why the pre-rollout checks passed anyway:** with `<` in `cpoptions`, `maparg("<C-Y>")`
also reads its argument literally, so it found the literal-string map and returned
`:files<CR>`. And `cp=1` was accepted as normal because the old gx paragraph (now
corrected) claimed plain vims had always run compatible.

**Fix, both boxes:** `~/local/vim/current/usr/share/vim/vimrc -> /etc/vim/vimrc` and
`.../vim92/debian.vim -> /usr/share/vim/vim82/debian.vim` (the distro vimrc finds it
via `runtime!`, which searches only the 9.2 tree). Both files are byte-identical on
Haven and Avalir. Plus `let g:nogx = 1` in `rc/exrc`, since plain vims running
`nocompatible` now load the `gx` map. These are host-local and must be redone on
each version bump (see "To bump the version later" above).

**Verified by real keystrokes**, 8.2 vs 9.2 on both boxes: in a `script` pty under
`TERM=screen`, open a file containing `5`, type `^P` (an `~/.exrc` map to `<C-A>`),
then `^K` (a map from a `-S` session file) that writes out `getline(1)` and state.
Both vims on both boxes gave identical results: `line1=6` (so both maps fired), `cp=0`,
no `<` in `cpo`, `modeline=0`, `bs=indent,eol,start`, `ruler=1`, empty `gx`, `g` ->
`G`. The harness was not kept; rebuild it from this description.
