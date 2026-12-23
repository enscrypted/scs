---
name: execute-task
description: >-
  Executes one task from a development plan: loads context, runs pre-flight
  checks against the plan branch, creates or resumes the task branch (the only
  step that marks a task in-progress), implements with the adaptation and
  bug-discovery protocols, verifies, commits, runs the fresh-context and
  cross-agent review loop, and merges the reviewed task branch locally into the
  plan branch. Opens the single plan PR when it finishes the last task. Logs
  every run to the plan's run log. Use when working on a specific plan task.
---

# Execute Task

## Context Required
HIGH-CONTEXT: plan overview, the task's `task.md`/`status.md`, dependency
status files, and AGENTS.md.

States, words, branch rules and the completion step:
`../create-plan/references/plan-lifecycle.md`. Review:
`references/review-loop.md`. Unattended behavior:
`../execute-plan/references/unattended.md`.

## Triggers

### Automatic
- None (manual only; `execute-plan` invokes it per task)

### Manual
- `/execute-task {plan-slug}/{task-path} [--unattended]`
- "work on {task-path} from {plan}", "pick up {task-path} from {plan}"

## Modes

- **Standalone** (default): you run it in your session. It asks where this
  skill says ask, runs the review loop itself, merges the reviewed task branch
  into the plan branch, and runs the completion step after the last task.
- **Delegated** (`--delegated`, set by `execute-plan` for implementer agents):
  never prompts — every ask-step halts per `unattended.md`. It implements,
  verifies and commits on its task branch, then stops: no review loop, no
  merge, no push, no completion step (the orchestrator runs those).
- **Unattended** (`--unattended` or headless): standalone flow under the
  stopping rules in `unattended.md` — including local merges of reviewed
  tasks, but never a push or a PR.

Every run appends one row to `.plans/{slug}/run-log.md` (header in lifecycle
section 7): start time (UTC), mode, task path, result, halt reason.

## Instructions

### Step 1: Load context

Read `.plans/{slug}/overview.md`, the task's `task.md` and `status.md`, and
`investigation.md` if present (a bug plan: root cause, severity, test gap) —
from the plan branch (`git show plan/{slug}:.plans/{slug}/…`) unless you are
already on the task branch. `complete`/`adapted` → report and stop.
`in-progress` → resume (standalone attended: ask resume or restart).

### Step 2: Pre-flight

1. **Working tree.** On the task branch with uncommitted work → resume. On
   another branch with uncommitted changes → stop and ask (or use a worktree:
   `git worktree add {path} …`). Never stash or discard someone's work.
2. **Plan branch.** `plan/{slug}` must exist locally. If only
   `origin/plan/{slug}` exists, `git switch --track -c plan/{slug}
   origin/plan/{slug}` (then return to where you were). Neither → the plan was
   never created here or is already merged: report and stop. Resolve `{base}`
   (lifecycle section 6) for the report and the completion step.
3. **Issue.** If `**Issue**` is set, read the description and every comment
   (`gh issue view {n} --comments` for GitHub; otherwise ask for the text).
4. **Dependencies.** Each `Depends On` task must be `complete`/`adapted` with
   review `passed`/`waived` **on the plan branch**:
   `git show plan/{slug}:.plans/{slug}/{dep}/status.md`. A dependency that is
   done but not yet reviewed and merged does not count — there is no stacking.
   Not ready → report the blocker and stop.
5. **Open defects.** Read the plan branch's Defects table. A defect whose
   `Blocks` names this task and is not yet `complete`/`adapted` (with review
   `passed`/`waived`) on the plan branch blocks it: if the task branch exists,
   record "Blocked on {defect-task-path}" in its `status.md`, set `blocked`,
   commit it on the task branch (Step 8 rules), log the run row, and stop.
   Name the defect to run first.
6. **Stale state.** A `not-started` task whose task branch exists, or an
   `in-progress` task with no task branch, gets investigated before anything
   else.
7. **Read** the docs and contracts `task.md` references (a `draft` contract:
   lifecycle section 4), the existing tests for the area, and the KB.
8. **Resuming a blocked task** whose blocking defect has merged into the plan
   branch: after Step 3, `git merge plan/{slug}` into the task branch to pick
   up the fix (conflicts resolved on the task branch, lifecycle section 6 step
   1; no rebase), then move the blocker line into Status History.

### Step 3: Create or resume the task branch, mark in-progress

The task branch is cut from the current tip of the plan branch (lifecycle
section 6):

```bash
b="task/{slug}/{task-path}"
if git show-ref --verify --quiet "refs/heads/$b"; then
  git switch "$b"
else
  git switch -c "$b" --no-track plan/{slug}
fi
```

If `plan/{slug}` is checked out in another worktree, that is fine — create the
task branch from it; never switch that worktree. If the task branch is checked
out in another worktree, work there instead.

Then — and only here — mark the task `in-progress` in `status.md` (Agent,
Branch, Status History row). If the overview `**Status**` is still
`not-started`, change that one line to `in-progress`.

### Step 4: Check file ownership

Modify only files in the task's File Ownership table. A file under Do NOT
Modify gets a stub or interface and a note in `status.md`.

### Step 5: Implement

When sources disagree: **issue/spec > architecture docs > task file**.

- **Adapt within the task** — a different path to the same outcome, a minor
  requirement change, a better existing pattern. Record each deviation in
  `status.md` Adaptations.
- **Escalate (mark `blocked`)** — scope changed, a new unplanned dependency, a
  file-ownership conflict, a kill criterion tripped (also ask whether to cancel
  the plan), or a blocking bug (Step 5a).

Write the tests and KB/doc updates `task.md` asks for as part of this task.
Unattended/delegated: adaptation narrows to mechanical equivalents; anything
needing judgement halts.

### Step 5a: Bug Discovery Protocol

| Situation | Action |
|---|---|
| Small bug in code you are changing | Fix inline with a regression test; record it as an adaptation |
| A bug that blocks this task | Add a defect task (below); this task goes `blocked` |
| Pre-existing, not blocking | Note it in `status.md` and the report; the session that merges this task adds the Defects row marked `not tasked` on the plan branch (shared tables are single-writer), with an issue reference (create the issue only if you agree; unattended: record it in the run summary); continue |
| Unrelated to the plan | An issue only (same rule); continue |

**Adding a blocking defect:**

- **Standalone:** on this task branch, add the blocker to `status.md`, set
  `blocked`, append the run-log row, and commit the work in progress (Step 8
  rules). Then switch to the plan branch (or use the checkout that has it) and
  run `add-defect` Steps 3–5 with `Found During` = this task and `Blocks` =
  this task, using the shared schema `../create-plan/references/defect-task.md`.
  The defect is committed on the plan branch; its fix runs next as
  `/execute-task {slug}/{defect-task-path}` on its own task branch. This task
  resumes after that merges (Step 2.8).
- **Delegated:** you cannot commit on the plan branch. Write the blocker and
  the full defect description (what breaks, reproduction, severity guess) into
  `status.md`, set `blocked`, commit on the task branch, log a `halted` run
  row, and stop. The orchestrator runs `add-defect` on the plan branch.

Bugs you or a reviewer find use `/add-defect` directly; both paths emit the
same schema.

### Step 6: Verify

1. Run the project's tests (AGENTS.md test command) and the tests this task
   added; record any intentional gap in `status.md`.
2. Run `pre-commit-check`.
3. Check every completion criterion in `task.md`. When one needs a live run
   (device, simulator, browser, API) and `.qa/config.md` front matter has
   `evidence: on`, run `capture-evidence {slug}/{task-path}`; otherwise mention
   the skill exists. Evidence stays local; nothing is uploaded.
4. KB: update affected docs; run `document-solution` for a new non-obvious
   pattern and `check-kb-index` when KB files changed; re-run
   `pre-commit-check` on them.
5. **Bug plans** (`investigation.md` exists): the regression test fails before
   the fix and passes after (red-green, recorded); the fix matches the
   investigation's root cause; consumers of changed behavior are checked; P0/P1
   need the test output under `status.md` Artifacts.

### Step 7: Update status

`status.md`: `complete` (or `adapted`, which requires an Adaptations entry),
`**Review**: pending`, timestamp, Status History row, Artifacts. Append the
run-log row (`complete`/`adapted`). Do not edit the overview's tables or
`.plans/README.md` — they carry no per-task status.

### Step 8: Commit

Stage the owned files plus plan bookkeeping by name, run `pre-commit-check`,
then commit with a plain message — no paths after it:

```bash
git add {owned files} .plans/{slug}/{task-path}/status.md .plans/{slug}/run-log.md
# run pre-commit-check now, as its own step
git commit -m "plan({slug}): {task title}"
```

Add `.plans/{slug}/overview.md` only if Step 3 changed its Status line. Never
`git add -A`, `git add .`, or a whole directory.

### Step 9: Review loop (standalone and unattended)

Run `references/review-loop.md` on `git diff plan/{slug}...HEAD`: the
fresh-context reviewer plus the cross-agent reviewer for AI-written code, in
parallel, at most 3 rounds, fix rounds by fresh implementer agents with new
commits. `passed` → set `**Review**: passed`, commit `status.md` (Step 8
rules). Escalated → task `blocked`, report the open findings and options,
stop. Delegated mode skips this step; `execute-plan` runs it after the wave.

### Step 10: Merge into the plan branch (standalone and unattended)

Follow lifecycle section 6, "Merging a task into the plan branch". No
confirmation is needed — the merge is local and the plan PR is your gate:

1. If the plan branch moved since this branch was cut, `git merge plan/{slug}`
   here and resolve any conflict on this branch (plan bookkeeping by the
   lifecycle's mechanical rules); stage the resolved files by name, run
   `pre-commit-check`, `git commit --no-edit`.
2. If that brought changes, re-run the tests and `pre-commit-check`; if
   resolving changed code, run one more review round (it counts toward the cap).
   A conflict that needs a judgement call: attended, ask; unattended, halt.
3. From the plan branch's checkout (`git switch plan/{slug}` when no other
   worktree has it checked out):
   `git merge --no-ff -m "plan({slug}): merge {task-path}" task/{slug}/{task-path}`.
4. `git worktree remove {path}` if the task had one, then
   `git branch -d task/{slug}/{task-path}`.

Nothing is pushed here; task branches stay local. Delegated mode skips this
step.

### Step 11: Completion step (standalone only)

If every task in the plan is now merged into the plan branch as
`complete`/`adapted`, run the completion step in lifecycle section 8 — for
bug plans, `references/bug-plan-completion.md`. It verifies the integrated
plan branch, archives the plan there, and (attended, after confirming the
push) opens the one plan PR into `{base}`. Unattended runs stop before the push
and list it in the summary.

### Step 12: Report

Result (with any deviations), the merge commit on `plan/{slug}` (or the task
branch when it stopped before merging), files changed, verification and review
results, KB outcome, newly ready tasks, the completion status and plan PR or
compare URL if Step 11 ran, and the next task to run.

## Exception Protocol

- No plan exists: use `create-plan` or just do the work; do not invent a plan
  directory.
- A one-line fix discovered mid-task in code you own: Step 5a "fix inline", not
  a defect task.
- The review loop may be waived only by you, with the reason recorded
  (`**Review**: waived`).
- Never commit task work directly on the plan branch, and never commit on or
  push to the base branch.

## Output

- Task branch with the implementation, tests, `status.md`, run-log row
- After a passed review: a `--no-ff` merge of it into `plan/{slug}` and the
  task branch deleted (standalone/unattended)
- Completion step and the plan PR (or compare URL) when this was the last task
  (standalone)
- Report as in Step 12

## Examples

User: "/execute-task due-date-reminders/task-02-reminder-scheduler"

Agent: pre-flight passes (task-01 is `complete`, review `passed` on
`plan/due-date-reminders`); cuts `task/due-date-reminders/task-02-reminder-scheduler`
from the plan branch, marks it in-progress, implements, tests pass,
`pre-commit-check` clean, commits; review round 1 (reviewer agent + Codex
read-only) finds one blocking race condition; a fresh implementer fixes it in a
new commit; round 2 passes. The plan branch has not moved, so it merges
`--no-ff` into `plan/due-date-reminders` and deletes the task branch. Reports
task-03 is now ready; nothing pushed.
