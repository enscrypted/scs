# Plan: [BUG TITLE] ([issue reference or "no issue"])

<!-- States, words, git rules: plan-lifecycle.md (create-plan skill references).
     Per-task status lives only in each task's status.md; the tables below have
     no status column on purpose. -->

**Status**: not-started
**Type**: bug
**Severity**: P0 | P1 | P2 | P3
<!-- P0: data loss/corruption, security exposure, app down — hotfix track
     P1: core feature broken for many users, no workaround — expedited
     P2: degraded, workaround exists — standard
     P3: cosmetic or edge case — standard, lower priority -->
**Created**: [YYYY-MM-DD]
**Issue**: [PROJ-123 / #123 or "none"]
**Reach**: [users/installs affected, or "unknown"]
**Related**: [related issues, PRs, prior investigations]
**Base branch**: [resolved base branch]
**Plan branch**: plan/[slug]
**Unattended**: not checked

## Bug Summary

[1-2 sentences: what is broken and who is affected]

## Root Cause

[2-5 sentences: the actual root cause with file, line, and what the code does
wrong. Full detail: [investigation.md](investigation.md).]

## Affected Systems

| System | Role | Impact |
|--------|------|--------|
| [System] | [What it does] | [How the bug/fix affects it] |

## Scope

### In Scope
- [Fix]
- [Regression test]
- [Consumer verification]

### Out of Scope
- [Item] — [reason; separate issue if applicable]

## Kill Criteria

- The fix introduces worse behavior than the original bug
- New evidence disproves the root cause
- [A condition specific to this bug]

## Task Summary

| Task Path | Title | Phase | Depends On | Blocks |
|-----------|-------|-------|------------|--------|
| task-01-[slug] | [Fix title] | — | — | — |
| task-02-regression-tests | [Test title] | — | — | — |
| task-03-verify-consumers | [Verify title] | — | task-01-[slug] | — |

## Branch Convention

Plan branch: `plan/[slug]`, cut from `origin/[base branch]`; it carries the
plan files and every reviewed fix, and becomes the single plan PR into
`[base branch]` at completion. Task branches: `task/[slug]/{task-path}`, cut
from the plan branch tip and merged back locally (`--no-ff`) after review
(lifecycle section 6).

## Key Files

| File/Directory | Relevance |
|----------------|-----------|
| [path] | **Primary fix** — [why] |

## Success Criteria

- [ ] The bug no longer reproduces with the original reproduction steps
- [ ] The regression test fails before the fix and passes after
- [ ] No previously fixed issue is reintroduced
- [ ] All existing tests pass
- [ ] Consumers handle the changed behavior
- [ ] KB / documentation updates done or explicitly not needed

## Defects

| Defect Task | Title | Severity | Found During | Blocks |
|-------------|-------|----------|--------------|--------|

## Completion Checklist

<!-- Verified by execute-task's bug-plan completion step. Do not remove items. -->
- [ ] All tasks complete or adapted, reviews passed or waived, merged into the plan branch
- [ ] Red-green regression test recorded in status.md Artifacts
- [ ] CI green
- [ ] investigation.md root cause matches the merged fix (no drift)
- [ ] Consumers verified (if applicable)
- [ ] Reproduction steps re-run by you (manual confirmation)
- [ ] KB/documentation updated or explicitly not needed
- [ ] Issue updated or closed (if there is one)

## Revert Plan

**Revert trigger**: [A specific condition — e.g., "reminder send failures rise above 1% after deploy"]
**Revert steps**: [Revert the plan PR's merge (or one task's merge commit), flip a flag, restore a config]

## References

- **Issue**: [link or "none"]
- **Investigation**: [investigation.md](investigation.md)
- **Related**: [links]
