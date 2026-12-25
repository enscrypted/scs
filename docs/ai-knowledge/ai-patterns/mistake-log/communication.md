---
last_updated: 2026-12-24
owner: agent-harness
scope: Mistake log entries, category communication
---

# Mistake log: communication

Part of the [mistake log index](../mistake-log.md). One row per distinct mistake; a recurrence bumps Count and Last seen instead of adding a row.

| Date | Mistake | Correction | Prevention | Files involved | Count | Last seen |
|---|---|---|---|---|---|---|
| 2026-12-24 | Owner asked for later component plans "at outline level" (goal, blocks with one-paragraph scopes, key decisions, dependencies); agent kept them only as short sections inside the roadmap and reported the planning as complete | Every planned component gets its own plan directory: near-term plans fully detailed with task files, later plans as an outline `overview.md` (block list with scopes, decisions, dependencies, no task files) | Before reporting planning done, check that every component named in the roadmap has a `.plans/{slug}/` directory; "outline" changes detail, not whether the plan document exists | .plans/ROADMAP.md, .plans/*/overview.md | 1 | 2026-12-24 |
