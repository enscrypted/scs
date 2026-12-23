# Orchestrator Kickoff Prompt

The opening prompt for a session that coordinates other agents. Its job is to
put everything the orchestrator would otherwise have to rediscover, or would
skip, into the user turn: goal, facts, constraints, the delegation plan with
named role agents, the bar for "done", and how to behave when nobody is watching.

Target length: a few dozen lines plus pasted material. Put long pasted material
(ticket bodies, logs, prior findings) at the top in XML tags and the task after
it.

## Template

```markdown
<ticket>
<pasted ticket or spec, if long>
</ticket>

# <Title>

<Goal: two or three sentences. What changes for the user, and why now.>

## Context
- Repo / base branch: <repo> / <branch>   Issue: <KEY, if any>   Plan: <path, if any>
- Read first: <KB docs and files, verified to exist>
- Already decided: <decisions, with when and why, so they are not reopened>
- Known traps: <verified facts with file:line that would otherwise cost a round>

## Constraints
- <constraint> — <one-clause reason>
- Repo rules in AGENTS.md apply (cite the specific ones that matter here by
  name rather than restating them).

## Done when
- <runnable check> → <expected result>
- <end-to-end demonstration: what a person would see, and how>
- New code paths have a named production caller; bug fixes have a regression
  test shown failing before the fix.
- Report each check as the command and its output.

## Delegation plan
| Work | Agent | Tier | Runs |
|---|---|---|---|
| <map the code paths for X> | researcher | sonnet, high | first |
| <implement X in files A, B> | implementer | sonnet, high | after research |
| <review: wiring, test honesty> | reviewer ×2, one dimension each | sonnet, high | parallel, after implement |
| <cross-agent review of the same diff> | <other harness or model family, per review-loop.md> | <its own default> | parallel with the reviewers |

- Delegation, fix rounds and review depth follow the orchestrator role's
  Delegation Rules, including the same-reviewer re-review in risk areas.
- Review follows `execute-task/references/review-loop.md` (in consumer repos
  under the installed skills directory): fresh-context reviewer plus a
  cross-agent reviewer on each revision, one round per revision, at most 3
  rounds; at the cap, stop and bring me the open findings and options.
- Briefs follow promptcraft's subagent brief format.

## Working state
- Progress file: <path, e.g. the plan task's status.md>. Updated after each
  step (by a delegated agent when the session runs as the coordination-only
  orchestrator role). On restart, read it, the tests and `git log` first.

## Asking vs proceeding
<Interactive or unattended block, below.>

## Final report
Outcome first, for a reader who did not watch: what changed, the evidence for
each "done when" check, what was deliberately left out, and open decisions.

## Harness: <name>
<block from harness-blocks.md>
```

## Asking vs proceeding blocks

**Interactive** (the user is at the keyboard):

```markdown
Ask before decisions that change scope, a shared contract, or what users see.
Proceed on reversible implementation choices and mention them in the report.
Confirm before destructive, irreversible or outward-facing actions (any push,
force push, deleting data, posting to an issue tracker or chat, opening or
merging a PR). Merging a reviewed task branch into the plan branch is local
and needs no confirmation.
```

**Unattended** (`--unattended`; the user started it and walked away). This is
the agent-harness standing policy from `execute-plan` / `execute-task`; when the
run executes a plan through those skills, their rules apply directly:

```markdown
Nobody is watching this run. Do not ask and wait: at any point that needs a
human answer, halt that piece of work, record the question with the options
and evidence in the progress file, and continue with work that does not
depend on it. Do not make provisional decisions on ambiguous requirements;
mechanically equivalent implementation choices are fine. Never, unattended:
push, open a PR, merge into the base branch, deploy, change production data,
communicate with users or third parties, or spend. Work lands locally: each
task on its own task branch, merged into the plan branch only after its review
loop passes. The single plan PR is opened later, in an attended session. Not
being able to ask is never a reason to skip tests or the evidence above.
```

## Choosing what to include

- Drop sections that would be empty. A small task needs Goal, Context, Done when,
  and the harness block.
- Include "Known traps" only for facts you verified this session.
- Add a constraint only when its absence has caused a failure, or when the agent
  could not infer it from AGENTS.md.
- For `feature-plan` tasks, the delegation plan is "use the planner subagent
  to run `create-plan`".
- Name paths as they exist in the target repo: agent-harness files live under
  `.agent-harness/` in consumer repos.
