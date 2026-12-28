---
last_updated: 2026-12-27
owner: agent-harness
scope: Mistake log entries, category testing
---

# Mistake log: testing

Part of the [mistake log index](../mistake-log.md). One row per distinct mistake; a recurrence bumps Count and Last seen instead of adding a row.

| Date | Mistake | Correction | Prevention | Files involved | Count | Last seen |
|---|---|---|---|---|---|---|
| 2026-12-27 | Test runner wrote results to a fixed path (`artifacts/editmode.xml`) and relied on deleting the old file before each run so a stale result could not be read as the new one | Each run writes its own uniquely named results and log (UTC timestamp + PID) that are never deleted or overwritten, and the reader verifies the file belongs to this run (it did not exist before launch; the NUnit `start-time` is not earlier than the launch) before parsing it | Any script that reads a tool-produced result file: per-run unique output path plus a provenance check (existence before start, timestamp or run id in the content); never "delete then hope" | tools/unity/run-tests.sh, docs/ai-knowledge/development/headless-verification.md | 1 | 2026-12-27 |
