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

1. Read `AGENTS.md` for repo context (project type, `Main branch` row, test commands, conventions).
2. **Find the install.** `HARNESS_DIR=.agent-harness`. If only `.ai-framework/` exists, this is an **agent-harness 1.x install**: keep `HARNESS_DIR=.ai-framework` for Steps 1–4; the mechanical upgrade in Step 4 renames it (see "Migrating the 1.x layout" below).
3. Inspect the consumer's branch, status and staged diff, and the submodule's
   branch and status, before changing either. Preserve existing edits and
   index entries. If either checkout has unrelated changes, or the submodule
   is on a feature branch, prepare the upgrade in an isolated clone or
   worktree with its own initialized submodule. Do not stash, reset, switch
   the user's feature branch, or reuse a submodule checkout shared with an
   active worktree.
4. Never commit the upgrade on the base branch: create a branch such as
   `chore/upgrade-agent-harness` from the base (resolve the base: the user →
   AGENTS.md `Main branch` row → `origin/HEAD`).
5. Record the current revision:
   ```sh
   OLD_SHA=$(git -C "$HARNESS_DIR" rev-parse --short HEAD); echo "$OLD_SHA"
   ```
6. **Resolve the upgrade target** (your harness remote and branch; never assume `origin/main`):
   ```sh
   NAME=$(git config -f .gitmodules --get-regexp '^submodule\..*\.path$' \
     | awk -v p="$HARNESS_DIR" '$2 == p { sub(/^submodule\./, "", $1); sub(/\.path$/, "", $1); print $1 }')
   git config -f .gitmodules --get "submodule.$NAME.url"   # must be YOUR agent-harness remote
   BRANCH=$(git config -f .gitmodules --get "submodule.$NAME.branch" || true)
   git -C "$HARNESS_DIR" fetch origin
   [ -n "$BRANCH" ] || BRANCH=$(git -C "$HARNESS_DIR" symbolic-ref --short refs/remotes/origin/HEAD 2>/dev/null | sed 's|^origin/||')
   [ -n "$BRANCH" ] || { git -C "$HARNESS_DIR" remote set-head origin --auto && BRANCH=$(git -C "$HARNESS_DIR" symbolic-ref --short refs/remotes/origin/HEAD | sed 's|^origin/||'); }
   TARGET="origin/$BRANCH"
   git -C "$HARNESS_DIR" log --oneline HEAD.."$TARGET"
   ```
   If the URL is not the agent-harness remote you mean to track (for example
   a 1.x install whose remote has since moved), stop and ask for the right
   URL, then `git submodule set-url -- "$HARNESS_DIR" <url>`,
   `git submodule sync -- "$HARNESS_DIR"`, and fetch again. To pin a release branch, set it once with
   `git config -f .gitmodules submodule.$NAME.branch <branch>`.
7. If `HEAD..$TARGET` is empty and this is not a 1.x install, report "already up to date" and stop.

### Step 2: Review What Changed

```sh
git -C "$HARNESS_DIR" log --format='%h %s' HEAD.."$TARGET"
git -C "$HARNESS_DIR" diff --name-only HEAD.."$TARGET" -- 'changelog/*.md' CHANGELOG.md
```

Categorize: new skills, updated skills, updated templates, updated scripts,
breaking changes. Read every changelog note in that exact range before running
anything. `CHANGELOG.md` and `changelog/*.md` are the migration source of
truth; commit messages are supporting context.

### Step 3: Move the Submodule

On the clean upgrade checkout, use the fetched commit directly so the
submodule's local branch does not need to change:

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

#### Migrating the 1.x layout

agent-harness 2.x installs at `.agent-harness/`; the 1.x layout used
`.ai-framework/`. When run from a 1.x install, `upgrade-repo.sh` itself:

1. renames the submodule with `git mv .ai-framework .agent-harness` (this updates the `.gitmodules` path; the rename is staged for your review) and re-runs itself from the new path. If both directories exist it stops with `MIGRATION REQUIRED` and prints the manual steps: follow them, after reviewing the old directory;
2. renames the submodule itself to `.agent-harness`: the `.gitmodules` section (staged), the `.git/config` section, and, in the main worktree when the submodule's gitfile points there, `.git/modules/.ai-framework` → `.git/modules/.agent-harness`;
3. rewrites project harness configs, permission rules and MCP entries that point at `.ai-framework/`, and replaces the old managed `.gitignore` block with the `# BEGIN:AGENT-HARNESS` block;
4. recognizes unedited agent-harness 1.x copies by fingerprint (`scripts/lib/legacy-1x.json`; 1.x wrote no lockfile) and updates them: skills and agent roles become harness-owned (copies of something 2.x no longer ships are pruned), 1.x git hooks are replaced, a 1.x `CLAUDE.md` becomes the `@AGENTS.md` import, the knowledge-base index and mistake log are replaced with the 2.x seeds, and copied 1.x workflow templates are replaced (`pr-ready-check.yml` is deleted). Anything you edited is kept: skills and roles become `framework-fork` for review in Step 5, edited git hooks are chained;
5. reports the remaining references it would not change on its own (only when it renamed or rewrote something this run), and every 1.x workflow copy you edited that it kept (CI still runs it); each of these is a `REVIEW` line and makes the exit code 3.

After it finishes, set `HARNESS_DIR=.agent-harness` and:

- `grep -rn '\.ai-framework' AGENTS.md CLAUDE.md .claude .codex .cursor .agents docs .github 2>/dev/null` and update what is left by hand (prose in AGENTS.md, CI workflows), with the user's confirmation for anything outside harness-managed files;
- check `git config -f .gitmodules --get-regexp '^submodule\.'` shows the path `.agent-harness` and your agent-harness URL;
- if the report says it kept the submodule's git directory at `modules/.ai-framework` (a linked worktree, or a gitfile pointing elsewhere), leave it alone: git keeps using it and it is not tracked.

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
swift python docs generic). Suggest missing sections, skill-table rows and
trigger items. The skills table and trigger section are harness-owned sections
inside the repo-owned file: update those; propose everything else. Keep
AGENTS.md within the 150-line budget.

#### 5e: Mistake log format
If `docs/ai-knowledge/ai-patterns/mistake-log.md` is still a flat log (no
category table), do not rewrite it during the upgrade. Offer `review-mistakes`,
whose first run splits it into per-category tables without losing entries.

### Step 6: Verify Derived Files and Native Integrations

- `CLAUDE.md` must be `@AGENTS.md` once unique legacy content has been moved
  into AGENTS.md, a scoped nested pair, or the KB. Never overwrite a divergent
  `CLAUDE.md` before reviewing it.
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

`upgrade-repo.sh` ends with the complete list of paths it created (`A`),
modified (`M`) or deleted (`D`), between `BEGIN AGENT-HARNESS CHANGES` and
`END AGENT-HARNESS CHANGES`, and writes the same `<code><TAB><path>` lines to
`$(git rev-parse --absolute-git-dir)/agent-harness-changes.tsv`. It includes
everything: mirrors, agents, configs, `.gitignore`, KB seeds, `.plans/README.md`,
replaced or deleted `.github/workflows/` files, and the submodule gitlink,
`.gitmodules` and a removed `.ai-framework` gitlink. A code ending in `!`
(`M!`) means that file already had your own uncommitted edits before the run:
show `git diff -- <path>` and stage it only after the user confirms.

Stage from that list (POSIX `sh`; works under sh, bash, dash and zsh's `sh`
emulation; paths with spaces are fine):

```sh
list="$(git rev-parse --absolute-git-dir)/agent-harness-changes.tsv"
tab=$(printf '\t')
if [ -f "$list" ]; then
  while IFS="$tab" read -r change path; do
    case "$change" in
      A|M) git add -- "$path" && echo "staged: $path" ;;
      D) git rm -q --cached --ignore-unmatch -- "$path" && echo "staged deletion: $path" ;;
      *) echo "review first (had uncommitted edits before the upgrade): $path" ;;
    esac
  done < "$list"
else
  echo "no change list: re-run the upgrade script" >&2
fi
git status --short
```

Then add, by name, the files you edited yourself in Steps 4–6 (for example
`AGENTS.md`, a workflow you fixed by hand). Anything else `git status` shows is
unrelated to the upgrade and stays unstaged. Run `pre-commit-check`, then:

```sh
git commit -m "chore: upgrade agent-harness to $(git -C .agent-harness rev-parse --short HEAD)"
```

Push and open the PR only after the user confirms.

### Step 9: Report

- Harness version: old → new (short SHAs), and the remote/branch tracked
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

### agent-harness 1.x install

```
User: upgrade the harness

Agent:
1. Finds .ai-framework/ (1.x layout). Its .gitmodules URL is not the remote to track:
   asks for the agent-harness URL, runs `git submodule set-url -- .ai-framework <url>`, fetches
2. Reads CHANGELOG.md for the range, detaches at origin/{branch}
3. Runs .ai-framework/scripts/upgrade-repo.sh → renames to .agent-harness, rewrites configs and hooks
4. grep finds one `.ai-framework/` mention in AGENTS.md prose; updates it after confirming
5. Validates, stages the script's change list (the renamed gitlink, .gitmodules, mirrors,
   replaced workflows, KB seeds) plus AGENTS.md; commits on chore/upgrade-agent-harness
```
