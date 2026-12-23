---
name: transition-plan
description: >-
  Closes out a repo plan in `.plans/{slug}/` on its plan branch plan/{slug}:
  completes a finished plan (verifies the merged tasks, archives the plan in a
  final commit, then opens the one plan PR to the base branch) or cancels an
  abandoned one with a recorded reason and cleans up its task branches. Use
  when completing, archiving, or cancelling a plan, or when asked to move a
  plan to another state.
---

# Transition Plan

## Context Required
MEDIUM-CONTEXT: plan slug, target state, the plan's `overview.md` and task
`status.md` files

The states, the legal moves, who owns each move, the completion step and the
git rules are defined in `create-plan/references/plan-lifecycle.md` (sections
3, 6 and 8). This skill applies them; if it disagrees with that file, the file
wins.

## Triggers

### Automatic
- None (manual only)

### Manual
- `/transition-plan {slug} --to complete`
- `/transition-plan {slug} --to cancelled --reason "..."`
- "complete {plan}", "archive {plan}", "close out {plan}"
- "cancel {plan}", "abandon {plan}"

## Instructions

### Step 1: Parse arguments

Required:
- `{slug}`: plan slug (kebab-case); the plan lives at `.plans/{slug}/`
- `--to {state}`: `complete` or `cancelled`

Optional:
- `--reason "..."`: required for `cancelled`; ask if missing

Other targets are not yours to set:

| Asked for | Answer |
|---|---|
| `in-progress` | `execute-task` sets it when the first task starts. Run `/execute-task {slug}/{task-path}` |
| `not-started` | Not a legal move back. To restart, cancel this plan and create a new one |
| "pause", "deprioritize", "backlog" | Repo plans have no paused state. Leave it as is (nothing runs until you run it), and optionally record a dated note in the overview's `## Decisions` |

Say which applies and stop.

### Step 2: Read the current state

Resolve `{base}` (lifecycle section 6). The plan lives on its plan branch:
read `git show plan/{slug}:.plans/{slug}/overview.md` (`**Status**`; treat
legacy `completed`/`done` as `complete`). If only `origin/plan/{slug}` exists,
create the local branch from it (`git switch --track -c plan/{slug}
origin/plan/{slug}`).

- No `plan/{slug}` branch, or `.plans/{slug}/` missing on it → check
  `git log --all --oneline -- .plans/{slug}/ | head -3`. History with an
  archive commit (`plan({slug}): archive …`) means the plan was already
  completed: report it (and whether the plan PR is open or merged) and stop.
  No history → ask the user to check the slug.
- Missing or unknown `**Status**` → report it and stop.
- `**Status**: complete` but `.plans/{slug}/` still on the plan branch → an
  earlier completion did not finish; continue at Step 3, item 5 (archive).
- `**Status**: cancelled` → already cancelled; report it and stop.

Then derive the plan's status from the task `status.md` files on the plan
branch (lifecycle section 3); list task branches still open with
`git branch --list 'task/{slug}/*'`.

### Step 3 (`--to complete`): Run the completion step

Work in the checkout that has `plan/{slug}` checked out (`git worktree list`),
or switch to it; never on the base branch. Follow lifecycle section 8 — for a
bug plan (`investigation.md` exists),
`../execute-task/references/bug-plan-completion.md`:

1. Every task's `status.md` on the plan branch is `complete`/`adapted` with
   review `passed`/`waived`, and no `task/{slug}/*` branch is left. If not,
   list what remains (unfinished, unreviewed, or reviewed-but-unmerged tasks —
   `execute-task` or `execute-plan` merges those) and stop.
2. Run the full test command on the plan branch tip; check the Success
   Criteria it proves and list manual ones as pending. A failure keeps the plan
   `in-progress`: record it, offer `add-defect`, stop.
3. Bug plans: ask the user to verify with the original reproduction steps on
   a build of the plan branch.
4. Offer `document-solution` for what is worth keeping.
5. **Archive commit**: set the overview `**Status**` to `complete`, stage it by
   name, run `pre-commit-check`, `git commit -m "plan({slug}): complete"`.
   Then:
   ```bash
   git rm -r -q -- .plans/{slug}
   # remove the plan's row from .plans/README.md, then:
   git add .plans/README.md
   ```
   run `pre-commit-check`, and `git commit -m "plan({slug}): archive complete
   plan"`.
6. **Plan PR**: ask immediately before `git push -u origin plan/{slug}`, then
   open the one PR from `plan/{slug}` into `{base}` (lifecycle section 6):
   `gh pr create --base {base} --head plan/{slug} …` when `gh` is installed
   and authenticated and `origin` is on GitHub, otherwise print the compare
   URL. Body: outcome, tasks merged with review results, verification and
   pending manual checks, issue reference. Merging is the user's call.

If the PR review later asks for changes: a small fix goes through a short task
branch off `plan/{slug}`, reviewed and merged like any task; anything bigger:
`git revert {archive-commit}` restores the plan, add defects with
`add-defect`, run them, and rerun this step (lifecycle section 8).

### Step 4 (`--to cancelled`): Cancel

Lifecycle section 8, cancellation. Nothing merges and no PR is opened.

1. Ask for confirmation, quoting the reason (never cancel unattended).
2. On the plan branch: set `**Status**: cancelled` and record the reason with
   today's date (`date +%Y-%m-%d`) — under `## Kill Criteria` as
   `Tripped: {criterion} — {date}` when a kill criterion tripped, otherwise in
   the overview's `## Decisions`. Stage the overview by name, run
   `pre-commit-check`, `git commit -m "plan({slug}): cancel — {reason}"`.
3. Offer `document-solution` for anything worth keeping (findings, a
   disproved approach).
4. **Task branches**: list task worktrees (`git worktree list`) and
   `task/{slug}/*` branches, and ask before removing them. `git worktree
   remove {path}` refuses a dirty worktree — leave those and report them.
   Unmerged task branches need `git branch -D`, which the git guard blocks
   until the user authorizes it (`AGENT_HARNESS_ALLOW_DESTRUCTIVE_GIT`); never
   set that yourself.
5. **Plan branch**: keep `plan/{slug}` as the record (default), or delete it
   after explicit confirmation — locally from another branch, and its remote
   copy (`git push origin --delete plan/{slug}`) only if it was pushed and the
   user confirms that too. To ship part of the plan anyway, use
   `--to complete` instead, with the unfinished tasks recorded as dropped in
   `## Decisions`.

### Step 5: Report

- Plan slug and title
- Transition: {current} → {target}, and the reason (cancelled)
- What the completion step checked, and anything left pending (manual
  criteria, reproduction check)
- Plan branch, push status, PR or compare URL (complete); task branches
  removed or kept and the plan branch's fate (cancelled)
- Recovery: `git log --all -- .plans/{slug}/`

## Output

- `complete`: the completion step run on `plan/{slug}`, the archive commit
  (`.plans/{slug}/` and its `.plans/README.md` row removed), then the one plan
  PR into the base branch (or compare URL)
- `cancelled`: the status and reason committed on `plan/{slug}`, task
  branches and worktrees handled as you chose, the plan branch kept or
  deleted; no PR

## Examples

### Complete a finished plan
```text
/transition-plan due-date-reminders --to complete
→ 5/5 tasks merged into plan/due-date-reminders, reviews passed; full suite green
  on the plan branch; success criteria checked (1 manual check pending); archive
  commit; push confirmed; plan PR #58 opened into main
```

### Completion blocked by an unmerged task
```text
/transition-plan due-date-reminders --to complete
→ Not yet: task/due-date-reminders/task-05-e2e-reminder-flow is complete but its
  review is pending. Run /execute-task due-date-reminders/task-05-e2e-reminder-flow
  to finish the review and merge it, then rerun.
```

### Cancel a plan
```text
/transition-plan offline-sync --to cancelled --reason "Superseded by the sync-engine plan"
→ status and reason committed on plan/offline-sync; one unmerged task branch
  kept (deleting it needs your authorization); plan branch kept as the record;
  no PR
```
