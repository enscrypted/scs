---
name: review-mistakes
description: >-
  Reviews and prunes the mistake log: merges duplicate entries, retires entries
  that no longer apply, promotes patterns seen 3+ times into AGENTS.md rules,
  updates counts and the Last reviewed date, and splits an old flat
  mistake-log.md into per-category tables. Use when the user says
  /review-mistakes, "review the mistake log", or "clean up mistakes". Suggested
  (never auto-run) at session start when the log is over 30 days since review
  or a category has about 25+ entries.
---

# Review Mistakes

## Context Required
LOW-CONTEXT: AGENTS.md and the mistake log index only

## Purpose

Keep the mistake log small, true, and useful. `log-mistake` adds rows; this
skill curates them. History is never deleted silently: retired and promoted
entries move to `retired.md` with a reason.

## Layout it works on

- Index: `docs/ai-knowledge/ai-patterns/mistake-log.md` (category table with link, entry count, last updated; a `Last reviewed: YYYY-MM-DD` line)
- Category tables: `docs/ai-knowledge/ai-patterns/mistake-log/<category>.md`, columns `Date | Mistake | Correction | Prevention | Files involved | Count | Last seen`
- Retired: `docs/ai-knowledge/ai-patterns/mistake-log/retired.md`, same columns plus `Retired on` and `Reason`

## Triggers

### Manual
- `/review-mistakes`
- "review the mistake log"
- "clean up mistakes"

### Suggested at session start (never auto-run)
Only suggest, in one line, then continue the user's task:
- `Last reviewed` is more than 30 days old, or
- any category table has about 25 or more rows.

A `Last reviewed: never` index (fresh seed) counts as due only once the log has 5 or more entries. Suggest at most once per session; if the user declines or ignores it, do not repeat. Suggestion text: "The mistake log was last reviewed N days ago (or: [category] has N entries). Want me to run review-mistakes?"

## Instructions

### Step 1: Detect format
Read the index. If it has no category table and the file holds flat entries (`## [date] - category`, `## date - Label`, `### [category] - ...` and similar), this is the **flat format**: offer the split in Step 2. Otherwise go to Step 3. If the index is missing, say so and stop (nothing to review).

### Step 2: Migrate a flat log (first run only)
Follow `references/migration.md`. In short: commit or confirm a clean tree so git history is the backup, run `<skill-dir>/scripts/split-mistake-log.py --dry-run` (`<skill-dir>` = the directory containing this SKILL.md), show the proposed category per entry, let the user adjust, run it for real, then verify the table row total equals the old entry count. Nothing is dropped: unparseable entries and any other text land verbatim in `mistake-log/unparsed.md` (folded in during Step 3), and if a line would still be lost the script exits 1 without writing.

### Step 3: Merge duplicates
First, if `mistake-log/unparsed.md` exists, read every block in it, assign each to the best category (ask the user when unclear), add it as a table row in that category file, and remove the block from `unparsed.md`; delete `unparsed.md` and its index row once empty. Recount the index afterwards.

Within and across category tables, find rows describing the same mistake and correction. Show each proposed merge. On confirmation keep the clearest row, sum the counts, set `Last seen` to the latest date, keep the earliest `Date`, and union the files. Move the dropped row's text into the kept row's Prevention only if it adds information.

### Step 4: Retire stale entries
Check each candidate against current reality: referenced files or scripts gone, the rule changed, the tool replaced. List candidates with the evidence and **ask the user to confirm** each retirement. Confirmed rows move to `retired.md` with `Retired on` (today) and a one-line `Reason`. Do not retire on age alone.

### Step 5: Promote recurring patterns
For rows with `Count` 3 or more (or several rows sharing one root cause), draft a short imperative rule for the AGENTS.md "Things to Avoid" section (or the nearest scoped AGENTS.md). Show the exact proposed text and target file; **apply only after confirmation**. Check the rule is not already present, and keep each AGENTS.md within the 150-line budget (the same budget `framework-doctor`'s brevity check enforces); if the rule does not fit, propose moving older detail to a KB doc instead of exceeding it. Move the promoted row to `retired.md` with Reason `promoted to AGENTS.md: <rule summary>`.

### Step 6: Update the index
Recount rows per category, refresh `last updated` from each table's latest `Last seen`, add or remove category rows (an empty category file may be removed only if it holds no rows), and set `Last reviewed: <today>`. Verify today's date with `date`, do not guess. Run `check-kb-index` because `docs/ai-knowledge/` changed.

### Step 7: Summarize
```text
Mistake log reviewed (YYYY-MM-DD)
Merged: N   Retired: N   Promoted: N (rules added to <file>)   Migrated: N entries
Entries now: N across M categories. Next review suggested after YYYY-MM-DD.
```

## Exception Protocol
- Log empty or index missing: report and stop.
- User declines a merge, retirement, or promotion: leave that row untouched and continue.
- Never edit rows you were not asked to review; never delete a row without moving it to `retired.md`.
- Do not set `Last reviewed` if the user cancelled before Step 6.

## Output
Updated category tables, `retired.md`, and index; any approved AGENTS.md rules; the Step 7 summary.
