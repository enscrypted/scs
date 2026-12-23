# Create Bug Plan — Workflow

The detailed procedure behind `../SKILL.md`. Load it once the skill is
selected. Plan states, words and git rules:
`../../create-plan/references/plan-lifecycle.md`.

## Choosing the right response

```
Bug discovered
  │
  ├─ Reported from use (an issue, a user message, your own use)?
  │   ├─ Quick fix (one file, obvious cause, minutes)? → fix inline: branch,
  │   │   regression test, PR. No plan.
  │   └─ Otherwise, or it needs investigation → /create-bug-plan
  │
  ├─ Found while executing a plan task?
  │   ├─ In the code you are changing, small → fix inline as an adaptation
  │   ├─ Blocks your task → defect task (execute-task Step 5a)
  │   ├─ Pre-existing, not blocking → Defects row "not tasked" + an issue
  │   └─ Unrelated → an issue only; /create-bug-plan later if it matters
  │
  └─ Found by testing or review of a plan's deliverables?
      ├─ Regression in the plan's own work → /add-defect {plan-slug}
      └─ Pre-existing → an issue; triage separately
```

A plan's defect tasks are for bugs that plan must fix to meet its success
criteria. Everything else gets its own bug plan or an issue.

| Aspect | /create-plan | /create-bug-plan |
|---|---|---|
| First step | Explore the codebase | Investigate the root cause |
| Investigation | Context gathering | Mandatory written artifact |
| Regression test | Per task | Mandatory dedicated task |
| Size | 5–15 tasks | 2–5 tasks, flat layout |
| Kill criteria | Product/technical risks | Fix worse than the bug; wrong root cause |

## Step 1: Gather the report

- **Issue reference** (`#123`, `PROJ-123`, URL): read the description and
  every comment (`gh issue view {n} --comments` for GitHub; otherwise ask the
  user to paste them). Extract summary, reproduction steps, the reporter's
  hypothesis, related issues.
- **Description only**: ask what is broken, who is affected, how to reproduce,
  and what was already tried.
- **Base branch**: resolve per lifecycle section 6 and confirm.

### Step 1b: Severity

| Severity | Criteria | Workflow |
|---|---|---|
| **P0** | Data loss or corruption, a security exposure, or the app down/unusable for most users | Hotfix track: Steps 2, 2a, 2c, 2e; Steps 2b and 2d are marked `deferred (P0)` and backfilled after the fix ships. One fix task + one regression task. |
| **P1** | A core feature broken for many users, no workaround | Full investigation, expedited |
| **P2** | Degraded, a workaround exists, limited reach | Full investigation |
| **P3** | Cosmetic, an edge case, an easy workaround | Full investigation, lower priority; may batch with related fixes |

Classify from evidence, not labels: how many users or installs are affected,
whether bad data is being written, whether a workaround exists. Record it in
the overview `**Severity**`.

## Step 2: Investigate the root cause

1. Check `docs/ai-knowledge/README.md` for the area first.
2. Follow the code path from the reporter's hypothesis. For large searches,
   fan out to `researcher` role agents in parallel.
3. For each suspected issue record file and lines, what the code does versus
   what it should do, and why (the cause, not the symptom).
4. State plainly whether the original hypothesis was confirmed, partly right,
   or wrong.
5. List every consumer of the buggy path (modules, clients, jobs, files read
   elsewhere).

### Step 2a: Origin analysis (mandatory)

Use `git blame` and `git log -L`/`-S` on the affected lines to find the change
that introduced the behavior, then read that commit, its PR, and its issue.

**Tone**: this is history, not blame. Reference commits, PRs and issues — not
people. Every prior change was the best decision with the information
available then.

Classify (one):
- **Side effect of a prior change** — what that change solved, and how this
  bug followed from it.
- **Coverage gap** — the feature never handled this case: a *missing case*
  (the requirement existed) or an *edge case* (nobody anticipated it).
- **Evolved from a refactor** — behavior changed during a refactor or merge.
- **Pre-existing gap** — older than the feature or than tracked history.
- **Configuration/data issue** — the code is right; config or data is not.

### Step 2b: Feature history (mandatory except P0)

Trace how the affected feature evolved so the fix restores intended behavior
instead of patching a symptom:

1. From the origin commit, follow PR links and issue references backward
   (`gh pr view`, `gh issue view`, `git log --grep`, `gh search issues
   "{keyword}"`), oldest first.
2. Build a timeline: date, commit/PR/issue/plan, what changed (requirement,
   implementation, fix, workaround).
3. Read the comments on the key items: clarified requirements, open questions
   nobody answered, workarounds that quietly became permanent.
4. Find the **original requirement** — the source of truth for intended
   behavior — and any later change that deliberately altered it (the latest
   deliberate change wins). An undocumented requirement is itself a finding.
5. Check development plans: `.plans/` and deleted plans via
   `git log --all --diff-filter=D --name-only -- .plans/`. A plan's Out of Scope list often explains why a case
   was never handled.
6. Look for parallel investigations: other open issues, bug plans, or branches
   on the same area.

Record it all in `investigation.md`.

### Step 2c: Test gap (mandatory)

Find the tests that cover the buggy path. If they exist, explain why they
passed: mocks hiding real behavior, data that never triggers the case, wrong
assertions, happy path only, an integration gap, or a disabled test. If none
exist, say so. Then specify the regression test: preconditions, the triggering
action, the expected result, and why it would have caught this bug.

### Step 2d: Affected systems (automatic, except P0)

Name every system the bug or the fix touches: the code paths here, and anything
that consumes the changed behavior (an API response, an event, a file format,
a client app). For each, say whether it needs a change, a check, or nothing.
A consumer in this repo gets a verify-consumers task (Step 4). If the root
cause itself lies outside this repo, stop and say so: the fix belongs to a
plan in the repo that owns that code; this repo may still get a plan for its
own guard or workaround.

### Step 2e: Confidence (mandatory)

| Confidence | Meaning | Action |
|---|---|---|
| **High** (>85%) | Code path confirmed; origin and test gap agree | Proceed |
| **Medium** (50–85%) | Likely, with named uncertainty | Present the uncertainty; get confirmation before tasks |
| **Low** (<50%) | Hypothesis disproved with no alternative, or competing causes | **Stop.** No tasks. Report what was found, ruled out, and exactly what evidence would move it (logs, data, access, a reproduction) |

A Low investigation that names what is unknown beats a High plan built on a
wrong assumption.

**Review gate.** Present the investigation — severity, root cause and
confidence, origin, feature history, test gap, affected systems — and, in
the same message, confirm the base branch (the plan branch `plan/{slug}` is
cut from it). Wait for confirmation. Optionally run
a fresh `reviewer` agent over `investigation.md` first
(`../../execute-task/references/review-loop.md`, plan-review form) when the
root cause is subtle.

## Step 3: Slug

`{issue}-{2-4-word-slug}` where `{issue}` is `gh-{n}` for a GitHub issue or the
lowercased key (`proj-123`) for another tracker; `bugfix-{2-4-word-slug}` with
no issue.

## Step 4: Design the fix tasks

Standard tasks — omit what does not apply, never the regression test:

1. **Fix** (always): the minimal, focused change.
2. **Regression test** (always): fails before the fix, passes after, guards
   against reintroduction.
3. **Verify consumers** (when behavior crosses an interface): every consumer
   handles the changed behavior.
4. **Data cleanup** (when bad data exists): a script plus a dry-run report;
   running it against real data needs your explicit go-ahead and never runs
   unattended.

Each task, from `bug-task.md`: explicit file ownership with Do NOT Modify,
Testing, Documentation / KB Updates, and Conflict Avoidance Notes for parallel
tasks. Too big for one task → split into ordered siblings.

Also fill the overview's kill criteria ("the fix makes things worse", "root
cause disproved", plus one specific to this bug) and the revert plan (trigger
and steps).

## Step 5: Plan branch and files

Cut the plan branch before writing any file (lifecycle section 6):

```bash
git fetch origin {base}
git switch -c plan/{slug} --no-track origin/{base}
```

Use the local `{base}` when the repo has no remote. With unrelated uncommitted
changes in the checkout, use `git worktree add --no-track -b plan/{slug} {path}
origin/{base}` instead. The plan branch carries the plan files from now on;
every fix task later gets its own `task/{slug}/{task-path}` branch cut from
it and merged back after review.

Flat layout:

```text
.plans/{slug}/
  overview.md         (bug-overview.md)
  investigation.md    (bug-investigation.md)
  task-01-{slug}/     task.md (bug-task.md), status.md (../../create-plan/references/plan-task-status.md)
  task-02-regression-tests/
```

## Step 6: Plans index

Add the plan to `.plans/README.md` (before Step 7, so it is in the
same commit):

```markdown
| [{Plan Title}]({slug}/overview.md) | bug | {bug summary} | {YYYY-MM-DD} |
```

## Step 7: Git operations (mandatory)

Plan files are committed on `plan/{slug}`, never on the base branch. There is
no PR at creation: the plan, its fixes and their reviews reach the base branch
together in the single plan PR that the completion step opens.

1. Stage the plan files by name:
   ```bash
   git add .plans/README.md $(find .plans/{slug} -type f -name '*.md')
   ```
2. Run `pre-commit-check` on the staged files.
3. Commit the checked index exactly as staged:
   ```bash
   git commit -m "plan({slug}): create bug plan"
   ```
4. Optional: ask "Push `plan/{slug}` for a remote copy?", and only on a yes
   `git push -u origin plan/{slug}`. Unattended runs never push.

If a git command fails, list the exact remaining commands in the report. Never
leave plan files silently uncommitted.

## Step 8: Summary for the issue

Write `## Summary for the issue` at the end of `investigation.md`: root cause;
how it happened (the origin classification in neutral framing — "the change in
{PR/commit} correctly addressed {problem}; as a side effect, {…}"); the
original requirement and whether it still holds; severity and reach; affected
systems; the test gap and the new regression test; the fix plan (tasks);
open questions. Systems, not people.

If the issue is on GitHub and `gh` is available, offer to post it
(`gh issue comment {n} --body-file …`) — only after confirmation, never
unattended. Otherwise include it in the report, ready to paste into whatever
tracker the user uses.

## Step 9: Report

Severity with a one-line justification; root cause and confidence; tasks;
affected systems; the key risk; the plan branch `plan/{slug}` (pushed or
local only); a worktree path if Step 5 used one (run `/execute-task` from
there — the plan branch's checkout is where task branches merge back); the
issue summary if it was not posted; pending git commands if any; next step
`/execute-task {slug}/task-01-…` (or `/execute-plan {slug}`).

## Completion

When the last task completes, `execute-task` runs
`../../execute-task/references/bug-plan-completion.md`: success criteria,
verification with the original reproduction steps, knowledge capture, the
optional issue update, then the archive commit on the plan branch and the
single plan PR — in that order, so `investigation.md` is still there when it is
needed.

## Worked example

User: "/create-bug-plan #214"

Issue #214: "Reminders fire at the wrong hour for users outside UTC."

- **Severity P1**: every user outside UTC gets reminders at the wrong time; no
  workaround.
- **Root cause (High)**: `app/services/reminder_scheduler.rb:42` builds the
  fire time with `Time.utc` from the task's due date and ignores the user's
  stored time zone.
- **Origin**: side effect — the change that moved scheduling into a background
  job (PR #160) correctly removed request-time computation and, as part of
  that, dropped the per-user zone lookup.
- **Feature history**: the original requirement (issue #88) says "24 hours
  before the due time in the user's time zone" and was never changed.
- **Test gap**: `spec/services/reminder_scheduler_spec.rb` only uses UTC
  users. Regression test: a user in `America/New_York` with a task due 09:00
  local gets a reminder at 09:00 local the day before.
- **Affected systems**: the scheduler job; the mobile app displays the
  server time verbatim, so it needs no change.

```text
.plans/gh-214-reminder-timezone/
  overview.md            (P1, plan branch plan/gh-214-reminder-timezone)
  investigation.md
  task-01-zone-aware-scheduling/
  task-02-regression-tests/
```

Report: "P1 — wrong reminder time for all non-UTC users. Root cause (High):
the scheduler ignores the user's time zone since PR #160. Two tasks, committed
on `plan/gh-214-reminder-timezone`. Next: `/execute-plan gh-214-reminder-timezone`
(or `/execute-task gh-214-reminder-timezone/task-01-zone-aware-scheduling`);
the plan PR opens when both tasks are merged into the plan branch."
