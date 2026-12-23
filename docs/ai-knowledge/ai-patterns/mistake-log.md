---
last_updated: 2026-12-23
owner: agent-harness
scope: Index of recurring agent correction patterns (category tables live in mistake-log/)
---

# Mistake Log

Recurring agent errors, kept so later sessions do not repeat them. This file is the index; entries live in one table per category under `mistake-log/`. At session start, read this index and open only the categories that match the work. Record corrections with `log-mistake`; prune and promote with `review-mistakes`.

## How to Use

1. **Session start**: read this index; open only the matching category tables. If `Last reviewed` is over 30 days old (or is `never` and the log has 5+ entries) or a category has about 25+ entries, suggest `review-mistakes` once (never auto-run).
2. **When corrected**: `log-mistake` adds a row to the right category table, or bumps Count and Last seen on a recurrence. Only real errors a future agent would repeat are logged; clarifications are not. It creates a new category only if none fits.
3. **Pattern threshold**: a mistake with Count 3+ should be promoted to an AGENTS.md rule by `review-mistakes`. Retired and promoted rows move to `mistake-log/retired.md` with a reason; nothing is deleted silently.

| Category | Entries | Last updated |
|---|---|---|
| [testing](./mistake-log/testing.md) | 0 | n/a |
| [git-and-prs](./mistake-log/git-and-prs.md) | 0 | n/a |
| [conventions](./mistake-log/conventions.md) | 0 | n/a |
| [data-and-migrations](./mistake-log/data-and-migrations.md) | 0 | n/a |
| [tooling-and-env](./mistake-log/tooling-and-env.md) | 0 | n/a |
| [communication](./mistake-log/communication.md) | 0 | n/a |
| [other](./mistake-log/other.md) | 0 | n/a |

## Stack-specific categories

Create these only when an entry fits none of the starter categories (kebab-case name, a new file with the standard table header, a new index row):

- Unity, Android, other native or mobile: `platform-and-build` (Gradle, manifests, signing, IL2CPP stripping, store requirements) and `native-interop` (JNI/`AndroidJavaProxy`, P/Invoke, callback threading)
- Web front end: `ui-and-accessibility`
- Services with a database: keep data issues in `data-and-migrations`

Last reviewed: never
