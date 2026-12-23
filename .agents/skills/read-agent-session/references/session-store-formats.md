# Session Store Formats (per-harness, undocumented, version-unstable)

Both harnesses' local session stores are **internal implementation
details, not published APIs**. Nothing here is guaranteed stable across
tool versions. Every field access in this doc should be treated as
optional/best-effort: check for key presence before reading, tolerate
missing/renamed/reordered fields, and never assume a record type list is
exhaustive. The formats below are as observed in real local session files
(Claude Code and Codex); re-verify against your harness version if summaries
start looking wrong after a tool upgrade.

---

## Claude Code

**Location**: `~/.claude/projects/<encoded-cwd>/<session-id>.jsonl`

- `<encoded-cwd>` is the absolute cwd with **every character that is not an
  ASCII letter or digit replaced by `-`**: `/`, `.`, `_`, spaces and any
  other punctuation. Examples: `/home/user/code/task-tracker` becomes
  `-home-user-code-task-tracker`; `/tmp/app.v2/my_repo` becomes
  `-tmp-app-v2-my-repo`. Verified 2026-12-23 against a real store for `/`,
  `.` and `_` (an earlier version of this skill replaced only `/`, so paths
  containing dots or underscores silently found nothing).
- The cwd is the **symlink-resolved** path where the session started (on
  macOS a session started in `/tmp/x` is stored under `-private-tmp-x`), so
  look up both the given and the resolved path.
- The encoding is lossy (`a-b`, `a_b` and `a.b` all collide) and
  undocumented, so never decode it. Build it forward for lookup, and fall
  back to reading the `cwd` field recorded in the session records (see
  below). Very long paths may be shortened by some versions (not verified);
  the recorded-cwd fallback covers that case too.
- One directory per project (cwd), one `.jsonl` file per session.
- A snapshot subdirectory (`<session-id>/`) may sit alongside the
  `.jsonl` -- ignore it; the flat `.jsonl` file is the source used here.

**Format**: one JSON object per line. Observed top-level `type` values
(not exhaustive): `mode`, `permissionMode`, `isSnapshotUpdate` (snapshot
records), `user`, `assistant`, and others. The two that matter for
summarization:

### `type: "user"` records
Top-level keys observed: `cwd`, `entrypoint`, `gitBranch`, `isSidechain`,
`message`, `origin`, `parentUuid`, `permissionMode`, `promptId`,
`promptSource`, `sessionId`, `timestamp`, `type`, `userType`, `uuid`,
`version`.

- `message.role` == `"user"`.
- `message.content` is usually a **plain string** (the user's prompt
  text) but can also be a list of content blocks (e.g. tool results fed
  back in) -- handle both.
- `timestamp` (ISO 8601) and `uuid`/`parentUuid` let you reconstruct turn
  order if needed; usually file order alone is sufficient.

### `type: "assistant"` records
Top-level keys observed: same envelope as user, plus `requestId`.

- `message.role` == `"assistant"`.
- `message.content` is a **list of content blocks**, each with its own
  `type` (observed: `"thinking"`, `"text"`, tool-use blocks). For a
  handoff summary, `text` blocks are the primary signal (what the agent
  said/decided); `thinking` blocks are extended reasoning and can be
  skipped or lightly skimmed for decision rationale; tool-use blocks
  indicate files/commands touched.
- `message.model`, `message.stop_reason`, `message.usage` are present but
  not needed for summarization.

- The first records of a file may be queue/meta records without `cwd`
  (`type: "queue-operation"`); the helper probes the first ~50 records.
- `isMeta: true` marks harness-injected user records (command caveats,
  injected context). Slash-command turns arrive as user text wrapped in
  `<command-name>` / `<command-message>` / `<local-command-stdout>` tags.
  None of these are the user's goal.

### Extraction guidance for Step 3 summarization
- **Goal**: the first `user` record that is not `isMeta`, not a sidechain,
  and not a command wrapper or system reminder.
- **Files touched**: scan assistant tool-use blocks for file paths
  (Read/Edit/Write/Bash targets).
- **Last known state**: the last several `user`/`assistant` records
  before EOF.
- Skip `mode`/`permissionMode`/snapshot-only records entirely -- they carry
  no conversational content.

---

## Codex

**Location**: `~/.codex/sessions/YYYY/MM/DD/rollout-<timestamp>-<uuid>.jsonl`

- Date-partitioned by year/month/day subdirectories -- there is no flat
  `~/.codex/sessions/*` listing; you must recurse (e.g.
  `**/rollout-*.jsonl`) or use the helper script, which already does this.
- One file per session ("rollout"). The session's own `cwd` is recorded
  inside the file (see `session_meta` below), NOT encoded into the path --
  unlike Claude Code, Codex session files for every repo are interleaved
  in the same date-based tree, so **cwd matching requires opening files**,
  not just listing a directory. This is the main reason the helper script
  reads the first few lines of each candidate file rather than trusting
  the path alone.

**Format**: one JSON object per line, envelope shape:
```json
{"timestamp": "...", "type": "<top-level-type>", "payload": {...}}
```

Observed top-level `type` values and, where applicable, `payload.type`
sub-values (counts from a real ~920-line session, for scale/frequency
intuition only -- not a spec):

| top-level `type` | `payload.type` | meaning |
|---|---|---|
| `session_meta` | -- | first record; `payload.cwd` = repo path, `payload.id` = session id, `payload.originator`, `payload.cli_version`, `payload.base_instructions` (system prompt, skip) |
| `turn_context` | -- | per-turn metadata |
| `event_msg` | `user_message` | user's prompt text |
| `event_msg` | `agent_message` | assistant's visible reply text |
| `event_msg` | `agent_reasoning` | assistant's reasoning/thinking (verbose; skim only) |
| `event_msg` | `token_count` | usage accounting; skip |
| `event_msg` | `task_started` / `task_complete` / `turn_aborted` | lifecycle markers; useful for "last known state" |
| `response_item` | `message` | structured message item |
| `response_item` | `function_call` / `function_call_output` | tool call + its result (file paths, commands) |
| `response_item` | `reasoning` | structured reasoning item |
| `response_item` | `custom_tool_call` / `custom_tool_call_output` | custom tool invocation + result |

### Extraction guidance for Step 3 summarization
- **cwd match**: read `session_meta.payload.cwd` from the first record (or
  first few lines) of each candidate file; only consider files whose cwd
  matches the current repo.
- **Goal**: first `event_msg`/`user_message` record's text.
- **Key decisions / files touched**: scan `function_call` /
  `function_call_output` (and `custom_tool_call*`) payloads for file
  paths and command text.
- **Last known state**: the last `agent_message`, plus whichever of
  `task_complete` / `turn_aborted` appears last -- `turn_aborted` is a
  strong signal the session ended mid-task (exactly the failover case
  this skill exists for).
- `base_instructions` in `session_meta` is the Codex system prompt --
  never include it in a summary; it's large and not session-specific.

---

## Cursor

Not implemented in this release. Cursor's local session/history store
location and format have not been verified. When
adding support, follow the same pattern: locate the store, confirm cwd
association, extract the same four summary fields (goal / decisions /
files / last state), and add a row to the SKILL.md scope section.

---

## General defensive-parsing rules (both harnesses)

1. Always wrap per-line `json.loads` in a try/except and skip malformed
   lines rather than aborting the whole read -- a single corrupted line
   (e.g. from a crash mid-write) should not block the whole handoff.
2. Never assume a fixed total line/record count -- stream/iterate, don't
   index by position except for "first N lines" / "last N lines" checks.
3. Treat every nested key path (`message.content`, `payload.cwd`, etc.) as
   optional. Use `.get()` chains, not direct indexing.
4. If the set of top-level `type` values you observe includes something
   not listed in the tables above, that's expected (both formats will
   keep adding record types) -- ignore unknown types rather than erroring.
5. Re-verify these tables when a tool's summaries start looking wrong;
   that's the signal the on-disk format changed.
