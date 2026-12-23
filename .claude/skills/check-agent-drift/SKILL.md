---
name: check-agent-drift
description: >-
  Verifies that AGENTS.md accurately reflects the current codebase state.
  Use when user says "check for drift", "verify documentation", or during
  periodic maintenance. Identifies stale paths, missing patterns, outdated
  commands, and undocumented conventions. Suggests targeted fixes.
---

# Check Agent Drift

## Context Required
FULL-CONTEXT: AGENTS.md + relevant KB

## Triggers

### Automatic
- None (resource-intensive, run on request)

### Manual
- `/check-agent-drift`
- "run check-agent-drift"
- "verify agents.md"
- "is our documentation current?"
- "check for drift"
- Periodically during long projects

## Instructions

### Step 0: Run the Doctor first
Run `framework-doctor` (or `.agent-harness/scripts/doctor/run-doctor.sh .`)
before this skill. The Doctor already covers skill registration, mirror
parity, lockfile, hooks, and KB index drift. This skill focuses on what the
Doctor cannot check: whether AGENTS.md still describes the code.

### Step 1: Parse AGENTS.md sections
- Commands and their expected behavior
- File paths and patterns
- Conventions and constraints
- Integration details

### Step 2: Verify Commands section
- For each documented slash command / skill:
  - Verify the referenced skill or doc file exists
  - Verify the command name matches the deployed skill/command mapping
  - Flag stale aliases, missing files, or renamed commands
- For each documented build/test/lint command, confirm the tool and script it
  names still exist (e.g. the script is in `package.json`, the Makefile target
  exists). Do not run destructive or long-running commands to check.

### Step 3: Verify File Patterns section
- Check that listed paths exist
- Flag paths that don't exist or have moved (use `git log --follow` / `git log
  --diff-filter=R` to find the new location)

### Step 4: Verify Conventions against recent code
- Sample recent commits (last 20)
- Check if commits follow documented patterns
- Flag patterns that diverge from documentation

### Step 5: Scan for undocumented patterns
- Look for new top-level directories not in AGENTS.md
- Look for new conventions in recent commits and merged PRs
- Check for new integrations or services

### Step 6: Check constraints accuracy
- Verify documented constraints are still valid
- Check for changed infrastructure or requirements

### Step 7: Generate drift report

```text
AGENTS.md Drift Check
=====================

Checking against codebase state...

DRIFT DETECTED:

[STALE_PATH] Line 45
  Documented: app/workers/report_worker.rb
  Reality: File moved to app/workers/reports/generate_worker.rb
  SUGGESTION: Update path reference

[MISSING_PATTERN] Recent commits
  Pattern found: New convention in codebase
  Not documented in AGENTS.md
  SUGGESTION: Add documentation

[OUTDATED_COMMAND] Line 23
  Documented: old command
  Reality: Command changed
  SUGGESTION: Update command

NO DRIFT:

✓ Section 1 - accurate
✓ Section 2 - confirmed

=====================
N drift issues found, M sections verified OK

Would you like me to apply suggested fixes?
```

### Step 8: Offer to apply fixes
- Show proposed AGENTS.md changes
- Apply only with user confirmation
- Run `pre-commit-check` before staging the edit

## Exception Protocol

- No `AGENTS.md` in the repo: stop and suggest `setup-repo` instead.
- Doctor reports hard failures (broken mirrors, missing registrations): fix
  those first; a drift report on top of a broken install is noise.
- User asks only about one section: check that section and say the rest was
  not verified.

## Output

- Detailed drift report to console
- Specific AGENTS.md line references
- Actionable suggestions with proposed text
- Option to apply fixes after confirmation

## Examples

User: "Let's make sure our docs are up to date"

Agent runs the Doctor, then the drift check, and reports findings with
specific line references and suggestions for each issue found.
