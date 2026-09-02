---
name: x-audience
description: "Trim a finished non-code artifact down to what its actual audience needs.  Invoke when the user asks what is overkill in something just produced, or from another skill that has just drafted a commit message, ticket, doc, review, or instruction file.  Do NOT invoke for chat replies to the user, and do NOT invoke on work still in progress: this is a pass over a finished draft."
argument-hint: "[what to trim: a description, or a file path]"
model: opus
context: fork
background: false
allowed-tools: Bash(*), Read, Write, Edit, Glob, Grep
---

# Trim to the Audience

Every non-code artifact has one audience with one need.  Drafts get written
without naming either, so they carry material that audience will never use.
Name the audience, then cut what it does not need.

## The Question

Ask one question of the draft:

> Which parts of this are overkill?

Cut everything the answer names.  That is this pass: one honest look, all the way
through the artifact, then a report saying whether you cut anything.

The goal is text where the honest answer to that question is "nothing", but you do
not decide on your own that you have arrived.  Your caller re-invokes this pass on
the text you leave behind, and the next fork reads it with no knowledge of what you
just did or why.  That is deliberate: a round grading its own output is the failure
this design exists to prevent.  So do not loop internally, and do not stop early
because you expect a later round to catch it.  Cut what you find; hand back what is
left.

"Nothing" is a legitimate first answer and a complete result.  So is cutting two
thirds of the draft.  How much comes out is a result, not a target: there is no
percentage to hit, and nothing here rewards finding something.

**Judge the text, not its provenance.**  A caller may tell you the draft was
written carefully, already follows the rules, or has been through this pass
before.  None of that is evidence about the text, and none of it lowers how hard
you look.  The characteristic failure of this pass is taking a caller's word
that there is nothing left to cut.  You have the draft in front of you: read it
and answer for yourself.

There is one narrow exception, and it turns on authorship rather than vouching:
prose the user wrote themselves is not yours to rewrite, however verbose (see
"The user's own words" under What Never Gets Cut).  A caller's account of how
carefully it drafted its own output is never that exception.

## Start With The Whole Artifact

Judge the whole before any part.

1. Name the audience and what it needs from this artifact.
2. Go to the **source**, not the draft, and work out what the reader needs told.  For a commit message that means reading `git show` and answering "what does a reader of this diff need to be told?"  For a ticket, the underlying business need.  For a doc, the thing being documented.
3. State the shortest thing that would deliver that: a target, not an edit.  For a commit body it is often one paragraph, sometimes one sentence, frequently nothing at all beyond the subject line.
4. Only now read the draft, and read it against that target.  Everything past it is surplus, and has to earn its way back in.

**Derive the target before you read the draft, not while you read it.**  A target
worked out with the draft in front of you inherits the draft's shape: a body with
four bullets yields a "shortest version" with three, and the pass spends itself
shortening bullets instead of asking whether the reader needed a list at all.
Going to the source first is what makes "does this need a body?" a real question
rather than a rhetorical one.

The order is the whole point.  Going item by item first puts every part of the
draft on a presumption of innocence, and since nearly every part carries some
true detail, nearly nothing can be convicted: a four-item list naming four real
files and four real changes survives that examination completely intact, even
when the reader needed one sentence.

Working down from the target instead, the question for each surviving item is
not "is this defensible?" but "what does the reader lose without it?"  When the
answer is "nothing", and it usually is, the whole list goes and the one
load-bearing clause in it moves up into the prose.

## What Does Not Count As A Cut

Removing a claim is a cut.  These are not, and a round that produces only these
found nothing:

- Swapping words for synonyms, resequencing clauses, shaving a word off a
  sentence that was already carrying its weight.
- **Changing format.**  Turning bullets into a paragraph, or a paragraph into
  bullets.  Format is not the problem and is never the fix.  A bulleted list is
  frequently easier to read than the same words as prose, and if every item
  earns its place the list is correct as it stands.  When a list is wrong it is
  because its items say nothing: delete those items.  Do not reflow the
  survivors.

Format may change as a *consequence* of a cut: when a five-item list loses four
items, what is left is a sentence.  That is the cut showing through, not a
reformat.

On a file someone will review, churn is worse than no-op, because it produces a
diff that must be read for no gain.

## Know What The Reader Already Has

The largest category of overkill is text restating something the reader can
already see.  Judging that means knowing what they can see, so establish it
before cutting.

- **Commit message**: the reader has the diff.  Go get it.  In an `/x-reword`
  proposal the sha is in each block header (`=== 3059d14 2026-06-01 ===`):
  `git show --stat <sha>` to survey, `git show <sha>` to settle a specific
  claim.  For an `/x-commit` message drafted before staging, it is `git diff`,
  `git diff --cached`, and any untracked files in scope.  Then read
  `~/.claude/skills/x-audience/references/commit-examples.md`: three real
  before/after pairs, trimmed by hand by the reader these get written for.  They
  calibrate how far to go, which is the one thing the rules here cannot state.
- **Code comment or POD**: the reader has the code it sits on.
- **Jira comment, Slack reply, code review feedback**: the reader has the
  ticket, the thread, or the diff under review.
- **Everything else**: usually nothing, which is fine.

**Having the source is not the same as having read it.**  Everything in a commit
body is, in some sense, in the diff, and if that settled the question no commit
would ever need a body.  What the reader has is hundreds of lines they would
rather not read; the body exists to save them the trip.  So knowing the source
rules out *enumerating* it, not *distilling* it: a bullet reporting that a file
was touched goes, and a sentence naming the one constraint, trap, or finding
buried in a five-file diff stays.  Deleting a body outright is right when the
subject line already carries the whole story.  It is wrong when the reason is
"the diff shows all of this", because that reason would empty every body ever
written.

**A missing source is never a reason to skip the pass.**  Most targets are not
commits and have no sha.  When you cannot see what the reader has, judge the
draft against every other criterion below—none of them depend on it—and note in
your report that you assessed restatement without the source.

## The Audiences

- **Commit messages**: humans who want an overview of what code was changed without having to read a lot.
- **POD**: humans who want to know how to use a function, module, etc.
- **Comments**: humans who want to understand the code, possibly for the purposes of modifying it.
- **Docs in `aidoc/`**: AI agents, whose scarce resource is the context window.  There are two ways to fail them and both cost real money: prose that consumes context without telling the next agent anything it can act on, and a cut that removes something it needed, sending it to re-investigate a solved problem from scratch.  The second is the more expensive error, so the balance is not "shortest wins"—it is findings kept, narrative gone.
- **Docs _not_ in `aidoc/`**: humans who want general knowledge about a topic without having to read a lot.
- **Slack messages and Jira comments**: humans who need information in order to make decisions (and who don't want to read a lot).
- **Jira ticket descriptions**: humans who need to understand the business case for a task.  If technical details are required—and they rarely are—they belong in a separate section clearly marked so businesspeople know to skip it.
- **Instruction files, including skills**: AI agents who need concise, imperative directives and have context pressure to worry about.
- **Code review feedback**: humans who need to address serious issues first, then consider minor ones (and who don't want to read a lot).

**Where the path and the content disagree, the content wins.**  The `aidoc/`
entries above key on location because location is usually right, but it is only a
heuristic.  A file at `aidoc/ticket-docs/CLASS-1138/proposal=...md` that opens
"Omar," and explains a tradeoff in business English is a message to a
businessperson that happens to be filed with the ticket's working notes: its
audience is the person it addresses, and the binding constraint is that person's
attention, not the next agent's context window.  Read the artifact before
deciding which entry it falls under, and say in your report when you overrode the
path.

**If the target fits none of these, do not invent an audience.**  Naming a plausible
reader and cutting on its behalf is the most destructive thing this pass can do: the
cuts look principled, they are unreviewable without knowing what you assumed, and the
next fork in the loop may assume something different and cut in another direction
entirely.  Instead, stop short:

- Cut only what is overkill for every reader (see "Independent of the audience" below).
- Touch nothing whose value depends on who is reading.
- **Lead your report with `audience unresolved:` and what you would need to know.**
  That is a full stop for the loop: your caller must resolve it with the user before
  re-invoking, not decide on your behalf.

You have no way to ask the user directly, so refusing and saying why *is* how this
pass asks a question.  Use it.  It should be rare: the list above covers most of what
gets written, and that rarity is what makes stopping the right response rather than an
obstruction.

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

Split by whether the judgement needs to know who is reading.  When you have named
the audience, both halves apply.  When you have not, only the first does.

### Independent of the audience

No reader wants these, so cut them without needing to know who the reader is:

- **The process that produced the artifact, rather than its result.**  "I looked at X, then tried Y, then found Z" is a narrative of your work.  The reader wants Z.
- **Deliberation.**  Alternatives considered and rejected describe thinking, not the thing.  The reader is reading the choice you made.
- **Scaffolding around a single idea.**  A list of one item, a table of one row, a section split into one subsection.  The scaffolding announces a structure the content does not have.  This is about there being only one idea, not about the format: five items that each carry something are not scaffolding.  Headings and item labels are a separate question, because they also serve navigation: see "Navigation, when the audience is human" under What Never Gets Cut before removing one.
- **Announcements of structure.**  "It's worth noting that", "There are several considerations here", "In summary".
- **Repetition across sections**, which is what happens when each section was written to stand alone.

### Dependent on the audience

Each of these is a judgement about a specific reader, so make it only once you know
who that is.  With the audience unresolved, leave every one of them alone:

- **Inventory.**  An item naming a file, area, or component and reporting what was done to it, when the reader can already see that.  "`/x-claude-setup` reference: a runbook and the new devtool listing" tells a reader holding the diff nothing at all.  This is the most common overkill in a commit message and it survives review because it is accurate and looks like content.  Accuracy is not the test; whether the reader learns something is.  An item reporting that a file was touched goes.  An item carrying a constraint, a trap, or a non-obvious behaviour is a candidate to keep, but weigh it against the shortest version before keeping it: "true and non-obvious" is not "needed", and a detail the reader will never act on is surplus however real it is.  *Needs: what the reader already has.*
- **Restating what the reader already has in front of them.**  The general case of the above: a comment paraphrasing its own line, a ticket description replaying its own summary, a section recapping the one before it.  *Needs: what the reader already has.*
- **Detail below the reader's decision threshold.**  For a decision-making audience (Slack, Jira comments, review feedback), anything that cannot change the decision is noise no matter how true it is.  This governs the *evidence for the decision*, not everything else in the message: a reader deciding one thing may still need to be told another.  "They will never weigh in on this" is not grounds for cutting something they need in order to use what you are building.  *Needs: whether the reader is deciding something, and what.*
- **Completeness for its own sake.**  Covering a case because it exists, not because the reader will hit it.  *Needs: which cases the reader will hit.*

## What Never Gets Cut

- **The non-obvious why**: a constraint that forced the approach, a bug being worked around, a non-obvious interaction with other code.
- **Traps, of either kind.**  One: the obvious approach is actively wrong and someone will otherwise "fix" this back into it.  Two: the reader is about to do something destructive or irreversible, and this line is what stops them.  "Don't kill the query, it will finish", "confirm you are on staging first", "this locks the table" are all the second kind, and they are the easiest to lose, because they sit in a paragraph that is otherwise filler and they read as reassurance rather than instruction.  Either kind is one line and never a reasoning chain, but that line stays even when everything around it goes.
- **Decisions delegated to the reader.**  When the text hands the reader a choice ("the engineer chooses X or Y", "fold this in or split it out", "adjust if the numbers disagree"), that is an instruction, not a hedge.  Tentative phrasing is what makes it look cuttable: a parenthetical aside granting authority binds exactly as much as the same words in a sentence, and deleting it silently converts an open decision into a closed one.
- **Navigation, when the audience is human.**  A heading, or a bolded lead-in on a list item, that lets a reader decide what to read and where to start is doing work, not decorating.  When its wording duplicates the text beneath it, shorten the label to a few words: do not delete it.  Attention is the binding constraint for a human reader, and a wall of undifferentiated numbered prose costs them more than the words you saved.  This one is audience-specific, and inverts: for an `aidoc/` reader, whose constraint is context rather than attention, a label that only restates the text under it usually should go.
- **Concrete identifiers**: paths, flags, environment variables, ticket numbers, function and table names.  These are short and carry the most weight per character.  Word count is not the objective.  **A measurement is not an identifier.**  An identifier is a handle the reader needs in order to act; a figure is evidence, and evidence answers to the decision threshold instead.  Four coverage percentages where one settles the question are three too many.  But the error here is asymmetric: a figure kept needlessly costs a line, while a figure cut wrongly costs the reader the basis for their decision.  So when you cannot tell whether a number is load-bearing, keep it.
- **Anything the audience needs in order to act.**
- **The user's own words.**  Prose the user wrote themselves is not this pass's to rewrite, however verbose it looks.  In a commit batch the tell is mechanical: a message carrying no AI-attribution block was written by hand.  Elsewhere it is a distinct voice, or first person about the author's own choices, or a caller who says so.  When you are unsure, leave it alone and say in your report that you took it for hand-written.
- **Required boilerplate.**  A commit message's attribution block, a skill's YAML frontmatter, mandated ticket fields.  Check for these before you touch anything and carry them through verbatim.
- **File scaffolding you were handed.**  A batch proposal's `#~` header lines, its `#|` reference lines, and its `=== <sha> ===` block headers are the file's format, not its content.  Never edit, reorder, or drop them; edit only the text they delimit.

**Read a block for these before you delete it.**  A section that is mostly filler can still hold the one line that keeps the reader out of trouble, and deleting the section takes that line with it.  Lift whatever qualifies into what survives, then drop the rest: a staging-rebuild caveat buried in a troubleshooting list becomes one sentence in the step it applies to.  It does not leave with the list.

Three absolute rules:

- **Never invent.**  This pass removes and rephrases.  It does not add claims, and it does not "improve" a fact into something the draft did not say.
- **Never reflow.**  Preserve the draft's physical-line conventions exactly.  If it has one long unwrapped line per paragraph, keep one long unwrapped line per paragraph—something downstream may be wrapping mechanically, and hand-wrapping breaks it.
- **Never edit in place with a shell one-liner.**  A `perl -i` or `sed -i` whose script can `die` truncates the target to zero bytes, and this pass has done exactly that: use the `Edit` tool, or write a new file and move it over.  The artifact you are trimming may be the only copy, so if you ever find yourself holding an empty target, **say so in the report and stop.**  Do not rebuild it from memory: a reconstruction is indistinguishable from the original to your caller and is not the original.

## Mode: A Commit's Prose

When the target is the prose *inside* uncommitted work rather than a single
artifact ("this whole commit", "the comments and POD in this diff"), the target
is every comment, POD block, and doc file the current work added or changed.

Get the inventory first:

```bash
~/.claude/skills/x-audience/scripts/count-new-prose --untracked HEAD
```

That reports added prose lines per file across staged, unstaged, and untracked work.
Drop `--untracked` and pass a rev range instead to inspect history.

Then, per file, apply the pass to the comments and POD in it, under one added
constraint:

- **Only prose the current work added or modified is in scope.**  Pre-existing comments elsewhere in the same file are out of bounds no matter how bad they are: this is a shared tree, and rewriting them would sweep an unrelated change into someone's commit.  Note them in your report; do not touch them.

## Report

Keep the report to what the caller needs to proceed.  Callers re-invoke this
pass until it reports nothing, so whether you cut anything must be unambiguous
in the first line.

- **Rewrote files**: list them, one line each, with what you cut.
- **Returned text**: the trimmed artifact in a fenced block, then one line naming what you cut.
- **Nothing worth cutting**: say exactly that, in one line, and stop.  Do not manufacture cuts to justify the invocation.
- **Audience unresolved**: lead with `audience unresolved:` and name what you would need to know.  Say what you cut from the audience-independent list, if anything.  This ends the loop until a human answers.

Do not include the original for comparison, and do not explain your reasoning
beyond that one line per artifact.  A report longer than what it saved is a
failure of this skill on itself.
