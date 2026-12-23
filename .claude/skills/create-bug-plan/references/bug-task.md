# Task: [TASK TITLE]

<!-- Replace [TASK TITLE] with a concise description of what this task accomplishes -->

**Plan**: [Bug plan name]
**Task ID (phase-local)**: task-[NN]
**Task Path**: task-[NN]-[slug]
**Depends On**: [task-path] or "None"
**Issue**: [PROJ-123 / #123] or "none"

## Objective

[1-2 sentence description of what this task accomplishes]

## Context

<!-- For bug fix tasks, reference the investigation.md findings.
     The executing agent should be able to understand the full bug context from this file
     plus the investigation.md. -->
[Reference investigation.md findings. Include specific file paths and line numbers.]

## Before You Start

<!-- execute-task runs this checklist. It also creates or resumes the task
     branch and is the only step that marks the task in-progress — do not do
     either by hand (plan-lifecycle.md sections 2 and 6). -->

- [ ] Every task in `Depends On` is `complete` or `adapted` with review `passed` or `waived`
- [ ] This task's `status.md` is not already `in-progress` or `complete` (if it is, investigate first)
- [ ] If `Issue` is set, read it — description and every comment
- [ ] Read [investigation.md](../investigation.md) for the root cause, origin, and test gap
- [ ] Read the referenced docs:
  - [path/to/relevant-doc.md]

<!-- If the issue, docs, or code contradict this file, the live sources win:
     issue/spec > architecture docs > this task file. Adapt and record the
     deviation in status.md Adaptations (execute-task Step 5). -->

## File Ownership

<!-- Files this task is authorized to create or modify. No other concurrent task
     may touch these files. If you need a file owned by another task, stub the dependency. -->

| File | Action | Notes |
|------|--------|-------|
| [path] | modify | [Brief note] |

### Do NOT Modify

<!-- Files owned by sibling tasks or shared resources that must not change. -->

- `[path/to/file]` — owned by [task-path]
- `[path/to/shared-file]` — shared resource, read-only

## Implementation Steps

### Step 1: [Action]
[Detailed instructions]

### Step 2: [Action]
[Detailed instructions]

## Testing

<!-- For the regression test task, this IS the main deliverable.
     For the fix task, verify existing tests still pass. -->
- [ ] [Test requirement 1]
- [ ] Existing tests still pass
- [ ] `pre-commit-check` passes

## Documentation / KB Updates

- [ ] Update existing docs / KB files affected by this task, or explicitly note "No KB/doc updates required"
- [ ] If no KB doc exists for the changed subsystem and this task introduces a reusable or non-obvious pattern, run `document-solution`
- [ ] If KB files change, run `check-kb-index`

## Completion Criteria

- [ ] [Criterion 1]
- [ ] [Criterion 2]
- [ ] Documentation / KB updates completed or explicitly marked not needed
- [ ] Changes committed on `plan/[slug]/[task-path]`
- [ ] Status updated in `status.md`

## Conflict Avoidance Notes

<!-- Guidance for avoiding conflicts with parallel tasks. Delete this section if there
     are no parallel tasks. -->

- [task-path] creates [resource] that this task consumes. If that task is not yet complete,
  stub the interface and revisit after it merges into the plan branch.
