---
name: framework-doctor
description: >-
  Runs agent-harness consistency, security, drift, hook, and harness capability
  checks. Use after setup or upgrade, at session start when the lifecycle hook
  is installed, in CI, or when asked to check harness health. Advisory by
  default; --strict fails on hard invariants and --fix applies only
  deterministic repairs.
---

# Framework Doctor

## Context Required
LOW-CONTEXT: AGENTS.md only

## Triggers

### Automatic
- Asynchronous session-start hook, when installed (advisory output only)
- End of `setup-repo` and `upgrade-framework`
- Harness CI

### Manual
- `/framework-doctor`, `/framework-doctor --strict`, `/framework-doctor --fix`
- "run the doctor", "check harness health", "check framework health"

## Instructions

### Step 1: Pick the entry point

```sh
# Consumer repo (harness installed as the .agent-harness/ submodule)
.agent-harness/scripts/doctor/run-doctor.sh .

# The agent-harness repo itself (--self context)
scripts/doctor/run-doctor.sh

# Hard invariants fail CI
scripts/doctor/run-doctor.sh --strict

# Apply deterministic repairs, then report remaining findings
scripts/doctor/run-doctor.sh --fix
```

Every detector emits `OK`, `INFO`, `WARN`, or `FAIL`. Default mode always
reports and exits zero. `--strict` exits nonzero when at least one `FAIL`
remains or a detector crashes without emitting a `FAIL` line. Session-start
output is advisory context and must never block startup.

### Step 2: Read the detector results

`run-doctor.sh` discovers detectors dynamically: every `*.sh` in
`scripts/doctor/` except itself runs, so the set below can grow without this
skill changing. Each detector is also runnable on its own
(`scripts/doctor/<name>.sh [--strict] [repo_root]`).

| Detector | Contract |
|---|---|
| `brevity-budget` | AGENTS.md/CLAUDE.md stay under 150 lines; skill bodies under 500 lines |
| `claude-single-source` | every CLAUDE.md is the `@AGENTS.md` import form, not a drifting hand copy. Never regenerate a customized one: move its unique content into AGENTS.md (or the KB / a nested pair) first |
| `harness-version` | installed Claude Code, Codex, and Cursor versions satisfy the capability baseline; runs each CLI under a scratch `HOME`, runs only Cursor's own CLI (`cursor-agent`, or an `agent` inside a Cursor install), and is skipped (INFO) at session start |
| `hook-health` | hook syntax, process filters, executability, and resolution paths agree |
| `kb-index` | every `docs/ai-knowledge/` document is reachable from `README.md`, directly or through a linked sub-index (e.g. mistake-log categories), and the index links no missing files; findings are `FAIL` under `--strict` |
| `lockfile-validity` | `skills-lock.json` v2 accounts for deployed skills and their recorded hashes |
| `mcp-health` | MCP baseline drift, context cost, duplicate names, and static secret hygiene |
| `nested-pair-integrity` | every scoped AGENTS.md has its CLAUDE.md sibling, and vice versa |
| `orphaned-agents` | agent definitions are referenced somewhere outside their own source |
| `skill-parity` | `.claude/skills/` and `.agents/skills/` mirrors have identical content |
| `skill-registration` | skills on disk are referenced in AGENTS.md and TRIGGER-CHECKLIST.md |
| `skill-spec` | skill frontmatter (name matches dir, description 1-1024 chars) and body budgets |
| `staleness` | context documents carry `last_updated` metadata and are not stale; a 1.x `**Last Updated**` footer counts (INFO: convert it when you next edit the doc); never mass-edits docs |
| `submodule-lag` | consumer submodule and lock metadata are not behind the harness origin; unread changelog notes surface; an uninitialized submodule is a `WARN` (run `git submodule update --init`), never compared |

`brevity-budget`, `skill-registration`, `orphaned-agents`, and `staleness` are
advisory: `WARN` lines and exit 0, also under `--strict`. `nested-pair-integrity`
turns its findings into `FAIL` under `--strict`; `claude-single-source` always
reports a non-import `CLAUDE.md` as `FAIL`.

Detectors that walk the tree look only at files git would commit (tracked,
plus untracked files that are not ignored by `.gitignore`, `.git/info/exclude`
or your global excludes), so an ignored scratch or build directory is never a
finding. The summary counts detectors (14 today) separately from finding
lines; one detector can print several `OK` lines. If `python3` is older than
3.11, the Doctor prints a single `FAIL: python-version` line with install
guidance instead of running the detectors.

If the run shows a detector not in this table, describe it from its header
comment rather than guessing.

Static MCP checks cannot prove runtime OAuth properties. Audience-bound tokens,
PKCE, secure token storage, and no token passthrough remain acceptance criteria
during setup and security review.

### Step 3: Deterministic `--fix` only

`--fix` only repairs the repository this harness copy belongs to: the
harness repository itself, or the project holding it at `.agent-harness/`. It
runs the same layout check as the install scripts first and refuses (exit 2)
any other target, so run the target project's own
`.agent-harness/scripts/doctor/run-doctor.sh --fix`. It never executes scripts
found in the target repository. The repairs are:

1. Create a missing `CLAUDE.md` containing exactly `@AGENTS.md` next to an
   authored `AGENTS.md` (`apply_safe_fixes.py`).
2. Restore a missing skill mirror (`.claude/skills/` ↔ `.agents/skills/`) from
   the present counterpart (`apply_safe_fixes.py`).
3. Re-sync skills, Codex and Cursor role adapters, and the lockfile with this
   harness copy's `sync-skills.sh` (local forks stay untouched).

It must not rewrite authored instructions, choose between divergent skill
forks, delete unknown MCP servers, change credentials, upgrade harnesses, or
silently trim content. Explain those findings and leave the decision visible.

### Step 4: Report

Summarize every `WARN` and `FAIL` with the affected path, why it matters, and
the exact remediation. Report detector counts and the command and exit status
used. Run `pre-commit-check` before staging or committing any repair.

## Exception Protocol

- Not inside a repo with the harness installed (no `.agent-harness/` and not the
  harness repo): say so and offer `setup-repo` instead of running anything.
- `python3` missing or older than 3.11 (`FAIL: python-version`): report that no detector ran; do not mark anything OK.
- Never claim the harness is healthy while any `FAIL` remains.

## Output

- Per-detector `OK`/`INFO`/`WARN`/`FAIL` lines plus a summary
- For each `WARN`/`FAIL`: path, impact, exact remediation
- The command run and its exit status; with `--fix`, the list of repairs applied

## Examples

- `/framework-doctor` — advisory run in a consumer repo; prints per-detector
  results and a summary, always exits 0.
- `/framework-doctor --strict` — CI gate; exits nonzero if any detector emits a
  `FAIL` (for example `skill-parity` finds a `.claude/skills/` mirror missing its
  `.agents/skills/` counterpart) or a detector crashes.
- `/framework-doctor --fix` — recreates a missing `@AGENTS.md` shim, restores a
  missing skill mirror, regenerates Codex and Cursor adapters, then reports the
  findings that still need your decision.
