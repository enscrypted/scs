---
name: document-solution
description: >-
  Creates a knowledge base document from a complex problem solution. Use when
  KB lookup missed then solved via code search, bug fix required 3+ files,
  solution used non-obvious pattern, or 5+ exchanges to resolve. Captures
  patterns, gotchas, and key files for future reference.
---

# Document Solution

## Context Required
FULL-CONTEXT: AGENTS.md + relevant KB

## Triggers

### Automatic (CRITICAL - KB Fallback-Update Rule)

**KB Miss → MUST Document**: When this sequence occurs:
1. You checked KB for relevant docs
2. No relevant doc existed
3. You searched code/investigated to solve
4. You successfully solved the problem

→ **MUST run `document-solution`** to capture the pattern.

**Other automatic triggers:**
- Bug fix required understanding 3+ files to solve
- Solution used non-obvious pattern not in KB
- Conversation had 5+ back-and-forth exchanges to resolve
- Integration with external system

### Manual
- `/document-solution`
- "run document-solution"
- "document this"
- "add this to the knowledge base"
- "this should be documented"

## Instructions

### Step 1: Analyze the solution
- What was the root problem?
- What files/models were involved?
- What was the non-obvious part?
- What gotchas did we encounter?

### Step 2: Check for an existing doc
Search `docs/ai-knowledge/` (index first, then `grep -ril` on key terms). If a
doc already covers the area, update it instead of creating a second one.

### Step 3: Determine category
Use the categories that exist in the repo's `docs/ai-knowledge/`. The default
seed has:
- `architecture/` - System design, data flow, model relationships
- `features/` - User-facing functionality and behavior
- `integrations/` - External systems and services
- `api/` - API endpoints, serialization, authentication
- `bugfixes/` - Specific bug patterns and fixes
- `frontend/` - Client-side code, state, build tooling
- `ui-patterns/` - Reusable UI and interaction patterns
- `prompts/` - Prompts and agent instructions worth reusing

`sessions/` and `ai-patterns/` are owned by `save-session` and
`log-mistake`; do not put solution docs there. Create a new category only when
none fits, and say so in the report.

### Step 4: Generate filename
- Format: `kebab-case-topic.md`
- Example: `external-api-pagination.md`

### Step 5: Create document
Fill in `references/kb-template.md` (in this skill's directory). Keep the
`**Context**:` line specific: it is what `check-kb-index` puts in the "When to
Read" column, and what future agents match on.

Write for a reader who was not in this session: no session narrative, no
names of people, no secrets or internal URLs.

### Step 6: Save document
Save to `docs/ai-knowledge/[category]/[filename].md`

### Step 7: Run check-kb-index
Update the knowledge base index.

### Step 8: Confirm to user
```text
Solution documented: docs/ai-knowledge/[category]/[filename].md

Knowledge base index updated.

Future agents will find this when working on: [trigger keywords]
```

## Exception Protocol

- The fix was trivial and obvious from the code (one file, no gotcha): skip and
  say why.
- An existing KB doc already captures it accurately: update its `Last Updated`
  only if you changed content; otherwise skip.
- The repo has no `docs/ai-knowledge/`: ask before creating it (suggest
  `setup-repo`).
- The content is sensitive (credentials, customer data, security bypass
  details): do not write it; tell the user what was left out.

## Output

- New or updated file: `docs/ai-knowledge/[category]/[filename].md`
- Updated: `docs/ai-knowledge/README.md` (via check-kb-index)
- Confirmation with document location

## Examples

After fixing a sync bug caused by an external API's cursor pagination, the agent
creates the KB doc and reports:
```text
Solution documented: docs/ai-knowledge/integrations/external-api-pagination.md

Knowledge base index updated.

Future agents will find this when working on: external API, pagination, rate limits
```
