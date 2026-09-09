---
name: x-trim-file
description: "Trim a whole file of historically untrimmed content: chunk it at its own natural boundaries, run `/x-audience` over each chunk in parallel, reassemble.  For files too large to hand the audience pass in one piece.  Invoke only when the user asks for it by name."
argument-hint: <path-to-file>
disable-model-invocation: true
allowed-tools: Bash(~/.claude/skills/x-trim-file/scripts/chunk-file *), Bash(git status*), Bash(git diff*), Bash(wc *), Read, Edit, Write, Agent, Skill, AskUserQuestion
---

# Trim A Whole File

## Before You Start

- **Never a step inside another skill.**  The design assumes a session with
  nothing else in it.
- **The file must be committed clean.**  Check `git status --porcelain <file>`.
  This rewrites in place in a shared synced tree, so without a clean starting
  point you cannot tell your cuts from someone else's work.  Dirty or untracked
  is a stop, not a warning.
- **Chunks live in the session scratchpad**, never beside the file.

## Step 1: Read The File, And Name The Audience Once

Read the whole file.  Then, before any chunking, settle two things for the file
as a whole:

1. Who reads it, and what they need from it.
2. The shortest thing that would deliver that.

Hand both to every fork.  Each fork sees only its chunk, so a fork left to guess
will guess differently from its neighbour, and the joined file reads as two
documents.

If the audience will not resolve, stop and ask the user.  Never invent one.

## Step 2: Choose Boundaries

Cut at the file's own seams, not at byte offsets:

- **A todo file**: each item.
- **An `aidoc/` doc or README**: each section that stands on its own.
- **A narrative summary**: each episode, phase, or dated entry.

Then:

- **A chunk is one or more whole units.**  Never split a unit across chunks.
- **Coalesce adjacent small units** up to roughly 120 lines a chunk.  That is a
  ceiling, not a target: three short items that belong together are a fine chunk.
- **A unit larger than the ceiling is its own chunk.**  Do not carve it to fit:
  half an item has no audience and no reader to judge against.
- **A boundary is the line its unit starts on**, and never a blank line: the
  script refuses those.
- **Aim under 12 chunks in a wave.**  More than that, run a second wave after the
  first returns.  Do not widen the chunks to shrink the count.

### Units That Get No Fork

Some units must not be trimmed at all, and the way to protect one is to split it
into its own chunk and then hand that chunk to nobody.  It rides through the run
and joins byte-identical.

The case that forces this: **a plan whose decision is still open.**  Rejected
alternatives, a risk table, a list of open questions.  A fork will cut into such
a section whatever target you state.

Ask the user whether the decision is settled whenever the file is a plan or a
proposal.  If it is not, hold those sections out.

## Step 3: Confirm With The User

Always, even when the structure looks obvious.  Show the plan as a table: chunk
number, the line it starts on, its first line, its line count, and whether it
gets a fork.  Say how many forks that is, which is not always the chunk count.
Then wait.

The user may hand back a different boundary list.  Use theirs as given.

## Step 4: Split

**A whole-file style fix the user asked for goes here, before the split.**  A
sweep of, say, space-padded em dashes to colons: do it in one edit on the whole
file, once the clean check has passed, so every fork inherits corrected text.
Left until after the join it collides with the forks, which invent their own
fixes when they trip the `block-spaced-emdash` hook mid-edit.

Blind replacement is not safe on a line that already carries a colon: `## Phase 0:
Prep work: improve coverage` is worse than what it replaced.  Read the headings
afterwards and reword any that now stutter.

```bash
~/.claude/skills/x-trim-file/scripts/chunk-file --split -o <scratch-dir> -b <line,line,...> <file>
```

Boundary lines are 1-based, as `Read` reports them, and exclude line 1.  The
script prints one chunk path per line and writes the manifest that `--join`
checks against.  `--noaction` first shows the plan without writing anything.

## Step 5: Fan Out, One Fork Per Chunk

Launch every in-scope chunk in a **single message** of parallel `Agent` calls:
`subagent_type: general-purpose`, no `model`, no `run_in_background`.  The chunks
held back under step 2 get no call at all.

The calls return immediately even so, and each fork reports later as a task
notification: you do not get to block on the wave.  Wait for all of them before
joining, and keep count as they land.  Joining early is not a partial result, it
is a join against chunks still being rewritten under you.

Give each agent exactly this, and nothing more:

```
Trim the file at <chunk-path>.

Its readers are <audience>, and what they need from the document this chunk
belongs to is <target>.

Invoke `/x-audience` with that path.  Re-invoke it on the same path until it
reports nothing worth cutting, to a maximum of five rounds.

The chunk's first line is a boundary marker: file scaffolding you were handed.
Never cut, reword, or reorder it.  If a round of the pass renames or deletes
that line, restore it verbatim before going on, and say so in your report.

The other chunk files beside yours belong to forks running right now, and they
are changing as you work.  Read them if you need to; never write one, and never
restore one that looks wrong to you, however plainly.  What you would be
reverting is its owner's finished work.  Write nothing but your own chunk.

Punctuation style in this file is already settled and is not yours to change.
Cut and rephrase; leave dashes, quotes and ellipses exactly as you found them.

Report: how many rounds you ran, and one line on what came out.
```

**Tell the fork nothing about how the file came to be.**  Not that the user
wrote it, not that it has been trimmed before, not that you already picked the
boundaries carefully.  A caller vouching for its text is the one thing reliably
able to talk that pass into a no-op.

## Step 6: Join

```bash
~/.claude/skills/x-trim-file/scripts/chunk-file --join <scratch-dir>
```

It refuses rather than guesses, and a refusal is a real problem in the run:
report it and stop, do not reassemble by hand.  A lost boundary line usually
means a round of the pass gutted its section and relabelled the heading to
match, so the chunk to look at is the one named.

On success it removes the chunks and the manifest, so do the reading you need
for step 7 from the joined file.

## Step 7: The Pass Only You Can Run

Re-read the joined file.  Look for exactly the things a chunk-local fork could
not see, and nothing else:

- **The same point made in two chunks.**
- **A reference to something another chunk deleted**: "as described above", a
  pointer to a section that is now a heading and two lines.
- **A heading that now restates the whole of what is under it.**
- **A unit reduced to nothing but its heading.**  Drop the heading too.
- **Scaffolding that survived in one chunk because that fork found nothing to
  cut.**  When parallel sections all carry the same labels (`**What it does**:`,
  `**Goal**:`) and every other fork stripped them, strip such a label here only
  where what follows it is empty of content or already said elsewhere in that
  chunk.  Where the line says something its heading does not, leave it and report
  the inconsistency instead.  Either way, touch nothing else in the chunk.

Do not otherwise re-trim inside a chunk.  Those converged; a second opinion here
is just churn on a file the user is about to review.

## Step 8: Report

- Total lines before and after, and per chunk, one line on what came out.
- Which chunks got no fork, and that the join reported them unchanged.
- Name the audience and target you derived, so the user can check the premise
  every cut was made under.
- Anything the join or a fork refused.

The user reviews this as a diff against the committed file.  Keep the report to
what the diff does not already show.
