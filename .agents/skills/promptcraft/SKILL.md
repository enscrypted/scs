---
name: promptcraft
description: >-
  Builds prompts for AI coding agents in Claude Code, Codex, or Cursor: an
  orchestrator kickoff prompt, a brief for one role subagent (implementer,
  reviewer, tester, researcher, planner, documenter, test-writer, fix round), or
  a batch kit of standing rules plus one brief per batch of plan tasks. Names role agents
  and their model tiers explicitly and adds a per-harness block. Use when the
  user says "create/generate/write a prompt", "make this into a prompt",
  "brief an agent", "build batch prompts for this plan", or /promptcraft.
---

# PromptCraft

## Context Required
MEDIUM-CONTEXT: AGENTS.md, `agents/*.md` frontmatter, KB index; the plan when
building a batch kit.

## Triggers

### Automatic
- "create a prompt", "generate a prompt", "write a prompt for", "make this into a prompt"
- "optimize this prompt", "write a Claude Code / Codex / Cursor prompt"
- "brief an agent", "write a brief for the <role>", "prompt for the orchestrator"
- "build batch prompts", "prompts for this plan / wave"

### Manual
```
/promptcraft [kickoff | brief <role> | batch-kit <plan-slug>] [task-type]
             [--harness claude|codex|cursor] [--interview] [--unattended] <description>
```

`/promptcraft <task-type> <description>` with no mode produces a kickoff
prompt.

**Rewriting an existing prompt** ("optimize this prompt"): keep its intent and
facts, restructure it into the matching mode's template, apply
`references/principles.md`, run the Step 5 check, and list what you changed.

Standard agent-harness guidance applies by default (review flow, unattended
stopping rules, delegation rules). If the user wants something different, they
say so in the request; record it in the prompt as an explicit override.

## Modes

| Mode | Produces | Reference |
|---|---|---|
| `kickoff` (default) | Opening prompt for a session that runs the work, usually as the orchestrator | `references/orchestrator-kickoff.md` |
| `brief <role>` | A self-contained brief for one role agent, or a fresh fix-round agent | `references/subagent-briefs.md` |
| `batch-kit <plan>` | `STANDING-RULES.md` + one brief per batch, saved next to the plan | `references/batch-kit.md` |

Every mode applies `references/principles.md` and ends with one block from
`references/harness-blocks.md`.

## Role set

The roles a prompt may name: `orchestrator`, `planner`, `implementer`,
`reviewer`, `researcher`, `documenter`, `tester`, and `test-writer`. There
is no other role; if none fits, say so and use a general-purpose agent with an
explicit model (principle 18).

## Task types (kickoff)

| Type | Default delegation | What "done when" must include |
|---|---|---|
| `feature-research` | researcher | Findings with `file:line` or source URL; no code changes |
| `bug-fix` | implementer + reviewer + cross-agent review | Regression test shown failing first; root cause named. Non-trivial production bugs: suggest `create-bug-plan` |
| `tracker-docs` | documenter or in-session | The tracker fields the repo uses are set; issue read back after writing |
| `sql` | in-session or implementer | The data-scoping rules from AGENTS.md hold on every query; query plan checked for hot paths |
| `feature-plan` | planner via `create-plan` | Plan files committed on `plan/{slug}`; tasks sized to one agent and one task branch. Offer a batch kit |
| `test-writing` | tester → test-writer | Each new test fails when the covered behavior is removed |
| `general-dev` | implementer + reviewer + cross-agent review | Runnable checks; production caller named for new paths |
| `code-review` | reviewers, one dimension each, plus one cross-agent reviewer | Every finding with severity, confidence, `file:line`, failure scenario |

If the type is not given, infer it from the description; ask only when two
types fit equally.

**Review model (all code-producing types).** Prompts cite the shared review
loop, `execute-task/references/review-loop.md` (a sibling skill directory),
instead of restating it: a fresh-context `reviewer` plus a cross-agent
reviewer (a different agent type, harness or model family than the author),
both on the same revision as one round, at most 3 rounds, then the user gets
the open findings and options. No PR bots.

## Instructions

### Step 1: Resolve the inputs
- **Mode and type** from the arguments or the description.
- **Harness:** `--harness`, else the harness running this skill.
- **Attended or unattended:** `--unattended`, or the user says they will step
  away. Unattended prompts get the decision table; interactive ones do not.
- **Interview:** only with `--interview`. Otherwise ask nothing unless the goal
  or the "done when" check is missing and cannot be found; then ask just that.

### Step 2: Gather facts (do not invent them)
1. Read AGENTS.md and note the rules that matter for this task, to cite by name.
2. Check the KB index for docs the agent should read first.
3. Read the issue, plan, or task files named in the input.
4. Read each delegated role's `model` and `effort` from its frontmatter
   (`agents/<role>.md` in the agent-harness repo, `.agent-harness/agents/<role>.md`
   in consumer repos). For a Codex target, use the role's `.codex/agents/<role>.toml`
   `model` / `model_reasoning_effort`; for Cursor, the harness's agents run on
   `inherit` (the session's model), so say that. Never write model IDs into
   Claude prompts; quote whatever the target harness's agent file sets.
5. Verify every path you will name exists. A trap or fact you could not verify
   goes in as a question for the agent, not as a fact.

### Step 3: Interview (`--interview` only)
Follow `references/interview.md`.

### Step 4: Write the prompt
Use the mode's template and `references/principles.md`. Then add the harness
block. For `batch-kit`, write the files to the plan's `prompts/` directory.

### Step 5: Check it before showing it
- [ ] Goal states the outcome and why; long pasted material sits above the ask.
- [ ] Every constraint not obvious from AGENTS.md has a one-clause reason.
- [ ] Defaults follow standard agent-harness guidance unless the user asked for an override.
- [ ] Repo rules are cited, not copied; hook-enforced rules are not restated.
- [ ] "Done when" is a runnable check with an expected result, plus evidence.
- [ ] Every delegation names a role from the role set and its tier; no unnamed "spawn an agent".
- [ ] Code-producing work cites `execute-task/references/review-loop.md` (reviewer + cross-agent reviewer, 3-round cap) instead of restating it.
- [ ] Scope says what is not the agent's job.
- [ ] No motivational exhortations ("think hard", "be thorough", "don't be lazy").
- [ ] No request to show reasoning in the response (current Claude models can refuse those).
- [ ] Rule wording follows the emphasis guidance in principles.md.
- [ ] Every named path was verified this session.
- [ ] Exactly one harness block, matching the target harness.

### Step 6: Deliver
Show the prompt, then offer:
1. **Use it here**: start working from it in this session.
2. **Copy**: on macOS, `LC_ALL=en_US.UTF-8 pbcopy < "$file"` (plain `pbcopy`
   from a tool shell can garble em-dashes and quotes); elsewhere, the
   platform's clipboard tool or just print it.
3. **Save**: write to a file the user names (batch kits are always saved).
4. **Launch a new session** from a saved file:
   - Claude Code: `claude --agent <role> "$(cat "$file")"` runs the whole
     session as that role (`orchestrator` for kickoff prompts, the brief's role
     for briefs), so its model and rules apply.
   - Codex: `codex "$(cat "$file")"`
   - Cursor: `cursor-agent "$(cat "$file")"`
   - Unattended: the run needs permissions that will not stop for prompts,
     chosen by the user. On Claude, `acceptEdits` still prompts for shell
     commands, so the commands the run needs (tests, builds, git) must be
     pre-approved in settings, or the user picks `bypassPermissions` in a
     sandbox. On Codex, `--approve-for-me` (routes approvals through automatic
     review in the workspace-write sandbox; do not combine it with `-s`).
     Never pick a bypass mode on the user's behalf.

## Exception Protocol

- The user already has a complete prompt and wants it run: run it; do not
  rewrite it.
- The task is a one-line change: return a one-line instruction instead of a
  structured prompt. Make the change only if the user also asked you to.
- Do not generate a batch kit for a plan whose tasks are not yet defined;
  suggest `create-plan` first.

## Output

- The prompt (or kit files), with the self-check in Step 5 passed.
- The delivery options in Step 6.
- For batch kits: the paths written.
