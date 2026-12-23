# Task: Defect — [TITLE]

<!-- The one defect schema. Used by add-defect (found by you or a reviewer) and
     execute-task Step 5a (found by an agent mid-task). Lifecycle rules:
     plan-lifecycle.md section 5. -->

**Plan**: [Plan name] ([plan-slug])
**Phase**: [Phase number or "—" for a flat plan]
**Task ID**: task-[NN]
**Task Path**: [phase-N/]task-[NN]-defect-[slug]
**Depends On**: "None"
**Blocks**: [task-path of the blocked task] or "None"
**Issue**: [PROJ-123 / #123] or "none"
**Severity**: P0 | P1 | P2 | P3
**Found During**: [task-path, "review", "testing", or "use"]

## Bug Description

[What is broken, how to reproduce it, expected vs actual behavior. When an agent
found it mid-task, add one or two sentences on what it was doing at the time.]

## Root Cause

<!-- Brief if known; "TBD — needs investigation" if not. If it needs deep
     investigation, consider /create-bug-plan instead. -->

**File**: [path] (lines [N-M]) or "TBD"
**What it does**: [current behavior]
**What it should do**: [expected behavior]

## File Ownership

| File | Action | Notes |
|------|--------|-------|
| [path] | modify | [Brief note] |

### Do NOT Modify

- `[path]` — owned by [task-path]

## Implementation Steps

### Step 1: Regression test
[A test that fails now and will pass after the fix. Run it and confirm it fails.]

### Step 2: Fix
[Specific fix instructions, or investigation steps if the root cause is TBD]

## Testing

- [ ] Regression test fails before the fix and passes after (red-green)
- [ ] Existing tests still pass
- [ ] `pre-commit-check` passes
- [ ] The original reproduction steps no longer reproduce the bug

## Documentation / KB Updates

- [ ] Update affected docs/KB, or write "No KB/doc updates required"
- [ ] If the bug reveals a non-obvious pattern, run `document-solution`

## Completion Criteria

- [ ] Bug fixed and regression test committed
- [ ] Changes committed on `task/[plan-slug]/[task-path]`
- [ ] `status.md` updated
- [ ] The blocked task's blocker resolved: after this task merges into the plan branch, the blocked task merges the plan branch into its own branch and clears the blocker (plan-lifecycle.md section 5)
