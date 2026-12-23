---
name: create-plan
description: >-
  Creates a git-native development plan from a feature description. Frames the
  outcome (before/after, measure, hypothesis), checks it is coherent, explores
  the codebase, breaks the work into dependency-ordered tasks with file
  ownership, kill criteria and a verification strategy that a fresh reviewer
  agent confirms, then writes .plans/{slug}/ on the plan branch plan/{slug},
  where reviewed task branches later merge before one plan PR goes to the base
  branch. Use when starting a feature, project, or multi-step change.
---

# Create Plan

## Context Required
HIGH-CONTEXT: AGENTS.md, KB index, and the relevant code.

All states, status words, branch names and git rules come from
`references/plan-lifecycle.md`. Read it once per session before writing a plan.

## Triggers

### Automatic
- None (manual only)

### Manual
- `/create-plan [feature description]`
- "create a plan for…", "plan this feature", "break this into tasks"

## Instructions

### Step 1: Frame the plan

Ask **one plain question at a time** for decisions, in the user's own words. Do
not volunteer defaults or pre-filled answers unless the user asks ("give me a
default", "what are my options?"); then explain or propose. Group the clerical
fields into a single question:

- **Clerical (one grouped question):** working title, type (`product` |
  `technical` | `bug` — use `create-bug-plan` for bugs), issue reference
  (`PROJ-123`, `#123`, or none), optional target date, base branch (resolve
  per lifecycle section 6 and confirm).
- **Decision — Outcome:** "What is true before, and what is true after?" Then
  the measure (what signal shows it worked, where you read it) and a one-line
  hypothesis. If the Before/After cannot be stated crisply, the plan is not
  ready: say so and stop.
- **Decision — Scope:** what is explicitly out, and why.

If the issue reference is a GitHub issue and `gh` is available, read it with
`gh issue view {n} --comments`; otherwise ask the user to paste the relevant
description and comments.

### Step 2: Coherence check

Before going further, check the outcome fits its container: the title/slug, the
type, and the scope list. If the outcome has drifted from any of them — a slug about refactoring with an
outcome about a new user-facing feature — stop and flag it. Fix the title,
slug or scope, or get the user to confirm it is deliberate. Do not carry
an incoherent frame into task design.

### Step 3: Explore the codebase

1. Read `AGENTS.md` for conventions, constraints, risk areas, and any
   `Max parallel tasks` cap.
2. Check `docs/ai-knowledge/README.md` for relevant KB docs.
3. Read the code the change lands in and the patterns it should follow.
4. List files to create or modify, the tests/harnesses that cover the area, and
   the KB/docs that will need updates (or that a new pattern needs
   `document-solution`).

### Step 4: Break into tasks

1. **File ownership** — each task owns specific files; no two tasks in the same
   phase modify the same file. Record sibling-owned files under Do NOT Modify.
2. **Dependency order** — sequential work forms a chain; independent tasks can
   run in parallel.
3. **Right-sized** — one agent session each (roughly 1–20 file changes).
4. **IDs** — `task-01`, `task-02`, … paired with a unique task path such as
   `task-01-db-schema` or `phase-1/task-01-db-schema`.
5. **Quality and knowledge ownership** — every implementation task owns the
   tests that prove it and the KB/doc updates it triggers, or states why none
   are needed. If that makes a task too big, split it into ordered siblings;
   never leave verification as an unowned follow-up.

Populate each task from `references/plan-task.md`. Warn if the plan exceeds 15
tasks or 4 phases and suggest splitting it.

### Step 5: Kill criteria and verification strategy

- **Kill criteria:** 2–3 concrete, measurable tripwires — no vibes ("p99 above
  50 ms under the load test → the approach is wrong"). Mandatory.
- **Verification strategy:** map every success criterion to the test, harness,
  or manual check that proves it. Risk areas (auth, data migrations, money,
  external integrations, plus any `AGENTS.md` lists) get a real manual or
  end-to-end pass — no waiver.
- **Open questions:** give each a provisional answer so the plan can move.
  Unattended runs halt on any that touch a queued task.

### Step 6: Group into phases

Phase 1 = tasks with no dependencies; each later phase depends on earlier ones.
Five or fewer tasks → flat layout with no phases.

### Step 7: Fresh reviewer confirms verification

Delegate a review of the draft overview and task files to the `reviewer` role
agent with fresh context — never this session's own judgement. Brief: "Check
that every success criterion maps to a concrete check, every task owns its
tests and KB updates, risk areas have a real pass, kill criteria are
measurable, file ownership does not overlap within a phase, and the outcome
matches the tasks. Return blocking findings and suggestions." Where subagents
are unavailable, run a different harness's CLI read-only (see
`../execute-task/references/review-loop.md`) or ask the user to run the review
in a fresh session. Fix and re-review, at most 3 rounds; then bring the user the
open findings. Record the result under Verification Strategy.

### Step 8: Cut the plan branch and write the files

Cut the plan branch first, so plan files are never written on the base branch
(lifecycle section 6):

```bash
git fetch origin {base}
git switch -c plan/{slug} --no-track origin/{base}   # no remote: git switch -c plan/{slug} --no-track {base}
```

`--no-track` keeps `origin/{base}` from becoming the plan branch's upstream
(otherwise `git status` reports it "ahead" of the base and a bare `git push`
aims at the base); the first `git push -u origin plan/{slug}` sets the right
one. Task branches are cut the same way. If `plan/{slug}` already exists, the
slug is taken: pick another or resume that plan. If the checkout has unrelated uncommitted changes, use
`git worktree add --no-track -b plan/{slug} {path} origin/{base}` and work there.

Write:

- `.plans/{slug}/overview.md` from `references/plan-overview.md`
- per task: `task.md` (`references/plan-task.md`) and `status.md`
  (`references/plan-task-status.md`) under `.plans/{slug}/{task-path}/`
- `.plans/{slug}/contracts/{name}.md` from `references/plan-contract.md` when
  parallel tasks must agree on an interface before they start (status
  `draft`; freeze it with `manage-contracts` before the consuming wave)

### Step 9: Update the plans index

Add a row to `.plans/README.md` (create it from the harness template
`templates/plans-README.md` if absent):

```markdown
| [{Plan Title}]({slug}/overview.md) | {type} | {Objective} | {YYYY-MM-DD} |
```

### Step 10: Commit on the plan branch

1. Stage the files this skill wrote by name — never `git add -A`, `git add .`,
   or a bare directory:
   ```bash
   git add .plans/README.md .plans/{slug}/overview.md \
     .plans/{slug}/{task-path}/task.md .plans/{slug}/{task-path}/status.md  # …each file
   ```
2. Run `pre-commit-check` on the staged files.
3. Commit the checked index as is: `git commit -m "plan({slug}): create plan"`.
4. No PR now: tasks merge into `plan/{slug}` as they pass review, and the
   completion step opens the single plan PR (lifecycle section 8). Push only if
   you want a remote copy — ask immediately before `git push -u origin
   plan/{slug}`.

If any git command fails, report the exact remaining commands. Never leave
plan files silently uncommitted.

### Step 11: Report

Plan name, slug, type; outcome (before/after, measure); phases and tasks with
the parallel groups; kill criteria; verification strategy and the reviewer's
result; KB follow-up; the plan branch `plan/{slug}` (and whether it was
pushed); worktree path if one was created; next step (`/execute-plan {slug}`
or `/execute-task {slug}/{task-path}` — no merge needed first).

## Exception Protocol

- A one-file, obvious change needs no plan: just branch, fix, test, PR.
- Bugs go to `create-bug-plan`; a bug in an active plan's own deliverables goes
  to `add-defect`.

## Output

- `.plans/{slug}/` with `overview.md`, task directories, optional `contracts/`
- Updated `.plans/README.md`
- One commit on `plan/{slug}` (pushed only if you asked); no PR until the
  completion step
- A summary as in Step 11

## Examples

User: "/create-plan Add due-date reminders to tasks"

```text
.plans/due-date-reminders/
  overview.md                    (product, 2 phases, 5 tasks, plan/due-date-reminders)
  task-01-reminder-schema/       task.md, status.md (not-started)
  task-02-reminder-scheduler/
  task-03-notification-sender/
  task-04-settings-ui/
  task-05-e2e-reminder-flow/
```

Reports: "Plan `due-date-reminders` (product). Before: users miss due dates
because nothing reminds them. After: they get a reminder 24 h before. Measure:
share of tasks completed by their due date. Tasks 01–02 can run in parallel.
Verification strategy reviewed by a fresh reviewer agent (1 round, 2 fixes).
Committed on `plan/due-date-reminders` (not pushed). Next:
`/execute-plan due-date-reminders`."
