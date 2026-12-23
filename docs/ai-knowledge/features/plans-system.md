---
last_updated: 2026-12-23
owner: agent-harness
scope: Entry point for the git-native development plan workflow (.plans/)
---

# Plans System (`.plans/`)

Context: read this when creating, executing, or reviewing a structured
development plan. Keywords: plan, task, wave, status.md, contract, defect,
archive.

Active plans live in `.plans/{plan-slug}/`. A plan states its outcome, kill
criteria and verification strategy before implementation, keeps task status in
Git (one `status.md` per task), and records adaptations instead of silently
diverging from the approved intent. `.plans/README.md` is the index.

Use the skills rather than editing plan state by hand:

- `create-plan` or `create-bug-plan` creates the plan on its plan branch
  `plan/{plan-slug}`; you freeze it.
- `execute-task` runs one task on its task branch
  `task/{plan-slug}/{task-path}` with preflight and verification gates; it is
  the only step that marks a task `in-progress`.
- `execute-plan` runs the remaining dependency graph in waves, one worktree per
  parallel task.
- `add-defect` records a defect found while the plan runs.
- `manage-contracts` owns the interface contracts between parallel tasks.
- `transition-plan` completes a finished plan (archive commit, then the one
  plan PR), or cancels one.

Every AI-authored task is reviewed by an agent that did not write it (a
fresh-context reviewer plus a cross-agent reviewer), at most 3 rounds before
the open findings come back to you. A task that passes merges locally into the
plan branch; tasks never open PRs.

The full rules (status words, who changes them, branches, archive) are in the
lifecycle spec: `.claude/skills/create-plan/references/plan-lifecycle.md` (the
same file is under `.agents/skills/` and `.agent-harness/skills/`). Parallel
waves are capped by `Max parallel tasks` in `AGENTS.md` (default 5).

Plans are per repo: a plan, its contracts and its run log all live in that
repo's `.plans/{plan-slug}/`. A finished plan is removed by an archive commit
on its plan branch, which then goes to the base branch as one PR (git history
keeps the plan).
