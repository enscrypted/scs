#!/usr/bin/env python3
"""Split a flat mistake-log.md into an index plus per-category tables.

Usage:
  split-mistake-log.py [--root DIR] [--owner NAME] [--dry-run] [--override N=category ...]

Reads <root>/docs/ai-knowledge/ai-patterns/mistake-log.md (the agent-harness
1.x flat format: "## [date] - category", "## date - Label", "### [category] -
title" and similar entries), writes mistake-log/<category>.md tables, rewrites
mistake-log.md as the index. Entries it cannot turn into a row, and any
non-template text outside entries, are kept verbatim in mistake-log/unparsed.md.
Before writing, every non-blank, non-template input line is checked against the
output; if any would be lost, or an output file already has rows, it exits 1
and writes nothing. Stdlib only. The flat file is replaced, so commit first
(git history is the backup).

--owner sets the `owner:` frontmatter of generated files; it defaults to
`agent-harness`, matching the seeded knowledge-base files.
"""
import argparse, os, re, sys, datetime

CATS = ["testing", "git-and-prs", "conventions", "data-and-migrations",
        "tooling-and-env", "communication", "other"]
LEGACY = {"testing": "testing", "test": "testing", "tests": "testing",
          "convention": "conventions", "conventions": "conventions",
          "process": "conventions", "security": "conventions",
          "data": "data-and-migrations",
          "migration": "data-and-migrations", "migrations": "data-and-migrations",
          "integration": "tooling-and-env", "tooling": "tooling-and-env",
          "infrastructure": "tooling-and-env", "infra": "tooling-and-env",
          "env": "tooling-and-env", "performance": "other", "logic": "other",
          "api": "other", "git": "git-and-prs", "pr": "git-and-prs",
          "prs": "git-and-prs", "communication": "communication"}
FIELDS = {"mistake": "mistake", "error": "mistake", "correction": "correction",
          "correct approach": "correction", "prevention": "prevention",
          "files involved": "files", "date": "date", "recurrence": "recurrence"}
# Entry headings seen in agent-harness 1.x logs (level 2-4):
#   ## [2026-12-01] - [convention]   (log-mistake 1.0.0 format)
#   ## 2026-12-01 - Workflow          (the same without brackets)
#   ## 2026-12-01: testing / ## 2026-12-01 – testing / ## [2026-12-01]
#   ### [Category] - Brief Description   (the 1.0.0 seed's format comment)
#   ### Category - Brief Description
HEADING = re.compile(r"^(#{2,4})\s+(.*?)\s*#*\s*$")
SEP = r"\s*(?:[-–—:|]\s*)?"
DATED = re.compile(r"^\[?\s*(\d{4}-\d{2}-\d{2})\s*\]?" + SEP + r"(.*)$")
BRACKETED = re.compile(r"^\[([^\]]+)\]" + SEP + r"(.*)$")
PLAIN_LABELED = re.compile(r"^([A-Za-z][\w/&+.-]*(?: [\w/&+.-]+){0,2})\s+[-–—:|]\s+(.+)$")
FIELD = re.compile(r"^\*\*([A-Za-z ]+?):?\*\*:?\s*(.*)$")
DATE = re.compile(r"\d{4}-\d{2}-\d{2}")
# Lines of the 1.x seed file that are scaffolding, not entries.
TEMPLATE_LINES = {
    "# Mistake Log",
    "This document records patterns of errors that agents have made, to prevent repetition.",
    "## How to Use",
    "1. **Session start**: Scan this document for patterns to avoid",
    "2. **When corrected**: Add new entry using the `log-mistake` command",
    '3. **Pattern threshold**: If an error appears 3+ times, add it to AGENTS.md "Things to Avoid"',
    "---",
    "## Log Entries",
}
TEMPLATE_RE = re.compile(r"^\*\*Last Updated\*\*:?.*$|^Last Updated:.*$", re.I)
# The seed's own HTML comments; any other comment is user text and is kept.
TEMPLATE_COMMENTS = ("Entries are added automatically by the log-mistake command", "Format:")
COMMENT = re.compile(r"<!--(.*?)-->", re.S)


def category_for(label):
    """Map a legacy label to a category; accepts `convention` and `[convention]`."""
    m = re.match(r"[\s\[\]]*([a-z0-9-]+)(?=[\s\]]|$)", label.lower())
    return LEGACY.get(m.group(1) if m else "", "other")


def cell(lines):
    out, para = [], []
    for ln in lines:
        s = ln.strip()
        if not s:
            if para: out.append(" ".join(para)); para = []
            out.append("<br><br>")
        elif s[:2] in ("- ", "* "):
            if para: out.append(" ".join(para)); para = []
            out.append("<br>" + s)
        else:
            para.append(s)
    if para: out.append(" ".join(para))
    text = " ".join(out).replace(" <br>", "<br>").replace("<br> ", "<br>")
    text = re.sub(r"(<br>){3,}", "<br><br>", text)
    text = re.sub(r"^(<br>)+|(<br>)+$", "", text)
    return text.replace("|", "\\|")


def heading_entry(line):
    """(date, label, title) if `line` starts a log entry, else None."""
    m = HEADING.match(line)
    if not m or m.group(2).strip() in ("How to Use", "Log Entries", "Mistake Log"):
        return None
    level, text = len(m.group(1)), m.group(2).strip()
    d = DATED.match(text)
    if d:
        rest = d.group(2).strip()
        b = BRACKETED.match(rest)
        if b:
            return d.group(1), b.group(1).strip(), b.group(2).strip()
        p = PLAIN_LABELED.match(rest)
        if p:
            return d.group(1), p.group(1).strip(), p.group(2).strip()
        return d.group(1), rest, ""
    if level < 3:
        return None
    b = BRACKETED.match(text)
    if b:
        return "", b.group(1).strip(), b.group(2).strip()
    p = PLAIN_LABELED.match(text)
    if p:
        return "", p.group(1).strip(), p.group(2).strip()
    return None


def is_template(line):
    s = line.strip()
    return s in TEMPLATE_LINES or bool(TEMPLATE_RE.match(s))


def split_comments(text):
    """Drop HTML comments; return (text without comments, user comments to keep)."""
    kept = []
    for m in COMMENT.finditer(text):
        body = m.group(1).strip()
        if body and not body.startswith(TEMPLATE_COMMENTS):
            kept.append(m.group(0))
    return COMMENT.sub("", text), kept


def parse(text):
    """Split into entries plus text found outside any entry.

    An entry runs from its heading to the next heading or `---` rule. Inside
    it, a line that belongs to no field (text before the first field, or a bold
    label that is not a known field with no field open) marks it `loose`: a
    loose entry is kept verbatim instead of being reflowed into a table row.
    Non-template text outside entries is returned as verbatim blocks.
    """
    entries, outside, block, cur = [], [], [], None

    def flush_block():
        if any(ln.strip() for ln in block):
            outside.append("\n".join(block).strip("\n") + "\n")
        block.clear()

    for ln in text.splitlines():
        head = heading_entry(ln)
        if head:
            flush_block()
            if cur: entries.append(cur)
            date, label, title = head
            cur = {"date": date, "label": label, "title": title, "raw": [ln],
                   "fields": {}, "cur": None, "loose": False}
            continue
        if cur is not None and (ln.strip() == "---" or HEADING.match(ln) or ln.startswith("# ")):
            entries.append(cur); cur = None
        if cur is None:
            if is_template(ln):
                flush_block()
            elif ln.strip() or block:
                block.append(ln)
            continue
        cur["raw"].append(ln)
        if not ln.strip():
            if cur["cur"]: cur["fields"][cur["cur"]].append(ln)
            continue
        f = FIELD.match(ln)
        if f and f.group(1).strip().lower() in FIELDS:
            k = FIELDS[f.group(1).strip().lower()]
            cur["cur"] = k
            cur["fields"].setdefault(k, []).append(f.group(2))
        elif cur["cur"]:
            cur["fields"][cur["cur"]].append(ln)
        else:
            cur["loose"] = True
    if cur: entries.append(cur)
    flush_block()
    return entries, outside


def norm(text):
    return re.sub(r"\s+", " ", text).strip()


def unaccounted(text, entries, output):
    """Input lines whose text does not appear in the generated output.

    Independent of the parser's bookkeeping: every non-blank, non-template line
    of the flat log (its value, for a field line) must be found in what is about
    to be written. Entry headings are covered by the Date column and category.
    """
    heads = {e["raw"][0] for e in entries}
    hay = norm(output)
    missing = [e["raw"][0] for e in entries
               if e["title"] and norm(e["title"].replace("|", "\\|")) not in hay]
    for ln in text.splitlines():
        s = ln.strip()
        if not s or is_template(ln) or ln in heads:
            continue
        f = FIELD.match(s)
        value = f.group(2) if f and f.group(1).strip().lower() in FIELDS else s
        value = norm(value)
        if value and value not in hay and value.replace("|", "\\|") not in hay:
            missing.append(s)
    return missing


def has_rows(path):
    if not os.path.exists(path):
        return False
    with open(path, encoding="utf-8") as f:
        return any(ln.startswith("| ") and not ln.startswith("| Date |") for ln in f)


def render_table(cat, rs, today, owner):
    body = ["---", f"last_updated: {today}", f"owner: {owner}",
            f"scope: Mistake log entries, category {cat}", "---", "",
            f"# Mistake log: {cat}", "",
            f"Part of the [mistake log index](../mistake-log.md). One row per distinct mistake; "
            "a recurrence bumps Count and Last seen instead of adding a row.", "",
            "| Date | Mistake | Correction | Prevention | Files involved | Count | Last seen |",
            "|---|---|---|---|---|---|---|"]
    for r in rs:
        body.append(f"| {r['date']} | {r['mistake']} | {r['correction']} | {r['prevention']} | {r['files']} | {r['count']} | {r['last']} |")
    return "\n".join(body) + "\n"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--root", default=".")
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--override", action="append", default=[], help="N=category (1-based entry number)")
    ap.add_argument("--owner", default="agent-harness", help="owner: frontmatter value (default: agent-harness)")
    a = ap.parse_args()
    owner = a.owner.strip() or "agent-harness"
    base = os.path.join(a.root, "docs/ai-knowledge/ai-patterns")
    flat = os.path.join(base, "mistake-log.md")
    text = open(flat, encoding="utf-8").read()
    if "mistake-log/" in text and "| Category |" in text:
        sys.exit("Already in index format; nothing to split.")
    body, kept_comments = split_comments(text)
    entries, outside = parse(body)
    ov = {int(k): v for k, v in (o.split("=", 1) for o in a.override)}
    rows, unparsed = {}, []
    for i, e in enumerate(entries, 1):
        f = e["fields"]
        if e["loose"] or "mistake" not in f or "correction" not in f:
            unparsed.append("\n".join(e["raw"]).rstrip() + "\n")
            print(f"entry {i}: kept verbatim in unparsed.md ({e['raw'][0].strip()})")
            continue
        label = e["label"].strip()
        cat = ov.get(i) or category_for(label)
        if cat not in CATS: cat = re.sub(r"[^a-z0-9-]+", "-", cat.lower()).strip("-") or "other"
        rec = [d for r in f.get("recurrence", []) for d in DATE.findall(r)]
        dm = DATE.search(" ".join(f.get("date", [])))
        date = e["date"] or (dm.group(0) if dm else "unknown")
        mistake = cell(f["mistake"])
        if e["title"]: mistake = f"**{e['title'].replace('|', chr(92) + '|')}.** " + mistake
        # A label that maps to no category (e.g. "Workflow") is kept in the row.
        if label and category_for(label) == "other" and label.strip("[] ").lower() != "other":
            mistake = f"[{label.strip('[] ').replace('|', chr(92) + '|')}] " + mistake
        row = {"date": date, "mistake": mistake, "correction": cell(f["correction"]),
               "prevention": cell(f.get("prevention", [])), "files": cell(f.get("files", [])) or "n/a",
               "count": 1 + len(rec), "last": max([date] + rec) if date != "unknown" else (max(rec) if rec else "unknown")}
        rows.setdefault(cat, []).append(row)
        print(f"entry {i}: {date} {label or '-'} -> {cat}")
    loose = outside + kept_comments
    for block in loose:
        first = block.strip().splitlines()[0]
        print(f"text outside entries, kept verbatim in unparsed.md: {first[:70]}")
    n_rows = sum(len(v) for v in rows.values())
    if n_rows + len(unparsed) != len(entries):
        sys.exit(f"entry count mismatch: {len(entries)} parsed vs {n_rows + len(unparsed)} written; nothing written")
    print(f"parsed {len(entries)}, tables {n_rows}, unparsed {len(unparsed)}, outside-entry blocks {len(loose)}")

    today = datetime.date.today().isoformat()
    files = {f"{cat}.md": render_table(cat, rs, today, owner) for cat, rs in sorted(rows.items())}
    if unparsed or loose:
        parts = ["# Mistake log: unparsed", "",
                 "Entries and text the split could not turn into table rows, kept verbatim. "
                 "Run `review-mistakes` to fold them into a category table.", ""]
        parts += unparsed
        if loose:
            parts += ["## Text found outside entries", ""] + loose
        files["unparsed.md"] = "\n".join(parts)
    missing = unaccounted(body, entries, "\n".join(files.values()) + "\n".join(kept_comments))
    if missing:
        print("Refusing to write: these lines would be lost:", file=sys.stderr)
        for ln in missing:
            print(f"  {ln}", file=sys.stderr)
        sys.exit(1)
    if not entries and not loose:
        sys.exit("No entries found; nothing to split (the flat file is left as is).")
    if a.dry_run: return

    d = os.path.join(base, "mistake-log")
    targets = [os.path.join(d, name) for name in files]
    busy = [t for t in targets if has_rows(t) or (t.endswith("unparsed.md") and os.path.exists(t))]
    if busy:
        sys.exit("Refusing to overwrite existing entries in: " + ", ".join(busy) + ". Merge or move them first.")
    os.makedirs(d, exist_ok=True)
    idx = []
    for cat, rs in sorted(rows.items()):
        known = [r["last"] for r in rs if r["last"] != "unknown"]
        idx.append((cat, len(rs), max(known) if known else "unknown"))
    if "unparsed.md" in files:
        idx.append(("unparsed", len(unparsed) + len(loose), "unknown"))
    for name, content in files.items():
        with open(os.path.join(d, name), "w", encoding="utf-8") as fh:
            fh.write(content)
    lines = ["---", f"last_updated: {today}", f"owner: {owner}",
             "scope: Index of recurring agent correction patterns (category tables live in mistake-log/)", "---", "",
             "# Mistake Log", "",
             "Recurring agent errors, kept so later sessions do not repeat them. This file is the index; "
             "entries live in one table per category under `mistake-log/`. At session start, read this index and "
             "open only the categories that match the work. Record corrections with `log-mistake`; prune and "
             "promote with `review-mistakes`.", "",
             "| Category | Entries | Last updated |", "|---|---|---|"]
    for cat, n, last in idx:
        lines.append(f"| [{cat}](./mistake-log/{cat}.md) | {n} | {last} |")
    lines += ["", "Last reviewed: never", ""]  # Step 6 of review-mistakes sets the date
    with open(flat, "w", encoding="utf-8") as fh:
        fh.write("\n".join(lines))
    for name in files:
        print(f"wrote {os.path.join(d, name)}")
    print(f"wrote {flat} (index)")


if __name__ == "__main__":
    main()
