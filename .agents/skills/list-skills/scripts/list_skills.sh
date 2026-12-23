#!/bin/sh
# List skills installed on disk, built at run time from SKILL.md frontmatter.
#
# Usage: list_skills.sh [--source] [--format text|tsv] [repo_root]
#
# Scans, in order (first source wins on duplicate names):
#   skills/  .agents/skills/  .claude/skills/  .agent-harness/skills/
# For each skill prints: name, first sentence of the description, and the
# trigger type: "auto+manual" when the "### Automatic" subsection under
# "## Triggers" has content other than "None", else "manual".
set -eu

SHOW_SOURCE=0
FORMAT=text
ROOT=.
while [ $# -gt 0 ]; do
  case "$1" in
    --source) SHOW_SOURCE=1 ;;
    --format) shift; FORMAT="${1:-}" ;;
    --format=*) FORMAT="${1#--format=}" ;;
    -h|--help) sed -n '2,10p' "$0"; exit 0 ;;
    -*) echo "list_skills.sh: unknown option $1" >&2; exit 2 ;;
    *) ROOT="$1" ;;
  esac
  shift
done
case "$FORMAT" in text|tsv) ;; *) echo "list_skills.sh: --format must be text or tsv" >&2; exit 2 ;; esac
[ -d "$ROOT" ] || { echo "list_skills.sh: no such directory: $ROOT" >&2; exit 2; }

found=0
for src in skills .agents/skills .claude/skills .agent-harness/skills; do
  for f in "$ROOT/$src"/*/SKILL.md; do [ -f "$f" ] && found=1 && break; done
done
if [ "$found" -eq 0 ]; then
  echo "list_skills.sh: no SKILL.md found under skills/, .agents/skills/, .claude/skills/ or .agent-harness/skills/ in $ROOT" >&2
  exit 1
fi

for src in skills .agents/skills .claude/skills .agent-harness/skills; do
  dir="$ROOT/$src"
  [ -d "$dir" ] || continue
  for f in "$dir"/*/SKILL.md; do
    [ -f "$f" ] || continue
    awk -v src="$src" '
      function trim(s) { sub(/^[ \t]+/, "", s); sub(/[ \t\r]+$/, "", s); return s }
      function unquote(s) { if (s ~ /^".*"$/ || s ~ /^'"'"'.*'"'"'$/) s = substr(s, 2, length(s) - 2); return s }
      NR == 1 { if ($0 != "---") exit; infm = 1; next }
      infm && $0 == "---" { infm = 0; next }
      infm {
        if ($0 ~ /^[A-Za-z_-]+:/) {
          key = $0; sub(/:.*/, "", key)
          val = $0; sub(/^[^:]*:[ \t]*/, "", val); val = trim(val)
          cur = key
          if (key == "name") name = unquote(val)
          if (key == "description") { if (val ~ /^[>|][-+]?$/) desc = ""; else desc = unquote(val) }
        } else if (cur == "description") {
          line = trim($0); if (line != "") desc = (desc == "" ? line : desc " " line)
        }
        next
      }
      /^## / { intrig = ($0 ~ /^## Triggers/); inauto = 0; next }
      intrig && /^### / { inauto = ($0 ~ /^### Automatic/); next }
      inauto {
        line = trim($0)
        if (line == "") next
        if (!seen_auto) {
          seen_auto = 1
          l = tolower(line); gsub(/[*_`-]/, "", l); l = trim(l)
          if (l ~ /^none/) auto = 0; else auto = 1
        }
      }
      END {
        if (name == "") exit
        s = desc
        gsub(/e\.g\. /, "e.g.\001", s); gsub(/i\.e\. /, "i.e.\001", s)
        if (match(s, /\. /)) s = substr(s, 1, RSTART)
        gsub(/\001/, " ", s)
        printf "%s\t%s\t%s\t%s\n", name, (auto ? "auto+manual" : "manual"), src, s
      }
    ' "$f"
  done
done | awk -F '\t' 'seen[$1]++ { next } { print }' | LC_ALL=C sort -t "$(printf '\t')" -k2,2 -k1,1 |
awk -F '\t' -v show="$SHOW_SOURCE" -v fmt="$FORMAT" '
  {
    if (fmt == "tsv") {
      if (show) print $1 "\t" $2 "\t" $3 "\t" $4; else print $1 "\t" $2 "\t" $4
    } else {
      printf "%s  [%s]%s\n  %s\n\n", $1, $2, (show ? "  (" $3 ")" : ""), $4
    }
  }
'

