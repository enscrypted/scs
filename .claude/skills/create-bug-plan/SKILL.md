---
name: create-bug-plan
description: >-
  Creates a git-native bug fix plan from an issue or a bug description. First
  investigates and records severity, root cause with file and line evidence,
  origin, feature history, the test gap, confidence, and affected systems;
  then generates two to five fix tasks with a mandatory regression test,
  commits them on the plan branch plan/{slug}; fixes merge into it and ship in
  one plan PR at completion. Use for non-trivial bugs; use add-defect for bugs
  in an active plan's own deliverables.
---

# Create Bug Plan

## Context Required

HIGH-CONTEXT: AGENTS.md, the KB index, the relevant code and its history, the
issue (when there is one).

## Triggers

### Automatic
- None (manual only)

### Manual
- `/create-bug-plan [issue reference, URL, or description]`
- "create a bug plan", "investigate and plan this bug", "plan this bug fix"

## Required References

Read `references/workflow.md` before investigating — it is the authoritative
procedure (severity, investigation, affected systems, git, the issue
summary). Plan states, words and git rules:
`../create-plan/references/plan-lifecycle.md`. Load templates only when writing
the artifact:

| Artifact | Template |
|---|---|
| Investigation | `references/bug-investigation.md` |
| Repo plan overview | `references/bug-overview.md` |
| Task | `references/bug-task.md` |
| Task status | `../create-plan/references/plan-task-status.md` |

## Instructions

### Step 1: Gather and triage
Read the issue and every comment (or ask for the details), resolve the base
branch, and classify severity P0–P3 (workflow Step 1b). Only P0 takes
the hotfix track.

### Step 2: Investigate
Check the KB, then follow the real code path (workflow Steps 2–2e): root cause
with file:line evidence, origin analysis, feature history, test gap,
affected-systems assessment, confidence.

### Step 3: Confidence and review gate
Low confidence → stop, no tasks. Medium → present the uncertainty and get
confirmation. Always present the investigation and confirm the base branch
before creating any plan file.

### Step 4: Design tasks
A shared slug, then dependency-ordered tasks with explicit file ownership: one
minimal fix and one regression test always; consumer verification and data
cleanup when they apply.

### Step 5: Write the plan
Cut the plan branch `plan/{slug}` from `origin/{base}` first, then write
`.plans/{slug}/` (overview, investigation, tasks) and update
`.plans/README.md`.

### Step 6: Commit (no PR yet)
Stage the plan files by name, run `pre-commit-check`, then a plain
`git commit -m`. Push only if you confirm. No PR now: fix tasks run on
`task/{slug}/…` branches, merge into the plan branch after review, and the
completion step opens the single plan PR.

### Step 7: Issue summary and report
Write `## Summary for the issue` into `investigation.md`, offer to post it,
and report with the next `execute-task` command.

## Investigation Gates

The investigation is incomplete without:

- Severity, reach (users/installs), data-corruption risk, and workaround.
- The original hypothesis confirmed or disproved, with file and line evidence.
- The origin commit/PR (or an explicit "predates tracked history" note).
- The original requirement and material changes to it.
- The existing test inventory, the precise gap, and the red-green regression
  test design.
- Affected systems, and whether the root cause is in this repo.
- Root-cause confidence and what would raise it.

**P0 exception:** feature history and the affected-systems assessment may be marked
`deferred (P0)` and backfilled after the hotfix ships; every other gate still
applies.

Never name a person as the cause of a bug. Reference commits, PRs and issues.

## Task Gates

Every plan has one minimal fix task; one regression task that fails before and
passes after the fix; consumer verification when behavior crosses an interface;
a data-cleanup task (dry run first, your explicit go-ahead before real data)
when bad data exists; documentation/KB disposition; explicit success criteria;
kill criteria; and a revert plan (trigger and steps). A root cause outside this
repo is reported, not planned here: the fix gets its own plan in the repo that
owns the code.

## Exception Protocol

Stop and report instead of inventing details when:

- root-cause confidence is Low;
- a required repository, the reproduction, or the issue history is unavailable;
- a Medium-confidence investigation has not been confirmed;
- a push has not been explicitly confirmed immediately beforehand;
- the base branch cannot be resolved (lifecycle section 6).

If shell access fails, report the exact remaining git commands. Never silently
leave plan files uncommitted. A quick, obvious one-file fix needs no plan.

## Output

- `.plans/{slug}/` with `overview.md`, `investigation.md`, and two to five task
  directories; updated `.plans/README.md`
- A commit on `plan/{slug}` (pushed only after confirmation); the plan PR
  comes later, from the completion step
- An issue summary (posted after confirmation, or ready to paste) and a report
  with the first `execute-task` command
