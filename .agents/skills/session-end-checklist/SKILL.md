---
name: session-end-checklist
description: >-
  Quick checklist to run before ending any AI session. Use when user says
  "done", "thanks", "bye", "wrapping up", or any session-ending phrase.
  Catches automation that should have triggered but didn't. This is the
  safety net for agent compliance across all other skills.
---

# Session End Checklist

## Context Required
LOW-CONTEXT: AGENTS.md only

## Triggers

### Automatic (MUST detect and run)

Trigger when user says ANY of:
- "done", "done for now", "that's all", "thanks"
- "ending session", "wrapping up", "stopping here"
- "bye", "talk later", "end of day"
- Any indication session is ending

"Commit" / "push" phrases on their own trigger `pre-commit-check`, not this
checklist; a commit is not the end of a session.

### Manual
- `/session-end-checklist`
- "run session-end-checklist"
- "end session"
- "wrap up"

## Instructions

Run through this checklist and take action on any "Yes":

### Step 1: Complex Problem Check
```text
Did we solve something that required:
- Reading 3+ files?
- 5+ back-and-forth exchanges?
- A non-obvious pattern?
- KB lookup that found nothing?

→ If YES: Run `document-solution`
```

### Step 2: Correction Check
```text
Did the user correct a real agent error (wrong person/role, wrong model, violated convention, false "done")?
- Not: clarifications, scope sharpening, "also include…", preference tweaks

→ If YES (meaningful): Check the mistake-log index and the matching category table for duplicates/recurrence, then run `log-mistake` per its Purpose gate.
→ Then glance at the index: if `Last reviewed` is over 30 days old (or `never` with 5+ entries) or a category has ~25+ entries, suggest `review-mistakes` in one line (suggest only, never auto-run, once per session).
→ If clarification only: update the work product; do not log.
```

### Step 3: KB Modification Check
```text
Did I create or modify any file in docs/ai-knowledge/?

→ If YES: Run `check-kb-index`
```

### Step 4: Session Length Check
```text
Was this a long session (20+ turns), or is work unfinished?

→ If YES: Run `save-session` (it updates this session's doc if one exists)
```

### Step 5: Plan Status Check
```text
Did this session execute or change a plan task under `.plans/`?

→ If YES: make sure the task's `status.md` reflects what happened (status
  words per `create-plan/references/plan-lifecycle.md`), with a Status
  History row for each change. A reviewed task should be merged into its plan
  branch; a task branch left unmerged is open work to mention. If the last
  task just merged, mention the completion step
  (`/transition-plan {slug} --to complete`), which opens the plan PR.
```

### Step 6: Uncommitted Changes Check
```text
Are there uncommitted changes that should be committed (including any files
the steps above just wrote)?

→ If YES: Run `pre-commit-check`, then offer to commit (targeted `git add`
  of the named files; never `git add -A` or `git add .`)
```

## Exception Protocol

Skip the entire checklist only when:
- User explicitly says "skip the checklist" or "don't run session end"

Suppress individual steps when:
- Step 1 (document-solution): the solution was trivial — single file, obvious fix, no KB miss; or session was under 5 turns
- Step 2 (log-mistake): no corrections occurred this session — **if corrections happened, run it even in a 2-turn session, unless log-mistake's own Exception Protocol applies** (e.g. a requirement pivot or newly revealed external context is not a mistake)
- Step 3 (check-kb-index): no KB files were created or modified
- Step 4 (save-session): session was under 20 turns, context usage is not near limit, and nothing is left unfinished
- Step 5 (plan status): no `.plans/` task was executed or changed
- Step 6 (pre-commit-check): working tree is clean and nothing is staged — **always run if there are staged/changed files, even in a short session**

## Output

Report to user:

```text
Session End Checklist
=====================

[x] Complex problem documented: [filename or "None needed"]
[x] Corrections logged: [count or "None"]
[x] KB index updated: [Yes/No/Not needed]
[x] Session saved: [filename or "Not needed"]
[x] Plan status: [updated/Not needed]
[x] Pre-commit check: [Passed/Issues found/No changes]

Session complete. Ready for next session.
```

## Examples

User: "That's all for today, thanks!"

Agent runs through checklist:
1. Complex problem solved → runs `document-solution`
2. User corrected once → runs `log-mistake`, which applies its meaningful-error gate
3. KB modified by document-solution → runs `check-kb-index`
4. Long session → runs `save-session`
5. No plan task touched
6. Uncommitted changes → runs `pre-commit-check`

```text
Session End Checklist
=====================

[x] Complex problem documented: integrations/external-api-retry-pattern.md
[x] Corrections logged: 1 (naming convention)
[x] KB index updated: Yes (after document-solution)
[x] Session saved: sessions/2026-12-23-external-api-retries.md
[x] Plan status: Not needed
[x] Pre-commit check: Passed - 4 files ready

Session complete. Ready for next session.
```
