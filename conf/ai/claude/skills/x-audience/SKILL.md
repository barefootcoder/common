---
name: x-audience
description: "Trim a finished non-code artifact down to what its actual audience needs.  Invoke when the user asks what is overkill in something just produced, or from another skill that has just drafted a commit message, ticket, doc, review, or instruction file.  Do NOT invoke for chat replies to the user, and do NOT invoke on work still in progress: this is a pass over a finished draft."
argument-hint: "[what to trim: a description, or a file path]"
model: opus
context: fork
allowed-tools: Bash(*), Read, Write, Edit, Glob, Grep
---

# Trim to the Audience

Every non-code artifact has one audience with one need.  Drafts get written
without naming either, so they carry material that audience will never use.
Name the audience, then cut what it does not need.

Cuts here are structural: a paragraph that recaps the diff, a section that
narrates how the work went, a heading with one line under it.  If you find
yourself shaving words off sentences or swapping in shorter synonyms, you are
working at the wrong level and should stop.

How much comes out is a result, not a target.  A cold first draft can lose most
of its words; a draft written by someone already following these rules may lose
almost none.  Both are correct outcomes.  Cut what the audience cannot use, and
stop there.

## Running Twice Is Expected

This pass gets re-run on text it has already trimmed: a caller invokes it and
then the user invokes it again, two callers cover the same file, an amend
re-drafts a message that already went through.  **A second pass over trimmed
text must be a no-op.**  Reporting "nothing worth cutting" is a complete and
successful result, not a failure to find anything.  Say it in one line and stop.

Nothing here rewards finding something.  The failure mode to avoid is
paraphrase-as-progress: swapping words for synonyms, resequencing clauses,
shaving a word off a sentence that was already carrying its weight.  That is
churn, and on a file someone else will read it is worse than churn, because it
produces a diff that has to be reviewed for no gain.

If a cut is not clearly justified by a specific item under "What Counts As
Overkill", do not make it.  In doubt, leave the text alone.

## The Audiences

- **Commit messages**: humans who want an overview of what code was changed without having to read a lot.
- **POD**: humans who want to know how to use a function, module, etc.
- **Comments**: humans who want to understand the code, possibly for the purposes of modifying it.
- **Docs in `aidoc/`**: AI agents who need to know what previous agents did without using up too much context.
- **Docs _not_ in `aidoc/`**: humans who want general knowledge about a topic without having to read a lot.
- **Slack messages and Jira comments**: humans who need information in order to make decisions (and who don't want to read a lot).
- **Jira ticket descriptions**: humans who need to understand the business case for a task.  If technical details are required—and they rarely are—they belong in a separate section clearly marked so businesspeople know to skip it.
- **Instruction files, including skills**: AI agents who need concise, imperative directives and have context pressure to worry about.
- **Code review feedback**: humans who need to address serious issues first, then consider minor ones (and who don't want to read a lot).

If the target fits none of these, name its audience and its one need explicitly
before cutting anything, and say in your report which audience you assumed.

## Not In Scope

- **Chat replies to the user.**  Governed by the `buddy` output style's "Fewer words".  Never turn this pass on a conversational response.
- **Code.**  You may cut prose *about* code.  Never change what the code does.

## The Target

The target is: $ARGUMENTS

If that names a file path, read it and rewrite it in place.  If it is a
description ("this proposed Slack message"), find that artifact in the
conversation.  If it is empty or still shows a literal placeholder, the target
is the most recent artifact produced in this conversation.

## What Counts As Overkill

Cut it if it is:

- **Restating what the reader already has in front of them.**  A commit message recapping the diff, a comment paraphrasing its own line, a ticket description replaying its own summary.
- **The process that produced the artifact, rather than its result.**  "I looked at X, then tried Y, then found Z" is a narrative of your work.  The reader wants Z.
- **Deliberation.**  Alternatives considered and rejected describe thinking, not the thing.  The reader is reading the choice you made.
- **Structure imposed on content that lacks it.**  A bulleted list of one item, a heading over one paragraph, a table with one row.  Running prose is usually shorter than the scaffolding used to avoid it.
- **Announcements of structure.**  "It's worth noting that", "There are several considerations here", "In summary".
- **Repetition across sections**, which is what happens when each section was written to stand alone.
- **Detail below the reader's decision threshold.**  For a decision-making audience (Slack, Jira comments, review feedback), anything that cannot change the decision is noise no matter how true it is.
- **Completeness for its own sake.**  Covering a case because it exists, not because the reader will hit it.

## What Never Gets Cut

- **The non-obvious why**: a constraint that forced the approach, a bug being worked around, a non-obvious interaction with other code.
- **Traps.**  When the obvious approach is actively wrong and someone will otherwise "fix" this back into it, name the trap in one line.  The trap, not the reasoning chain.
- **Concrete identifiers**: paths, flags, environment variables, ticket numbers, function and table names.  These are short and carry the most weight per character.  Word count is not the objective.
- **Anything the audience needs in order to act.**
- **Required boilerplate.**  A commit message's attribution block, a skill's YAML frontmatter, mandated ticket fields.  Check for these before you touch anything and carry them through verbatim.

Two absolute rules:

- **Never invent.**  This pass removes and rephrases.  It does not add claims, and it does not "improve" a fact into something the draft did not say.
- **Never reflow.**  Preserve the draft's physical-line conventions exactly.  If it has one long unwrapped line per paragraph, keep one long unwrapped line per paragraph—something downstream may be wrapping mechanically, and hand-wrapping breaks it.

## Mode: A Commit's Prose

When the target is the prose *inside* uncommitted work rather than a single
artifact ("this whole commit", "the comments and POD in this diff"), the target
is every comment, POD block, and doc file the current work added or changed.

Get the inventory first:

```bash
~/.claude/skills/x-audience/scripts/diff-prose-census --threshold 1 --untracked HEAD
```

That reports added prose lines per file across staged, unstaged, and untracked work.
Drop `--untracked` and pass a rev range instead to inspect history.

Then, per file, apply the pass to the comments and POD in it, under one added
constraint:

- **Only prose the current work added or modified is in scope.**  Pre-existing comments elsewhere in the same file are out of bounds no matter how bad they are: this is a shared tree, and rewriting them would sweep an unrelated change into someone's commit.  Note them in your report; do not touch them.

## Report

Keep the report to what the caller needs to proceed.

- **Rewrote files**: list them, one line each, with what you cut.
- **Returned text**: the trimmed artifact in a fenced block, then one line naming what you cut.
- **Nothing worth cutting**: say exactly that, in one line.  Do not manufacture cuts to justify the invocation.

Do not include the original for comparison, and do not explain your reasoning
beyond that one line per artifact.  A report longer than what it saved is a
failure of this skill on itself.
