---
name: x-alerts
description: "Pick up a pending AI alert and work it.  Invoke when the user says to deal with an alert, mentions the launch banner, or asks what is pending.  Do NOT invoke merely to silence something: clearing an alert by hand is a bug, not a fix."
argument-hint: "[check-name]"
disable-model-invocation: true
allowed-tools: Bash(*), Read, Edit, Write, Glob, Grep, Skill, AskUserQuestion
---

# Address an AI Alert

AI alerts are aimed at **you**, not the user: things that need an agent to diagnose,
surfaced at `claude` launch. Design and rationale:
`aidoc/projects/home-network/ai-alerts/README.md`.

## 1. See what is pending

```
~/common/aidoc/projects/home-network/ai-alerts/bin/ai-alert-check
```

Act on the exit status:

- **0**: nothing pending. Say so and stop. Do not go looking for work.
- **1**: alerts are listed, **oldest first**.
- **2**: the alert *channel itself* is broken (no `ops` share here, or the monitor has
  stopped running). **That is the problem to fix**, and not a reason to conclude nothing
  is wrong.

If the user only wanted to know what is waiting, answer from this list and stop.

## 2. Pick one

If `$ARGUMENTS` names a check, take that one. Otherwise take the first listed. If
several look related (say, three jobs on one host), mention that to the user before
diving in: it usually means one underlying cause rather than three problems.

Read the alert's own record for the full detail:

```
~/common/aidoc/projects/home-network/ai-alerts/bin/ai-alert list
```

Then `cat` the file you care about.

## 3. Follow the `context` field

Take the alert's `context` hint literally: `load the nas-sync project` means invoke
`/x-aidoc-project nas-sync` before doing anything else.

## 4. Fix the underlying problem

Diagnose, propose, get the user's go-ahead for anything beyond reading, fix.

## 5. Verify, and let it clear itself

**Re-run the check that raised the alert.** When it passes, it clears its own alert.

**Never run `ai-alert clear` to finish a task.** It exists for a producer to clear its
own alert.

If you think an alert is simply **wrong** -- stale, bogus, describing something already
fixed -- then the check that raised it is what needs fixing, and that is worth telling
the user rather than silencing.
