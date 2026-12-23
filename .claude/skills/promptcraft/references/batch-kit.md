# Batch Kit (plans and waves)

For a plan executed by many agents: one standing-rules file that every agent
reads, plus one short brief per batch. The shape comes from a large plan run
in waves of parallel agents. The rules below are the
agent-harness's standard ones; a user who wants something different (overnight
permissions, a different review flow) says so when asking for the kit, and the
kit records it as an explicit override.

**Unit of work:** 1 batch = 1 task (or issue) = 1 fresh agent = 1 task branch,
merged into the plan branch after review. One agent holding several unrelated
fixes does none of them with full attention; a batch is one mental model, one
reviewable diff, and small enough to hold in context. Tasks open no PRs: the
plan ships as one plan PR at completion
(`create-plan/references/plan-lifecycle.md` section 6).

## Where it goes

`.plans/<slug>/prompts/`, next to the plan. Files: `STANDING-RULES.md`, then `batch-<NN>-<slug>.md` per batch. Commit them
on the plan branch `plan/<slug>` (stage by name, `pre-commit-check`, plain
`git commit -m`) so the next agent, and you later, can see exactly what each agent
was told. Briefs point to the standing rules (`Read <path> before starting`);
paste them inline only when the target cannot read files.

## STANDING-RULES.md template

Fill the `<!-- CUSTOMIZE -->` parts from the plan, AGENTS.md and the user's
request. If a part cannot be filled from those, ask once (or, with
`--unattended`, leave it as a visible `TODO: <question>`); never invent values.
Delete sections that do not apply. Each section exists because its absence cost
a session on a real plan.

```markdown
# Standing rules — <plan slug>

Applies to every agent on this plan. Read it before starting your batch.

## Governing principle
<!-- CUSTOMIZE: the one test every scoping or design call is judged against,
with when and why it was decided. Two-sided if over- and under-doing are both
defects. -->

## Isolation
- Work in your own worktree on your task branch `task/<slug>/<task-path>`, cut
  from the plan branch `plan/<slug>`; never in the main checkout, which holds
  the plan branch and is used by the user and the orchestrator.
- Do not use `git stash`: worktrees share one stash ref, so a stash in one is
  visible and poppable in another. Commit to a scratch commit instead.
- Stay inside your batch's file list. If you need a file another batch owns,
  stop and ask.
<!-- CUSTOMIZE: per-batch resource offsets (ports, compose project names,
database names) so parallel stacks do not collide; bring your stack down when
done. -->

## Shared resources
<!-- CUSTOMIZE: disk/memory checks before builds, what is safe to reclaim, and
in what order. -->

## Evidence bar
1. Red first (behavior changes): run your regression test on the plan branch commit you started from
   and record the failure. Docs-only and config-only batches state the check
   that shows the change took effect instead.
2. Exercise the real path end to end (a real request, a real UI action), not
   only a mocked unit.
3. Name the production caller that reaches your change.
4. Green after; removing your call site makes it red again.
5. Record all of this in your status file. "Tests pass" alone is not a report.

## Asking vs proceeding
<interactive or unattended block from orchestrator-kickoff.md, plus:>
Stop and ask when a decision changes scope, adds a dependency, changes a contract
another batch depends on, needs a version bump, or the obvious fix is bigger
than the batch describes. Finding that the batch description is wrong about
something load-bearing is expected, not a failure; say so.

## Review and mutations
- Review and analysis agents are read-only.
- The owning agent runs any mutation, with a timeout and a restore path tested
  before the run. Bound every sweep.
- Review follows `execute-task/references/review-loop.md`: fresh-context
  reviewer plus cross-agent reviewer, at most 3 rounds, then escalate to the
  user. No PR bots. Review depth follows the orchestrator role's Delegation
  Rules.

## Delegation
- Mechanical sweeps and enumeration: the cheapest role that fits. Bounded
  tracing: a standard-tier role. Decisions and anything stated as fact: you.
- Ask subagents for the exact command and its raw output, and re-run the
  pivotal check yourself before acting on it.
- Fix rounds, review depth: the orchestrator's Delegation Rules.

## Status updates
- When your checks are green, commit on your task branch and set your task's
  `status.md` to `complete` (or `adapted` if you deviated) with
  `**Review**: pending`. Do not push, open a PR, or merge: whoever runs the
  review loop merges your branch into the plan branch once review passes.
  Status words follow the plan lifecycle spec
  (`create-plan/references/plan-lifecycle.md`).
- Put decisions, evidence, adaptations and what you left for others in your
  status file before handing back; the next agent starts with none of your
  context.
- Do not edit another batch's status file. If your work changes what a later
  batch must do, say so under Adaptations in yours, naming the batch.

## Tracker (optional; delete if the plan uses no issue tracker)
<!-- CUSTOMIZE: which issues to update, the terminal state for each kind of
batch, and the CLI or tool to use (for example `gh issue comment`). Read the
issue back after writing it. -->
```

## Batch brief template

```markdown
# Batch <NN> — <title>

Read `<path>/STANDING-RULES.md` first.

**Agent:** <role> (<tier>, <effort>)   **Issue:** <KEY, if any>   **Branch:** task/<slug>/<task-path> from plan/<slug>
**Resource offset:** <port offset / project name, if the plan uses them>

## Goal
<Two or three sentences: the defect or feature, and why it matters.>

## Files
- Yours: <list>
- Owned by in-flight batches (do not edit): <list with batch numbers>

## Known traps
- <verified fact with file:line that would otherwise cost a round>

## The distinguishing test
<The one test that separates a real fix from one that only looks fixed, e.g.
"a new call site with no explicit context is still gated".>

## Done when
- <checks>
- Status: each covered plan task's `status.md` (`.plans/<slug>/<task>/status.md`),
  updated per the standing rules; `execute-plan` reads these.

## Harness: <name>
<block from harness-blocks.md>
```

## Building a kit

Input: `batch-kit <plan-slug>`, resolved as `.plans/<slug>/` in the current
repo (missing → ask the user to check the slug). Task branches are cut from the
plan branch `plan/<slug>` (overview `**Plan branch**`); the base branch, for
the final plan PR, comes from the overview, else the AGENTS.md `Main branch`
row, else `origin/HEAD`.

1. Read the plan's tasks, dependencies and file ownership.
2. Group tasks into batches of one mental model each; record each batch's
   files and which in-flight batches own neighbouring files.
3. For each batch, verify the traps you list (open the file, run the check).
   Unverified traps go in as questions, not facts.
4. Write STANDING-RULES.md once; write the briefs; assign resource offsets
   from a single table and state each in its brief.
5. After each wave, fold what the agents found into the standing rules and
   the remaining briefs.
