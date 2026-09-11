---
name: x-reword
description: Revise the messages of already-made, unpushed commits.  Invoke when the user wants to fix, trim, or reword commit messages before a push (typically ahead of `vp1`/`vc push-some`), or says something like "clean up those commit messages" or "these are too verbose".  Handles the OLDEST unpushed commits, since those are the ones that get pushed first.  Rewords only the commits an agent wrote: messages the user typed himself are left alone.  Do NOT invoke to write a message for a commit that has not been made yet: that is `/x-commit`.
allowed-tools: Bash(bin/git-reword-batch *), Bash(~/.claude/skills/x-reword/scripts/chunk-proposal *), Bash(git log*), Bash(git show*), Bash(git status*), Bash(git-helper-local-commits*), Read, Edit, Write, Skill, Agent, AskUserQuestion
---

# Reword Unpushed Commits

You are revising the commit messages of commits that already exist but have not been pushed.
The tree is never touched: only commit objects are rewritten.
Nor are the user's own messages: only what an agent wrote is in scope.

**The mechanical work belongs to `bin/git-reword-batch`.  Never run `git rebase` yourself.**
These repos are shared between machines by Syncthing, so a rebase in the live repo moves the
branch once per commit and syncs every intermediate state to the peers.  The script computes
the whole rewrite in a clone outside the synced tree and lands it as a single compare-and-swap
ref flip.

## Step 1: Establish the range

Ask the user how many commits, unless they already said.  The unit is **oldest-first**, because
that is the order `vc push-some` sends them: `vp1 44` pushes the oldest 44.  So "the ones I'm
about to push" means the oldest N, never the most recent N.

```bash
bin/git-reword-batch -r <repo> -p -c <n|all> -o <file>
```

`-c all` takes every unpushed commit.  The script prints the proposal path and reports the
denominator (`proposal for 40 of the oldest 44 unpushed commits in common (4 hand-written,
skipped); 106 unpushed in all`) so the scope is visible before anyone starts editing.

The proposal holds only the commits an agent wrote: `/x-commit` signs every message it produces
with an attribution block, and one without it was typed by the user.  The script drops those and
names them in the header.  `-H` includes them anyway, and is for the user to ask for by name.

`-c` counts commits **in range**, not blocks to edit: `-c 44` is still the oldest 44 unpushed,
and however many of those an agent wrote is what you get.

## Step 2: Read the proposal and draft improvements

Read the file.  Each block is one commit: `#|` lines are the original for reference and are
ignored on read; everything else in the block is the new message and is what you edit.

Draft better messages where they are warranted.  The user's stock complaint about their own
messages is verbosity, so bias toward cutting.  Apply `/x-commit`'s message rules: imperative
mood, uncapitalised subject, no trailing period, a body only for the non-obvious *why*, ASCII
with em-dashes closed up, and the AI-attribution block left exactly as it is.

Leave a block completely alone when its message is already fine.  The script compares old to new
and only rewrites what actually changed, so an untouched block costs nothing.

**Then run `/x-audience` over the drafts, in chunks, until it reports nothing worth cutting**,
before showing the user anything: cutting before review is far cheaper than cutting after.

Chunk first, one commit per invocation.  The pass judges each message against what its reader
already has, and that judgement gets shallower the more messages share one invocation.  Measured
against the same 44-commit batch: all at once removed a quarter of the body prose and never
reported itself finished, eight at a time removed about 45%, one at a time removed half and
converged on its own.  A typical batch is three to five commits, so this is usually three to
five invocations.

```bash
~/.claude/skills/x-reword/scripts/chunk-proposal --split <file>
```

That writes `<file>.chunkNN`, one commit block each, and prints their paths.  Loop the pass on a
chunk until it reports nothing worth cutting for that chunk, to a maximum of five rounds, then
move to the next.  Then:

```bash
~/.claude/skills/x-reword/scripts/chunk-proposal --join <file>
```

`--join` refuses unless the block count still matches, so a dropped block cannot land silently,
and a round trip with no chunk edited reproduces the file byte for byte.

On a batch big enough that serial chunks would drag (a month's worth, forty-odd commits), run
them concurrently: spawn one general-purpose agent per chunk, each driving its own loop.  Do NOT
raise `-n` to make chunks bigger instead.  Chunk size is the thing that degrades the result;
agent count is not.

Pass each chunk's path explicitly: the fork has no conversation to search, so a vague target
finds nothing.  Each invocation is a fresh fork reading its chunk as it now stands, and it works
out for itself what the reader of each message already has, since the sha sits in every block
header and `git show` is a command it can run.

**Tell the fork nothing about how you drafted.**  Not that you applied `/x-commit`'s rules, not
that you already biased toward cutting, not that the drafts are tight.  A caller vouching for its
own text is the one thing reliably able to talk this pass into a no-op, and a no-op on a first
draft is how a batch of 44 messages reaches the user untrimmed.

## Step 3: Show the user, and let them edit

Summarise what you changed and why, grouped by kind of change (too verbose, wrong mood, subject
does not match the diff, and so on) rather than commit by commit.  Give them the file path so
they can edit it directly in vim.  They may rewrite anything you drafted.

Do not proceed until they say to.

## Step 4: Apply

```bash
bin/git-reword-batch -r <repo> -a <file>
```

The script refuses rather than guesses.  Expect it to stop if:

- a commit in the proposal is no longer unpushed (someone pushed while you worked): re-propose
- the branch moved since the proposal was generated: the compare-and-swap declines the flip
- a configured writer is unreachable

**An unreachable peer is a stop, not a warning.**  A machine that Syncthing cannot reach also
cannot be checked for concurrent work, and an unreachable peer here usually means something worth
fixing on its own merits.  Report it to the user rather than working around it.  Only if they
explicitly say that peer cannot interfere, re-run adding `-q <device>`.

## Step 5: Confirm

Show the resulting `git log` for the range.  Confirm the commit *count* is unchanged: that is the
signature of the one genuinely destructive failure mode, where commits outside the edited range
get dropped.

## If something went wrong

`bin/git-reword-batch -r <repo> -R` rolls the branch back to the pre-rewrite head recorded in the
journal.  It works as long as the old objects are still present, which is why `gc.auto` is 0.

`bin/git-reword-batch -r <repo> -s` reports journal state and whether Syncthing has left conflict
files on the refs.

### Recovering from a peer collision

If a peer committed while a rewrite was landing, you get a divergence: a `.sync-conflict` file on
the ref, with one side holding the rewritten history and the other the peer's new commit.
**Nothing is lost.**  Objects from both sides survive, and the journal at
`~/local/git-rewrite/<repo>.jsonl` records `old_head` and `new_head` for every rewrite this
machine performed.  The procedure:

1. Read the journal: this machine rewrote `old_head` into `new_head`.
2. Any commit reachable from the conflicting ref but from neither `old_head` nor `new_head` is
   the peer's genuine work.
3. Rebase those commits onto `new_head`.
4. Flip with a three-argument `git update-ref` so the move is still a compare-and-swap.
5. `syncthing-rescan --path "$(git rev-parse --absolute-git-dir)"`.

There is deliberately no script for this yet.  Write one if you are the agent that meets the
first real collision and its actual shape justifies it, and record what you learned here.

## Adding a repo to the scheme

`conf/git-peers.conf` maps a repo's `origin` URL to the machines that might write to it and the
Syncthing folders carrying it.  A repo with no section is refused outright.  A repo flagged
`shared = yes` (CE, which other developers push to) is refused for rewriting, because commits can
arrive there from a direction Syncthing cannot see.
