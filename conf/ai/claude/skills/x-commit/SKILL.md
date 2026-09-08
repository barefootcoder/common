---
description: "Git commit with proper message formatting.  Invoke ONLY when the user has explicitly asked you to commit—NOT proactively because work feels complete, because you are wrapping up a task, or because committing would be the natural next step.  When work feels done, summarize what you did and ASK whether to commit; wait for an explicit go-ahead.  The user values that pause: it is where they say 'oh, but also include X', 'fold this into the last commit instead', or 'one more thing first'.  Once the user HAS asked for a commit, this skill is mandatory: never run `git commit` without loading it first."
---

# Git Commit Skill

Create or amend git commits with proper message formatting.

**This skill is mandatory for all git commits.** Do not run `git commit` directly—always invoke this skill first so that commit message formatting, attribution, and constraints are applied correctly.

## Scope Determination

Invoked as: `/x-commit {{ARGS}}`—or auto-invoked when a commit is needed.

- **No args / auto-invoked**: Commit files modified during this conversation
- **With args**: Specific files, or instructions like "amend", or both

**Stage only YOUR work--this is a shared tree.**  Several of these repos are
Syncthing shares worked by multiple agents and machines at once, and even on a
single machine the working copy routinely carries unrelated in-flight edits.  So:

- Stage the specific files THIS conversation changed, **by explicit path**.
  Never `git add -A`, `git add .`, `git add -u`, or `git commit -a`--those
  sweep up whatever else is dirty, including another agent's uncommitted work.
- First run `git status --porcelain` and reconcile it against what you actually
  touched this session.  Dirty files you did not change are NOT yours to commit:
  leave them unstaged.
- If you cannot tell whether a dirty file is yours, ask rather than commit it.

## Repo Consistency Gate (before committing)

Some of the user's repos live in a Syncthing share, where a peer's commit can
arrive ref-first: `refs/heads/master` syncs before its objects do, so HEAD ends
up pointing at an object this machine does not have yet.  Committing on that
broken base makes a tangle.  Before staging, confirm the base resolves:

```bash
git rev-parse --verify HEAD >/dev/null 2>&1 || echo "BROKEN BASE"
```

If that prints `BROKEN BASE` (or any `git` command reports `bad object HEAD`),
**STOP--do not commit.**  The repo is mid-sync.  Tell the user, and recover
by running a rescan on the machine that *made* the missing commit so its objects
get announced (`syncthing-rescan --path "$(git rev-parse --absolute-git-dir)"`),
then wait for this machine to pull them.  Never `git gc` / `prune` / `repack` to
"fix" it--that destroys the only local copy of not-yet-synced objects.  The
full runbook is in the `/x-claude-setup` reference under "Syncthing".

## Trim the Prose Before Staging

Run this before staging anything.  A coding session of any size produces comments and POD
in the same over-verbose register as a first-draft commit message, and it needs the same
correction.  This is not conditional and the user is not asked: it runs.

Start with the count, which is both the gate and the work list:

```bash
~/.claude/skills/x-audience/scripts/count-new-prose --untracked HEAD -- <your paths>
```

No output means there is no new prose at all: go straight to staging.  Otherwise it prints one
line per file.  **How each file gets trimmed turns on whether it is newly-created or merely
modified** (`git status --porcelain`: `??` vs ` M`), because the pass trims a *whole* file while
your new prose may be only a few lines of one:

- **Newly-created (untracked) file**: the whole file is your addition, so the whole-file pass
  fits.  Each such file gets its own invocation of the pass (below).
- **Modified file**: only the lines you added are yours.  Do NOT hand the whole file to the
  pass: it would trim the *entire* file, slow on a big doc and rewriting pre-existing prose you
  did not author (a scope violation on a shared tree).  Instead read `git diff -- <file>`, trim
  only the lines you added, and leave every pre-existing line byte-identical: a self-review of a
  handful of lines, not a fork loop.

Never hand the pass a whole multi-file diff: its attention divides across whatever it is given,
so a seven-file diff yielded four small cuts over seven sequential rounds and half an hour of
wallclock, where one file at a time converges in two or three rounds.

**Fan the newly-created files out concurrently.**  With more than one such file to trim, spawn
one general-purpose agent per file, each looping the pass on its own file and nothing else.  They edit disjoint
files, so they cannot collide, and wallclock tracks the slowest single file instead of the sum.

**Each loop re-invokes until its pass reports nothing, and stops at five rounds either way.**  A
fresh fork reading trimmed text often still finds something, so one round is never enough; note
any file that hits the cap and go stage.

**Order matters: trimming edits files, so every fork loop and self-review must finish before
`git add`.**  Trim after staging and the trimmed text sits unstaged while the untrimmed text
gets committed.

Three constraints on how the count is used:

- **It measures how much new prose exists, not whether any of it has been trimmed.**  Trimming lowers the count but never to zero, so a count after a pass looks exactly like one before it.  Never report it to the user as evidence that anything is or is not trimmed, and never re-run it to decide whether a loop should go again: only the pass's own report ends a loop.
- **Scope it to your own paths, the same ones you are about to stage.**  Unscoped, it reports every dirty and untracked file in the tree, including other agents' in-flight work, and the pass would then go rewrite it.
- **There are no exemptions.**  Not for prose you already discussed with the user this session, not for a tree the pass ran against earlier, not for a draft that already looks short.  A previous pass is not evidence about the text as it stands now, and neither is your own confidence in it: the pass judges what is in the file.

## Commit Message Format

Default form—most commits need nothing more than this:

```
brief description of changes

Generated, partially or fully, using [Claude Code](https://claude.ai/code)
-   model: Claude <MODEL_FAMILY> <MODEL_VER> - <MODEL_ID>
```

A body goes between the subject and the attribution block, but only when warranted (see "Body" below).

### First Line (Subject)

- Use imperative mood ("add feature" not "added feature")
- Do NOT capitalize the first letter—this is a short description, not a sentence
- Do NOT end with a period
- Prefer an *intent* or *purpose* framing over a flat enumeration of changes.  "tweak X to improve Y" reads better than "do A, do B, do C" even when A, B, and C are all accurate—the body, if any, can enumerate.

### Body

**Most commits do not need a body at all.**  Commit messages are written for humans, who have short attention spans and can read the diff if they want detail.  The subject line already identifies the change; the body's only job is to record context the diff cannot convey on its own.

- **The body is for the non-obvious *why*, not the *what*.**  Do not redescribe what changed—the diff does that.  Use the body only for a constraint that forced the approach, a bug being worked around, an alternative tried and abandoned, a non-obvious interaction with other code, or similar.  If the *why* is plain from the subject, omit the body entirely.
- **Keep it short.**  When a body is warranted, one or two sentences is almost always enough.  A multi-line body for a small diff is a sign you are recapping rather than explaining.  Resist the urge to summarize what you just did; trust the reader.
- **Do not hand-wrap.**  Write each paragraph and each bullet as a single, unwrapped physical line, with two spaces between sentences.  The skill reflows the whole message to 95 columns mechanically before committing (see "Producing the Commit" below), so manual line breaks only get in the way—and a sentence break that lands at a manual wrap would lose its double space.
- Use `-` bullet points when you are genuinely listing distinct items; several conceptually-distinct tweaks within one change set qualify.  The test is never the format—a list is frequently easier to read than the same content as prose, and turning one into a paragraph is not an improvement.  The test is whether each item carries something the diff does not already show.  An item that names a file or area and reports what was done to it ("`foo.pm`: updated the POD") is inventory, and the reader holding the diff learns nothing from it: delete that item.
- Use backticks liberally for inline code formatting (GitHub renders these in commit messages).  Backtick the following:
  - Commands: `git`, `npm`, `sed` (even common ones like `bash` when referring to typing/running something)
  - Code snippets and keywords: `@ARGV`, `if`, `while`, `use strict`
  - Full command lines: `date +%Y-%m-%d`, `npx ccusage`
  - Command switches: `-A`, `-x`, `--grep`
  - Pathnames (including partial paths): `/var/tmp/launch-project/`, `**/private/`, `-hold` suffix.  End directory paths with a trailing `/` to distinguish them from files.
  - Environment variables (always include `$`): `$PATH`, `$PERL5LIB`
  - Keystrokes: `Ctrl-G`, `^G`, `Meta-V`, `Esc`
  - Anything typed literally into a program or config: `:set paste`, `select count(*) from tblfoo`, `additionalDirectories`
- Do NOT backtick generic English words that happen to also be technical concepts (e.g. stdin, cron job, pull request are fine without backticks)
- **Keep the message ASCII, with em-dashes closed up**: per the global `CLAUDE.md` writing-style rule, use no `…` and straight quotes, and write an em-dash as an unspaced `--` set tight against the words it joins.  So `old school--I'm used to`, never the space-padded `old school -- I'm used to`, and never the `—` glyph.  Beyond style, ASCII keeps the reflow's column math exact, since the wrapper counts bytes.

### AI Attribution (Last Lines)

- You MUST include the attribution block exactly as shown in the template above.
- The attribution must record the model that did the **actual work being committed**—not whatever model happens to be running `/x-commit`.  Those can differ: `/x-commit` itself is unpinned, but it inherits its model from any wrapping skill that pinned one, so a downcycled wrapper can silently downcycle the commit attribution too.  Do NOT guess, and do NOT trust the "You are powered by..." line in the system prompt—it is templated at session start and goes stale across `/model` switches.  Instead, read the work model directly from the session transcript:
  ```bash
  tac ~/.claude/projects/$(realpath . 2>/dev/null | sed 's|/|-|g')/$CLAUDE_CODE_SESSION_ID.jsonl 2>/dev/null \
    | jq -r 'select(.type=="assistant" and .attributionSkill != "x-commit") | .message.model' \
    | head -1
  ```
  The `attributionSkill != "x-commit"` filter excludes turns spent inside `/x-commit` itself, so the result is the model of the most recent turn that did substantive work (e.g. `claude-opus-4-8`).  From the ID, derive the family/version for the human-readable half—e.g. `claude-opus-4-8` → "Claude Opus 4.8", `claude-sonnet-4-6` → "Claude Sonnet 4.6", `claude-haiku-4-5-20251001` → "Claude Haiku 4.5".  Final line format: `-   model: Claude Opus 4.8 - claude-opus-4-8`.
- **A mismatch between the transcript result and the system-prompt "You are powered by..." line is EXPECTED—it is the whole reason for this probe, not a discrepancy to investigate.**  When the probe returns a model, treat it as authoritative and proceed silently: do not re-probe, count turns per model, or pause to reconcile the two.  The system prompt matters only as the empty-probe fallback below.
- If the transcript probe returns nothing, fall back to the system-prompt line, but flag the uncertainty to the user before committing.  Most common cause: `/x-commit` is the first skill invoked in a brand-new session and there is no prior non-commit turn yet.
- Do NOT add any additional AI attribution beyond the template (no extra "Co-Authored-By", "[Created by AI]", or similar lines).

## Producing the Commit

The body is written unwrapped (one line per paragraph/bullet—see "Body"), so the message
must be reflowed to 95 columns before it is committed.  Write the full drafted message
(subject, body, attribution block) to a file, run the audience pass over it, reflow it, then commit with `-F`:

```bash
# the audience pass has already rewritten the draft in place by this point
~/.claude/skills/x-commit/scripts/reflow-commit-msg < /tmp/commit-msg.draft > /tmp/commit-msg.txt
git commit -F /tmp/commit-msg.txt
```

`reflow-commit-msg` (pure core Perl, no deps) wraps each over-long line independently: the
subject line and the attribution block pass through untouched, fenced ``` ``` ``` code blocks
are preserved verbatim, bullets wrap with a hanging indent, and interior whitespace—including
two-spaces-between-sentences—is preserved wherever a wrap doesn't fall there.  It
is idempotent, so re-running it (e.g. on an already-reflowed message during an amend) is safe.

### The Audience Pass on the Message (not optional)

After writing the draft and before reflowing, invoke the `x-audience` skill with
`/tmp/commit-msg.draft` as its target.  It forks, trims the message down to what a
commit-message reader actually needs, and rewrites the file in place.

**Re-invoke it until it reports nothing worth cutting**, however early that comes, and stop
at five rounds either way.  Each invocation is one honest look by a fork that has not seen
the previous round's reasoning, which is the point: a round grading its own output is the
failure this loop exists to avoid.

**This is where brevity actually gets enforced.**  The guidance under "Body" above sets
the target; this pass is what hits it, because judging finished text works where trying
to be terse while composing does not.  Do not skip it because the draft already looks
short, and do not tell the fork how carefully you drafted: a caller vouching for its own
text is exactly what talks the pass out of looking.  Hand it the file and the audience,
nothing more.

The pass reads the diff itself to judge what the message restates, so run it from the
repo and leave the work unstaged or staged as it lies: it uses `git diff` and
`git diff --cached`.

`x-audience` is required to carry the attribution block through verbatim and to leave the
body's physical lines unwrapped, so the reflow below still works on its output.  If the
rewritten draft comes back missing the attribution block or hand-wrapped, that is a bug
in the pass: restore the draft, commit without it, and say so.

## After Committing: Announce Objects (Syncthing repos)

Right after a successful commit, push the new loose objects out so other
machines don't see `master` point at objects they lack (the same failure the
consistency gate guards against, from the sending side).  Run this
unconditionally--it is a silent no-op outside a Syncthing folder:

```bash
syncthing-rescan --path "$(git rev-parse --absolute-git-dir)"
```

`syncthing-rescan` is allowlisted and wraps the rescan POST internally, so it
does not trip the `curl -X POST` deny rule--do NOT call the Syncthing REST API
directly.

## Amending Commits

When asked to amend a commit (e.g., to fold in additional changes):

1. **Read the existing commit message first** (`git log -1 --format=%B`).
2. **Assess the nature of the new code being added:**
   - *Bug fix / typo correction for the original commit's code*—no message
     change needed; use `--no-edit`.
   - *Additional feature work or separate fixes*—the message must be
     updated to cover the new material.
3. **When updating the message, _integrate_—do not replace.**
   - Start from the full existing message text.
   - Add new information describing the additional changes, typically just
     above the AI attribution block.
   - If the new code materially changes something already described in the
     message (e.g., a different approach was taken, a file mentioned was
     replaced), revise that part of the message so it reflects the final
     state.  Do NOT leave stale descriptions of earlier iterations.
   - Do NOT discard context from the original message that is still accurate.
4. **Write for the final snapshot, not the edit history.**  Future readers
   will see one commit.  The message should describe that commit coherently,
   as if everything was done at once.  Never phrase things as "also added" or
   "additionally fixed"—just state what the commit does.

## Constraints

- **No amending pushed commits** - verify with `git status` first
- **No `--no-verify`** unless explicitly requested
- **No history rewriting in THIS skill** - it handles simple commits only.  Rewriting commit
  messages further back belongs to `/x-reword`.  Never reach for a bare `git rebase -i` here: a
  rebase in the live repo moves the branch once per commit, and every intermediate state syncs to
  the other machines.
- Before amending, confirm HEAD is the user's commit
- **Inspect staged state with `git status --porcelain`** or `git diff --cached --name-only`—not `git status -s | grep`.  The user's `color.ui = always` makes anchored greps on colored git output silently fail (see global `CLAUDE.md`).

## Pre-commit Hook Failures

If hooks modify files: stage the changes, amend with `--no-edit`.
