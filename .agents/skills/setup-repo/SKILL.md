---
name: setup-repo
description: >-
  Agent-led installation of agent-harness in a repo, or migration of an
  existing agent setup to it. Adds the `.agent-harness/` submodule, runs the
  init/upgrade scripts for the mechanical work, picks the stack template
  (including Unity), preserves divergent instructions and local skill forks,
  merges harness config structurally, and leaves the repo validated. Use when
  adding the harness to a repo or modernizing an existing install.
---

# Setup Repo

## Context Required
HIGH-CONTEXT: repo AGENTS.md (if present), harness changelog, current harness config

## Triggers

### Manual
- "set up agent-harness", "set up the harness", "set up the AI framework"
- "initialize this repo with the harness"
- "migrate this repo to agent-led setup"
- `/setup-repo`

## Instructions

### 1. Preflight

1. Read the repo's existing `AGENTS.md`, `CLAUDE.md`, skill directories
   (`.claude/skills/`, `.agents/skills/`), MCP configs, hook configs, stack
   files, and `git status`.
2. Decide which case this is:
   - **New install**: no harness submodule yet.
   - **Upgrade**: `.agent-harness/` exists → use `upgrade-framework` instead
     (its Step 1 initializes an empty submodule directory first and handles a
     pinned commit that no longer exists upstream).
   - **agent-harness 1.x install**: `.ai-framework/` exists → use `upgrade-framework`; its mechanical step renames the submodule to `.agent-harness/` and rewrites references.
3. Do not discard dirty work or repo-specific instructions. If the tree has
   unrelated changes, work in a separate branch or worktree; never stash or
   reset the user's work.
4. Create a branch for the setup (e.g. `chore/setup-agent-harness`) from the
   base branch (resolve: the user → AGENTS.md `Main branch` row →
   `origin/HEAD`); never commit the setup on the base branch.

### 2. Add the Submodule

The harness is consumed as a git submodule at `.agent-harness/`, pointing at
the user's own copy of agent-harness (a fork or clone of it on their git host,
for example `https://github.com/<you>/agent-harness.git`). Ask for the URL if
you do not know it; do not guess. If that copy is private, tell the user that
anyone cloning this repo with submodules (and CI, via the
`AGENT_HARNESS_TOKEN` secret) needs read access to it.

```sh
git submodule add https://github.com/<you>/agent-harness.git .agent-harness
if [ "$(git -C .agent-harness rev-parse --show-toplevel 2>/dev/null)" = "$(cd .agent-harness && pwd -P)" ]; then
  git -C .agent-harness log -1 --format='%h %s'
else
  echo "STOP: .agent-harness is not a checkout; git -C would act on this repository" >&2
fi
```

Never run `git -C .agent-harness ...` (or any harness script) until that
check passes: an empty or uninitialized directory makes git act on the
consumer repository instead.

Optionally pin a release branch: `git config -f .gitmodules submodule..agent-harness.branch <branch>`.
Fresh clones of the consumer then need `git submodule update --init`; say so
in the report.

### 3. Choose the Stack and Run Mechanical Setup

`init-repo.sh` detects the stack; pass `--stack` only to override it.

| Stack key | Detected from |
|---|---|
| `unity` | `ProjectSettings/ProjectVersion.txt` at the repo root or exactly one directory down (override: `git config harness.unityproject <path>`) |
| `rails` | `Gemfile` |
| `react` / `node` | `package.json` (react/next dependency → `react`) |
| `swift` | `Podfile`, `Package.swift` |
| `python` | `requirements.txt`, `pyproject.toml` |
| `docs` / `generic` | Markdown-only / anything else |

```sh
.agent-harness/scripts/init-repo.sh            # detected stack
.agent-harness/scripts/init-repo.sh --stack unity
```

It never overwrites an existing `AGENTS.md`/`CLAUDE.md` and never stages or
commits. It creates the KB seed (`docs/ai-knowledge/`), `.plans/`, skill and
agent mirrors for Claude Code, Codex and Cursor, the managed `.gitignore` block,
harness hook configs, and git hooks (chaining any existing hooks rather than
replacing them), then runs validation and Doctor, and prints the list of paths it changed
(Step 8 stages from it) and the next steps. In a new `AGENTS.md` it
fills the `Main branch` row from `origin/HEAD` (without a remote, only when
the repo has a single branch) and, for Unity, the editor version row; confirm
both. If the branch row is still a CUSTOMIZE comment (init prints a NOTE: no
`origin/HEAD` and more than one branch), ask the user which branch work merges
into and fill it in. Exit 3 means it finished with `ACTION REQUIRED` items
(including a Doctor `FAIL`): resolve each one. `MIGRATION REQUIRED`: stop the
script path and resolve the preservation decision before rerunning. Exit 2
means bad arguments or a refused layout, and nothing was written: the harness
must be at `.agent-harness/` at the top level of the project's git repository
(not your home directory) and registered as a submodule. For a copy vendored
on purpose (plain files, no submodule), re-run with `--vendored`.

**Unity repos.** After init, confirm with the user and record in AGENTS.md:

- the Unity project path (several projects found → pin one with `git config harness.unityproject <path>`)
- the editor version from `ProjectSettings/ProjectVersion.txt`, and that it is installed
- the target platform (e.g. Android) and any vendor SDK that is provisioned locally rather than committed
- the headless verification commands (batchmode import/compile, EditMode, PlayMode) and that the test wrapper fails when zero tests ran
- `.gitattributes`: Unity YAML (`*.unity`, `*.prefab`, `*.asset`, `*.meta`) as text with `eol=lf`, binaries through Git LFS if the repo uses it, and optionally the UnityYAMLMerge merge driver (its path is machine-specific, so it goes in local git config, never in a committed file)
- that the installed git `pre-commit` hook runs the Unity checks (`.agent-harness/hooks/unity-checks.sh`: `.meta` pairing, GUID changes and duplicates, generated folders, keystores; large non-LFS files and build outputs as warnings). Large-file threshold: `git config harness.unitymaxfilemb <MB>` (default 10). `sh .agent-harness/scripts/doctor/run-doctor.sh .` reports hook health
- the privacy rule: agents work from text (logs, metrics); real camera/mic captures can contain bystanders, so they stay in a gitignored folder and are not sent to remote models without consent

### 4. Reconcile Instructions

- `AGENTS.md` is canonical. Preserve all repo-specific content; fill the template's `<!-- CUSTOMIZE -->` markers from the repo (Main branch, test commands, constraints).
- `CLAUDE.md` must be the one-line `@AGENTS.md` import once unique legacy content has been moved into the canonical root guidance, a scoped nested pair, or the KB.
- Add nested `AGENTS.md` + `CLAUDE.md` pairs only at real subsystem boundaries.
- Keep each `AGENTS.md` within the 150-line budget; move detail into the KB rather than deleting content.

### 5. Reconcile Skills

Read `skills-lock.json` (v2) and inspect every warning:

- `framework`: managed copy of a harness skill.
- `repo-local`: canonical source is `.agents/skills/{name}`, mirrored to Claude.
- `framework-fork`: preserve it. Keep the fork, harvest the generic improvement upstream (`harvest-skill`), or deliberately reset to the harness source.
- Divergent `.agents`/`.claude` copies require a content review; never choose by timestamp.

### 6. Merge Harness Config

The scripts merge structurally. Review their preservation messages; if
something still needs merging, use JSON/TOML parsers, never text
concatenation, and add only missing harness entries from:

- `.agent-harness/templates/.mcp.json` → `.mcp.json`
- `.agent-harness/templates/cursor/mcp.json` → `.cursor/mcp.json`
- `.agent-harness/templates/codex/config.toml` → `.codex/config.toml`

Preserve same-named repo overrides and unrelated settings. Add optional MCP
servers (e.g. Playwright for web UI scenarios) only when the stack or workflow
needs them, pinned to a version. Complete OAuth interactively; never write
long-lived credentials into tracked files.

Lifecycle hooks live in `.claude/settings.json`, `.codex/hooks.json` and
`.cursor/hooks.json`; missing event groups are merged without replacing
permissions or repo-owned hooks. Distinguish configured from trusted/running:
Codex loads project hooks and agents only in a trusted project and asks for
`/hooks` review of changed definitions.

Optional per-machine settings (git config, never committed):
- `harness.leakdenylist`: path to your private denylist for `pre-commit-check`'s leak scan

### 7. Configure Native Language Intelligence

Do not install an LSP-over-MCP bridge. For Claude Code, print the official
plugin for the stack, then install it at project scope if the user wants it:

```sh
.agent-harness/scripts/configure-native-lsp.sh --stack STACK
.agent-harness/scripts/configure-native-lsp.sh --stack STACK --apply
```

The plugin needs its language server binary on PATH (see
`.agent-harness/templates/lsp/README.md`); for Unity C#, IDE/Editor
integration plus `dotnet build` of the generated `.csproj` files can stand in
when no server is installed. Stacks without an official plugin print nothing
and exit 0. Cursor uses its editor language extensions. Codex has no native LSP
surface, so make sure AGENTS.md names deterministic compile, typecheck, lint
and test commands.

### 8. Customize, Validate, Commit

1. Replace every applicable `<!-- CUSTOMIZE -->` marker in `AGENTS.md`.
2. Register repo-relevant skills in the AGENTS.md skills table / triggers.
3. Run:

```sh
.agent-harness/scripts/validate-setup.sh
sh .agent-harness/scripts/doctor/run-doctor.sh .
```

4. Run the repo's own tests for any changed hooks, configs or scripts.
5. Stage exactly what setup created, by path. `init-repo.sh` ends with the
   list of every path it created or changed (between `BEGIN AGENT-HARNESS
   CHANGES` and `END AGENT-HARNESS CHANGES`) and writes it to
   `$(git rev-parse --absolute-git-dir)/agent-harness-changes.tsv`: the
   `.agent-harness` gitlink and `.gitmodules`, `AGENTS.md`, `CLAUDE.md`,
   `skills-lock.json`, `.gitignore`, the files under `.agents/`, `.claude/`,
   `.codex/`, `.cursor/`, `.agent/rules/`, `docs/ai-commands/`,
   `docs/ai-knowledge/`, `.plans/`, and `.mcp.json`. Stage it with the loop in
   `upgrade-framework` Step 8 (same list file, same codes; the snippet is
   safe in sh, bash and zsh; `A` = new, not in `HEAD`), then add by name
   any file you edited yourself afterwards (for example `.gitattributes`).
   Never `git add -A`, `git add .`, or a bare directory. Then run
   `pre-commit-check` on the staged set and commit with a plain
   `git commit -m` in a separate step.
6. Report: preserved content and forks, migration decisions, auth or trust
   still required, and the exact validation and Doctor results. Push and open a
   PR only after the user confirms.

## Output

- `.agent-harness/` submodule added and recorded in `.gitmodules`
- Canonical instruction pair (`AGENTS.md` + `CLAUDE.md` = `@AGENTS.md`) with no lost content
- Harness and repo-local skills classified in lockfile v2
- Claude/Codex/Cursor agents, skills and MCP configs deployed; git hooks installed and chained
- Native language intelligence configured, or an exact unsupported-state report
- Validation and Doctor results, with unresolved decisions listed

## Examples

- **New install, Unity** — "set up the harness" in a repo whose Unity project
  lives in `App/`: add the `.agent-harness` submodule, run `init-repo.sh`
  (detects `unity`, project path `App`), fill AGENTS.md (editor version,
  Android target, headless test commands, C# 9 rule), confirm the pre-commit hook runs the Unity checks, add `.gitattributes` rules for Unity YAML, run
  validate + Doctor, then stage by path and report.
- **New install, Rails** — add the submodule, run `init-repo.sh` (detects
  `rails`), reconcile the existing `AGENTS.md`/`CLAUDE.md` into the canonical
  pair, merge MCP config, print the LSP plugin, validate, report preserved
  content and any OAuth still required.
- **agent-harness 1.x install (`.ai-framework/`)** — hand off to `upgrade-framework`,
  which renames the submodule to `.agent-harness/` and migrates references.
