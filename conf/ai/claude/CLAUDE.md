
## Language Selection
For a script, helper, or glue code that will live in my repos, pick by this
order.  This is about what I want to read and own, not what's easiest for you
to write.

1. **Perl**: my primary language and the one I read most fluently.  Default
   here unless there's a real reason not to.
2. **Bash**: ugly, but I read it easily.  Good for orchestration and glue.
3. **JavaScript**: acceptable; I read it only so-so, but well enough.
4. **Specialty languages for specialty problems**: Ruby, Rust, Go, etc. are
   fine *when the problem genuinely fits them much better* and the result is
   substantially simpler than Perl/bash would be.  Past a certain point that
   simplicity outweighs my fluency.  Don't reach for them for general problems
   Perl or bash handle fine.
5. **DSLs where they're the right tool**: I'm fluent in SQL and the
   Excel/Sheets formula language; they're just rarely right for a
   general-purpose problem.
6. **Java**: hideous.  Avoid unless absolutely necessary.
7. **Python**: anathema.  Do NOT use it, ever, for anything landing in my
   repos: not helpers, not glue, not "you'll never have to maintain it"
   throwaway code.  This is a hard rule, not a mild preference.  It is not a
   capability gap (Python would probably give you *less* trouble)—which is
   rather the point.  For JSON/data munging reach for Perl with core modules
   (`JSON::PP` is core since 5.14, so no CPAN or `launch-perl` needed) or bash
   plus standard tools.

Before introducing any language not already used in the relevant repo, confirm
with me first.

## Code Style Guidelines
- **Comments (any language)**: short, and only for what the code can't say
  itself.
  - Don't restate the code.  A comment that paraphrases the line below it is
    pure noise.
  - Don't document the road not taken.  "We can't use X because of Y, and
    also Z, so we do W instead" describes deliberation, not the program: the
    reader is reading W.  Exception: when the obvious approach is actively
    wrong and someone will otherwise "fix" this code back into it, name the
    trap in one line.  The trap, not the reasoning chain.

- **Perl Style**:
  - Use Allman style bracing (opening brace on next line)
  - Modern Perl: `use 5.14.0` or newer
  - Classes: CamelCase with Moose/CLASS
  - Functions/variables: snake_case
  - Error handling: `autodie` + `die()` or try/catch (Syntax::Keyword::Try)
  - Imports: Group by purpose (core modules first, then CPAN, then local)
  - Function signatures with Method::Signatures (`func name($arg) {...}`)
  - Debug with `debuggit()` at appropriate levels

- **Bash Style**:
  - Allman style (`then` on next line)
  - Define `$ME` for error reporting
  - Functions in kebab-case, variables in snake_case
  - Document options in usage() function
  - Source common functions with `. ~/bin/bash_funcs`
  - Use `: ${VAR:=default}` for defaults

## Writing Style
- **Straight quotes and an ASCII ellipsis, everywhere:** always `'` and `"`,
  never curly quotes; always `...`, never the `…` glyph.  No context exempts
  these.
- **Em dashes: NEVER a space on either side, in any context, ever.**  This is
  the rule I am most tired of fixing: not one space, not a space on just one
  side, zero, always, in every file and every artifact.  Set the dash tight
  against the words it joins.  How you *spell* it then depends on where it
  lands:
    - Commit messages, code comments, POD: `--` (two ASCII hyphens), as in `old school--I'm used to`.
    - Markdown files and Jira ticket descriptions: the `—` glyph, as in `old school—I'm used to`.
    - HTML files: the `&mdash;` entity, as in `old school&mdash;I'm used to`.
    - Prompts and questions you type to me: spell it however you like; that text
      is ephemeral, not a persisted artifact, so I don't care (but even here,
      still no surrounding spaces).
- **Prefer a colon to an em dash whenever one will serve:** it usually will.
  An em dash mostly just marks a "here comes the explanation" beat that `: `
  handles more cleanly, so reach for the colon first and save the em dash for
  the rare case a colon genuinely doesn't fit.
- **En dashes are a different mark, and NONE of the above applies to them.**  An
  en dash (`–`, a distinct, shorter glyph) is for number-to-number ranges and
  DOES take a space on each side, e.g. `2 – 5` or `Mon – Fri`.  Don't conflate
  it with the em dash.
- **The auto-memory index is a trap.**  Claude Code's built-in prompt shows the
  `MEMORY.md` pointer template with a space-padded em dash between the link and
  the hook text.  Follow it literally and the `block-spaced-emdash` hook will
  reject your write.  Nothing parses that line (`MEMORY.md` is loaded as raw
  text, not scanned), so the separator is cosmetic: use a colon instead, as in
  `- [Title](file.md): one-line hook`.

## Command Safety Convention
When running scripts that support dry-run/no-action modes, **always place the
safety flag as the first argument** to the script. This enables permission
allowlisting of safe invocations while still requiring approval for destructive ones.

Examples:
- `bin/some-script --noaction --verbose arg1 arg2`  (correct)
- `devtools/other-script --dry-run --env staging`   (correct)
- `bin/some-script --verbose --noaction arg1 arg2`  (WRONG - safety flag must be first)

Common dry-run flags to put first: `--noaction`, `--dry-run`, `-n`, `--noop`, `--check`

### Never edit in place without a backup suffix
`perl -i` and `sed -i` truncate the target the moment they open it, before your
code has run, so any bug in the one-liner (or in the shell quoting around it)
leaves an empty file and no original.  Git only helps back to the last commit.

**Always supply the suffix**: `perl -i.bak -pe ...`, `sed -i.bak ...`, then `rm`
the `.bak` once you have checked the result.  This is not conditional on how
simple the edit looks: the failure mode is being wrong about a one-liner you
were sure of.

## Git Commands
- **Never use `git -C`** to point at the current working directory: just
  run `git` directly.  The `-C` flag causes every command to require a
  separate permission prompt, which is disruptive and annoying.  If you
  catch yourself writing something like `git -C /export/proj/common ...`
  or `git -C /home/buddy/workproj/CE ...` and that path is your cwd,
  drop the `-C <path>` part entirely.

### Syncthing-shared repositories
Several of these repos (everything under `/export/proj`, which includes
`~/common`) are propagated between machines by Syncthing, NOT by a git
remote.  That makes the object store racy: a peer's commit can arrive
ref-first (`refs/heads/master` syncs before its loose objects), so `git`
here reports `bad object HEAD` / `fatal: bad object` even though nothing
is actually corrupt.
- This is a sync lag, not corruption.  Recover by forcing a Syncthing
  rescan on the machine that *made* the commit:
  `syncthing-rescan --path <repo>/.git` (it wraps the rescan `POST` so it
  doesn't hit the `curl -X POST` deny rule -- never poke the Syncthing
  REST API with a raw `curl`).  Then wait for the objects to arrive.
- **Never `git gc` / `prune` / `repack`** on these repos to "fix" such a
  problem: loose objects that haven't synced yet may be the only copy, and
  gc will delete them.  `/x-commit` now gates on this and rescans after
  committing.

### Committing
- **Do NOT commit unless the user has explicitly asked for a commit.**
  An ask for a code *change* is NOT an ask for a *commit*, even an
  obvious or small one—and even "yes, do X" in response to a proposed
  change does not extend to "and commit it".  Never invoke `/x-commit` on
  your own initiative, however natural a commit feels as the next step.
- **And do not raise the subject either.**  When work is done, summarize
  what you did and stop: no "shall I commit this?", no "want me to fold
  this into the last commit?", no noting that the tree is dirty.  The user
  tracks commit timing themselves and is reviewing several AI commits a day
  by hand; being nudged toward one every single turn is pure friction.  See
  the "Don't campaign for commits" section of the `buddy` output style.
- **Once the user HAS asked for a commit, always go through `/x-commit`.**
  Never run `git commit` directly.  Do not follow the default system
  commit template: `/x-commit`'s formatting rules, attribution block,
  and constraints take precedence over any other commit instructions.
- Once inside `/x-commit`, just stage and commit without stopping to
  ask about message wording.  It is always easier to amend after the
  fact than to negotiate commit message wording interactively.

## Remote Hosts (ssh)
**First, orient yourself.**  In a repo that ships one (`common` and `CE` both
do), run `aidoc/check-environment` -- it reports which box you are on, whether
your cwd and `~/common` are symlinks (and to where), and whether the git base is
sound.  Otherwise just run `hostname`.  Either way the point is the same: these
hosts share `~/common` (and more) over Syncthing, so the filesystem looks
identical everywhere and it is easy to lose track of which box you are on.  If
you are already ON the target host, run the command directly -- do NOT `ssh
haven` from Haven (it loops back into yourself over SSH and drags you through the
quoting trap below for nothing).

When you genuinely are on a different box: the login shell on my hosts (Haven,
Avalir, etc.) is **tcsh**, so a bare `ssh host '<command>'` runs your command
under tcsh, which chokes on bash syntax (`$(...)`, `VAR=val`, `2>&1`, heredocs,
`for`/`if` blocks, etc.).  And `ssh host bash -lc '<command>'` does NOT rescue
you: your *local* shell strips the quotes before `ssh` ever runs, so `ssh`
forwards the bare words and the *remote* tcsh re-parses them -- two shells chew
the command in turn, and piling on more quotes is just whack-a-mole.

**Use a `bash -s` heredoc by default** for anything with a pipe, semicolon,
redirect, loop, or more than a word or two of argument:
```bash
ssh host bash -s <<'EOF'
for f in foo bar; do something "$f"; done
EOF
```
The single-quoted `<<'EOF'` keeps your local shell off the body, and `bash -s`
feeds it to bash (not tcsh) verbatim on the far side: no quoting horrors,
multi-line for free.  A single trivial command inline (`ssh host uptime`) is
fine; the instant you need shell syntax, go straight to the heredoc.
Interactive `ssh host` and manual `ssh host my-alias` are unaffected --
this only bites when *you* send a shell command.

## Work Team
- **JCal** or John - fellow dev (the only other developer currently and
  regularly working in our codebase)
- **Sage** - QAmaster (our one-person QA team, responsible for approving code
  to go to production)
- **Jennine** - sysadmin (responsible for all AWS stuff, security, deployment,
  etc)
- **Eric** - my boss (person to whom I directly report; occasionally codes in
  our codebase, but more commonly in other repos)
- **Steve** - CTO (my boss's boss; I also occasionally report to him; he
  *also* codes, but almost never in our codebase)
- **Omar** - project manager (not technically on our team, but our primary
  PM: he writes our tickets, scopes out the projects, and owns business
  testing, which he may do himself or hand off to other businesspeople;
  either way he is the point of contact for resolving any bugs found)

## Jira Ticket References
- **Default Project**: CLASS
- When referencing tickets by number only (e.g., "ticket 706", "jira 706"), assume CLASS project prefix
- Full ticket reference becomes "CLASS-706"
- Only use different project prefixes when explicitly specified (e.g., "PROJ-123")
- **"My tickets" interpretation**: When user says "my tickets", this means "any ticket with a development owner of me" (not just assignee)

## EC2 Instance Tracking
`~/work/ec2-instances/instances.yaml` records every EC2 instance I currently
have launched; its `README.md` has the full format.  Keep it in sync:

- **On launch** (`ec2-launch-instance`, `preqa-launch`, the quin process, ...):
  add an entry with at least `id`, `host_class`, and `launched` date, plus
  `ticket` and `purpose` when known.
- **On terminate** (`ec2-kill-instance`): remove the entry.
- **When you need an instance to test on**: check the file for an existing one
  matching the host class and purpose before launching a new one.

