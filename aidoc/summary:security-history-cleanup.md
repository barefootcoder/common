# Security-Oriented Git History Cleanup Plan

Goals:

1. Remove sensitive-but-not-critical data from this repository's git history.
2. Rewrite and push the cleaned history to GitHub.
3. Avoid reintroducing the old history from other local clones.
4. Find commit messages that reference other commits (by SHA) so they can be reviewed.

The repo is **personal**, and it is acceptable to rewrite public history and force-push.

---

## 0. Inputs Needed From the User

1. **Repository location**
   - Local path to the *primary* working clone where the rewrite will be performed.
   - Git remote URL (e.g., `git@github.com:USER/REPO.git`).

2. **Sensitive patterns**
   - Exact strings or regex patterns that should be removed/obfuscated, such as:
     - Internal IPs.
     - NAS username(s).
     - Syncthing device IDs.
     - Any other hostnames/usernames/devices/IDs they care about.

3. **List of other clones**
   - Machines/paths where this repo has been cloned or mirrored.
   - Any backup locations that may contain `.git` directories for this repo.

Confirm the user understands that we *cannot* guarantee removal from third-party
caches/indexes or from anyone else who already cloned the repo.

---

## 1. Preflight Checks

1. Work in the primary clone, and survey it:

   ```bash
   cd /path/to/repo
   git remote -v
   git branch -a
   git status
   ```

2. If the working tree is dirty, commit or stash the changes, or abort and ask the user.

3. Back up the repo before any rewrite (optional but recommended):

   ```bash
   cd ..
   cp -a repo repo-backup-before-cleanup
   ```

---

## 2. Identify Commit Messages That Reference Other Commits

The negative lookahead keeps pure date-like values such as `20250604` out of the results.

```bash
git log --all -Pi --grep='\b(?!20[0-9]{6}\b)[0-9a-f]{7,40}\b' --oneline
```

**Agent task:**

- Present the resulting list to the user.
- Ask whether any of these messages need to be updated after the history rewrite.

---

## 3. Identify Sensitive Data in History

### 3.1. Search the current working tree

For each sensitive pattern provided by the user (e.g., `192.168.0.10`):

```bash
git grep -n '192.168.0.10'
```

### 3.2. Search through history for occurrences

For each pattern:

- String match:

  ```bash
  git log -S '192.168.0.10' --oneline --all
  ```

- Regex match:

  ```bash
  git log -G '192\.168\.0\.[0-9]+' --oneline --all
  ```

**Agent task:**

- Produce a list of files/commits containing sensitive data.
- Group them by type (IP addresses, usernames, device IDs, etc.).
- Confirm with the user how each type should be handled, e.g.:
  - **Replace** with generic placeholders.
  - **Remove** the file entirely from history.
  - **Move** data to a non-version-controlled location and adjust scripts to load from there.

---

## 4. Prepare for History Rewrite (`git filter-repo`)

1. Verify `git filter-repo` is installed; if not, tell the user how to install it for their platform (https://github.com/newren/git-filter-repo).

2. In the repo root, prepare a `replace-text.txt` file for `git filter-repo` from the user's actual patterns, if we will be doing string replacements.

   Example format:

   ```text
   # Format:   literal-or-regex   replacement

   192.168.0.10             192.168.0.10_REDACTED
   nasuser                  NAS_USER_REDACTED
   ```

---

## 5. Perform the History Rewrite

From the repo root:

1. Run `git filter-repo` with text replacement:

   ```bash
   git filter-repo --force --replace-text replace-text.txt
   ```

   - Add `--path` / `--invert-paths` if removing whole files from history.
   - `--force` is needed only if this repo has already been filtered before.

2. Re-run the Section 3 searches (working tree and history) for every sensitive pattern.

3. Re-run the SHA-reference search from Section 2 and decide whether any remaining commit-message references to SHAs are acceptable.

---

## 6. Force Push Cleaned History to GitHub

Once the user is satisfied with the local, cleaned history:

1. Confirm the remote:

   ```bash
   git remote -v
   ```

2. Force push each rewritten branch:

   ```bash
   git push --force-with-lease origin <branch>
   ```

3. If the repo has any protected branches on GitHub that disallow force pushes, the user must temporarily relax those settings or explicitly allow force pushes before this step.

---

## 7. Clean Up Other Local Clones and Backups

To avoid reintroducing the old (dirty) history, **every other clone** of this repo, plus any bare mirrors used as backups, must be handled.

### 7.1. Preferred: delete and re-clone

```bash
cd /path/to/parent
rm -rf repo
git clone git@github.com:USER/REPO.git repo
```

### 7.2. Alternative: reset existing clones

If the user wants to keep local branches/config, in each clone:

```bash
cd /path/to/repo
git fetch origin
git reset --hard origin/main      # adjust branch name as needed
```

```bash
git reflog expire --expire=now --all
git gc --prune=now --aggressive
```

---

## 8. Check Non-Git-History Surfaces

The following are **not** automatically fixed by rewriting git history:

1. **GitHub issues and comments**: search for the sensitive patterns; edit or delete offenders.
2. **README / docs / wiki pages**: redact or generalize any references.
3. **CI logs and artifacts (e.g. GitHub Actions)**: check recent workflow runs; delete logs and artifacts where the platform allows.
4. **Generated documentation sites** (GitHub Pages, etc.): rebuild from the cleaned repo and redeploy.

---

## 9. Final Verification Checklist

- [ ] All known sensitive patterns are absent from the working tree and the entire commit history (Section 3 searches).
- [ ] Commit-message SHA references (Section 2 search) have been reviewed. Leave any remaining as-is unless the user asks to update them to the new SHAs.
- [ ] Cleaned history has been force-pushed to GitHub.
- [ ] All other local clones have been deleted and re-cloned, or hard-reset to the new history and garbage-collected.
- [ ] External surfaces (issues, docs, CI logs, pages) have been checked and cleaned.

Then tell the user that the identified sensitive data is gone from this repo's history and their own clones, but that existing external copies (clones, caches, third-party services) may still hold previous versions.
