# Subagent Briefs

A brief is what an orchestrator hands to one role agent. The agent sees none of
the parent conversation, so the brief carries every task fact it needs. It does
not repeat repo rules: role agents load AGENTS.md/CLAUDE.md themselves
(see harness-blocks.md for the exceptions).

Keep a brief to roughly 15-40 lines plus any pasted findings or excerpts. If it
grows past that, the task is probably two tasks.

## Skeleton (every role)

```markdown
**Agent:** <role> (<model tier>, <effort>)   e.g. implementer (sonnet, high)
**Objective:** <one-sentence outcome> — <why it matters / who uses the result>

**Context**
- Issue / plan task: <key and path>
- Read first: <files, KB docs; verified to exist>
- Already decided: <decisions it must not reopen>

**Scope**
- Target: <checkout or worktree path, branch, and diff range (e.g. plan/<slug>...task/<slug>/<task-path> for a plan task, origin/<base>...HEAD otherwise)>
- Yours: <files this agent may change; for read-only roles, what to read or review>
- Not yours: <files other agents own right now; report a needed change instead>

**Done when**
- <command> → <expected result>
- <second check, if any>

**Return** (outcome first, short: this section overrides the role's default Output Contract where they differ)
- <format: file:line list, findings table, decision + evidence ...>
- The command and its output for each check you ran; say which checks you
  could not run and why.

**Stop and report instead of guessing if:** <conditions>
```

Fill `<model tier>, <effort>` from the target harness's own agent file: Claude
`model:` / `effort:` frontmatter (e.g. `sonnet, high`, not a capability-tier
comment), Codex `.codex/agents/<role>.toml` `model` / `model_reasoning_effort`,
and for Cursor write "inherits the session model". The Claude source is the role's frontmatter (`agents/<role>.md`,
or `.agent-harness/agents/<role>.md` in a consumer repo). Never hardcode model
IDs. Valid roles: orchestrator, planner, implementer, reviewer, researcher,
documenter, tester, and test-writer.

## Role deltas

Add these lines to the skeleton for the role.

### implementer

- Scope guard: "Deliver what the objective asks. List adjacent bugs,
  refactors and missing tests at the end instead of doing them."
- Bugs: "Write the regression test first and show it failing on the current
  code before the fix."
- New code paths: "Name the production caller that reaches the new code."
- Iterating: affected tests only with a summary reporter; the full suite once at
  the end (the agent's *Keeping Output Small* section covers the commands).
- Parallel implementers: request worktree isolation and give each a disjoint
  file set.

### reviewer (one dimension per reviewer)

- One dimension per reviewer, named as a question, for example:
  - **Wiring:** is every new function reachable from a production caller?
  - **Test honesty:** does each new test fail without the fix? Is any
    assertion vacuous?
  - **Correctness + scoping:** logic, error paths, and the repo's data-scoping
    rules from AGENTS.md (for example per-account or per-user isolation, when
    the repo declares it).
  - **Blast radius:** does the change make an existing mechanism apply to
    fewer cases, or touch a shared contract?
- "Report every finding in the reviewer's VIOLATION / WARNING / NOTE format,
  adding a confidence level, `file:line` and a concrete failure scenario
  (input → wrong result)." Do not ask for high-severity only: reviewers
  follow that literally and drop real bugs.
- Read-only: no edits, migrations, seeds or long-running mutation runs.

### cross-agent reviewer

- Who runs it, the commands, and the round rules are in
  `execute-task/references/review-loop.md`; use its brief format.
- Give it the diff range, the objective, and the done-when checks, not the
  author's summary of why the change is right.

### fix round (fresh agent)

- Paste the findings verbatim inside `<review_findings>` tags, each with
  `file:line` and its failure scenario.
- "Fix these findings only. If one is wrong, say why with evidence and leave the
  code unchanged."
- Name the checks that must pass afterwards.

### tester

- The exact commands, scoped to the affected area first.
- "Return failures only: test name, first error line, `file:line`. Do not
  paste passing output."

### test-writer

- The coverage gaps as a list (from the tester or reviewer).
- "Each new test must fail when the behavior it covers is removed. Do not
  write tests that restate the implementation."

### researcher

- The questions, numbered.
- Allowed sources, for example "first-party docs only (vendor docs, source
  repos); mark anything you could not verify".
- "For each claim: source URL or `file:line`, and a short quote."
- Word cap for the report.

### planner

- The goal, constraints and decisions already made.
- Output: plan files via `create-plan`, committed on the plan branch
  `plan/{slug}`, with tasks small enough for one agent and one task branch.

### documenter

- What was solved, the files involved, and the destination (KB category or
  session handoff).
- "Update the KB index (`check-kb-index`)."

### general-purpose (only when no role fits)

- Say why no role fits, and set the model on the call explicitly. Otherwise
  it inherits the parent's model.

## After the agent returns

- Treat the report as a claim. Re-run the one check you will act on (open the
  `file:line`, run the command) before stating it as fact.
- Record findings you rejected and why; do not drop them silently.
