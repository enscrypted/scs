# Plan: [PLAN TITLE]

<!-- Replace [PLAN TITLE] with a clear, outcome-oriented name.
     States, words, and git rules: plan-lifecycle.md (create-plan skill references). -->

**Status**: not-started
**Type**: product | technical | bug
**Created**: [YYYY-MM-DD]
**Target Date**: [YYYY-MM-DD or "none"]
**Issue**: [PROJ-123 / #123 or "none"]
**Base branch**: [resolved base branch]
**Plan branch**: plan/[plan-slug]
**Unattended**: not checked

<!-- Status: not-started | in-progress | complete | cancelled.
     execute-task flips not-started -> in-progress (Status line only); the
     completion step sets complete. Per-task status lives only in each task's
     status.md — the tables below deliberately have no status column. -->

## Outcome

**Before**: [Who] has to [painful thing].
**After**: [Who] can [better thing].
**Measure**: [The signal that shows it worked, and where you read it]
**Hypothesis**: [One line: why this change produces that outcome]

## Objective

[1-2 sentences: what this plan delivers]

## Scope

### In Scope
- [Item]

### Out of Scope
<!-- Be explicit about what is excluded and why. This prevents scope creep. -->
- [Item] — [reason excluded]

## Kill Criteria

<!-- Specific, measurable tripwires. If one becomes true, stop and decide with
     the user whether to cancel. Record a trip as "Tripped: {criterion} — {date}". -->
- [e.g., "If load testing shows >50ms p99 latency on the critical path, the approach is wrong"]
- [e.g., "If the required API is deprecated before this ships"]

## Verification Strategy

<!-- How you will know each success criterion is met: which tests, which
     harnesses, which manual checks. Risk areas (auth, data migrations, money,
     external integrations, anything AGENTS.md lists) always get a real manual
     or end-to-end pass; no waiver. A fresh reviewer agent confirmed this
     strategy during create-plan; record that here. -->
- [Criterion] → [test / harness / manual check that proves it]
- Reviewed by a fresh reviewer agent on [YYYY-MM-DD]: [accepted | changes made: ...]

## Phases

<!-- Omit for a flat plan (≤5 tasks, single phase). -->

| Phase | Name | Tasks | Dependencies | Description |
|-------|------|-------|--------------|-------------|
| 1 | [Phase name] | task-01, task-02 | None | [Description] |
| 2 | [Phase name] | task-03, task-04 | Phase 1 | [Description] |

## Task Summary

| Task Path | Title | Phase | Depends On | Blocks |
|-----------|-------|-------|------------|--------|
| phase-1/task-01-db-schema | [Title] | 1 | — | — |
| phase-1/task-02-task-service | [Title] | 1 | — | — |
| phase-2/task-03-api-endpoints | [Title] | 2 | phase-1/task-01-db-schema | — |
| phase-2/task-04-ui-flow | [Title] | 2 | phase-1/task-01-db-schema, phase-1/task-02-task-service | — |

## Branch Convention

Plan branch: `plan/[plan-slug]`, cut from `origin/[base branch]`; holds these
plan files and every merged task. Task branches: `task/[plan-slug]/{task-path}`,
cut from the plan branch tip and merged back (`--no-ff`) after review. One PR,
plan branch → base, at completion (plan-lifecycle.md sections 6 and 8).

## Contract References

<!-- Delete when the plan has no contracts. -->

| Contract | Purpose | Status | Consumed By |
|----------|---------|--------|-------------|
| [{name}.md](contracts/{name}.md) | [What it defines] | draft | [task paths] |

## Key Files

| File/Directory | Relevance |
|----------------|-----------|
| [path] | [Why this file matters] |

## Defects

<!-- Added by add-defect and execute-task Step 5a (plan-lifecycle.md section 5).
     Status lives in each defect task's status.md. -->

| Defect Task | Title | Severity | Found During | Blocks |
|-------------|-------|----------|--------------|--------|

## Open Questions

<!-- Each with a provisional answer so the plan can move. Unattended runs halt on
     any open question that touches a queued task. -->
- [Question] — provisional: [answer]

## Decisions

| Date | Decision | Reason |
|------|----------|--------|

## Risks

- [Risk] — [Mitigation]

## Success Criteria

<!-- Every criterion must be demonstrable and mapped in Verification Strategy. -->
- [ ] [Criterion]
- [ ] All tests pass
- [ ] Required KB / documentation updates are complete or explicitly marked not needed
- [ ] No regressions in existing functionality

## References

- **Related plans**: [links or "None"]
- **Design / spec docs**: [links or "None"]
