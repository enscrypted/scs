# MAP — an effort too big for one session

Use when the subject is too big for one sitting (several subsystems or milestones), or when a session's frontier is still growing after round 7.

This is the **only** lane that writes a file, because a node map has to survive across sessions.

## What it does

Chart the effort as a map of nodes, settle the order, then run a normal grilling session inside each node — one at a time, each in its own fresh conversation.

Do not grill the whole thing. A 200-question session is what happens when someone tries; the questions get worse as the context fills, and the scope grows to absorb the uncertainty.

## Step 1 — Decompose

Ask only what's needed to draw the map. Roughly 8–12 questions, one round:

- What are the distinct pieces of work? Name each one in a phrase.
- Which pieces could ship on their own and be useful?
- What does each piece depend on — another piece, a decision, a user, an external party?
- Which pieces are load-bearing for the rest, and which are leaves?
- What is genuinely unknown at this level, versus unknown inside a specific node?
- What's the first thing that has to be true for any of this to matter?

## Step 2 — Write the map

One file, `GRILL-MAP-<slug>.md`, in the working directory unless the user names a location. Confirm the path before writing.

```markdown
# Grill map — <effort>
Drawn: <date> · Status: <n> of <n> nodes grilled

## Order
1. <node> — <lane> — <status>
2. <node> — <lane> — <status> — blocked by 1

## Nodes

### 1. <name>
**Lane:** IDEA | SPEC | PLAN | BUILD
**Ships alone:** yes/no
**Depends on:** —
**Open at map level:** <what the map couldn't settle>
**Status:** not grilled | grilled <date> | READY | NOT READY

## Settled at map level
- <decisions that apply to every node, so no node re-litigates them>

## Unknowns blocking the map
- <things that must be answered before any node can be grilled>
```

## Step 3 — Run the nodes

Pick the first unblocked node. Announce its lane. **Start a fresh conversation for it** — a session per node, not per map. The map, settled decisions, status, and open items are the handoff context; this is the exception to "hand the same conversation to the next step" in `SKILL.md`. When it finishes, update that node's status and its open items in the map file.

The map is the only durable state. Individual node sessions stay stateless; their output goes wherever that lane's output goes.

## Re-entry

When invoked with an existing map present: read it, report where things stand in three lines, and offer the next unblocked node. Don't re-decompose.
