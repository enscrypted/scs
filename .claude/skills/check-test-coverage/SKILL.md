---
name: check-test-coverage
description: >-
  Identifies missing test coverage for new or modified code. Use after you
  finish implementing a feature or fix in this session, after adding service
  classes, or before opening a PR. Scans public methods plus exported
  functions/hooks/components in changed files, checks for corresponding tests,
  and offers to generate skeleton test scaffolding.
---

# Check Test Coverage

## Context Required
LOW-CONTEXT: AGENTS.md only

## Triggers

### Automatic (advisory)
- After you finish implementing a feature or fix in this session
- After adding new service classes, models, or public modules in this session
- Before opening a PR (`git diff origin/{base-branch}...HEAD` has source changes)

These are suggestions, not gates: offer the check once, and run it when the
user agrees or when a plan task's Testing section requires it.

### Manual
- `/check-test-coverage`
- "run check-test-coverage"
- "check tests" or "check coverage"
- "do we have tests for this?"
- "what tests are missing?"

## Instructions

### Step 1: Identify target files
- Get the list of new/modified files: this session's edits, or
  `git diff --name-only origin/{base-branch}...HEAD` plus uncommitted changes
- Filter to application source directories (read AGENTS.md; e.g. `app/` for
  Rails, `src/` for Node/React, the package dir for Python,
  `Assets/Scripts/` for Unity)
- Exclude files that don't need tests (migrations, configs, generated code,
  Unity `.meta` / scene / prefab files)

### Step 2: Map each file to a primary expected test location
```text
app/models/task.rb                         → spec/models/task_spec.rb
app/services/sync_records.rb               → spec/services/sync_records_spec.rb
src/components/UserProfile.tsx             → src/components/__tests__/UserProfile.test.tsx
task_tracker/services/reminders.py         → tests/services/test_reminders.py
Assets/Scripts/Runtime/Tasks/TaskList.cs   → Assets/Tests/EditMode/TaskListTests.cs
```

Use the mapped path as the first check, then search repo-standard alternate
test locations (integration suites, shared harnesses, e2e folders, Unity
PlayMode test assemblies, or repo-specific test dirs from AGENTS.md) before
treating the file as uncovered.

### Step 3: Parse the source file for testable units
- Public instance and class methods (Ruby, Python, C#)
- Exported functions and hooks (JS/TS)
- Exported UI components (React/TSX)
- Public methods on Unity `MonoBehaviour` / plain C# classes (skip Unity
  message methods like `Awake`/`Update` unless they hold logic worth testing)

### Step 4: Check for matching tests
- First check the primary expected test file
- If it does not exist, also search repo-standard alternate locations before
  flagging missing coverage
- If one or more test files exist: look for corresponding test descriptions or
  behavior coverage across those files (`describe`/`it`, `test_*`, NUnit
  `[Test]` / `[UnityTest]` methods)
- Flag every uncovered testable unit with its declaration line reference

### Step 5: Generate report

```text
Test Coverage Check
===================

Files analyzed: N

MISSING TEST FILES:

[NO_TEST_FILE] app/services/sync_records.rb
  No test file found. Create: spec/services/sync_records_spec.rb
  Testable units needing coverage:
  - #call (line 12)
  - #normalize_row (line 34)

[UNCOVERED_TESTABLE_UNITS] Assets/Scripts/Runtime/Tasks/TaskList.cs
  Test file exists but missing coverage for:
  - TaskList.Complete(int) (line 45)

[UNCOVERED_TESTABLE_UNITS] src/components/UserProfile.tsx
  Test file exists but missing coverage for:
  - UserProfile (line 14)
  - useUserProfileActions (line 29)

FULLY COVERED:

✓ app/models/task.rb - all public methods and exported units covered

===================
Summary: 1 file missing tests, 4 uncovered testable units need tests
```

### Step 6: Offer to generate tests
- "Would you like me to generate skeleton tests for the missing coverage?"
- If yes, create test scaffolding in the repo's framework (RSpec, Jest/Vitest,
  pytest, NUnit) with one describe/test block per uncovered unit. Skeletons
  must fail or be marked pending until real assertions are written; never
  generate empty passing tests.

## Exception Protocol

- No source changes (docs, config, or generated files only): report "nothing
  to check" and stop.
- Repo has no test framework configured: say so and suggest adding one in a
  separate task instead of generating tests.
- A unit is covered only by an end-to-end or scenario suite that cannot be
  mapped mechanically: list it as "covered elsewhere (unverified)", not missing.

## Output

- Console report of coverage gaps
- File:line references for uncovered testable units
- Option to generate skeleton test scaffolding

## Examples

User: "I just added a new service, check if we need tests"

```text
Test Coverage Check
===================

Files analyzed: 1

MISSING TEST FILES:

[NO_TEST_FILE] app/services/sync_records.rb
  No test file found. Create: spec/services/sync_records_spec.rb

  Testable units needing coverage:
  - #call (line 12)
  - #normalize_row (line 34)

===================
Would you like me to generate a skeleton test file?
```
