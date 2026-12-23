# Trigger Checklist (Quick Reference)

Use this checklist to verify you're triggering skills correctly. The
"MUST Trigger" sections are mandatory behaviors (the same ones as the QUICK
TRIGGERS table in `AGENTS.md`); "SHOULD Offer" sections are recommendations;
the rest run when asked.
Every installed skill is listed here, including the ones a stack template
leaves out of its own table.

---

## At Session Start

- [ ] Read `AGENTS.md`
- [ ] Check `docs/ai-knowledge/README.md` for relevant docs
- [ ] Review the index `docs/ai-knowledge/ai-patterns/mistake-log.md` (open matching `mistake-log/<category>.md` tables) for patterns to avoid
- [ ] If its `Last reviewed` is over 30 days old (or "never" with 5+ entries) or a category has ~25+ entries, suggest `review-mistakes` once (do not auto-run)
- [ ] Check for active session files in `docs/ai-knowledge/sessions/`
- [ ] If the session-start Doctor reports the `.agent-harness` submodule is behind, offer `upgrade-framework`

---

## During Session - Mandatory Triggers

### 🔴 MUST Trigger: `pre-commit-check`

When user:
- Says "commit", "git commit"
- Says "stage", "git add", "add these files"
- Says "prepare for commit"
- Asks to create a PR
- Any variation of committing code

**Action**: Run `pre-commit-check` BEFORE the git operation, not after.

---

### 🔴 MUST Trigger: `log-mistake`

When the user corrects a real agent error, for example:
- "that's wrong", "that's not right", "that's incorrect"
- "no, it should be...", "actually..."
- "you forgot to...", "you missed..."
- "we already discussed...", "I told you earlier..."
- Provides a fix for your output, points out a convention you violated, or
  explains why your approach won't work

Clarifications and scope tweaks are not mistakes: update the artifact instead.

**Action**: Run `log-mistake` immediately. Do NOT wait for "please log this".

Manual curation: `/review-mistakes`, "review the mistake log", "clean up mistakes" run `review-mistakes`
(merge duplicates, retire stale entries, promote 3+ patterns to AGENTS.md, split a flat log).

---

### 🔴 MUST Trigger: `document-solution`

When ALL of these are true:
1. You checked KB for relevant docs
2. No relevant doc existed
3. You searched code/investigated to solve
4. You successfully solved the problem

Also when:
- Bug fix required reading 3+ files
- Solution used non-obvious pattern
- 5+ back-and-forth exchanges to resolve
- User says "document this"

**Action**: Run `document-solution` → then `check-kb-index`.

---

### 🔴 MUST Trigger: `check-kb-index`

When you:
- Created any file in `docs/ai-knowledge/`
- Modified any file in `docs/ai-knowledge/`
- Deleted any file in `docs/ai-knowledge/`
- Ran `document-solution`

**Action**: Run `check-kb-index` to update the index.

---

### 🟡 SHOULD Offer: `save-session`

When:
- Session reaches 20+ turns or context usage passes ~70%
- User says "let's pause", "continue later", "stop for now"
- User indicates switching to a different task

**Action**: Offer `save-session` to create a handoff doc (recommended, not
mandatory; run it directly when the user asks for a handoff).

---

### 🔴 MUST Trigger: `session-end-checklist`

When user says ANY of:
- "done", "done for now", "that's all", "that's it"
- "thanks", "thank you", "bye", "talk later"
- "ending session", "wrapping up", "stopping here"
- Any indication session is ending

"Commit" or "push" on their own trigger `pre-commit-check`, not this checklist.

**Action**: Run `session-end-checklist` to catch any missed automation.

This is the SAFETY NET - it verifies all other triggers fired correctly.

---

## Planning Skills (Manual Triggers)

Plans live in `.plans/{slug}/` in this repo. States, branches and the
completion step: `.agents/skills/create-plan/references/plan-lifecycle.md`.

### `create-plan`

When user says ANY of:
- "create a plan", "plan this feature", "break this into tasks"
- "I need a plan for...", "plan this out"
- `/create-plan` or `/create-plan [description]`

**Action**: Run `create-plan` to frame the outcome, check coherence, and write `.plans/{slug}/` with dependency-ordered tasks, file ownership, kill criteria and a verification strategy, committed on its own plan branch `plan/{slug}` (no PR yet; the plan ships in one PR at completion).

---

### `create-bug-plan`

When user says ANY of:
- "create a bug plan", "plan this bug fix", "investigate and plan this bug"
- `/create-bug-plan [issue reference, URL, or description]`

**Action**: Run `create-bug-plan` to investigate root cause (with file and line evidence), triage severity, and generate a bug-fix plan with a mandatory regression test.

**NOT for**: Bugs in an active plan's own deliverables → use `add-defect` instead.

---

### `add-defect`

When user says ANY of:
- "add a defect", "add a bug to the plan"
- "found a bug in {plan-slug}", "the review found an issue with..."
- `/add-defect {plan-slug} "{description}"` or `/add-defect {plan-slug} --blocks {task-path} "{description}"`

**Action**: Run `add-defect` to add a defect task to an existing plan when testing, review or use finds a bug the plan must fix before it ships.

---

### `execute-task`

When user says ANY of:
- "work on task-01", "execute task-02 from {plan-slug}"
- "pick up the next task", "work on {task-path} from {plan-slug}"
- `/execute-task {plan-slug}/{task-path}`

**Action**: Run `execute-task` to load task context, check dependencies, cut the task branch from the plan branch, implement, verify, run the review loop (fresh-context reviewer + cross-agent reviewer, at most 3 rounds), and merge the task branch locally into `plan/{slug}`. Tasks never open PRs.

---

### `execute-plan`

When user says ANY of:
- "run the plan", "execute remaining tasks", "run all tasks"
- "execute the {plan-slug} plan"
- "run the plan unattended", "run it overnight"
- `/execute-plan {plan-slug} [--unattended] [--sequential]`

**Action**: Run `execute-plan` to build the dependency DAG and execute tasks in parallel waves, each in its own worktree on a task branch; reviewed tasks merge into the plan branch one at a time. Every run writes task outcomes to `.plans/{plan-slug}/run-log.md`. A run is unattended only when started with `--unattended` (after a machine-verified eligibility check) or when it runs headless; unattended runs halt and record instead of improvising. An interactive run never turns unattended on its own.

---

### `manage-contracts`

When user says ANY of:
- "create a contract", "define the interface", "add a contract"
- "freeze the contract", "lock the contract"
- "update contract", "change the contract"
- "deprecate contract"
- `/manage-contracts` or `/manage-contracts {plan-slug}`

**Action**: Run `manage-contracts` to create, freeze, update, or deprecate the interface contracts between a plan's parallel tasks.

---

### `transition-plan`

When user says ANY of:
- "complete this plan", "archive the plan", "close out this plan"
- "cancel this plan", "abandon this plan"
- `/transition-plan {slug} --to complete` or `/transition-plan {slug} --to cancelled --reason "..."`

**Action**: Run `transition-plan` to close out a repo plan: run the completion step for a finished plan (every task merged into `plan/{slug}`), archive it on the plan branch and open the one plan PR into the base branch; or cancel one with a recorded reason (no PR).

---

### `promptcraft`

When user says ANY of:
- "create a prompt", "generate a prompt", "write a prompt for", "make this into a prompt"
- "optimize this prompt", "write a Claude Code / Codex / Cursor prompt"
- "brief an agent", "write a brief for the <role>", "prompt for the orchestrator"
- "build batch prompts", "prompts for this plan / wave"
- `/promptcraft`

**Action**: Run `promptcraft` to build an orchestrator kickoff prompt, a role-agent brief, or a plan batch kit, with a block for the target harness.

---

### `grill`

When user says ANY of:
- "grill this", "grill me", "pressure-test this", "poke holes in this"
- `/grill`

**NEVER self-invoke this skill.** It is user-entered only — an agent reaching for it on its own turns every request into an interrogation.

**Action**: Run `grill`. It routes itself to a lane (IDEA / SPEC / PLAN / BUILD / MAP) from the artifact in front of it, runs the mandatory security round on both engineering lanes, refuses non-answers on decision questions, and ends on an explicit READY / NOT READY verdict with a paste-ready output block.

---

## QA Skills (Manual Triggers)

### `write-scenarios` / `run-scenarios` / `fix-scenarios`

Use `write-scenarios {TICKET-ID}` to author driver-annotated UI QA scenarios
before a PR. Use `run-scenarios {TICKET-ID}` to execute them with the driver
configured in `.qa/config.md` (Playwright, Appium for iOS, or Unity on Android) and
record evidence-backed results; it checks its own results file and hands
BLOCKED, unrun or outdated scenarios to `fix-scenarios` (at most two repair
rounds). Use `fix-scenarios {TICKET-ID}` manually to repair existing scenarios
in place; it never adds scenarios or turns a failure into a pass.
`{TICKET-ID}` is a plan slug, a GitHub issue (`GH-123`) or a tracker key (`PROJ-123`).

---

### `capture-evidence`

**Manual only** (`/capture-evidence {plan-slug}/{task-path} [ISSUE-REF]`, "record evidence for this task"), or from `execute-task`'s verification step when `.qa/config.md` front matter has `evidence: on`. Captures screenshots, bounded recordings, filtered device logs and API responses (adb, iOS simulator, desktop, browser tool) into `.qa/evidence/{plan-slug}/{task-path}/` in the repo, which must be gitignored. Media is never committed or uploaded; the task's `status.md` records only the repo-relative path.

---

## Maintenance & Utility Skills (Manual Triggers)

### `check-test-coverage`

Offer once (never a gate) after you finish a feature or fix, add public
modules, or before a PR; run on "check tests", "check coverage", "what tests
are missing?" or `/check-test-coverage`.

**Action**: Run `check-test-coverage` to find changed public code without tests and offer skeleton tests.

---

### `check-agent-drift`

When user says "check for drift", "verify agents.md", "is our documentation
current?" or `/check-agent-drift`.

**Action**: Run `check-agent-drift` to find stale paths, outdated commands and undocumented conventions in `AGENTS.md`.

---

### `cleanup-sessions`

When user says "clean up old sessions", "delete old session files" or
`/cleanup-sessions [--days N] [--dry-run] [--force]`. Suggest it (never
auto-run) when `docs/ai-knowledge/sessions/` has 10+ files or the Doctor's
staleness detector flags old sessions.

**Action**: Run `cleanup-sessions`; it scans for unlogged mistakes and solutions before deleting and asks for confirmation.

---

### `list-skills`

When user asks "what skills are available?", "what automation do we have?",
"list skills" or `/list-skills`.

**Action**: Run `list-skills`; it lists the skills actually installed, built from SKILL.md frontmatter on disk.

---

### `read-agent-session`

When user says ANY of:
- "read the claude session", "resume from codex", "pick up where the other tool left off"
- out of usage / model suspended in one harness and continuing in another (cross-harness failover)
- `/read-agent-session --<tool> [<session-id>]` or `/read-agent-session --<tool> --list`

**Action**: Run `read-agent-session` to locate and SUMMARIZE another harness's local session store (Claude Code / Codex) into a compact resumable handoff. Read-only; never dumps raw transcripts. Complements `save-session` as the fallback when no structured handoff exists.

---

### `setup-repo`

When user says "set up agent-harness", "initialize this repo with the harness",
or "migrate this repo to agent-led setup", run `setup-repo`. The agent must
preserve divergent instructions and local skill forks; scripts perform
mechanical work only.

---

### `upgrade-framework`

When:
- User says "upgrade the harness", "update agent-harness", "sync framework", "pull latest harness"
- Session start reports the `.agent-harness` submodule is behind its remote
- `/upgrade-framework`

**Action**: Run `upgrade-framework` to move the submodule to the latest release, run the mechanical upgrade (which also migrates a legacy install), read the changelog notes in range, and review changes against the repo's AGENTS.md.

---

### `framework-doctor`

When user says ANY of:
- "run the doctor", "check harness health", "check framework health"
- `/framework-doctor` (advisory by default; `--strict` for CI; `--fix` for safe repairs)

**Action**: Run `framework-doctor` to check skill parity and registration, nested `AGENTS.md`/`CLAUDE.md` pairs, the `@AGENTS.md` import, KB index, brevity budgets, lockfile, hooks, MCP config, and harness versions, then report or apply only deterministic fixes.

---

### `harvest-skill`

When the user explicitly asks to promote/upstream a repo-local skill, run
`harvest-skill`. Never infer harvesting from a hash mismatch.

---

## Self-Check Questions

After completing any non-trivial task, ask yourself:

1. **Did I check KB first?** If not, I should have.
2. **Did KB have what I needed?** If no → need to document solution.
3. **Was I corrected by user?** If yes → need to log mistake.
4. **Did I modify KB files?** If yes → need to update index.
5. **Is user committing code?** If yes → need pre-commit check.
6. **Is session getting long?** If yes → offer save-session (recommended).
7. **Is user ending session?** If yes → run session-end-checklist.

---

## Skill Quick Links

| Skill | Location |
|-------|----------|
| `pre-commit-check` | `.agents/skills/pre-commit-check/SKILL.md` |
| `session-end-checklist` | `.agents/skills/session-end-checklist/SKILL.md` |
| `log-mistake` | `.agents/skills/log-mistake/SKILL.md` |
| `review-mistakes` | `.agents/skills/review-mistakes/SKILL.md` |
| `document-solution` | `.agents/skills/document-solution/SKILL.md` |
| `check-kb-index` | `.agents/skills/check-kb-index/SKILL.md` |
| `save-session` | `.agents/skills/save-session/SKILL.md` |
| `cleanup-sessions` | `.agents/skills/cleanup-sessions/SKILL.md` |
| `read-agent-session` | `.agents/skills/read-agent-session/SKILL.md` |
| `check-test-coverage` | `.agents/skills/check-test-coverage/SKILL.md` |
| `check-agent-drift` | `.agents/skills/check-agent-drift/SKILL.md` |
| `list-skills` | `.agents/skills/list-skills/SKILL.md` |
| `promptcraft` | `.agents/skills/promptcraft/SKILL.md` |
| `grill` | `.agents/skills/grill/SKILL.md` |
| `create-plan` | `.agents/skills/create-plan/SKILL.md` |
| `create-bug-plan` | `.agents/skills/create-bug-plan/SKILL.md` |
| `add-defect` | `.agents/skills/add-defect/SKILL.md` |
| `execute-task` | `.agents/skills/execute-task/SKILL.md` |
| `execute-plan` | `.agents/skills/execute-plan/SKILL.md` |
| `manage-contracts` | `.agents/skills/manage-contracts/SKILL.md` |
| `transition-plan` | `.agents/skills/transition-plan/SKILL.md` |
| `write-scenarios` | `.agents/skills/write-scenarios/SKILL.md` |
| `run-scenarios` | `.agents/skills/run-scenarios/SKILL.md` |
| `fix-scenarios` | `.agents/skills/fix-scenarios/SKILL.md` |
| `capture-evidence` | `.agents/skills/capture-evidence/SKILL.md` |
| `setup-repo` | `.agents/skills/setup-repo/SKILL.md` |
| `upgrade-framework` | `.agents/skills/upgrade-framework/SKILL.md` |
| `framework-doctor` | `.agents/skills/framework-doctor/SKILL.md` |
| `harvest-skill` | `.agents/skills/harvest-skill/SKILL.md` |

**Last Updated**: December 2026
