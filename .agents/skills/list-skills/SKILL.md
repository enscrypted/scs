---
name: list-skills
description: >-
  Lists the skills actually installed in this repo, with descriptions and
  trigger type, built at run time from SKILL.md frontmatter on disk. Use when
  the user asks "what skills are available", "what automation do we have", or
  "list skills".
---

# List Skills

## Context Required
META: no project context needed

## Triggers

### Automatic
- None (manual only)

### Manual
- `/list-skills`
- "run list-skills"
- "what skills are available?", "show me the skills"
- "what automation do we have?", "list commands"

## Instructions

### Step 1: Build the list from disk

Run the helper from the repo root (`<skill-dir>` is the directory containing
this SKILL.md):

```sh
sh <skill-dir>/scripts/list_skills.sh --format tsv .
```

It scans `skills/` (the harness repo itself, `--self` context),
`.agents/skills/`, `.claude/skills/`, and `.agent-harness/skills/` in that
order, dedupes by frontmatter `name` (first source wins), and prints
`name<TAB>trigger<TAB>first sentence of description`, automatic-trigger
skills first, then alphabetical. Add `--source` to show which directory each
skill came from. Exit 1 means no skills were found: say so and suggest
`setup-repo`.

If `sh` is unavailable, do the same by hand: read each `*/SKILL.md`
frontmatter `name` and `description`, and mark a skill `auto+manual` when its
`### Automatic` subsection under `## Triggers` lists anything other than
"None".

### Step 2: Present it

Never print a remembered or hard-coded list; show only what Step 1 found.
Group the output:

1. **Fires automatically** — every `auto+manual` skill
2. **Planning** — manual skills whose name or description mentions plan, task,
   defect, contract, or bug
3. **Everything else** — remaining manual skills, alphabetical

One entry per skill:

```text
{name}
  {first sentence of description}
  Triggers: {auto+manual | manual}
```

End with this note:

```text
Invoke any skill with /skill-name or plain language. Automatic skills also fire
on their own when their trigger occurs.
```

## Exception Protocol

- No skill directories found: report the paths checked and suggest `setup-repo`.
- A SKILL.md has no frontmatter `name`: skip it and list its path as malformed.
- The user asks about one skill: show its full description and Triggers section
  instead of the whole list.

## Output

- A grouped list of the skills installed in this repo, each with name, one-line
  description, and trigger type
- Any malformed or unreadable SKILL.md paths

## Examples

User: "what skills do we have?"

```text
Fires automatically
  check-kb-index — Verifies and updates the knowledge base README.md index after documentation changes.
  log-mistake — Logs correction patterns when the user corrects a real agent error.
  pre-commit-check — Validates staged files against AGENTS.md standards before any git commit.

Planning
  create-plan — Creates a git-native development plan from a feature description.
  execute-task — Executes a single task from a development plan.

Everything else
  grill — Pressure-tests an idea, spec, implementation plan, or existing diff by interrogation.
  list-skills — Lists the skills actually installed in this repo.

Invoke any skill with /skill-name or plain language. Automatic skills also fire
on their own when their trigger occurs.
```
(Abbreviated; a real run lists every installed skill.)
