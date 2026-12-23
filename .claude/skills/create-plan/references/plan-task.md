# Task: [TASK TITLE]

<!-- Replace [TASK TITLE] with a concise description of what this task accomplishes.
     Run it with /execute-task [plan-slug]/[task-path]. States and git rules:
     plan-lifecycle.md (create-plan skill references). -->

**Plan**: [Plan name] ([plan-slug])
**Phase**: [Phase number or "—" for a flat plan]
**Task ID (phase-local)**: task-{NN}
**Task Path**: [task-path] (e.g. `task-01-db-schema` or `phase-1/task-01-db-schema`)
**Depends On**: [{task-path}, {task-path}] or "None"
**Issue**: [PROJ-123 / #123] or "none"

## Objective

[1-2 sentences: what this task accomplishes]

## Context

<!-- Everything the executing agent needs beyond this file: specific files,
     architecture docs, contracts, patterns, decisions from the overview. An
     agent should be able to do the task from this file plus what it links. -->
[Background]

## Before You Start

<!-- execute-task runs this checklist. It also creates or resumes the task
     branch and is the only step that marks the task in-progress — do not do
     either by hand. -->

- [ ] Every task in `Depends On` is `complete` or `adapted` with review `passed` or `waived` on the plan branch (merged)
- [ ] This task's `status.md` is not already `in-progress` or `complete` (if it is, investigate first)
- [ ] If `Issue` is set, read it — description and every comment — for the latest requirements
- [ ] Read the referenced docs and contracts:
  - [path/to/relevant-doc.md]

<!-- If the issue, architecture docs, or the code contradict this file, the
     live sources win: issue/spec > architecture docs > this task file. Adapt
     and record the deviation in status.md Adaptations (execute-task Step 5). -->

## File Ownership

<!-- Files this task may create or modify. No other task in the same phase may
     touch them. If you need a file another task owns, stub the dependency. -->

| File | Action | Notes |
|------|--------|-------|
| [path/to/file] | create / modify | [Brief note] |

### Do NOT Modify

- `[path/to/file]` — owned by [task-path]
- `[path/to/shared-file]` — shared, read-only

## Implementation Steps

### Step 1: [Action]
[Detailed instructions]

### Step 2: [Action]
[Detailed instructions]

## Testing

<!-- Concrete test files, harnesses, or manual checks. Map each to the
     overview's Verification Strategy line it serves. -->
- [ ] [Test requirement]
- [ ] Existing tests still pass
- [ ] `pre-commit-check` passes

## Documentation / KB Updates

- [ ] Update affected docs/KB files, or write "No KB/doc updates required"
- [ ] If no KB doc covers the changed subsystem and this task introduces a reusable or non-obvious pattern, run `document-solution`
- [ ] If KB files change, run `check-kb-index`

## Completion Criteria

- [ ] [Criterion]
- [ ] Documentation / KB updates done or explicitly not needed
- [ ] Changes committed on `task/[plan-slug]/[task-path]`
- [ ] `status.md` updated

## Conflict Avoidance Notes

<!-- Delete when no task runs in parallel with this one. -->

- [task-path] creates [resource] this task consumes. If it is not merged into
  the plan branch yet, stub the interface and revisit after it merges.
