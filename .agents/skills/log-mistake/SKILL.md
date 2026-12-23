---
name: log-mistake
description: >-
  Logs correction patterns when the user corrects a real agent error. Use when
  the user says "that's wrong", "actually", "you forgot", "you missed", or
  provides a fix; gates out clarifications and scope tweaks that only need a
  plan edit. Entries live in per-category tables under mistake-log/;
  recurrences bump a count instead of duplicating, and repeat violations of
  documented rules count too. Suggests an AGENTS.md rule when a pattern recurs
  3+ times.
---

# Log Mistake

## Context Required
LOW-CONTEXT: AGENTS.md only

## Purpose

The mistake log is a **future-agent prevention** reference, not a transcript
of every pushback. Log only when a later session would otherwise repeat a real
wrong call: wrong role or owner assumed, violated convention, violated
data-scoping rule, false "done", wrong claim about the code, and similar.

**Do not log:**
- Clarifications or scope sharpening ("also include X", "note that Y still works")
- Preference tweaks that belong only in the plan, status, or doc being edited
- Meta commentary about process ("don't log that")
- Near-misses you already corrected in the same turn before the user had to

If the right action is "update the plan," do that and **skip** this skill.

Gate before writing: **Would a future agent make a real wrong call without
this entry?** If no, do not log.

## Triggers

### Automatic (only when the gate above passes)

Candidate signals (still apply the gate):
- "that's wrong", "that's not right", "that's incorrect"
- "no, it should be...", "actually...", "not quite..."
- "you forgot to...", "you missed...", "you need to..."
- "we already discussed...", "I told you earlier...", "like I said..."
- "that won't work because...", "the problem with that is..."
- The user fixes a real agent error, points out a violated convention, or
  explains why your approach is wrong

Do not wait for "log this mistake" when it *is* a meaningful error. Do not
treat every "note / also / clarify / make sure" as a mistake; update the
artifact instead.

### Manual
- `/log-mistake`
- "run log-mistake", "log this correction", "remember this for next time"

## Instructions

### Step 0: Meaningful-error gate (required)

1. Did the agent assert or do something **incorrect**, not merely incomplete?
2. Is the prevention tip useful beyond this one plan edit?
3. Is it already covered by a mistake-log row or an AGENTS.md rule?

- Question 1 or 2 is no → **stop**. Edit the work product only and say so
  (see Step 7, "Not logged").
- Question 3 finds a matching mistake-log row → recurrence path (Step 4).
- Question 3 finds an AGENTS.md rule that already forbids it → **still log**.
  Repeated violations of a documented rule are the strongest recurrence
  signal. Use the `conventions` category (or the rule's natural category),
  and make the Prevention cell cite the AGENTS.md section, for example
  `Re-read AGENTS.md "Git Staging" before staging`. If a row for that rule
  already exists, it is a recurrence (Step 4).
- Otherwise → continue to Step 1 and add a new entry.

### Step 1: Identify the mistake
- What did the agent do wrong, and what type of error was it?
- Which files or code were affected?

### Step 2: Identify the correction
- What should have been done instead, and why is that right?
- Which rule or pattern was violated?

### Step 3: Pick the category

Starter set (the index lists the repo's actual categories):
- `testing` — missing test, wrong assertion, bad fixture, false "tests pass"
- `git-and-prs` — branch/PR/merge workflow, staging, merging before review
- `conventions` — violated an AGENTS.md rule or repo pattern, wrong file location
- `data-and-migrations` — schema/migration, data scoping, data correctness
- `tooling-and-env` — scripts, CLIs, MCP/harness config, upgrade paths, environment
- `communication` — misread scope or intent, wrong claim, false "done"
- `other` — fits nothing above (logic, API, performance one-offs)

Labels in a flat log from the agent-harness 1.x layout map as: `data` →
data-and-migrations, `convention` → conventions, `integration` →
tooling-and-env, `logic`/`api`/`performance` → other (full table:
`review-mistakes` migration reference). Create a new category only if none fits:
kebab-case name, a new file with the Step 5 header, and a new index row.
Suggested names for the repo's stack (AGENTS.md Project Context), so repos
converge: Unity, Android or other native/mobile → `platform-and-build`
(Gradle, manifests, signing, IL2CPP stripping, store rules) and
`native-interop` (JNI, P/Invoke, callback threading); web front end →
`ui-and-accessibility`. Database issues stay in `data-and-migrations`.

### Step 4: Sanitize and check for duplicates

Sanitize first:
- Redact secrets, tokens, credentials, and URLs with sensitive query params.
- Generalize customer/org names, ticket numbers, and proprietary project
  details unless the repo already stores them intentionally.
- Summarize the correction neutrally instead of quoting the user verbatim.

Then read the index, the matching category table, and `retired.md` if present.
Look for a row with a materially similar mistake/correction and overlapping
files.

- **Recurrence** (a row matches): do not add a row. Increment its `Count`, set
  `Last seen` to today, optionally tighten its Prevention text, then do the
  index update in Step 5 (set that category's `Last updated`) and continue to
  Step 5b.
- **Matches a row in `retired.md`**: the retirement was wrong. Tell the user,
  move the row back to its category with Count + 1 and today's `Last seen`,
  then update the index (Step 5).
- **Legacy flat log** (`mistake-log.md` has `## [date] - category` entries and
  no category table): offer `review-mistakes` first; it splits the log without
  losing entries. If the user declines, append the entry in the old flat
  format (or a `**Recurrence:** {YYYY-MM-DD}` line for a repeat), run
  `check-kb-index`, and finish with the flat-log message in Step 7. Skip
  Steps 5 and 6.

### Step 5: Write to the category file

Index: `docs/ai-knowledge/ai-patterns/mistake-log.md` (the index, not the log).
Entries: `docs/ai-knowledge/ai-patterns/mistake-log/<category>.md`.

For a new entry, append one row (create the file with this header if new):

```markdown
| Date | Mistake | Correction | Prevention | Files involved | Count | Last seen |
|---|---|---|---|---|---|---|
| YYYY-MM-DD | What was done wrong | What should have been done | How to catch it next time | files or n/a | 1 | YYYY-MM-DD |
```

Keep cells on one line (use `<br>` for breaks, escape `|` as `\|`).

Index update (new entries **and** recurrences): set the category row's entry
count (rows in its table) and `Last updated` to today; add a row for a new
category. Do not touch `Last reviewed`; only `review-mistakes` sets it.

### Step 5b: Update the KB index
Run `check-kb-index` after modifying the index or a category file.

### Step 6: Check for repeated patterns
If the row's `Count` is 3 or more, or the category now has about 25+ rows:

```text
Pattern Alert: this mistake has now been logged {Count} times
(or: {category} has 25+ entries).

Consider promoting it to an AGENTS.md rule. Run `review-mistakes` to merge,
retire and promote, or tell me to propose the rule now.
```

For a row that already cites an AGENTS.md rule, suggest making the rule more
prominent or adding a check (hook, `pre-commit-check` item) instead of
restating it.

### Step 7: Confirm to the user

```text
Mistake logged: docs/ai-knowledge/ai-patterns/mistake-log/{category}.md
Category: {category}
{New row added; index updated. | Existing row updated: Count now N, Last seen YYYY-MM-DD.}
```

Not logged (Step 0 stopped):
```text
Not logged — treated as a clarification / plan edit, not a future-prevention mistake.
```

Flat log (migration declined):
```text
Mistake logged: docs/ai-knowledge/ai-patterns/mistake-log.md (flat format)
{New entry appended | Recurrence line appended}
```

## Exception Protocol

- No `docs/ai-knowledge/ai-patterns/` in the repo: offer to create the index and
  the starter category files (the harness `knowledge-base/` seed), or skip and
  say so.
- The correction is about the user's preference for this one artifact: edit the
  artifact, do not log.
- Unsure whether it is a real error: ask once; if still unclear, do not log.

## Output

- A new or updated row in `docs/ai-knowledge/ai-patterns/mistake-log/<category>.md`
  plus the index row in `mistake-log.md`; **or** a flat entry/Recurrence line in
  `mistake-log.md` (migration declined); **or** an explicit "Not logged"
- Updated KB index via `check-kb-index`
- Pattern alert when Count ≥ 3 or a category reaches about 25 rows

## Examples

New entry, documented rule violated for the first time:

User: "You used `git add -A` again. AGENTS.md says targeted adds only."

```text
Mistake logged: docs/ai-knowledge/ai-patterns/mistake-log/conventions.md
Category: conventions
New row added; index updated.
  Mistake: staged with `git add -A`, sweeping in build artifacts
  Correction: stage files by name
  Prevention: Re-read AGENTS.md "Git Staging" before any git add
```

Recurrence that crosses the alert threshold:

User: "Same thing — you staged the whole tree."

```text
Mistake logged: docs/ai-knowledge/ai-patterns/mistake-log/conventions.md
Category: conventions
Existing row updated: Count now 3, Last seen YYYY-MM-DD.

Pattern Alert: this mistake has now been logged 3 times.
The rule is already in AGENTS.md; consider a pre-commit-check item that flags
broad adds. Run `review-mistakes`, or tell me to propose the check now.
```

Clarification, not a mistake:

User: "Note you still need to be able to type in an email for one-offs."

```text
Not logged — clarification applied to the plan only.
```
