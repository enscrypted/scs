---
name: read-agent-session
description: >-
  Reads another AI coding harness's local session store (e.g. Claude Code
  reading a Codex session, or vice versa) and produces a compact, resumable
  handoff summary -- never a raw transcript dump. Use for cross-harness
  failover when the other harness ran out of usage, was suspended, or
  otherwise stopped mid-task and there is no save-session handoff doc. Read
  only; makes no changes to any session store.
---

# Read Agent Session

## Context Required
LOW-CONTEXT: AGENTS.md only. Loads `references/session-store-formats.md` only when actually parsing a session (progressive disclosure).

## Purpose

Cross-harness failover and handoff. When one harness (Claude Code, Codex,
...) stops mid-task -- usage limit, suspension, crash -- and no
`save-session` handoff doc exists, this skill lets the CURRENT agent read
the OTHER harness's local session store directly and continue the work.

This is the RAW fallback. Prefer `save-session` handoff docs when they
exist; only fall back to this skill when they don't.

## Scope (current release)

- Supported source harnesses: **Claude Code**, **Codex**.
- Cursor: not yet supported (its session store format is undocumented and
  unverified as of this writing) -- report "not yet supported" rather than
  guessing at a path.
- Read-only. This skill never writes to, modifies, or deletes any session
  store file, in any harness.
- The raw session file is read only by a local deterministic parser. Its bounded
  extract is then supplied to the current harness/model and is subject to that
  provider's normal data handling. Never claim the model-visible extract stays local.

## Triggers

### Manual
- `/read-agent-session --claude [session-id]`
- `/read-agent-session --codex [session-id]`
- `/read-agent-session --claude --list` (or `--codex --list`)
- "read the claude session", "pick up from the codex session", "resume from the other agent's session"

### Automatic
None. This skill is always explicitly invoked -- it reads another tool's
private data, so it must never fire silently.

## Instructions

### Step 1: Resolve which session to read

Invocation shape: `/read-agent-session --<tool> [<session-id>]` where
`<tool>` is `claude` or `codex`.

- If `--list` is passed: enumerate available sessions for that tool
  (scoped to the current cwd when possible) and stop -- do not summarize.
  Present as a short table: session id, last-modified, size. Let the user
  pick one.
- If `<session-id>` is given: locate that specific session for the tool.
- If no id is given: default to the **newest session for the current
  working directory** (repo-scoped, not global-newest) for that tool.

Use the helper script to do the lookup deterministically instead of
hand-rolling path logic. `<skill-dir>` is the directory containing this
SKILL.md (for example `.claude/skills/read-agent-session` or
`.agents/skills/read-agent-session` in a consumer repo,
`skills/read-agent-session` in the agent-harness repo itself):

```bash
python3 <skill-dir>/scripts/find_session.py --tool claude [--session-id ID] [--list]
python3 <skill-dir>/scripts/find_session.py --tool codex  [--session-id ID] [--list] [--since-days N]
```

The script defaults `--cwd` to the current directory (it also tries the
symlink-resolved path) and returns JSON (`path`, `session_id`, `mtime`,
`size_bytes`, and for Codex, the session's own recorded `cwd`). It never
prints message content -- only file-level metadata. A partial session id must
be unique; an ambiguous one is an error listing the candidates, so ask the
user which one. If it returns an `error` key, report the error and stop; do
not guess an alternate path.

### Step 2: Produce a bounded local extract

Do not read the raw JSONL with the model's file-reading tool. Pass the located
path to the deterministic streaming extractor so only a size-bounded subset
enters model context:

```bash
python3 <skill-dir>/scripts/extract_session.py \
  --tool <claude|codex> --path '<resolved-path>'
```

The extractor picks the goal from the first real user prompt, skipping
harness-injected records (Claude `isMeta` records, slash-command wrappers,
local-command output, system reminders). Load
`references/session-store-formats.md` only when the extractor reports malformed
or missing expected fields and adapter maintenance is required.

### Step 3: Summarize into a compact handoff

Produce a short summary with these sections (same spirit as
`save-session`'s handoff doc, but derived from a raw transcript instead of
authored fresh):

```markdown
## Session Handoff (from <tool>, session <id>)

**Goal**: <1-2 sentences on what the session was trying to accomplish>

**Key Decisions**: <bullet list of decisions made and why, if recoverable>

**Files Touched**: <paths seen in tool-call records, deduped>

**Open Threads**: <unresolved questions, errors last seen, TODOs>

**Last Known State**: <what the last few turns were doing when the session ended>
```

Keep this compact -- a few dozen lines, not a transcript. If the session
is large, prioritize the most recent ~20-30 turns plus any early messages
that state the original goal; do not attempt to summarize every turn.

### Step 4: Confirm and continue

Present the handoff summary to the user, then continue the work described
in "Last Known State" / "Open Threads" as the current session's next
action, using the current harness's own tools going forward.

## Exception Protocol

Skip / stop and report instead of guessing when:
- The requested tool's session store directory doesn't exist on this
  machine (harness never run here, or a version moved the store path).
- The session file exists but fails to parse as the documented format
  (e.g. a future version changed the schema) -- report "parse failed,
  format may have changed" rather than emitting a garbled summary.
- `--tool cursor` is requested -- report "Cursor not yet supported."
- No session-id is given, no sessions exist for the current cwd, and the
  user hasn't confirmed falling back to the tool's global newest session.

Never fabricate transcript content when parsing fails partway through --
summarize only what was successfully parsed and say so explicitly.

## Output

- A compact handoff summary (format in Step 3), printed to the
  conversation -- never a full transcript dump.
- Continuation of the actual task, once the summary is confirmed.

## Examples

User: `/read-agent-session --codex`

Agent resolves the newest Codex session for the current repo, runs the
bounded extractor, and reports:

```text
## Session Handoff (from codex, session 019e45e5-...)

**Goal**: Wire the new webhook retry logic into the ingestion service.

**Key Decisions**: Use exponential backoff capped at 5 retries (matches
the existing dead-letter queue policy).

**Files Touched**: app/services/webhook_ingestor.py, tests/test_webhook_ingestor.py

**Open Threads**: Last run had a failing test on the 5th-retry boundary case.

**Last Known State**: Was mid-fix on the boundary test when the session ended.

Continuing from the failing boundary test now.
```

User: `/read-agent-session --claude --list`

Agent runs the helper script with `--list`, presents a short table of
available Claude sessions for the current cwd (id / last-modified / size),
and waits for the user to pick one.
