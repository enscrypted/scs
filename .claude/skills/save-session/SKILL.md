---
name: save-session
description: >-
  Creates a handoff document capturing session context, decisions, and next
  steps. Use when conversation exceeds 20 turns, context usage exceeds 70%,
  user says "pause" or "save for later", or before switching tasks. Enables
  seamless continuation in a new conversation or by a different agent.
---

# Save Session

## Context Required
FULL-CONTEXT: AGENTS.md + relevant KB

## Triggers

### Automatic (offer it; recommended, not a mandatory trigger)
- Conversation exceeds ~20 turns
- Context usage exceeds 70%
- User says "let's pause here" or "save this for later"
- Before switching to unrelated major task

### Manual
- `/save-session`
- "run save-session"
- "save session" or "save progress"
- "create handoff doc"
- "let's pick this up later"

## Instructions

### Step 1: Generate filename
- Format: `YYYY-MM-DD-topic-slug.md` (hyphens throughout, matching the rest of the KB)
- Get the date from the system clock (`date +%Y-%m-%d`); never guess it
- Topic slug: 2-4 words describing main task, kebab-case
- Example: `2026-12-03-task-search-pagination.md`
- If a session doc for this session already exists, reuse it (see Exception Protocol)

### Step 2: Gather session context
- What task(s) were we working on, and toward which plan/task (`.plans/{slug}/...`) or issue, if any?
- What decisions were made and why?
- What was tried and rejected, and why? (Saves the next session from repeating it.)
- What files were created or modified? Is the work committed? (`git status --short`, current branch)
- What's still unfinished? What is the single next action?
- Any blockers or open questions?

### Step 3: Create handoff document

Save to `docs/ai-knowledge/sessions/[filename]` using `references/session-template.md` from this skill's directory (the directory containing this SKILL.md, for example `.claude/skills/save-session/` or `.agents/skills/save-session/`). Fill every section; write "None" rather than deleting a section, so the next reader knows it was considered.

Do not paste secrets, tokens, credentials, or personal data into the doc; it is committed. Reference where a value lives instead.

### Step 4: Update sessions index
- Read `docs/ai-knowledge/sessions/README.md`. If it is missing, create it from
  `.agent-harness/knowledge-base/sessions/README.md` (an "Active Sessions"
  table of `| [file-stem](./file.md) | Topic | YYYY-MM-DD |` rows).
- Add or update this session's row in the "Active Sessions" table.
- The main index (`docs/ai-knowledge/README.md`) links only
  `sessions/README.md`, never a session file. If that link is missing, add it
  to its Sessions section and run `check-kb-index`.

### Step 5: Confirm to user
```text
Session saved: docs/ai-knowledge/sessions/YYYY-MM-DD-topic-slug.md

To continue this work:
1. Start new conversation
2. Say: "Continue session from YYYY-MM-DD-topic-slug.md"
3. Agent will load context, verify it against the repo (git log, tests), and resume
```

A session doc is a claim about the past. The agent that resumes from it checks
it against the repo before acting on it: files, branches, and test results may
have changed since it was written. If another harness stopped without writing
one, `read-agent-session` recovers a summary from that harness's local
session store instead.

## Exception Protocol

Skip when:
- User says "don't save this" or "no need to document this"
- Session was exploratory/throwaway and user confirms nothing worth preserving

When a session document already exists for this session, **update it** rather than creating a new file:
- Refresh "Current State" and "Next Steps" with what happened since the last save
- Append new entries to "Key Decisions" and "Files Modified/Created"
- Do NOT create a second session file for the same session

## Output

- Created or updated session file: `docs/ai-knowledge/sessions/YYYY-MM-DD-topic-slug.md`
- Updated: `docs/ai-knowledge/sessions/README.md`
- Confirmation message with continuation instructions

## Examples

User: "let's save this and pick it up tomorrow"

Agent creates the session file and reports:
```text
Session saved: docs/ai-knowledge/sessions/2026-12-03-external-api-pagination.md

To continue this work:
1. Start new conversation
2. Say: "Continue session from 2026-12-03-external-api-pagination.md"
```
