---
name: upgrade-framework
description: >-
  AI-assisted agent-harness upgrade for a consumer repo. Moves the
  `.agent-harness/` submodule to the latest release of your harness remote
  (migrating an agent-harness 1.x install at `.ai-framework/` on the way), runs the mechanical
  upgrade script, then reviews what changed: new skills that need AGENTS.md
  entries, repo-specific context that updated skills rely on, local skill
  forks, and migration notes. Use after bumping the submodule, when the
  session-start check says it is behind, or when asked to upgrade the harness.
---

# Upgrade Framework

## Context Required
HIGH-CONTEXT: AGENTS.md, current skill state, harness changelog

## Triggers

### Automatic
- Session start reports the `.agent-harness` submodule is behind its remote
- User says "upgrade the harness", "update agent-harness", "pull latest harness", "upgrade the framework"

### Manual
- `/upgrade-framework`
- "upgrade framework"
- "sync framework"

## Instructions

### The agent-harness repo itself: self-upgrade

When working in the agent-harness repository itself (`skills/`, `hooks/`,
`templates/` and `scripts/` at the checkout root), the checkout is both
harness source and install target; there is no nested `.agent-harness/` to
bump. Update it through its normal branch + PR flow, then run:

```sh
scripts/upgrade-repo.sh --self
```

Continue with the review in Steps 5–7 using root paths. For separate calls use
`scripts/validate-setup.sh --self`, `scripts/install-hooks.sh --self`, and
`scripts/sync-skills.sh --self`. Run the relevant regression tests before the
PR. Never run the consumer commands below against this checkout's parent
directory.

### Step 1: Check Current State

Shell variables (`HARNESS_DIR`, `OLD_SHA`, `TARGET`) do not survive between
separate tool calls in most agent shells: set them again in each call that
uses them.

1. Read `AGENTS.md` for repo context (project type, `Main branch` row, test commands, conventions).
2. **Find the install.** `HARNESS_DIR=.agent-harness`. If only `.ai-framework/` exists, this is an **agent-harness 1.x install**: keep `HARNESS_DIR=.ai-framework` for Steps 1–4; the mechanical upgrade in Step 4 renames it (see `references/migrating-1x.md`).
3. **Make sure the harness is a checkout of its own** before any
   `git -C "$HARNESS_DIR"` command. In a fresh clone the submodule is an empty
   directory, and git run there silently acts on the consumer repository
   (fetching its remote, detaching its HEAD). Run this, and continue only when
   it prints `harness checkout: OK`:
   ```sh
   HARNESS_DIR=${HARNESS_DIR:-.agent-harness}
   harness_ok() {
     [ -d "$HARNESS_DIR" ] &&
       [ "$(git -C "$HARNESS_DIR" rev-parse --show-toplevel 2>/dev/null)" = "$(cd "$HARNESS_DIR" && pwd -P)" ]
   }
   harness_ok || git submodule update --init -- "$HARNESS_DIR" ||
     echo "NOTE: the pinned commit could not be checked out; see references/pinned-commit.md" >&2
   if harness_ok; then echo "harness checkout: OK"; else echo "STOP: $HARNESS_DIR is not an initialized checkout" >&2; fi
   ```
   If the init fails with "did not contain <sha>" or "not our ref" (the
   `NOTE` line), the pinned commit is gone from the remote: follow **Pinned
   commit missing upstream** (`references/pinned-commit.md`), then come back. Any other failure (no
   access, wrong URL; the `STOP` line): stop and report it; never run the
   steps below against an uninitialized directory.
4. Inspect the consumer's branch, status and staged diff, and the submodule's
   branch and status, before changing either. Preserve existing edits and
   index entries. If either checkout has unrelated changes, or the submodule
   is on a feature branch, prepare the upgrade in an isolated clone or
   worktree with its own initialized submodule. Do not stash, reset, switch
   the user's feature branch, or reuse a submodule checkout shared with an
   active worktree. A moved `$HARNESS_DIR` gitlink (` M .agent-harness`) left
   by that recovery is part of this upgrade, not an unrelated change.
5. Never commit the upgrade on the base branch: create a branch such as
   `chore/upgrade-agent-harness` from the base (resolve the base: the user →
   AGENTS.md `Main branch` row → `origin/HEAD`).
6. Record the revision you are upgrading from. Take it from the gitlink
   committed in the consumer, not from the submodule's HEAD (which may
   already have moved):
   ```sh
   OLD_SHA=$(git rev-parse --verify --quiet "HEAD:$HARNESS_DIR"); echo "${OLD_SHA:-none}"
   ```
7. **Resolve the upgrade target** (your harness remote and branch; never assume `origin/main`):
   ```sh
   NAME=$(git config -f .gitmodules --get-regexp '^submodule\..*\.path$' \
     | awk -v p="$HARNESS_DIR" '$2 == p { sub(/^submodule\./, "", $1); sub(/\.path$/, "", $1); print $1 }')
   git config -f .gitmodules --get "submodule.$NAME.url"   # must be YOUR agent-harness remote
   BRANCH=$(git config -f .gitmodules --get "submodule.$NAME.branch" || true)
   git -C "$HARNESS_DIR" fetch --tags origin
   [ -n "$BRANCH" ] || BRANCH=$(git -C "$HARNESS_DIR" symbolic-ref --short refs/remotes/origin/HEAD 2>/dev/null | sed 's|^origin/||')
   [ -n "$BRANCH" ] || { git -C "$HARNESS_DIR" remote set-head origin --auto && BRANCH=$(git -C "$HARNESS_DIR" symbolic-ref --short refs/remotes/origin/HEAD | sed 's|^origin/||'); }
   TARGET="origin/$BRANCH"
   git -C "$HARNESS_DIR" log --oneline -1 "$TARGET"
   ```
   If the URL is not the agent-harness remote you mean to track (for example
   a 1.x install whose remote has since moved), stop and ask for the right
   URL, then `git submodule set-url -- "$HARNESS_DIR" <url>`,
   `git submodule sync -- "$HARNESS_DIR"`, and fetch again. To pin a release branch, set it once with
   `git config -f .gitmodules submodule.$NAME.branch <branch>`. To upgrade to a
   release tag instead of the branch tip, set `TARGET=v<version>`.
8. If `$OLD_SHA` equals `$(git -C "$HARNESS_DIR" rev-parse "$TARGET")` and this
   is not a 1.x install, report "already up to date" and stop.

If the pinned commit is gone from the remote, follow
`references/pinned-commit.md` (in this skill's directory) before Step 2.

### Step 2: Review What Changed

Work out the version you are coming from and the notes to read (run the
target's copy, which reads everything through git, so it works whatever the
checkout currently holds):

```sh
git -C "$HARNESS_DIR" show "${TARGET}:scripts/lib/upgrade_range.py" > "${TMPDIR:-/tmp}/upgrade_range.py" &&
  python3 "${TMPDIR:-/tmp}/upgrade_range.py" --repo . --harness-dir "$HARNESS_DIR" --target "$TARGET"
```

It prints the old commit (and whether it still exists), the previous version
and how it was derived (`references/pinned-commit.md` lists the methods),
then every `CHANGELOG.md` section and `changelog/*.md` note newer than that
version. If it prints `unknown`, read every note.

When the range is a real commit range, the commit list is supporting
context: `git -C "$HARNESS_DIR" log --format='%h %s' "$OLD_SHA..$TARGET"`.

Categorize: new skills, updated skills, updated templates, updated scripts,
breaking changes. Read every listed section and note before running
anything. `CHANGELOG.md` and `changelog/*.md` are the migration source of
truth; commit messages are supporting context.

### Step 3: Move the Submodule

On the clean upgrade checkout (the Step 1 check printed `harness checkout:
OK`), use the fetched commit directly so the submodule's local branch does
not need to change:

```sh
git -C "$HARNESS_DIR" checkout --detach "$TARGET"
```

Do not run this against a dirty or active feature checkout.

### Step 4: Run the Mechanical Upgrade

```sh
"$HARNESS_DIR"/scripts/upgrade-repo.sh
```

It performs skill sync (classifying `framework`, `repo-local` and
`framework-fork` skills and writing lockfile v2), deploys Claude/Codex/Cursor
agents and skill mirrors, structurally merges harness configs and hooks,
installs git hooks (chaining any existing ones), validates, runs Doctor, and
lists every path it changed (Step 8 stages from that list).
Treat fork/divergence warnings and `MIGRATION REQUIRED` messages as decisions
for you, never as something to reset blindly. Exit 0 means nothing needs you
beyond reviewing any reported forks. Exit 3 means it finished but something
needs you: `REVIEW` lines, `ACTION REQUIRED` items, or a Doctor `FAIL`
(for example `skill-parity` when only one mirror of a skill was edited:
make `.agents/skills/<name>` and `.claude/skills/<name>` identical with the
version you keep). Resolve each one. If it stops with
`MIGRATION REQUIRED`, resolve that item and rerun. Exit 2 means a bad argument
or a refused layout, and nothing was written: the harness must sit at
`.agent-harness/` (or the 1.x `.ai-framework/`) at the top level of the project's
git repository, not in your home directory, and be registered as a submodule.
Fix what the message names; for a copy that is vendored on purpose (plain
files, no submodule) re-run with `--vendored`.

For a 1.x install (`.ai-framework/`), read `references/migrating-1x.md`:
what the script migrates by itself and the checks to run after it.

### Step 5: Intelligent Review

#### 5a: New Skills
For each newly installed skill: read its `SKILL.md`, add it to the AGENTS.md
skills table (matching the existing format), and add trigger lines to Quick
Triggers if it has automatic triggers.

#### 5b: Updated Skills — Repo-Specific Carryover
Skills are harness-owned and not modified locally; they read repo context from
AGENTS.md (their `Context Required` header). For each updated skill, check
AGENTS.md still provides what it needs:
- base branch (`Main branch` row) and test/build/lint commands
- deployment or release constraints
- the repo's data-scoping rules, if it declares any
- issue tracker keys, if it uses a tracker
- for Unity repos: the Unity project path, editor version, and the headless test command

If a skill now needs context AGENTS.md lacks, flag it: "Skill `{name}` now
references `{field}` but AGENTS.md doesn't include it. Add it?"

#### 5c: Repo-Specific Skills and Forks
For each `repo-local` skill: check whether it overlaps a new harness skill and
say so. For each `framework-fork`: keep the fork, harvest the generic
improvement upstream (`harvest-skill`), or deliberately reset to the harness
source. Divergent `.agents`/`.claude` copies need a content review; never
choose by timestamp.

#### 5d: AGENTS.md Template Diff
Compare AGENTS.md with the current template for its stack
(`$HARNESS_DIR/templates/AGENTS.<stack>.md`; stacks: unity rails react node
swift python docs generic). For a repo with several stacks, use the primary
one, the stack `init-repo.sh` detects (first match: unity, rails, react, node,
swift, python, docs, generic), and mention the others' template-only sections
as suggestions.

- **A 2.x AGENTS.md:** the skills table and trigger section are harness-owned
  sections inside the repo-owned file: update those; propose everything else.
- **A 1.x AGENTS.md** (no 2.x trigger table or Working Agreement, often over
  the 150-line budget): restructure it onto the 2.x template's section order
  with the user's confirmation, keeping every piece of repo content: project
  facts, commands, constraints, things to avoid, quick-reference rows. Apply
  the template's new sections (triggers, Working Agreement, `Main branch` and
  `Max parallel tasks` rows, evidence constraint) filled from the repo, and
  drop only 1.x harness boilerplate the template replaces (old trigger blocks,
  shim notes, legacy command lists).
- **Budget:** AGENTS.md stays within 150 lines. Content that does not fit
  moves verbatim into a KB doc (for example
  `docs/ai-knowledge/architecture/module-inventory.md`) that is linked from
  AGENTS.md and indexed in `docs/ai-knowledge/README.md`; never delete repo
  content to fit.

#### 5e: Mistake log format
If `docs/ai-knowledge/ai-patterns/mistake-log.md` is still a flat 1.x log
with entries, the mechanical upgrade kept it as is, did not seed the category
tables next to it, and reported `ACTION REQUIRED`. Split it in this upgrade so
the commit never holds a half-migrated log: show the dry run, review the
category of each entry (override with `--override N=category`), then write:

```sh
python3 .agent-harness/skills/review-mistakes/scripts/split-mistake-log.py --dry-run
python3 .agent-harness/skills/review-mistakes/scripts/split-mistake-log.py
```

It writes nothing if a line would be lost. Stage `mistake-log.md` and the
new `mistake-log/*.md` tables by name with the upgrade (Step 8). The split
does not need a clean tree for this: git `HEAD` still holds the flat file.
If the user would rather keep the flat log, leave it: `log-mistake` still
appends to it, and `review-mistakes` splits it later.

#### 5f: KB date metadata
The Doctor's `staleness` detector accepts a 1.x `**Last Updated**` footer
(INFO) and warns about KB docs with no date at all. Do not mass-edit the
user's docs during the upgrade; report the list. Add `last_updated:`
frontmatter (with `owner` and `scope`) only to the docs you touch, taking each
date from `git log -1 --format=%cs -- <file>`.

### Step 6: Verify Derived Files and Native Integrations

- `CLAUDE.md` must be `@AGENTS.md` once unique legacy content has been moved
  into AGENTS.md, a scoped nested pair, or the KB. Never overwrite or
  regenerate a divergent `CLAUDE.md` before reviewing it. The upgrade reports
  it once as `ACTION REQUIRED`; the validate `FAIL` and Doctor
  `claude-single-source` `FAIL` it also prints are the same item. Move the
  unique content (keyword-to-doc tables usually belong in the KB index's
  "When to Read" cells), then make the file the single line `@AGENTS.md`.
- Native LSP (Claude Code), when the stack has an official plugin:
  `"$HARNESS_DIR"/scripts/configure-native-lsp.sh --stack STACK` prints it;
  add `--apply` to install at project scope. The plugin needs its language
  server binary on PATH. Cursor uses its editor extensions; Codex relies on
  the compile/typecheck/lint/test commands in AGENTS.md. Never add an
  LSP-over-MCP bridge.
- Config merges: read the script's preservation messages. Any harness entry a
  release added and the script could not place is merged structurally (JSON/TOML
  parsers, never text concatenation) into `.mcp.json`, `.cursor/mcp.json`,
  `.codex/config.toml`, `.claude/settings.json`, `.codex/hooks.json`,
  `.cursor/hooks.json`, without overwriting repo overrides or credentials.
- Hooks: distinguish configured from trusted/running. Codex loads project hooks
  and agents only in a trusted project and asks for `/hooks` review of changed
  definitions; report that gate instead of claiming the hook runs.

### Step 7: Validate

```sh
"$HARNESS_DIR"/scripts/validate-setup.sh
sh "$HARNESS_DIR"/scripts/doctor/run-doctor.sh .
```

Fix any `validate-setup.sh` error and any Doctor `FAIL`; `WARN`/`INFO` are
advisory. Run the repo's own tests if hooks, configs, or scripts it depends on
changed.

### Step 8: Commit

Stage exactly what the upgrade changed, then run `pre-commit-check` on the
staged set, then commit in a separate step. Never `git add -A`, `git add .`,
`git add --all`, or a bare directory.

`upgrade-repo.sh` ends with the complete list of paths it created (`A`: new,
not in `HEAD`, including a new or renamed `.agent-harness` gitlink),
modified (`M`) or deleted (`D`), between `BEGIN AGENT-HARNESS CHANGES` and
`END AGENT-HARNESS CHANGES`, and writes the same `<code><TAB><path>` lines to
`$(git rev-parse --absolute-git-dir)/agent-harness-changes.tsv`. It includes
everything: mirrors, agents, configs, `.gitignore`, KB seeds, `.plans/README.md`,
replaced or deleted `.github/workflows/` files, and the submodule gitlink,
`.gitmodules` and a removed `.ai-framework` gitlink. A re-run keeps the
previous run's rows that are still uncommitted. A code ending in `!` (`M!`,
`A!`, `D!`) means that file already had your own uncommitted state before the
run: show `git diff -- <path>` and stage it only after the user confirms.

Stage from that list. The snippet is POSIX `sh` and safe to paste into sh,
bash, dash or zsh (its variable names avoid zsh's special parameters such as
`path` and `status`); paths with spaces are fine:

```sh
list="$(git rev-parse --absolute-git-dir)/agent-harness-changes.tsv"
tab=$(printf '\t')
if [ -f "$list" ]; then
  while IFS="$tab" read -r code file; do
    case "$code" in
      A|M) git add -- "$file" && echo "staged: $file" ;;
      D) git rm -q --cached --ignore-unmatch -- "$file" && echo "staged deletion: $file" ;;
      *) echo "review first (had uncommitted edits before the upgrade): $file" ;;
    esac
  done < "$list"
else
  echo "no change list: re-run the upgrade script" >&2
fi
git status --short
```

Then add, by name, the files you edited yourself in Steps 4–6 (for example
`AGENTS.md`, the split mistake log, a workflow you fixed by hand). Anything
else `git status` shows is unrelated to the upgrade and stays unstaged. Run
`pre-commit-check`, then commit with the release version in the subject (the
tag, else the newest `CHANGELOG.md` release, else the short SHA) and the
commits in the body:

```sh
v=$(git -C .agent-harness describe --tags 2>/dev/null | sed 's/^v//')
[ -n "$v" ] || v=$(sed -n 's/^## \[\([0-9][0-9.]*\)\].*/\1/p' .agent-harness/CHANGELOG.md | sed -n '1p')
[ -n "$v" ] || v=$(git -C .agent-harness rev-parse --short HEAD)
old=$(git rev-parse --short HEAD:.agent-harness 2>/dev/null || git rev-parse --short HEAD:.ai-framework 2>/dev/null || echo none)
git commit -m "chore: upgrade agent-harness to $v" -m "agent-harness $old -> $(git -C .agent-harness rev-parse --short HEAD)"
```

Push and open the PR only after the user confirms.

### Step 9: Report

- Harness version: old → new (versions and short SHAs; how the old version
  was derived if the old pin was missing upstream), and the remote/branch tracked
- 1.x layout migration performed (yes/no) and any references left for review
- New skills (one line each) and updated skills
- AGENTS.md changes made, and suggestions not applied
- Repo-local skills and forks, with the decision for each
- Validation and Doctor results
- Anything still needing you: auth, Codex hook trust, LSP binaries

## Output

- `.agent-harness/` submodule at the new revision (renamed from `.ai-framework/` for 1.x installs)
- Updated skill mirrors, agent definitions (Claude, Codex, Cursor), lockfile, and harness configs
- Updated `AGENTS.md` skills table / triggers and verified `CLAUDE.md`
- A commit on an upgrade branch, staged with targeted adds only

## Examples

### Routine upgrade

```
User: /upgrade-framework

Agent:
1. .agent-harness is 3 commits behind origin/{branch} (branch from the submodule's origin/HEAD)
2. Changelog range: 1 new skill (add-defect), 2 updated (create-bug-plan, execute-task)
3. Creates chore/upgrade-agent-harness, detaches the submodule at origin/{branch}, runs upgrade-repo.sh
4. AGENTS.md: Main branch is "develop" — create-bug-plan reads that row, nothing to change
5. Adds add-defect to the AGENTS.md skills table
6. validate-setup + Doctor clean; stages the 14 paths the script listed plus AGENTS.md; pre-commit-check clean
7. Reports: "Upgraded agent-harness abc1234 → def5678. 1 new skill, 2 updated.
   AGENTS.md skills table updated. Ready to push when you confirm."
```

A 1.x install with a pin missing upstream: `references/migrating-1x.md` (example at the end).
