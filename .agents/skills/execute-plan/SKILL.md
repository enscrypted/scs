---
name: execute-plan
description: >-
  Executes the remaining tasks of a development plan in dependency waves.
  Delegates each ready task to an implementer role agent in its own isolated
  worktree on a task branch cut from the plan branch, verifies every completion
  claim from the task branch itself, runs the fresh-context and cross-agent
  review loop, merges reviewed tasks locally into the plan branch one at a
  time, enforces phase gates, opens the single plan PR at the end, and logs
  every run. Supports --unattended runs behind a machine-verified eligibility
  check with halt-don't-improvise stopping rules. Use to run all remaining
  tasks in a plan.
---

# Execute Plan

## Context Required
HIGH-CONTEXT: the whole `.plans/{slug}/` directory and AGENTS.md.

States and git rules: `../create-plan/references/plan-lifecycle.md`.
Unattended rules: `references/unattended.md`. Review:
`../execute-task/references/review-loop.md`.

## Triggers

### Automatic
- None (manual only)

### Manual
- `/execute-plan {slug} [--unattended] [--sequential]`
- "run the plan", "execute the remaining tasks in {plan}"
- "run the plan unattended" / "run it overnight" (→ `--unattended`)

## Instructions

### Step 1: Load plan state

1. Resolve `{base}` (lifecycle section 6). The plan branch `plan/{slug}` must
   exist locally (`git switch --track -c plan/{slug} origin/plan/{slug}` if it
   exists only on the remote). Your checkout — the orchestrator's — holds the
   plan branch for the whole run: `git switch plan/{slug}` with a clean working
   tree (uncommitted changes → stop and ask).
2. Read every task's `status.md` from the plan branch — it shows merged work.
   A task branch that still exists (`git branch --list 'task/{slug}/*'`) means
   that task is unfinished, unreviewed, or unmerged; read its own copy
   (`git show task/{slug}/{task-path}:.plans/{slug}/{task-path}/status.md`) to
   see which.
3. Categorize: merged `complete`/`adapted` (skip), `in-progress` (an agent may
   own it — do not reschedule; report it), complete but not merged (review and
   merge it in Step 4 before new work), `blocked` (wait), **ready** (lifecycle
   section 2).
4. Each ready task must have concrete `Testing` and `Documentation / KB
   Updates` sections; tighten vague ones before scheduling (unattended: exclude
   and log a halt).
5. Warn when the plan has more than 15 tasks or 4 phases.
6. `--unattended`: run the eligibility check in `references/unattended.md`
   now; refuse to start when ineligible.

### Step 2: Build waves

- **Wave 1**: every ready task. **Wave N**: tasks that become ready after the
  previous waves have merged into the plan branch.
- **Parallelism cap**: the `Max parallel tasks` value in `AGENTS.md` if set,
  else 5 (3–5 is the right size). Some project types should run lower: a Unity
  project imports a separate `Library/` per worktree (minutes and gigabytes
  each) and the editor locks a project that is open, so stack templates such as
  `AGENTS.unity.md` set a lower cap. Extra ready tasks queue for the next wave.
- There is no stacking: a task waits until every dependency is reviewed and
  merged into the plan branch (lifecycle section 6).

Present the plan and ask once:

```text
Execution plan: {slug}   (plan branch: plan/{slug}, base: {base}, cap: {N})
Done:     task-01, task-02
Wave 1:   task-03, task-04   (parallel, own worktrees)
Wave 2:   task-05            (after wave 1 merges)
Waiting:  task-06            (blocked: {reason})
Each task works on task/{slug}/{task-path}, is reviewed, then merged locally
into plan/{slug}. Nothing is pushed.
Proceed? (y/n)
```

That confirmation authorizes the wave's task branches, worktrees, review
rounds and local merges. `--unattended`: do not ask; write the wave plan at the
top of `run-log.md` and proceed.

### Step 3: Run a wave (parallel role agents)

Every task in the wave branches from the same plan branch tip. In one turn,
delegate each task to the **`implementer` role agent by name** — never a
generic agent: the role's model and effort tier must apply, and the subagent
guard blocks generic agents without a model. Each agent gets its own isolated
worktree:

- **Claude Code:** the `Agent` tool with the `implementer` agent type,
  `isolation: "worktree"`, `run_in_background: true`. The harness names that
  worktree's branch itself, so the brief tells the agent to run
  `git switch -c task/{slug}/{task-path} --no-track plan/{slug}` inside it first (or
  `git switch task/{slug}/{task-path}` when the task branch already exists).
- **Codex / Cursor:** create one worktree per task on its task branch
  (`git worktree add --no-track -b task/{slug}/{task-path} ../{repo}-{task-id} plan/{slug}`,
  or without `-b` for an existing task branch), then "have the implementer
  agent run …" (Codex) or `/implementer …` (Cursor) in it, one per task; tell
  it to wait for all of them.

Brief each one (a `promptcraft` brief): "Run `execute-task {slug}/{task-path}
--delegated` (add `--unattended` if this run is) on branch
`task/{slug}/{task-path}` cut from `plan/{slug}`. Commit on the task branch
only; do not push, merge, or touch the plan branch. Decisions already made:
{…}. Files other in-flight tasks own: {…}. Return: result, branch, worktree
path, halt reason if any." If a worktree needs harness scripts, run
`git submodule update --init` in it first.

Wait for every agent to finish; background agents report on completion — do
not poll.

**Treat each report as a claim.** The agent wrote `status.md` in its own
worktree, so read the committed copy from the task branch (worktrees share
refs; nothing needs fetching):

```bash
git show task/{slug}/{task-path}:.plans/{slug}/{task-path}/status.md
git log --oneline plan/{slug}..task/{slug}/{task-path}
```

No such branch, or no commits beyond the plan branch → the task is not
complete, whatever the report says. Uncommitted changes left in its worktree
are not part of the claim.

### Step 4: Review and merge the wave

For each task whose committed status is `complete`/`adapted`, run
`../execute-task/references/review-loop.md` against its task branch
(`git diff plan/{slug}...task/{slug}/{task-path}`): a fresh-context
`reviewer` plus the cross-agent reviewer (AI-written code always gets both),
reviews of different tasks in parallel, fix rounds by **fresh** implementer
agents in the task's worktree, new commits only, at most 3 rounds. On
`passed`: commit `**Review**: passed` to the task branch. On escalation: the
task goes `blocked` and the findings go into the wave report; it does not
merge.

Then merge the passed tasks **one at a time, in wave order**, into the plan
branch (lifecycle section 6, "Merging a task into the plan branch"):

1. In the task's worktree: if the plan branch moved (an earlier task of this
   wave merged), `git merge plan/{slug}`; resolve conflicts there — plan
   bookkeeping by the lifecycle's mechanical rules — stage the resolved files
   by name, run `pre-commit-check`, `git commit --no-edit`.
2. If that brought changes, re-run the tests and `pre-commit-check` in the
   worktree; if resolving changed code, run one more review round (counted
   toward the cap). A conflict that needs a judgement call: attended, ask;
   unattended, halt that task (`halted` row, question in its `status.md`
   blocker) and go on with the next.
3. In your checkout (on `plan/{slug}`):
   `git merge --no-ff -m "plan({slug}): merge {task-path}" task/{slug}/{task-path}`.
4. `git worktree remove {path}`, then `git branch -d task/{slug}/{task-path}`.

A delegated agent that halted on a blocking bug left the defect description in
its `status.md`: run `add-defect` on the plan branch for it (Step 6).

### Step 5: Sequential fallback

Without subagents, or with `--sequential`: run `execute-task {slug}/{task-path}`
(standalone mode) for each ready task in order — it reviews and merges each
task itself — re-reading status from the plan branch after each.

### Step 6: Blockers

Attended: show each blocker with options — resolve it now, mark the task
`adapted` with a recorded reason, add a defect (`add-defect`, committed on the
plan branch), or stop the run. Unattended: never skip, adapt, or abort
silently — log a `halted` row, write the question into the task's `status.md`
blocker (committed on its task branch), and continue with tasks that do not
depend on it.

### Step 7: Phase gate

Before the next wave or phase, all must hold:

1. Every task of the phase is merged into the plan branch as
   `complete`/`adapted` with review `passed`/`waived`.
2. Required tests were added and ran; any gap is documented and accepted by you.
3. The project's test command passes on the plan branch tip after the wave's
   merges (or failures are understood and tracked as defects).
4. No task needed by the next wave is `blocked`.
5. Contracts are still accurate; a contract the next wave consumes is `frozen`
   (or meets the build-ahead rule).
6. KB/doc updates for the phase are done or tracked.

A failed gate: report it and wait (unattended: halt the dependent tasks).

### Step 8: Completion

When every task is merged into the plan branch as `complete`/`adapted`, run the
completion step (lifecycle section 8; bug plans
`../execute-task/references/bug-plan-completion.md`): verify the integrated
plan branch, archive the plan on it, then — attended, after confirming the push
— push `plan/{slug}` and open the one plan PR into `{base}` (or print the
compare URL). Unattended runs stop before the push and PR and list them in the
summary.

Report: tasks complete / adapted / blocked / halted; merge commits on the plan
branch; review results; test and KB status; halts with their questions; the
plan PR or the remaining step; next steps.

## Exception Protocol

- One remaining task: run `execute-task` directly.
- Tasks in the same phase that turn out to share files: run them sequentially
  and fix the plan's ownership tables.
- Never commit on, merge into, or push to the base branch, and never deploy
  from this skill. Merging the plan PR is yours.

## Output

- Every schedulable task executed, halted, or reported blocked
- `run-log.md` rows for every task run
- Reviewed tasks merged into `plan/{slug}` (one `--no-ff` merge each), their
  worktrees and branches removed; unreviewed or escalated ones left on their
  task branches
- Phase-gate results and a summary report
- The plan PR (or compare URL) once the last task merged (attended)

## Examples

User: "/execute-plan due-date-reminders"

Agent: 5 tasks, 2 merged. Wave 1 = task-03, task-04 (cap 5). User confirms. Two
implementer agents run in worktrees on `task/due-date-reminders/task-03-…` and
`task/due-date-reminders/task-04-…`; both commit. The task branches confirm
both `complete`. Review: task-03 passes round 1; task-04 needs one fix round
(fresh implementer), passes round 2. task-03 merges into
`plan/due-date-reminders`; task-04 first merges the moved plan branch (one
`run-log.md` conflict, both rows kept), tests pass, then merges. Phase gate
green on the plan branch tip. Wave 2 (task-05) runs and merges, the completion
step archives the plan on the plan branch, and after the user confirms the push
it opens the plan PR into the base branch.

User: "/execute-plan due-date-reminders --unattended"

Agent: eligibility passes (task-05 excluded: contract draft with no logged
build-ahead decision); writes `**Unattended**: eligible — verified
{YYYY-MM-DD}`; wave 1 runs without prompts; task-04 halts on an ambiguous
requirement (logged, blocker committed on its task branch); task-03 completes,
passes review and merges into the plan branch. Nothing is pushed. The summary
lists one question to answer and the remaining tasks.
