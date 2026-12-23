#!/usr/bin/env python3
"""
find_session.py - Locate the other harness's local session file(s) for the
current repo (by cwd), read-only, no third-party dependencies (stdlib only).

This script only FINDS and lightly INSPECTS session files. It deliberately
does NOT print raw transcript content -- that summarization step is done by
the invoking agent per SKILL.md Step 3, using the compact metadata this
script returns. Printing full message bodies here would defeat the "never
dump raw transcripts" rule.

Usage:
  python3 find_session.py --tool claude [--session-id ID] [--cwd PATH]
  python3 find_session.py --tool codex  [--session-id ID] [--cwd PATH] [--since-days N]
  python3 find_session.py --tool claude --list
  python3 find_session.py --tool codex --list

Output: JSON to stdout. On error, JSON with an "error" key and a non-zero
exit code. Never raises a raw traceback for expected failure modes (missing
store, empty store, unreadable file, ambiguous id) so the caller can degrade
gracefully.

Known store locations (see references/session-store-formats.md for details
and version-instability caveats):
  Claude Code: ~/.claude/projects/<encoded-cwd>/*.jsonl
  Codex:       ~/.codex/sessions/YYYY/MM/DD/rollout-*.jsonl (recursive)

Environment overrides (used by tests; also handy for non-default homes):
  AGENT_HARNESS_CLAUDE_PROJECTS_DIR   default ~/.claude/projects
  AGENT_HARNESS_CODEX_SESSIONS_DIR    default ~/.codex/sessions
"""
import argparse
import json
import os
import re
import sys
import time
from pathlib import Path

# How many leading records to inspect when looking for a recorded cwd.
CWD_PROBE_LINES = 50
# Codex: first pass only scans rollouts modified within this many days.
DEFAULT_SINCE_DAYS = 30


def claude_projects_root() -> Path:
    override = os.environ.get("AGENT_HARNESS_CLAUDE_PROJECTS_DIR")
    return Path(override) if override else Path.home() / ".claude" / "projects"


def codex_sessions_root() -> Path:
    override = os.environ.get("AGENT_HARNESS_CODEX_SESSIONS_DIR")
    return Path(override) if override else Path.home() / ".codex" / "sessions"


def encode_cwd_for_claude(cwd: str) -> str:
    """Claude Code names a project directory after the absolute cwd with every
    character that is not an ASCII letter or digit replaced by '-'. Verified
    on real stores for '/', '.', and '_' (e.g. '/tmp/app.v2/my_repo' ->
    '-tmp-app-v2-my-repo'). The mapping is lossy and undocumented, so it is
    only used forward, for lookup; the recorded `cwd` field is the fallback."""
    return re.sub(r"[^A-Za-z0-9]", "-", cwd)


def cwd_variants(cwd: str):
    """The cwd as given and with symlinks resolved (on macOS /tmp is
    /private/tmp, and Claude records the resolved path)."""
    variants = [cwd]
    try:
        real = os.path.realpath(cwd)
    except OSError:
        real = cwd
    if real not in variants:
        variants.append(real)
    return variants


def read_claude_session_cwd(path: Path):
    """Claude user/assistant records carry a top-level `cwd`. The first few
    records may be queue/meta records without one, so probe a bounded number."""
    try:
        with path.open("r", encoding="utf-8", errors="replace") as fh:
            for _ in range(CWD_PROBE_LINES):
                line = fh.readline()
                if not line:
                    break
                try:
                    rec = json.loads(line)
                except json.JSONDecodeError:
                    continue
                if isinstance(rec, dict) and isinstance(rec.get("cwd"), str):
                    return rec["cwd"]
    except OSError:
        return None
    return None


def session_entry(f: Path, session_id: str, cwd=None):
    stat = f.stat()
    entry = {
        "session_id": session_id,
        "path": str(f),
        "mtime": stat.st_mtime,
        "size_bytes": stat.st_size,
    }
    if cwd is not None:
        entry["cwd"] = cwd
    return entry


def claude_project_dirs_for(cwd: str):
    """Resolve candidate project dirs: exact encoded-name match first, then a
    fallback scan of every project dir whose sessions record a matching cwd
    (covers encoding changes, e.g. truncated or hashed long names)."""
    root = claude_projects_root()
    if not root.is_dir():
        return [], "store-missing"
    variants = cwd_variants(cwd)
    names = {encode_cwd_for_claude(v) for v in variants}
    direct = [root / n for n in sorted(names) if (root / n).is_dir()]
    if direct:
        return direct, "encoded-name"
    matched = []
    for proj in sorted(p for p in root.iterdir() if p.is_dir()):
        jsonls = sorted(proj.glob("*.jsonl"), key=lambda p: p.stat().st_mtime, reverse=True)
        for f in jsonls[:3]:
            recorded = read_claude_session_cwd(f)
            if recorded and recorded in variants:
                matched.append(proj)
                break
    return matched, "recorded-cwd"


def list_claude_sessions(cwd: str):
    dirs, _how = claude_project_dirs_for(cwd)
    sessions = []
    for proj_dir in dirs:
        for f in proj_dir.glob("*.jsonl"):
            try:
                sessions.append(session_entry(f, f.stem))
            except OSError:
                continue
    sessions.sort(key=lambda s: s["mtime"], reverse=True)
    return sessions


def read_codex_session_cwd(path: Path):
    """The Codex session's cwd lives in the first record's
    session_meta.payload.cwd. Defensive: only reads the first few lines."""
    try:
        with path.open("r", encoding="utf-8", errors="replace") as fh:
            for _ in range(5):
                line = fh.readline()
                if not line:
                    break
                try:
                    rec = json.loads(line)
                except json.JSONDecodeError:
                    continue
                if isinstance(rec, dict) and rec.get("type") == "session_meta":
                    return (rec.get("payload") or {}).get("cwd")
    except OSError:
        return None
    return None


def list_codex_sessions(cwd, since_days=None):
    """List Codex rollouts, optionally only those modified within since_days
    (bounds the scan on large stores; each candidate file's first lines are
    read to get its recorded cwd)."""
    root = codex_sessions_root()
    if not root.is_dir():
        return []
    cutoff = time.time() - since_days * 86400 if since_days else None
    variants = cwd_variants(cwd) if cwd else None
    sessions = []
    # Codex partitions by date: sessions/YYYY/MM/DD/rollout-*.jsonl
    for f in root.glob("**/rollout-*.jsonl"):
        try:
            if cutoff is not None and f.stat().st_mtime < cutoff:
                continue
            session_cwd = read_codex_session_cwd(f)
            if variants is not None and session_cwd not in variants:
                continue
            sessions.append(session_entry(f, f.stem.replace("rollout-", "", 1), session_cwd))
        except OSError:
            continue
    sessions.sort(key=lambda s: s["mtime"], reverse=True)
    return sessions


def find_by_id(sessions, session_id):
    """Exact id match wins. Otherwise a unique substring/prefix match.
    Returns (match, error)."""
    exact = [s for s in sessions if s["session_id"] == session_id]
    if exact:
        return exact[0], None
    partial = [s for s in sessions if session_id in s["session_id"]]
    if len(partial) == 1:
        return partial[0], None
    if len(partial) > 1:
        ids = [s["session_id"] for s in partial[:10]]
        return None, f"session id '{session_id}' is ambiguous ({len(partial)} matches): {ids}"
    return None, f"session id '{session_id}' not found"


def main():
    parser = argparse.ArgumentParser(description="Locate cross-harness session files (read-only).")
    parser.add_argument("--tool", required=True, choices=["claude", "codex"])
    parser.add_argument("--session-id", default=None)
    parser.add_argument("--cwd", default=os.getcwd())
    parser.add_argument("--list", action="store_true", help="List all sessions for this tool/cwd instead of resolving one.")
    parser.add_argument("--since-days", type=int, default=DEFAULT_SINCE_DAYS,
                        help="Codex only: scan rollouts modified in the last N days first; "
                             "falls back to a full scan when nothing matches. 0 = always full scan.")
    args = parser.parse_args()

    try:
        if args.tool == "claude":
            sessions = list_claude_sessions(args.cwd)
        else:
            window = args.since_days if args.since_days and args.since_days > 0 else None
            sessions = list_codex_sessions(args.cwd, window)
            if window and (not sessions or (args.session_id and find_by_id(sessions, args.session_id)[0] is None)):
                sessions = list_codex_sessions(args.cwd, None)
    except Exception as exc:  # defensive: undocumented formats may misbehave
        print(json.dumps({"error": f"failed to enumerate {args.tool} sessions: {exc}"}))
        sys.exit(1)

    if not sessions:
        print(json.dumps({"error": f"no {args.tool} sessions found for cwd={args.cwd}"}))
        sys.exit(1)

    if args.list:
        print(json.dumps({"tool": args.tool, "cwd": args.cwd, "sessions": sessions}, indent=2))
        return

    if args.session_id:
        match, error = find_by_id(sessions, args.session_id)
        if error:
            print(json.dumps({"error": f"{error} for {args.tool}"}))
            sys.exit(1)
        print(json.dumps(match, indent=2))
        return

    # Default: newest session for this cwd
    print(json.dumps(sessions[0], indent=2))


if __name__ == "__main__":
    main()
