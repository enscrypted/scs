---
name: add-defect
description: >-
  Adds a defect task to an existing plan when testing, review, or use finds a
  bug in the plan's own deliverables that the plan must fix before it can ship.
  Writes the defect task from the shared defect schema, adds its Task Summary
  and Defects rows, records a blocker on an unstarted task, and commits it all
  on the plan branch (never the base branch). The fix then runs as an ordinary
  task branch cut from the plan branch. Use for bugs in an active plan's work;
  use create-bug-plan for anything else.
---

# Add Defect

## Context Required
MEDIUM-CONTEXT: the plan overview, its task list, and the bug description.

States, words and git rules: `../create-plan/references/plan-lifecycle.md`
(section 5 for defects, section 6 for branches). Template: `../create-plan/references/defect-task.md`.

## Triggers

### Automatic
- None (manual only; `execute-task` Step 5a follows Steps 3–5 for bugs an
  agent finds mid-task)

### Manual
- `/add-defect {plan-slug} "{bug description}"`
- `/add-defect {plan-slug} --blocks {task-path} "{bug description}"`
- `/add-defect {plan-slug} {issue-ref}`
- "add a bug to the plan", "found a bug in {plan-slug}", "the review found an
  issue with…"

## When to use this

| Situation | Use |
|---|---|
| Bug in code this plan delivered or changed | `/add-defect` |
| That bug blocks a task in this plan | `/add-defect --blocks {task-path}` |
| A bug unrelated to any active plan | `/create-bug-plan` |
| Root cause unclear, needs investigation | `/create-bug-plan` |
| Trivial (one file, obvious fix, minutes) | Just fix it with a regression test |

## Instructions

### Step 1: Load the plan

Read `.plans/{plan-slug}/overview.md` from the plan branch
(`git show plan/{plan-slug}:.plans/{plan-slug}/overview.md`: Task Summary,
Defects, Base branch). No local or remote `plan/{plan-slug}` → the plan is
already merged or archived (see Exception Protocol). If an issue reference was
given, read it (`gh issue view {n}
--comments` for GitHub; otherwise ask for the text).

### Step 2: Gather the bug details

Ask only for what is missing: what is broken and how to reproduce it; where it
was found (which task's deliverable, `review`, `testing`, `use`); whether it
blocks a task and which; severity P0–P3 (scale in
`../create-bug-plan/references/workflow.md` Step 1b); an issue reference if one
exists.

### Step 3: Create the defect task

1. **Number**: one more than the highest `task-{NN}` anywhere in the plan,
   including phase subdirectories.
2. **Path**: `task-{NN}-defect-{2-3-word-slug}` — in the plan root for a flat
   plan, else in the phase of the task it blocks (or the latest phase).
3. **Get onto the plan branch before writing any file.** Every file this
   skill writes is committed on `plan/{plan-slug}` — never on a task branch or
   the base branch. If a checkout already has the plan branch
   (`git worktree list`), work there. Otherwise `git switch plan/{plan-slug}`
   in a checkout with no uncommitted changes; never carry or stash someone's
   work across the switch (use `git worktree add {path} plan/{plan-slug}` when
   the current checkout is dirty and run every later command inside it).
4. Write `task.md` from the shared defect template and `status.md` from
   `../create-plan/references/plan-task-status.md` (`not-started`).

### Step 4: Update the overview

1. **Task Summary** row — the blocked task goes in `Blocks`, not `Depends On`:
   ```markdown
   | {task-path} | Defect: {title} | {phase or —} | — | {blocked-task or —} |
   ```
2. **Defects** row:
   ```markdown
   | {task-path} | {title} | {severity} | {found during} | {blocked-task or —} |
   ```
3. **Blocking an existing task** (`--blocks`):
   - **No task branch yet** (`git branch --list task/{plan-slug}/{blocked}` is
     empty): add "Blocked on {defect-task-path}: {description}" to its
     `status.md` on the plan branch and set `blocked`; Step 5 commits it.
   - **It has a task branch** (in progress, blocked, or done but unmerged):
     do not edit it. The Defects row is the record: `execute-task`'s
     pre-flight finds the open defect that `Blocks` the task and marks it
     blocked on its own branch. If an agent is working that task right now,
     tell the user to stop it.
   - **Already merged** as `complete`/`adapted`: it is a regression — say so in
     the defect's Bug Description; nothing is reopened (lifecycle section 2).

### Step 5: Commit

On the plan branch, stage the files by name, run `pre-commit-check`, then
commit with a plain message:

```bash
git add .plans/{plan-slug}/{task-path}/task.md .plans/{plan-slug}/{task-path}/status.md .plans/{plan-slug}/overview.md
# add .plans/{plan-slug}/{blocked-task-path}/status.md when Step 4 recorded the blocker
# run pre-commit-check now, as its own step
git commit -m "plan({plan-slug}): add defect {task-path}"
```

Never `git add -A`, `git add .`, or a whole directory. Nothing is pushed: task
branches stay local, and the plan branch is pushed only when the plan PR opens
(or when you ask for a remote copy — confirm first). No PR is opened here.

### Step 6: Report

Defect path and title; severity; the plan-branch commit and any worktree
path; what it blocks and how the blocker is recorded (committed on the plan
branch, or picked up from the Defects row by `execute-task`); next step
`/execute-task {plan-slug}/{defect-task-path}`, which cuts
`task/{plan-slug}/{defect-task-path}` from the plan branch. The blocked task
resumes after the defect merges.

## Exception Protocol

- The plan is already archived or its plan PR merged: use `create-bug-plan`.
- The plan PR is open and the archive commit is on the plan branch: restore
  the plan first (`git revert {archive-commit}`, lifecycle section 8), then
  add the defect.
- The bug is in code no plan task touched: it is not this plan's defect —
  record an issue or use `create-bug-plan`.
- A defect that needs real investigation can still be added with Root Cause
  "TBD"; its first step is the investigation.

## Output

- `.plans/{plan-slug}/{task-path}/` with `task.md` and `status.md`
- Task Summary and Defects rows in the overview
- The blocked task's blocker recorded (committed for an unstarted task, or
  left to `execute-task`'s pre-flight)
- One commit on the plan branch; nothing pushed

## Examples

```text
User: /add-defect due-date-reminders --blocks task-04-settings-ui "Saving reminder settings shows a raw JSON error instead of a message"

Agent:
1. Highest task is task-05 → task-06-defect-settings-error-display
2. The main checkout is on plan/due-date-reminders and clean → writes there
3. Writes task.md (P2, found during review, blocks task-04) and status.md
4. Adds the Task Summary and Defects rows; task-04 already has its task branch
   → not edited; its next execute-task run picks up the blocker
5. Stages by name, runs pre-commit-check, commits on the plan branch
6. "Added task-06-defect-settings-error-display (P2). Blocks task-04-settings-ui.
   Run /execute-task due-date-reminders/task-06-defect-settings-error-display;
   task-04 resumes after it merges."
```
