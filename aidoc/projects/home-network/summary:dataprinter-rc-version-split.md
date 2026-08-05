# Data::Printer rc-file Version Split (2026-08-04/05)

Fixes a years-old annoyance: every Perl script in the CE work stack printed

```
*** WARNING *** rc file '/home/bburden/.dataprinter' doesn't look like a plain file. Skipping.
```

## Root cause

Two things stacked, and only the first is obvious.

**1. Data::Printer 0.x rejects symlinked rc files on purpose.** In `Data/Printer.pm`
0.39's `_load_rc_file`:

```perl
if ( -l $file || (!-f _) || -p _ || -S _ || -b _ || -c _ ) {
    warn "*** WARNING *** rc file '$file' doesn't look like a plain file. Skipping.\n";
```

It has two sibling checks that emit *different* warnings, both worth knowing:
group/world-writable (`$mode & 0020 || $mode & 0002`) and not-owned-by-you (`-o`).
So the rc file must be a plain file, mode 644 or stricter, owned by the effective
user. DP **1.x dropped all of this**: `return unless $filename && -e $filename && !-d $filename`.

`makeln`'s `rc/` loop symlinks every file in `rc/` to `~/.<file>`, so `~/.dataprinter`
was always a symlink, and 0.x always refused it.

**2. The rc-file format changed incompatibly at 1.00.** 0.x `eval`s the file as Perl
expecting a hashref; 1.x parses an INI-ish `key = value`. Each generation rejects the
other's format *loudly* (1.x even prints a 4-line migration hint). So "just copy it
instead of symlinking" trades one warning for a worse one, and **no dual-format file
is possible**: both parsers use `#` for comments, so there's no way to hide one
syntax from the other.

## The version landscape (this is not personal-vs-work)

| stack | Data::Printer |
|---|---|
| perlbrew 5.14.4 (personal) | 1.001001 |
| perlbrew 5.18.4 (personal) | 1.002001 |
| `/var/tmp/launch-projects/archer-boot` | 1.000004 |
| `/var/tmp/launch-projects/CE` | **0.39** |
| Vagrant dev sandbox | **0.39** |

archer-boot is a *work* stack and it is 1.x. The 0.39 comes from one line in
`$CEROOT/etc/archer-boot/dists.yaml` (`pathname: G/GA/GARU/Data-Printer-0.39.tar.gz`).
So the blast radius is exactly "CE under `launch`", not "work". quin has no DP at all.

## How it got this way

Filenames below are the ones these commits actually used, so they match what
`git show` displays: `conf/dataprinter` held the 0.x format and
`conf/dataprinter.1.0` the 1.x one. Both were renamed to today's
`conf/dataprinter-0.x` / `conf/dataprinter-1.x` as part of the 2026-08-05 fix.

- `854f0af` (2020-10-22) created both formats (`conf/dataprinter` = 0.x,
  `conf/dataprinter.1.0` = 1.x), `make_copy`'d the 0.x one to `~/.dataprinter`, and
  pinned *personal* DP to `== 0.40`. Both stacks were 0.x, so one file sufficed and
  `conf/dataprinter.1.0` sat dormant, never referenced by makeln.
- `957bf62` (2023-11-22) moved personal to 1.x, deleted `conf/dataprinter`, and
  renamed `conf/dataprinter.1.0` to `rc/dataprinter` so the generic rc loop would
  symlink it. That accounted for the personal stack but not CE's, which stayed 0.39.
  **This is where the warning started**, ~2.7 years before it was diagnosed.

## Rejected approaches, and why

- **CE's `launch.env`** (one `export DATAPRINTERRC=...` line) works and is arguably
  the correct architectural home, but that file is team-shared and its header
  demands "specific to the needs of the CE project ... as lean as possible". It also
  changes the environment of every CE script under cron on staging and prod. Too
  large a blast radius for a color preference.
- **A shell-level `$DATAPRINTERRC` alone** cannot discriminate by itself: `launch`
  forwards the environment verbatim (verified: `env DATAPRINTERRC=/tmp/PROBE launch
  perl -e 'print $ENV{DATAPRINTERRC}'` echoes the probe value under DP 0.39). Both
  generations honor the same variable.
- **Unpinning CE to 1.x.** 282 live CE files `use Data::Printer`. The API is more
  compatible than expected (`p`'s prototype is byte-identical `\[@$%&];%`, and
  `return_value`/`colored`/`hash_separator`/`print_escapes` all survive), but it is
  still a work migration with an output-format change across 282 files.
- **A `$VCTOOLS_PROJECT` var set by `vcd`.** Rejected in favor of a cwd test, which
  needs no change to the `_vcd-proj` alias and covers shells that reach CE without
  `vcd`.

## What was implemented

No work-repo files touched, and no makeln change.

1. `git mv rc/dataprinter conf/dataprinter-1.x`: out of `rc/`, so makeln stops
   creating `~/.dataprinter` at all.
2. `conf/dataprinter-0.x` restored from `854f0af` (the 0.x Perl hashref, `number => 'cyan'`).
   0.x has no `theme` concept, but its defaults already match Classic, so the two
   files render identically.
3. `rc/tcshrc`, with the other `setenv`s: `setenv DATAPRINTERRC ~/common/conf/dataprinter-1.x`,
   which is the 1.x default, correct for every stack but CE's.
4. `local/avalir/rc/tcshrc.local`, right after `setenv CEROOT`: repoint to the 0.x
   file when cwd is `$CEROOT` or below. Both `vcd <proj>` (via `_vcd-proj`) and
   `resrc` re-source `~/.tcshrc`, so this re-evaluates on both.
5. Removed the now-dangling `~/.dataprinter` on Avalir.

Ordering is load-bearing: the default is set early in `rc/tcshrc`, and
`~/.tcshrc.local` is sourced later (line ~406), so the repoint always wins.

```tcsh
set _p=(`realpath -m $CEROOT $cwd`)
if ( "$_p[2]"/ =~ "$_p[1]"/* ) then
	setenv DATAPRINTERRC ~/common/conf/dataprinter-0.x
endif
unset _p
```

Why that exact form:
- One `realpath` for both paths is the trick from archer-boot's `contains`
  (`lib/bash/fileops`). It resolves symlinks on both sides and normalizes away
  trailing slashes, which is why no explicit slash-stripping is needed.
- `-m` so a missing path can't error out a shell start.
- The trailing `/` on the left lets one glob cover both "is `$CEROOT`" and "is under
  `$CEROOT`", because tcsh's `*` matches the empty string. It stays anchored, so the
  real sibling `~/workproj/CE-mounted` does not false-positive.

### Verified

Per-directory (`~`, `$CEROOT`, `$CEROOT/lib/CE`, `CE-mounted`, `cheops`, `/tmp`) the
var resolves to the right file, and in a real pty-backed interactive tcsh `vcd CE`
plus a subdir `resrc` both give the 0.x file while `cd ~ ; resrc` returns to 1.x.
Both stacks then run silently and render identically (magenta key, cyan number):
`use Data::Printer colored => 1; my %h=(n=>42); p %h`.

## Traps for future agents

**`vc shell-complete` picks its output syntax from `$ENV{SHELL}`**
(`VCtools/lib/App/VC/Command/shell_complete.pm`: `file($ENV{'SHELL'})->basename`).
`~/.vctoolsrc` regenerates `~/.tcshrc.complete.vc` whenever `$?tcsh_reset` is set,
which `resrc` always does. So **running `resrc` from an agent's bash-driven tcsh
silently overwrites that file with bash completion code** (`COMPREPLY`, `compgen`).
Every subsequent tcsh startup then dies at `source $complete_file` with
`Badly placed ()'s.`, aborting `.tcshrc` partway: `~/.tcshrc.local` is never
sourced, so `$CEROOT` and every CE alias silently vanish. This happened during
this session and was repaired with
`env SHELL=/bin/tcsh ~/proj/VCtools/bin/vc shell-complete > ~/.tcshrc.complete.vc`.
**Always `env SHELL=/bin/tcsh` when driving tcsh from a bash tool call.**

**`tcsh -i -c` is not interactive enough to test rc changes.** `$?prompt` is false
on the first pass, so `bail_early` becomes `unknown` and `.tcshrc` does `goto END`
at line ~340, *before* `~/.tcshrc.local` is sourced. Use a pty:
`script -qc 'tcsh -i' /dev/null <<'EOF'`. Also beware that `$CEROOT`,
`$CE_REMOTE_USERNAME`, etc. are *inherited* into an agent's bash from the user's
session, so their presence is **not** evidence that `tcshrc.local` ran. Probe with
an alias (`alias cessh`) instead, since aliases are not inherited.

**tcsh is impoverished here in three specific ways**, all verified on 6.21.00:
- no binary `-ef` (`if ( "$a" -ef "$b" )` gives `if: Expression Syntax.`)
- no `:A` modifier (`Bad : modifier in $ 'A'.`), so no builtin realpath
- `$?x` does **not** short-circuit: `if ( $?FOO && "$FOO" == "x" )` dies with
  `FOO: Undefined variable` when FOO is unset. Two `$?` tests compound safely;
  mixing `$?x` with `$x` does not. Nest the tests instead.

**`-l` only tests the final path component.** A path through a symlinked *parent*
(`~/common/...`) is accepted by DP 0.x. Only the last component may not be a symlink,
which is what makes pointing `$DATAPRINTERRC` at a repo file work at all.

**archer-boot's `contains` is unanchored** (`[[ $path == "$dir"* ]]`), so
`contains ~/workproj/CE ~/workproj/CE-mounted` returns true. `discover-project` uses
`contains`, so this is a latent misattribution in `launch` itself. Note that a naive
anchor swap trades one bug for another: with `dir=/`, the anchored forms stop matching
anything, because `/` is the one canonical path that legitimately ends in a slash. A
correct fix strips a trailing slash from `$dir` before appending one. Being handled
separately; see `TODO.md`.

## Known, accepted corner

`launch` discovers its project from the *target script's path*
(`LAUNCH_DISCOVERY_BASED_ON`) and only falls back to `$PWD`. So
`launch $CEROOT/bin/whatever` run from outside `$CEROOT` uses the 0.39 stack while
cwd says otherwise, and warns. Likewise on a work host where CE is the only stack,
the 1.x default is wrong for an interactive shell outside `$CEROOT`. Neither is a
regression (both warned before this change), and a `$VCTOOLS_PROJECT` var would not
have fixed either. Non-interactive contexts (cron) are fine: they set no var and
there is no `~/.dataprinter`, so 0.x skips a nonexistent rc file silently.
