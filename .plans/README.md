# Development Plans

Git-native development plans for this repository. Each plan is a directory with
an overview, tasks, and per-task status files. The full rules (states, who
changes them, branches, archive) live in the lifecycle spec linked under
Status below; this page is the short version.

## Plans

<!-- One row per plan, added by create-plan / create-bug-plan and removed when
     the plan is archived. No status column: task status lives only in each
     task's status.md, so parallel branches never edit the same line. -->

| Plan | Type | Objective | Created |
|------|------|-----------|---------|

## How It Works

### Lifecycle

1. **Create**: `/create-plan` (or `/create-bug-plan`) writes the plan on its
   plan branch `plan/{slug}`, cut from the base branch; you review and freeze
   it there. No PR yet.
2. **Define contracts**: `/manage-contracts` records shared interfaces before
   parallel work starts.
3. **Execute**: `/execute-task {plan}/{task}` runs one task on its own task
   branch; `/execute-plan {plan}` runs the remaining tasks in dependency waves.
4. **Review, then merge locally**: each task is reviewed by an agent that did
   not write it (a fresh-context reviewer plus a cross-agent reviewer), at most
   3 rounds; once it passes, its task branch merges into the plan branch
   (`--no-ff`) and is deleted. Tasks never open PRs.
5. **Complete**: when every task is merged into the plan branch, the
   completion step verifies the integrated result, captures reusable knowledge
   with `/document-solution`, removes the plan directory in a final archive
   commit, and opens **one PR** from `plan/{slug}` to the base branch. Merging
   it is yours. Git history keeps the plan: `git log --all -- .plans/{slug}/`.
   Rerun it with `/transition-plan {slug} --to complete`;
   `/transition-plan {slug} --to cancelled` abandons a plan (nothing merges).

### Status

Task status lives only in each task's `status.md`; the overview's `**Status**`
line and this index carry no per-task state. The valid status words and who may
change them are defined once in the harness's lifecycle spec:
`.agent-harness/skills/create-plan/references/plan-lifecycle.md` (also synced to
`.claude/skills/create-plan/references/` and `.agents/skills/create-plan/references/`).

### Directory Structure

```text
.plans/
  README.md                       # this file
  {plan-slug}/
    overview.md                   # outcome, scope, kill criteria, verification, DAG
    run-log.md                    # one row per execute-task run
    contracts/{contract-name}.md  # shared interfaces between parallel tasks
    task-01-{slug}/               # flat layout; larger plans use phase-N/task-NN-{slug}/
      task.md                     # objective, steps, file ownership, criteria
      status.md                   # state, review, history, adaptations
```

### Branches

- Plan: `plan/{plan-slug}`, e.g. `plan/user-auth` — plan files plus every
  merged task; the only branch that becomes a PR
- Tasks: `task/{plan-slug}/{task-path}`, e.g. `task/user-auth/task-01-db-schema`
  — cut from the plan branch, merged back locally after review, then deleted

Nothing is committed directly on the base branch; merging the plan PR is
always yours.

### Parallel Execution

Tasks in the same wave (no dependencies between them) can run in parallel, each
in its own worktree. Every task lists the files it owns, and shared contracts
fix the interfaces, so parallel work integrates cleanly. Respect any
parallelism cap in `AGENTS.md`.

### Skills

- `/create-plan`, `/create-bug-plan`: create a plan
- `/execute-task`, `/execute-plan`: run tasks
- `/add-defect`: record a defect found during the plan
- `/manage-contracts`: define or amend shared interfaces
- `/transition-plan`: complete a plan (opens the plan PR) or cancel it
- `pre-commit-check`: runs before every task commit
