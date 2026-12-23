# Migrating an agent-harness 1.x install

Part of the `upgrade-framework` skill (Step 4).

## What the upgrade script does

agent-harness 2.x installs at `.agent-harness/`; the 1.x layout used
`.ai-framework/`. When run from a 1.x install, `upgrade-repo.sh` itself:

1. renames the submodule with `git mv .ai-framework .agent-harness` (this updates the `.gitmodules` path; the rename is staged for your review) and re-runs itself from the new path. If both directories exist it stops with `MIGRATION REQUIRED` and prints the manual steps: follow them, after reviewing the old directory;
2. renames the submodule itself to `.agent-harness`: the `.gitmodules` section (staged), the `.git/config` section, and, in the main worktree when the submodule's gitfile points there, `.git/modules/.ai-framework` → `.git/modules/.agent-harness`;
3. rewrites project harness configs, permission rules and MCP entries that point at `.ai-framework/`, and replaces the old managed `.gitignore` block with the `# BEGIN:AGENT-HARNESS` block;
4. recognizes unedited agent-harness 1.x copies by fingerprint (`scripts/lib/legacy-1x.json`; 1.x wrote no lockfile) and updates them: skills and agent roles become harness-owned (copies of something 2.x no longer ships are pruned), 1.x git hooks are replaced, a 1.x `CLAUDE.md` becomes the `@AGENTS.md` import, the knowledge-base index and an unedited mistake log are replaced with the 2.x seeds (a flat log with entries is kept for Step 5e), and copied 1.x workflow templates are replaced (`pr-ready-check.yml` is deleted). Anything you edited is kept: skills and roles become `framework-fork` for review in Step 5, edited git hooks are chained;
5. reports the remaining references it would not change on its own (only when it renamed or rewrote something this run), and every 1.x workflow copy you edited that it kept (CI still runs it); each of these is a `REVIEW` line and makes the exit code 3.

After it finishes, set `HARNESS_DIR=.agent-harness` and:

- re-list what is left: `python3 .agent-harness/scripts/lib/migrate_layout.py report --repo . --migrated`
  prints your files that still mention `.ai-framework/` or 1.x harness paths
  (`skills/TRIGGER-CHECKLIST.md`), skipping the harness checkout and every
  file the harness generates (its skill mirrors, agents, `docs/ai-commands/`,
  the lock), which legitimately describe the migration. Update what it lists
  by hand (prose in AGENTS.md, KB docs, CI workflows), with the user's
  confirmation for anything outside harness-managed files. Do not use a bare
  `grep -r` for this: it also matches the harness's own files;
- check `git config -f .gitmodules --get-regexp '^submodule\.'` shows the path `.agent-harness` and your agent-harness URL;
- if the report says it kept the submodule's git directory at `modules/.ai-framework` (a linked worktree, or a gitfile pointing elsewhere), leave it alone: git keeps using it and it is not tracked.

## Example

```
User: upgrade the harness

Agent:
1. Finds .ai-framework/ (1.x layout), empty in this clone. `git submodule update --init`
   fails: the pinned commit is gone from the remote (history rewrite). Recovers with
   `git submodule update --init --remote -- .ai-framework`; the check prints "harness checkout: OK"
2. upgrade_range.py: previous version 1.0.0 (1.x layout); notes to read: the 2.0 migration
   note and every later one; reads them, detaches at origin/{branch}
3. Runs .ai-framework/scripts/upgrade-repo.sh → renames to .agent-harness, rewrites configs
   and hooks; exit 3 with 2 items: CLAUDE.md (one item, even though validate and the Doctor
   also print it) and the flat mistake log with entries
4. Moves CLAUDE.md's unique keyword table into the KB index, makes CLAUDE.md `@AGENTS.md`;
   splits the mistake log after reviewing the dry run; migrate_layout.py report lists one
   `.ai-framework/` mention in AGENTS.md prose, fixed after confirming
5. Restructures the 1.x AGENTS.md onto the 2.x template, moving an overflow table into an
   indexed KB doc; validates, stages the change list plus its own edits, commits
   "chore: upgrade agent-harness to 2.0.1" on chore/upgrade-agent-harness
```
