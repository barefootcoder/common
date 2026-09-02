# Trimmed Commit Messages: Worked Examples

Three real before/after pairs, trimmed by hand by the repo owner: the reader
these were written for.  They calibrate *how far*, which is the one thing the
rules cannot state.

One fact from the set of 44 they came from: **no body that existed was ever
deleted outright.**  Bodies got shorter, sometimes much shorter.  None went away.
Emptying a body is not a bolder version of this pass, so if you are about to,
check that the subject line really does carry the whole story.

## A per-file inventory becomes one paragraph

Four bullets, each naming a file and what it got.  All four go.  The one thing the reader could not get from the diff, the never-`gc`/`prune`/`repack` trap, moves up into the prose.  Note what did *not* happen: the list was not reformatted into a paragraph.  It was deleted, and what survived happened to be a sentence.

Before:

```
guard git commits against Syncthing's ref-before-objects race

These repos sync via Syncthing, not a git remote, so a commit's `refs/heads/master` can
propagate before its loose objects do, leaving another machine with `bad object HEAD` for a
commit that is actually fine.  The recovery is a forced Syncthing rescan on the machine that
has the objects -- which is `POST`-only, and `POST` is deny-listed.

- add `syncthing-rescan`: wraps `POST /rest/db/scan` inside a vetted, allowlisted script (so it
  never trips the `curl -X POST` deny rule) and resolves an API key/GUI address from the local
  config.  `--path <p>` auto-detects which folder contains `<p>` and is a silent no-op when
  `<p>` is unsynced, so it is safe to call from any repo.
- `/x-commit`: gate on a resolvable `HEAD` before staging (refuse to commit on a mid-sync
  broken base), and run `syncthing-rescan --path` after committing to announce the new objects
  promptly.
- global `CLAUDE.md`: document the hazard (it is sync lag, not corruption; never
  `gc`/`prune`/`repack` to "fix" it) and add the rule that remote commands to my tcsh hosts
  must be wrapped in `bash -lc`.
- `/x-claude-setup` reference: a Syncthing recovery runbook (symptom, recovery, REST diagnosis)
  and the new devtool listing.
```

After:

```
guard git commits against Syncthing's ref-before-objects race

These repos sync via Syncthing, not a git remote, so a commit's `refs/heads/master` can
propagate before its loose objects do, leaving another machine with `bad object HEAD` for a
commit that is actually fine.  It is sync lag, not corruption: never `gc`/`prune`/`repack` to
"fix" it, since the unsynced loose objects may be the only copy.  Recovery is a forced rescan
on the machine that has the objects, which is `POST`-only and therefore deny-listed, hence
`syncthing-rescan` rather than a raw `curl`.
```

## A bullet list stays a list, and gets shorter

Five bullets to four, each rewritten to lead with the fact rather than the file it landed in.  Compare the first: the deployment mechanics go, the reason the tool exists and the quin exception stay.  Emptying this body would have lost the `gfreq=600` RC6 finding, which is the kind of thing that gets re-investigated once it is gone.

Before:

```
improve agent guidance/tooling for the synced repo, and verify Haven's GPU cap

- Add `aidoc/check-environment` (core-Perl, no CPAN, system-perl shebang so it runs under any
  perl): one command that reports which machine you are on, whether the cwd and `~/common` are
  symlinks and to where, and whether the git base resolves.  It replaces rediscovering those
  host-facts (often wrongly) one check at a time.
- Sharpen the cross-host `ssh` guidance in the global `CLAUDE.md`, the repo `CLAUDE.md`, and
  the home-network `README.md`: lead with confirming which host you are on (the recurring
  mistake is `ssh`-ing into the box you are already on), and make a `bash -s` heredoc the
  default, since an inline-quoted remote command gets chewed by both the local shell and the
  remote tcsh.
- Document the symlink topology and the Edit/Write tool's refusal to write through a symlinked
  file (`readlink -f` to the real target), and stop asserting `~/common` is a symlink: it is on
  Haven/Avalir but a real Syncthing share on quin, which `check-environment` reports per host.
- Add shared-tree commit hygiene to the repo `CLAUDE.md` and the `x-commit` skill: stage only
  your own files by explicit path, and do not pre-compute a commit before being asked, since
  concurrent agents make any pre-measured scope stale.
- Close the GPU-frequency-cap verification (Haven's `gt_max_freq_mhz`/`gt_boost_freq_mhz` hold
  at 400 across `termstart`/boot), and record that `viv-mon`'s `gfreq=600` readings are i915
  RC6 readout artifacts, not a cap breach.
```

After:

```
improve agent guidance/tooling for the synced repo, and verify Haven's GPU cap

- `aidoc/check-environment` reports which machine you are on and whether the cwd and `~/common`
  are symlinks, because agents kept rediscovering those facts one wrong check at a time.
  `~/common` is a symlink on Haven/Avalir but a real Syncthing share on quin.
- The cross-host `ssh` guidance now leads with confirming which host you are on--the recurring
  mistake is `ssh`-ing into the box you are already on--and makes a `bash -s` heredoc the
  default, since an inline-quoted remote command gets chewed by both the local shell and the
  remote tcsh.
- Shared-tree commit hygiene: stage only your own files by explicit path, since concurrent
  agents make any pre-measured scope stale.
- `viv-mon`'s `gfreq=600` readings are i915 RC6 readout artifacts, not a breach of the 400MHz
  cap, which holds across `termstart` and boot.
```

## Nothing at all

Every sentence carries something the diff cannot: that the four variants were chosen empirically, that three others are deliberately absent and why, and the cost that justifies the invocation gate.  A pass over this message correctly reports nothing worth cutting.

Unchanged:

```
add x-plan-review skill for multi-agent implementation-plan review

The four prompt variants were chosen empirically via the CLASS-990 prompt experiment, which is
also why bare-evaluate, explain-concerns, and steel-man are deliberately absent (the first two
as redundant, steel-man for poor recall plus a fabricated finding).  Gated behind
`disable-model-invocation` and an explicit-ask convention since each run spawns 9 subagents and
is non-trivial in cost.
```

