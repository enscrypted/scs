---
name: check-kb-index
description: >-
  Verifies and updates the knowledge base README.md index after documentation
  changes. Use when any file in docs/ai-knowledge/ is created, modified, or
  deleted, or after running document-solution. Ensures the index stays in
  sync with actual files and prevents broken links.
---

# Check KB Index

## Context Required
LOW-CONTEXT: AGENTS.md only

## Triggers

### Automatic
- After creating any file in `docs/ai-knowledge/`
- After modifying any file in `docs/ai-knowledge/`
- After deleting any file in `docs/ai-knowledge/`
- After running `document-solution` skill

**Exclude**: Do not retrigger when the only change is to `docs/ai-knowledge/README.md` made by `check-kb-index` itself.

### Manual
- `/check-kb-index`
- "run check-kb-index"
- "update kb index"
- "sync knowledge base"

## What the index covers

| Path | Indexed here? | Why |
|------|---------------|-----|
| `docs/ai-knowledge/<category>/*.md` | Yes | Normal KB docs |
| `docs/ai-knowledge/ai-patterns/mistake-log.md` | Yes | Entry point for the mistake log |
| `docs/ai-knowledge/ai-patterns/mistake-log/*.md` (category tables, `retired.md`) | No | Indexed by `mistake-log.md`; maintained by `log-mistake` / `review-mistakes` |
| `docs/ai-knowledge/sessions/*.md` | No | `sessions/README.md` is their index; maintained by `save-session` / `cleanup-sessions` |
| `docs/ai-knowledge/README.md` | No | This is the index |

The main index may keep a single static link to `sessions/README.md`; do not
list individual session files.

## Instructions

### Step 1: Scan all KB files
```bash
find docs/ai-knowledge \
  \( -path docs/ai-knowledge/sessions -o -path docs/ai-knowledge/ai-patterns/mistake-log \) -prune \
  -o -type f -name '*.md' ! -path docs/ai-knowledge/README.md -print | sort
```

### Step 2: Extract metadata for each file
- Category (from directory): `architecture/`, `features/`, `integrations/`, etc.
- Filename (without extension)
- "Context" line (from file header): "Read when..."
- Last modified date: `git log -1 --format=%cs -- <file>`, falling back to the
  file's modification time for uncommitted files

### Step 3: Load current README.md index
- Parse existing index table(s)
- Note current entries

### Step 4: Compare and identify changes
- **New files**: In file system but not in index
- **Removed files**: In index but not in file system
- **Stale dates**: Index date doesn't match file's last modified
- **Excluded files listed**: session files or mistake-log category tables that
  appear in the main index (remove them; see "What the index covers")

### Step 5: Generate updated index sections

For each category, create/update table:
```markdown
### Architecture
| Document | When to Read | Last Updated |
|----------|--------------|--------------|
| [doc-name](architecture/doc-name.md) | Context trigger | Mon YYYY |
```

A doc with no `**Context**:` line gets "(no context line)" in the "When to
Read" column and a note in the report, so the author can add one.

### Step 6: Update README.md
- Preserve non-index content (overview, how-to-use sections)
- Replace index tables with updated versions
- Add new category sections if needed
- Remove empty category sections

### Step 7: Report changes
```text
Knowledge Base Index Updated
============================

Added:
+ features/new-feature.md

Removed:
- bugfixes/old-issue.md (file deleted)

Updated dates:
~ architecture/component-model.md (Mon YYYY → Mon YYYY)

Index now has N documents across M categories.
```

## Exception Protocol

- `docs/ai-knowledge/` does not exist: stop; suggest `setup-repo` to seed the KB.
- The only change is this skill's own README rewrite: do not run again.
- README.md has hand-written sections that are not index tables: keep them
  verbatim; if you cannot tell index from prose, report instead of rewriting.

## Output

- Updated `docs/ai-knowledge/README.md`
- Console report of changes made

## Examples

After creating `docs/ai-knowledge/features/task-due-reminders.md`:
```text
Knowledge Base Index Updated
============================

Added:
+ features/task-due-reminders.md
  Context: "Working with task reminders, scheduling"

Index now has 25 documents across 6 categories.
```
