---
name: pre-commit-check
description: >-
  Validates the files about to be committed against AGENTS.md standards and
  the repo's stack before any git commit, staging, or PR. Use when user says
  "commit", "stage", "git add", "create a PR", or any commit/staging
  variation. Catches magic strings, N+1 patterns, missing tests, leftover
  debug output, Unity asset/.meta problems, secrets, and (when AGENTS.md
  declares them) data-scoping violations. Runs BEFORE git operations.
---

# Pre-Commit Check

## Context Required
LOW-CONTEXT: AGENTS.md only

## Triggers

### Automatic (MUST run BEFORE the git operation, not after)

Trigger when user says ANY of:
- "commit", "git commit", "create commit"
- "stage", "git add", "add these files", "add to staging"
- "prepare for commit", "ready to commit"
- "create a PR", "open a pull request"
- Any variation of committing or staging code

**IMPORTANT**: Run this check BEFORE executing git commit. If files are already staged, check those. If not yet staged, check working tree changes first.

### Manual
- `/pre-commit-check`
- "run pre-commit-check"
- "validate my changes"
- "check before commit"

## Instructions

### Step 1: Get files to check

Pick the block for the flow you are in. They are separate on purpose: the PR
block needs a base branch, the commit block never does.

**Commit / staging flow** (the default):

```sh
# Staged files win:
git diff --cached --name-only --diff-filter=d
# If nothing is staged, tracked changes plus untracked files:
{ git diff --name-only --diff-filter=d; git ls-files --others --exclude-standard; } | sort -u
```

**PR / branch-diff flow** (branch diff against the branch it will merge into):

```sh
# Resolve the base: user-given > plan task branch -> its plan branch >
# existing PR > AGENTS.md "Main branch" row > origin/HEAD.
# (A plan branch plan/{slug} falls through to the repo's base branch.)
BASE_BRANCH="${BASE_BRANCH:-}"
CURRENT=$(git symbolic-ref --short -q HEAD || true)
case "$CURRENT" in
  task/*/*)
    # task/{slug}/{task-path} merges locally into plan/{slug}: diff against the local ref, no fetch.
    PLAN_SLUG=${CURRENT#task/}; PLAN_SLUG=${PLAN_SLUG%%/*}
    if [ -z "$BASE_BRANCH" ] && git show-ref --verify --quiet "refs/heads/plan/$PLAN_SLUG"; then
      BASE_BRANCH="plan/$PLAN_SLUG"; BASE_REF="plan/$PLAN_SLUG"
    fi ;;
esac
if [ -z "$BASE_BRANCH" ] && command -v gh >/dev/null 2>&1; then
  BASE_BRANCH=$(gh pr view --json baseRefName --jq '.baseRefName' 2>/dev/null || true)
fi
if [ -z "$BASE_BRANCH" ] && [ -f AGENTS.md ]; then
  BASE_BRANCH=$(sed -n 's/^| *Main branch *| *`\{0,1\}\([^`|]*\)`\{0,1\} *|.*/\1/p' AGENTS.md | head -1 | sed 's/[[:space:]]*$//')
fi
if [ -z "$BASE_BRANCH" ]; then
  BASE_BRANCH=$(git symbolic-ref --short refs/remotes/origin/HEAD 2>/dev/null | sed 's|^origin/||')
fi
if [ -z "$BASE_BRANCH" ]; then
  echo "Cannot resolve the base branch. Ask the user, then set BASE_BRANCH."
else
  if [ -z "${BASE_REF:-}" ]; then
    git fetch origin "$BASE_BRANCH" >/dev/null 2>&1 || echo "Note: fetch of origin/$BASE_BRANCH failed; using the local ref."
    if git show-ref --verify --quiet "refs/remotes/origin/$BASE_BRANCH"; then BASE_REF="origin/$BASE_BRANCH"; else BASE_REF="$BASE_BRANCH"; fi
  fi
  git diff --name-only --diff-filter=d "$(git merge-base HEAD "$BASE_REF")"...HEAD
fi
```

Plan work has one PR per plan: a task branch is checked against its plan
branch before it merges there, and the plan branch against the repo's base
branch before the plan PR opens.

For commit/staging flows, prefer staged files; if nothing is staged, combine
tracked working tree changes with untracked files. For PR flows, check the full
branch diff plus anything still uncommitted. If the base cannot be resolved,
ask the user; do not guess `main`.

### Step 2: Determine applicable checks

Use the stack and constraints in `AGENTS.md` first. When AGENTS.md is silent,
detect the stack from files in the repo:

| Signal | Stack | Checks (Step 3) |
|---|---|---|
| `Gemfile`, `config/application.rb` | Ruby / Rails | Ruby |
| `package.json`, `tsconfig.json` | JavaScript / TypeScript | JS/TS |
| `pyproject.toml`, `setup.py`, `requirements*.txt` | Python | Python |
| `*.xcodeproj`, `Package.swift` | Swift / Objective-C | Swift |
| `ProjectSettings/ProjectVersion.txt` at the root or one directory down (plus `Assets/` beside it) | Unity / C# | C# + Unity assets |
| Only `*.md` and config | Docs / coordination repo | Docs |

Always run Step 3A (secrets and private data). Run Step 3B (leak scan) when
configured, Step 3C (plans) when `.plans/` files are selected.

Data-scoping checks (per-tenant, per-account, per-user isolation) run **only**
when AGENTS.md declares such a rule; then they apply regardless of language.

### Step 3: Check each selected file

**Ruby / Rails files**

a. **No magic strings** (when AGENTS.md has the rule)
   - Hardcoded status or enum values compared or assigned inline: `'pending'`, `'completed'`, `'in_progress'`
   - Flag: "Magic string at file:line - use constant or enum"
b. **Data scoping** (only when AGENTS.md declares a scoping rule)
   - Unscoped `.all`, `.find`, `.where` on models the rule covers; hardcoded scope IDs
   - Flag: "Potentially unscoped query at file:line"
c. **No N+1 patterns**
   - `.each` blocks with nested queries; associations used in loops without `.includes()`
   - Flag: "Potential N+1 at file:line - consider .includes()"
d. **Spec exists for new public methods** in `app/`
   - Flag: "Missing spec for ClassName#method_name or ClassName.method_name"

**JavaScript / TypeScript files**
- No `console.log` (unless in a development-only block)
- No hardcoded API endpoints or environment URLs (use config/constants)
- New components/hooks/functions with logic have a test

**Python files**
- No leftover `print()` / `breakpoint()` debugging in library code
- No bare `except:`; new public functions have a test

**Swift / Objective-C files**
- Flag force unwraps (`!`) and force casts (`as!`) in production code for manual review unless clearly confined to tests/previews/mocks
- Flag UI mutation inside background contexts (`DispatchQueue.global().async`, `Task.detached`, background completion handlers) without a hop to `DispatchQueue.main.async` / `@MainActor`
- No hardcoded service URLs or environment-specific values
- When project/workspace files change, verify the change set still looks structurally valid

**C# (Unity) files**
- `Debug.Log*` in runtime code (not under an `Editor/` folder or an editor-only asmdef) unless behind a conditional (`[Conditional]`, `#if UNITY_EDITOR || DEVELOPMENT_BUILD`) or an explicit logging wrapper
- `GameObject.Find*`, `FindObjectOfType`/`FindFirstObjectByType`/`FindObjectsByType`, `GetComponent*` or `Camera.main` inside `Update`/`LateUpdate`/`FixedUpdate`: cache in `Awake`/`Start`
- Per-frame allocations in those methods: `new` collections, LINQ, string concatenation/interpolation, boxing, closures capturing locals
- `async void` outside UI/event handlers (exceptions are lost); unobserved `Task`s
- Language level: when AGENTS.md pins a C# version (Unity's supported level is typically C# 9), flag newer syntax: file-scoped namespaces, `global using`, `required` members, raw string literals (`"""`), `record struct`, list patterns
- New runtime code in an assembly with no test assembly covering it: flag "Missing EditMode/PlayMode test" (tests cannot reference `Assembly-CSharp`; testable code belongs in a named asmdef)

**Unity assets** (any selected path under `Assets/` or embedded `Packages/`, or `ProjectSettings/`)

Run the harness's Unity checks on the index instead of re-implementing them
(the same script the git `pre-commit` hook runs, so running it here just gives
earlier feedback):

```sh
G=.agent-harness/hooks/unity-checks.sh         # consumer repo
[ -f "$G" ] || G=hooks/unity-checks.sh         # the agent-harness repo itself
[ -f "$G" ] && sh "$G"                         # add --project <path> to pin a project
```

It checks the **staged** changes, so stage the files first (targeted adds)
or tell the user which unstaged assets it could not see. Blocking findings
(exit 1): an asset or folder without its `.meta` or an orphan `.meta`; an
asset moved/deleted while its `.meta` stayed (or the reverse); a changed or
duplicated GUID; anything under `Library/`, `Temp/`, `Obj/`, `Logs/`,
`UserSettings/`, `MemoryCaptures/`, `Build/`, `Builds/`; keystores. Warnings:
large non-LFS files, `*.apk`/`*.aab`, GUIDs duplicated only in unstaged files.
Report each blocking finding as a violation and each warning as a warning. If
the script is missing (no harness install), check the same items by hand from
`git diff --cached --name-status` and `git ls-files`, and say the script was
missing.

In addition, by reading the diff:
- `*.unity`, `*.prefab`, `*.asset`, `*.meta` containing conflict markers (`<<<<<<<`, `>>>>>>>`): violation. Never resolve Unity YAML conflicts by hand; stop and ask.
- Hand-edited scene/prefab YAML beyond a trivial reviewed change, or any edited `.meta` content: flag for review (create and modify scenes/prefabs through Editor scripts so Unity serializes them)
- `ProjectSettings/ProjectVersion.txt` or other `ProjectSettings/*.asset` changes: flag for explicit confirmation (editor version bumps and project-wide settings)

**Docs / coordination repos**
- Relative links resolve; required sections present; templates not drifted; instructions accurate to the files they describe

### Step 3A: Secrets and private data (always)

- Files that should never be committed: `.env*` (except `.env.example`), `*.pem`, `*.p12`, `*.keystore`, `*.jks`, `id_rsa*`, credential JSON
- Inline secrets in the diff: private key headers, tokens, passwords, connection strings with credentials
- Captured media and device logs under QA/evidence folders (`.qa/evidence/`, `artifacts/`, recordings, `*.wav`, `*.mp4`, screenshots from real camera feeds): violation unless AGENTS.md names an approved synthetic or licensed fixture directory they live in. Real captures can contain bystanders and must stay local and uncommitted.

### Step 3B: Leak scan (optional)

Runs only when you have configured a denylist
(`git config harness.leakdenylist <file>`, a file kept outside the repo; the
harness ships none). The git `pre-commit` hook runs the same scan on staged
content and blocks on HARD hits; running it here catches them before the
commit attempt.

```sh
DENY=$(git config --get harness.leakdenylist 2>/dev/null || true)
S=.agent-harness/scripts/leak-scan.sh; [ -f "$S" ] || S=scripts/leak-scan.sh
if [ -n "$DENY" ] && [ -f "$DENY" ] && [ -f "$S" ]; then
  T=$(mktemp -d "${TMPDIR:-/tmp}/leak-scan.XXXXXX")
  # Staged content (commit flow). For unstaged or PR flows, copy the selected
  # working-tree files into "$T" with their paths instead.
  git diff --cached --name-only --diff-filter=d -z | git checkout-index --prefix="$T/" -z --stdin
  bash "$S" --hard-only "$T" "$DENY"; echo "leak-scan exit: $?"
  rm -rf "$T"
fi
```

Exit 1 = HARD hits: each is a violation. `leak-scan.sh` needs bash. Never
print the denylist itself into the conversation or a commit.

### Step 3C: Plans checks (when `.plans/` files are selected)

- Status words in `overview.md` / `status.md` / contracts are exactly the ones in `create-plan/references/plan-lifecycle.md` section 1; anything else is a violation (`[PLAN_STATUS]`)
- Never on the base branch: a commit of plan files on the resolved base branch is a violation (lifecycle spec, section 6)
- Plan branch commits (`plan/{slug}` checked out) carry only plan edits — plan files, `add-defect` rows, a cancellation reason, the archive — or a merge of a reviewed task branch. Task code staged directly on the plan branch is a warning `[PLAN_BRANCH]`: it belongs on a `task/{slug}/{task-path}` branch (lifecycle spec, section 6)
- **Status history (advisory, never blocking):** a staged `status.md` whose `**Current Status**` line changed (`git diff --cached -U0 -- <file>`) without a new `## Status History` row in the same diff gets a warning `[STATUS_HISTORY]` (lifecycle spec, section 2: every status change appends a row)

### Step 4: Report findings

```text
Pre-Commit Check Results
========================

Checking N selected files...

VIOLATIONS FOUND:

[MAGIC_STRING] app/services/task_sync.rb:42
  Hardcoded 'pending' - use constant or enum

[META_MISSING] Assets/Scripts/CaptionView.cs
  No Assets/Scripts/CaptionView.cs.meta staged or tracked - run a batchmode import and stage both

[UPDATE_LOOKUP] Assets/Scripts/CaptionView.cs:31
  GameObject.Find inside Update() - cache the reference in Awake()

WARNINGS:

[STATUS_HISTORY] .plans/user-auth/phase-1/task-02/status.md
  Current Status changed to complete with no new Status History row

========================
N violations, M warnings.

Options:
1. Fix violations before committing
2. Proceed anyway (user must explicitly confirm)
```

### Step 5: Wait for user decision
- If violations: ask "Fix these issues or commit anyway?"
- If clean (warnings only, or nothing): proceed with the commit

Stage with targeted adds only: name the files (`git add path/a path/b`), never
`git add -A`, `git add .`, or `git add --all`. Then commit the checked index
with a plain `git commit -m "…"`: no `-a`, no paths after the message (a
pathspec or `-a` commits something other than what this check passed, and the
Claude git guard blocks it).

### Step 5a: Authorize the checked staged tree (commit flows only)

After a clean result, or after the user explicitly chooses to proceed despite
reported violations, write the content-keyed sentinel used by the optional
Claude pre-commit guard. Do this only for a commit/staging flow where the index
was the reviewed input; PR-only branch-diff reviews do not authorize a staged
tree.

```sh
top=$(git rev-parse --show-toplevel)
s="$top/.agent-harness/hooks/claude/pre-commit-passed.sh"   # consumer repo
[ -f "$s" ] || s="$top/hooks/claude/pre-commit-passed.sh"     # the harness repo itself
if [ ! -f "$s" ]; then
  # Linked task worktree: submodules are not checked out there, so use the
  # main worktree's copy (first `git worktree list` entry), like the hooks do.
  main=$(git worktree list --porcelain | sed -n '1s/^worktree //p')
  s="$main/.agent-harness/hooks/claude/pre-commit-passed.sh"
fi
if [ -f "$s" ]; then
  sh "$s"
else
  echo "pre-commit-passed.sh not found: restore the harness checkout (git submodule update --init)" >&2
fi
```

Run it from inside the repo or worktree being committed: the sentinel lands in
that worktree's own git dir, so each task worktree authorizes only its own
staged tree.

Write the sentinel in its own step, then run `git commit` as a **separate**
command. The Claude PreToolUse hook evaluates the entire command string before
it runs, so chaining the sentinel write and the commit together (e.g.
`pre-commit-passed.sh && git commit ...`) still fails: the sentinel does not
exist yet when the guard inspects the command.

Never write the sentinel while findings are undecided or before the user has
approved a proceed-anyway result. Any later staging change invalidates it
automatically because it records `git write-tree`, not a boolean flag.

## Exception Protocol

Skip entirely when:
- Commit/staging flows: nothing is staged and the working tree is clean
- PR flows: only when the branch diff against the base is also empty (a clean working tree does NOT mean a PR has nothing to check)

Suppress **code-specific checks** when:
- AGENTS.md does not define the relevant constraint and the stack is absent (e.g., no scoping rule → no data-scoping checks; no Ruby → no Ruby checks)
- The repo is docs-only: link validity, required sections, and template drift still run

Never suppress Step 3A, the Unity checks on Unity repos, or Step 5's targeted-add rule.

## Output

- Console report of all violations and warnings with file:line references
- Clear counts
- User prompted to fix or proceed

## Examples

User: "commit my changes"

Agent runs pre-commit-check:
```text
Pre-Commit Check Results
========================

Checking 3 selected files...

✓ app/models/task.rb - OK
✓ app/services/task_assignment_service.rb - OK
✓ spec/services/task_assignment_service_spec.rb - OK

========================
All checks passed. Proceeding with commit.
```
