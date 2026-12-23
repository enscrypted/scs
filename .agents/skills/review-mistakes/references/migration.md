# Migrating a flat mistake-log.md

For repos that kept the agent-harness 1.x layout's single-file log.

Old format: one file, entries as `## [YYYY-MM-DD] - category` (or the seed's
`### [Category] - Description`) with `**Mistake:**`, `**Correction:**`,
`**Prevention:**`, `**Files involved:**` fields, and optional
`**Recurrence:** YYYY-MM-DD` lines. Headings written by hand are recognized
too: `## YYYY-MM-DD - Label` (no brackets), `## YYYY-MM-DD: label`,
`## [YYYY-MM-DD]` alone, `## YYYY-MM-DD - [label] - title`, and
`### Label - Description`.

New format: the same path becomes an index; entries become rows in
`mistake-log/<category>.md`.

## Procedure

1. Make sure git `HEAD` holds the flat log as it is now (`git diff --quiet HEAD -- docs/ai-knowledge/ai-patterns/mistake-log.md`); otherwise commit it first. HEAD is the backup of the flat file. Other changes may be pending: during a harness upgrade the split belongs in the upgrade commit, and an upgrade never seeds category tables next to a flat log with entries.
2. Dry run from the repo root. `<skill-dir>` is the directory holding this skill's SKILL.md (for example `.claude/skills/review-mistakes` or `.agents/skills/review-mistakes`):
   `python3 <skill-dir>/scripts/split-mistake-log.py --dry-run`
3. Show the entry-to-category assignment. The script maps legacy labels (`convention` to conventions, `data` or `migration` to data-and-migrations, `integration` to tooling-and-env, `testing` to testing, others to other; see Mapping rules). Labels like `convention` are coarse, so read each entry and override where a better category exists: `--override N=category` (N is the entry number in the dry-run output).
4. Run without `--dry-run`. Before writing anything, the script checks that every non-blank line of the flat log (other than the 1.x seed's own scaffolding: title, How to Use, rules, `Last Updated`, its format comment) appears in the output. If a line would be lost, or a target table already has rows, it exits 1 and writes nothing. A log with no entries at all (an untouched 1.x seed) also exits 1 and is left as is; replace it with the 2.0 index seed instead. Generated files get `owner: agent-harness` (matching the seeded KB files); pass `--owner NAME` to use another value.
5. Spot-check one multi-paragraph entry in its table row, confirm the index counts, then continue with the review steps.
6. Wrong categories after the split, before committing it: restore the flat file from `HEAD` without a destructive git command (`git show HEAD:docs/ai-knowledge/ai-patterns/mistake-log.md > docs/ai-knowledge/ai-patterns/mistake-log.md`), delete the category files the split created (they are new, untracked files; `git status` lists them), and rerun with the right `--override` values. Once the split is committed, move rows between tables by hand instead.

## Mapping rules

| Legacy label | Category |
|---|---|
| testing, test(s) | testing |
| convention(s), process, security | conventions |
| data, migration(s) | data-and-migrations |
| integration, tooling, infrastructure, infra, env | tooling-and-env |
| git, pr(s) | git-and-prs |
| communication | communication |
| performance, logic, api, anything else | other |

Labels are matched case-insensitively and may be bracketed or not, so
`## [YYYY-MM-DD] - [convention]` and `## [YYYY-MM-DD] - convention` map the
same way. Only the first word of a label counts, and it must end at whitespace or `]` (`testing/security` falls to other). The agent-harness test suite (`tests/test_split_mistake_log.py`) covers both forms.

Branch/PR/merge-workflow entries belong in git-and-prs, scope or intent misreads
in communication, even when their legacy label says `convention`.

## Field handling

- `Recurrence` lines: Count = 1 + number of recurrence dates; Last seen = latest recurrence date, else the entry date.
- Seed-format entries (`**Date**`, `**Error**`, `**Correct approach**`) map to Date, Mistake, Correction.
- The seed's own HTML comments (its format example) are ignored; any other comment is kept in `unparsed.md`.
- A label that maps to no category (for example `Workflow`) goes to other, and the row's Mistake cell starts with `[Workflow]` so the label is not lost.
- Multi-paragraph fields keep their text; paragraph and list breaks become `<br>` inside the cell, `|` is escaped.
- Entries missing a Mistake or Correction field, entries with text outside any field, and any non-seed text between entries are kept verbatim in `mistake-log/unparsed.md`.
