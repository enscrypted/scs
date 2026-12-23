## FIRST: Verify Context is Loaded

If you have NOT yet read `AGENTS.md` this session, read it NOW before proceeding.
If you have NOT yet scanned `docs/ai-knowledge/README.md` for relevant topics, do so NOW.

These files contain the project's conventions. Proceeding without them leads to incorrect implementations.

## DURING SESSION

- Load KB docs when task keywords match the README index
- On EVERY user message, check triggers: commit? correction? session end? → run the matching skill
- When context appears lost (unable to recall project conventions), re-read `AGENTS.md`

---

## Quick Reference

- This shim is intentionally generic and is managed by agent-harness; do not customize it.
- `AGENTS.md` holds the repo's stack, base branch, commands, constraints and review rules.
- Do not copy project-specific instructions into this file.

## Mandatory Auto-Triggers (Do NOT Skip)

These behaviors are MANDATORY. Do not wait for the user to ask:

| Trigger | Action |
|---------|--------|
| User says "commit", "stage", "git add" | Run `pre-commit-check` BEFORE the operation |
| KB lookup failed → solved via code search | Run `document-solution` to update the KB |
| User corrects a real error ("that's wrong", "actually...", etc.) | Run `log-mistake` (clarifications only update the work) |
| Modified any KB file | Run `check-kb-index` |
| User says "done", "thanks", "bye", ending session | Run `session-end-checklist` |

Skill procedures are in `docs/ai-commands/` (one file per skill).

## Key Patterns

- Re-read `AGENTS.md` and relevant KB docs before making assumptions about stack-specific patterns.
- Treat this shim as a pointer to canonical project instructions, not a second source of truth.
