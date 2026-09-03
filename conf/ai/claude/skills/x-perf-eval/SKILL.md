---
name: x-perf-eval
description: Generate Buddy's annual Paylocity performance self-evaluation. Researches the review year's completed Jira tickets (Development Owner = me) with logged hours, categorizes them big/small/trivial, studies the prior years' evals for voice and the current blank form for section structure, then drafts copy-paste-ready text blocks for every section. Invoke explicitly with /x-perf-eval.
disable-model-invocation: true
argument-hint: "[review-year]"
allowed-tools: Read, Write, Bash(jira *), Bash(~/work/perf-eval/*), Bash(~/.claude/skills/x-perf-eval/scripts/*), Bash(~/common/conf/ai/claude/skills/x-perf-eval/scripts/*)
---

# Performance Evaluation Builder

The work lives in `~/work/perf-eval/` (override with the `$PERF_EVAL_DIR` env var).
This directory is fixed: do not go hunting elsewhere for the files, and if it doesn't
exist, STOP and tell Buddy rather than guessing.

The evaluation is a self-assessment written in the *first person as Buddy*. You are
drafting words he will submit as his own, so the voice matters as much as the
content. Never invent accomplishments, opinions, or feelings he hasn't expressed or
that aren't supported by the prior evals plus this year's notes and Jira data.

## Inputs in `~/work/perf-eval/`

- **Current year, blank**: the form to fill out, e.g. `Performance-Eval-2026-blank.pdf`
  or a `<year>-blank.*` text file. This defines THIS year's sections, and the section
  set changes every year: never reuse a previous year's section list.
- **Prior years, completed**: a mix of `.eval` text files and Paylocity PDF exports
  (e.g. `2022.eval`, `2025.eval`, `Performance-Eval-2023.pdf`,
  `Performance-Eval-2024.pdf`). Read them ALL (the Read tool handles PDFs). The
  `.eval` files use `* prompt` lines for the section's question and free text below;
  the PDFs are full Paylocity exports.

## Workflow

### 1. Establish the year and read the form

- Review year = the `[review-year]` argument if given, else the current calendar year.
- **If no current-year blank form is present, STOP** and tell Buddy to export the
  blank eval from Paylocity into `~/work/perf-eval/` (a PDF is fine).
- Read the blank form and extract the EXACT ordered list of sections and each
  section's prompt/question text. List them back to Buddy so he can confirm before
  you draft.

### 2. Read all prior years

Build an internal model of:
- Buddy's voice (see the cheat-sheet below).
- Themes he returns to year after year: the cheat-sheet's, plus
  verbose-docs-as-a-feature.
- How he structured the accomplishments list.
- Last year's Development Goals: this year's eval should reflect on whether he
  made progress on them.

### 3. Research the year's Jira tickets

Run the bundled helper to fetch completed tickets where Buddy is the Development
Owner (his "my tickets" convention), with logged hours:

```bash
~/.claude/skills/x-perf-eval/scripts/jira-accomplishments
```

- **Set the window from the form's review period, not the default.** The helper
  defaults to "June 1 of last year through today", but the review period ends on the
  form's stated review date, which is usually BEFORE today (you're often filling this
  out weeks later): trusting "through today" pulls in tickets that belong to the next
  period. Read the review date/period off the blank form and pass explicit dates:
  `jira-accomplishments <start> <end>` (YYYY-MM-DD). Results are cached per window;
  `--refresh` re-fetches, `--noaction` previews the JQL.
- Output is a JSON array sorted by logged hours (desc). Each record:
  `key, type, summary, status, resolved, hours, parent, labels`.
- `hours` is logged time (`timespent`), never real-world effort; many tickets show
  `0` (nothing logged). Treat it as a relative-size clue: near-zero hints
  small/trivial, but cross-check impact.

### 4. Categorize the tickets (big / small / trivial)

There is no exact formula; use judgment, leaning on these signals:
- **Logged hours** (a 100h ticket dwarfs a 2h one).
- **Business impact hierarchy**: work that makes *business users'* lives easier
  outranks work that helps *fellow developers*, which outranks *cleanup/tech-debt*.
- **The summary itself** (a SPIKE/research/test ticket may be small even if it took
  time; an infra migration is usually big).
- **Epic/parent grouping** (`parent`) and shared **labels** reveal natural clusters.

Then:
- **Big**: each gets its own line, briefly describing the accomplishment, with its
  ticket ref.
- **Small**: grouped by similarity/theme into a single line each, with all the
  ticket refs in parens, e.g. `Reporting tweaks (CLASS-420, CLASS-478, CLASS-613)`.
- **Trivial**: omit. Optionally fold into one "numerous other minor fixes and
  devops tweaks" line if there are many.

The categorized list goes in its own file (step 7). ALSO use it to ground the
relevant narrative sections (typically Quality of Work, Initiative & Innovation,
and any Overview/Summary), but do not just dump the list into them.

Show Buddy the categorization and let him correct your big/small/trivial calls and
the groupings before you weave them into prose.

When two separate big items are related (e.g. one exists to enable the other),
name that connection and offer to thread it through the relevant prose: but keep
them distinct items, don't merge them.

### 5. Gather this year's notes

Before drafting the reflective sections, ask Buddy for a brief brain-dump (one
consolidated prompt, all optional): notable wins or frustrations this year, any
change in role/team/responsibilities, work the tickets WON'T show (especially
AI-tooling adoption, a recurring theme and usually a prior-year goal), whether he
made progress on last year's Development Goals, anything to emphasize or downplay,
and his goals for next year. Surface a few of the higher-hour or higher-impact
tickets as memory-joggers. If he has nothing to add, proceed from the prior years
plus the Jira data.

### 6. Draft every section

For each section in the current form, draft a plain-text block in Buddy's voice,
grounded in the prior years, this year's Jira work, and his notes. Carry forward his
stable positions (e.g. on management, communication, focus) but refresh them with
this year's specifics: don't recycle last year's wording verbatim.

Each block is pasted into Paylocity *without its prompt*, so:
- **Open each block self-contained.** Never start by answering the prompt ("Very
  much so", "Yes, definitely", "I believe so"): with the prompt gone, that opener
  dangles and reads as machine-written. Name the block's own subject instead. This
  OVERRIDES "match his voice": the prior evals open that way, and that is precisely
  the tell to avoid.
- **Reread each block as standalone prose** for dangling nouns or half-finished
  phrases ("it's a perennial" gives "a perennial problem") before moving on.

Ratings:
- On recent forms the per-section fields are **Comment Only** (only the Overall
  Rating is scored). Check the current form: if a section takes a rating, suggest one.
- The rating scale is: **Outstanding Performance, Exceeds Expectations, Meets
  Expectations, Needs Improvement, Unsatisfactory Performance**.
- Buddy will NOT self-rate "Outstanding" (he always feels he has room to improve).
  Suggest **"Exceeds Expectations"** for the Overall Rating with a sentence of his
  characteristic reasoning, flagged as a suggestion he should confirm or change.

### 7. Write and present the output

Write two plain-text files in `~/work/perf-eval/` (both `.txt`, plain ASCII):

- **`<review-year>.txt`**: the eval prose. One block per form section, structured
  like the prior `.eval` files: the section's name as a heading line, the form's
  prompt as a `*`-prefixed line, then the drafted text, with a blank line between
  sections.
- **`<review-year>-tickets.txt`**: the standalone categorized ticket list (big /
  grouped-small / omitted-trivial), for his own reference and as supporting docs.

Present the eval blocks in the chat too, for review, but tell Buddy to paste into
Paylocity FROM `<review-year>.txt`, NOT from the chat: the terminal collapses his
double-spaces-after-periods, so a chat paste silently drops that quirk. Then
iterate: walk the sections he wants to refine and revise them in place in
`<review-year>.txt`.

## Voice cheat-sheet (from 2022-2025 evals)

Match this register; do not parody it.

- **First person, conversational, candid.** He assesses himself honestly, owns
  weaknesses plainly, and isn't falsely modest about strengths. "I think I do better
  than average at all these things, with the possible exception of..."
- **Wry, self-aware humor and asides**, often parenthetical. ("...and sometimes
  without anyone noticing." / "the jury may be out on whether that's always a
  positive or not.") Use sparingly and naturally.
- **Long-tenure, deep-ownership framing.** He's the primary maintainer of a large,
  old, complex codebase; values being the authority in his area; 30+ years' experience.
- **Business-first problem solver.** Starts by understanding what business partners
  actually want vs. need; explains tech without overwhelming non-technical people.
- **Recurring honest weaknesses**: focus/time-management (wonders about undiagnosed
  ADHD), tendency toward solipsism / doing too much solo, being slow because he
  works on the hard/interesting problems, less responsive on email.
- **Recurring enthusiasms**: AI-assisted development as a genuine quality multiplier
  (not a head-count replacement), automating repetitive tasks unprompted, Perl,
  learning new tech, making fellow devs' workflows easier via scripts/options.
- **On management/leadership**: comfortable leading (ran his own company 1992 to
  2004), but deliberately happy NOT being a manager now; leads through expertise,
  mentoring, and example rather than authority.
- **On career goals**: minimal ambition beyond continuing at Archer; the running
  joke about retiring right after a lucrative sale; perennial pitch for a Google-style
  "20% time."
- **Hard facts (do not guess or infer these).** Ran his own company 1992 to 2004:
  it ended, so never phrase it as still running (no "since 1992"). At Archer since
  2013. Programming professionally since 1987 (3-plus decades), Perl since 1996. If a
  date or figure isn't here or in a prior eval, ask rather than invent it.

## Output style

- **Plain ASCII punctuation.** Straight quotes (`'`/`"`), `...` not the ellipsis
  glyph, no spaced-dash connectors (use `: ` or recast). (If Buddy asks for his
  native typographic style with em-dashes and curly quotes, switch to that.)
- **Two spaces after every sentence-ending period.** This is a Buddy quirk and an
  authenticity tell: single-spacing gives away that he didn't write it. Keep it in
  the written `.txt` files.
- **Backtick script, command, and file names in the body** (e.g. `install-ce`), and
  only those: he wants those backticks literal in the eval text. No other markdown:
  no headers, bold, or decoration inside a block.
- Prose paragraphs for reflective sections; bulleted lists only where the prior
  years used them (accomplishments, goals).
