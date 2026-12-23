---
name: harvest-skill
description: >-
  Promotes a proven repo-local or forked skill into the canonical agent-harness
  without leaking repo-specific details. Generalizes the workflow, adds
  customization markers, scans for leaks, registers it in all three places,
  tests it, and self-deploys mirrors. Use only when you explicitly choose to
  upstream a skill.
---

# Harvest Skill

## Context Required
HIGH-CONTEXT: the source skill being promoted, the harness
`skills/TRIGGER-CHECKLIST.md`, root `AGENTS.md` skills table, stack templates,
and the brevity budget

## Triggers

### Automatic
- None. Never harvest automatically, including from a lockfile hash mismatch.

### Manual
- `/harvest-skill {skill-name}`
- "promote this repo skill to the harness", "upstream this skill"

## Instructions

### Step 1: Locate the source and the harness repo
- Source: prefer canonical `skills/{skill-name}/` when the consumer repo has
  one; otherwise the repo-local `.agents/skills/{skill-name}/` mirror. Never
  treat `.claude/skills/` as a source — it is a generated mirror.
- Harness repo: the consumer's `.agent-harness/` submodule checkout, or the
  harness repo itself when you run with `--self`. Work on a branch in the
  harness repo, never on its default branch.

### Step 2: Confirm intent
Ask the user to confirm they want this skill upstreamed and which repos will
pick it up. Stop if they hesitate.

### Step 3: Audit and scan for leakage
1. Read every file in the source skill. Flag repo names, org or customer names,
   people, credentials, internal URLs, project keys, branch names, machine
   paths, stack-specific commands, and private business logic.
2. Run the harness's leak scanner (`.agent-harness/scripts/leak-scan.sh` in a
   consumer, `scripts/leak-scan.sh` with `--self`) against the source skill
   dir with your own denylist:
   ```sh
   denylist=$(git config --get harness.leakdenylist || printf '%s' "${LEAK_SCAN_DENYLIST:-}")
   .agent-harness/scripts/leak-scan.sh {source-skill-dir} "$denylist"
   ```
   No denylist ships with the harness. If neither `harness.leakdenylist` nor
   `LEAK_SCAN_DENYLIST` is set, ask the user for one; if they have none, do
   the manual audit only and say so in the report.
3. Require 0 HARD hits. Review every CONTEXTUAL hit and either generalize it or
   note why it is acceptable (for example, one tool named among peers).

### Step 4: Generalize into the harness
Copy the reusable workflow into `skills/{skill-name}/` in the harness repo.
Replace consumer-specific values with `<!-- CUSTOMIZE -->` markers or runtime
reads from the consumer's `AGENTS.md`. Use neutral examples (task-tracker app,
`example.com`, `PROJ-123`). Reference scripts as `<skill-dir>/scripts/...` and
move long guidance into `references/`. Re-run the Step 3 scan on the result.

### Step 5: Validate
- Frontmatter: `name` equals the directory name; `description` is 1-1024
  characters and states when to use the skill.
- Body within the brevity budget (about 500 lines / 5,000 tokens).
- `scripts/validate-skills-ref.sh` when the validator is installed.

### Step 6: Register in all three places
A skill is unreachable until it is listed in:
1. `skills/TRIGGER-CHECKLIST.md`
2. the skills table in the harness root `AGENTS.md`
3. each applicable `templates/AGENTS.*.md`

Add a changelog entry describing the new skill and any consumer follow-up.

### Step 7: Deploy and test
```sh
scripts/sync-skills.sh --self
scripts/doctor/run-doctor.sh --strict
```
Run the harness tests relevant to skills. Fix any `FAIL` before continuing.

### Step 8: Pre-commit
Run `pre-commit-check` before staging or committing. Stage files by name.

## Exception Protocol

- Leak scan reports any HARD hit: stop, generalize, re-scan. Never commit with a
  HARD hit.
- The skill only makes sense for one repo: decline to harvest and leave it
  repo-local.
- A harness skill with the same name exists: stop and ask whether to merge,
  rename, or replace it (replacement needs a changelog migration note).

## Output

Report the upstream source, removed or generalized details, leak-scan result
(HARD/CONTEXTUAL counts, or "no denylist available"), files created,
registration changes, doctor and test results, and any consumer follow-up.

## Examples

- `/harvest-skill verify-preview-diff` — promote a proven repo-local skill:
  audit it for repo names, credentials and internal URLs, copy the generalized
  workflow into `skills/verify-preview-diff/` with `<!-- CUSTOMIZE -->` markers,
  run the leak scan (0 HARD), register it in `TRIGGER-CHECKLIST.md`, the root
  `AGENTS.md` table and the stack templates, run `sync-skills.sh --self`, the
  doctor and tests, then report what was generalized.
