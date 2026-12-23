---
name: cleanup-sessions
description: >-
  Deletes old session handoff documents to prevent accumulation. Use when
  user says "clean up sessions", "delete old sessions", or when the sessions
  directory has 10+ files. Sessions older than 30 days are typically stale.
  Scans for unlogged mistakes and solutions before deletion and asks for
  confirmation in chat.
---

# Cleanup Sessions

## Context Required
META: no project context needed

## Triggers

### Automatic
- None (manual only)

### Manual
- `/cleanup-sessions [--days N] [--dry-run] [--force]`
- "run cleanup-sessions"
- "clean up old sessions"
- "delete old session files"

### Suggested (offer once, never auto-run)
- When `docs/ai-knowledge/sessions/` has 10+ files
- During periodic maintenance
- When the Doctor's `staleness` detector flags old sessions

## Options

| Option | Default | Description |
|--------|---------|-------------|
| `--days N` | 30 | Delete sessions whose filename date is more than N days ago |
| `--dry-run` | false | Report candidates only. Always wins, even with `--force` |
| `--force` | false | Skip the pattern scan and the chat confirmation |

## Instructions

Session files are named `YYYY-MM-DD-topic-slug.md` (the `save-session`
convention). Files without a date prefix are never deleted; they are reported
as skipped.

### Step 1: List candidates (dry run)

Run the snippet in Step 4 with `DRY_RUN=1`. It prints one `DELETE:` line per
session older than `--days` and changes nothing.

### Step 2: Scan for unlogged patterns (skip with `--force`)
- Read each candidate briefly for:
  - corrections that are not in the mistake log (`docs/ai-knowledge/ai-patterns/mistake-log/`)
  - solutions that are not documented in the KB
- If found, ask: "Session X has undocumented patterns. Log them first?" Run
  `log-mistake` / `document-solution` for the ones the user picks.

### Step 3: Confirm in chat
Agent tool shells are non-interactive, so never prompt with `read`. Show the
candidate list and ask the user to confirm. Only after an explicit "yes" (or
`--force`) run Step 4 with `CONFIRMED=1`. With `--dry-run`, stop after Step 1.

### Step 4: Delete and update the sessions index

Run from the repo root as one shell invocation (`sh <<'EOF' … EOF`), setting
`DAYS`, `DRY_RUN` and `CONFIRMED` from the options. It deletes the confirmed
candidates, then rewrites `sessions/README.md` atomically, removing every line
that contains a deleted file's basename (literal match, so dots and spaces in
names are safe). If the rewrite fails, the README is left untouched.

```sh
SESSIONS_DIR="${SESSIONS_DIR:-docs/ai-knowledge/sessions}"
DAYS="${DAYS:-30}"
DRY_RUN="${DRY_RUN:-0}"      # 1 = report only; always wins
CONFIRMED="${CONFIRMED:-0}"  # 1 = user approved the list in chat, or --force

cutoff=$(date -v-"${DAYS}"d +%Y%m%d 2>/dev/null || date -d "${DAYS} days ago" +%Y%m%d) || {
  echo "cannot compute cutoff date" >&2; exit 1; }
work=$(mktemp -d) || exit 1
candidates="$work/candidates"; deleted="$work/deleted"
: > "$candidates"; : > "$deleted"

find "$SESSIONS_DIR" -maxdepth 1 -type f -name '*.md' ! -name 'README.md' -print | sort |
while IFS= read -r f; do
  d=$(basename "$f" | cut -c1-10)
  case "$d" in
    [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]) ;;
    *) echo "SKIP (no date prefix): $f" >&2; continue ;;
  esac
  if [ "$(printf '%s' "$d" | tr -d '-')" -lt "$cutoff" ]; then
    printf '%s\n' "$f" >> "$candidates"
  fi
done

if [ ! -s "$candidates" ]; then echo "No sessions older than $DAYS days."; rm -rf "$work"; exit 0; fi
while IFS= read -r f; do echo "DELETE: $f"; done < "$candidates"

if [ "$DRY_RUN" = 1 ]; then echo "(dry run: nothing deleted)"; rm -rf "$work"; exit 0; fi
if [ "$CONFIRMED" != 1 ]; then echo "Not confirmed: ask the user, then re-run with CONFIRMED=1."; rm -rf "$work"; exit 0; fi

while IFS= read -r f; do
  if rm -- "$f"; then basename "$f" >> "$deleted"; else echo "Failed to delete $f — skipping" >&2; fi
done < "$candidates"

readme="$SESSIONS_DIR/README.md"
if [ -s "$deleted" ] && [ -f "$readme" ]; then
  tmp="$readme.tmp.$$"
  if awk 'NR==FNR { if ($0 != "") del[++n] = $0; next }
          { keep = 1; for (i = 1; i <= n; i++) if (index($0, del[i])) { keep = 0; break } if (keep) print }' \
       "$deleted" "$readme" > "$tmp"; then
    mv "$tmp" "$readme"
  else
    rm -f "$tmp"; echo "Failed updating $readme (left unchanged)" >&2
  fi
fi
echo "Deleted $(wc -l < "$deleted" | tr -d ' ') session(s)."
rm -rf "$work"
```

### Step 5: Report results
```text
Session cleanup complete:
- Scanned: X sessions
- Deleted: Y sessions (older than N days)
- Kept: Z sessions (recent)
- Skipped (no date prefix): W

Oldest remaining session: YYYY-MM-DD
```

## Exception Protocol

- `docs/ai-knowledge/sessions/` does not exist or is empty: report and stop.
- The user has not confirmed and `--force` is not set: do not delete.
- A candidate is referenced from an active plan or a KB doc (`grep -rl` its
  basename outside `sessions/`): keep it and say why.
- `sessions/README.md` is missing: delete the files anyway and report that no
  index was updated.

## Output

- Deleted session files
- Updated `docs/ai-knowledge/sessions/README.md` (only when deletions ran)
- Console report of cleanup results
- Warning if undocumented patterns were found

## Examples

User: "clean up old sessions"

```text
Scanning docs/ai-knowledge/sessions/...

Found 5 session files:
- YYYY-MM-DD-api-sync.md (38 days old) → DELETE
- YYYY-MM-DD-report-refactor.md (33 days old) → DELETE
- YYYY-MM-DD-api-endpoints.md (13 days old) → KEEP
- YYYY-MM-DD-component-model.md (5 days old) → KEEP
- YYYY-MM-DD-harness-upgrade.md (today) → KEEP

Delete the 2 sessions marked DELETE? (confirm in chat)
User: yes

Session cleanup complete:
- Scanned: 5 sessions
- Deleted: 2 sessions
- Kept: 3 sessions
```
