# Review Loop

How plan work gets reviewed before it merges into the plan branch. Used by
`execute-task` (standalone runs), `execute-plan` (after each wave), and
`create-plan` / `create-bug-plan` (plan review). There are no PR bots in this
loop: tasks have no PRs, and the one plan PR is yours to review.

## Who reviews

1. **Fresh-context reviewer.** A new `reviewer` role agent that receives only a
   short brief — never the implementer itself, and never a resumed agent
   carrying the implementer's conversation. Fresh context is the point: it
   reads the diff the way someone who wasn't there would.
2. **Cross-agent reviewer — required for AI-generated code.** When any agent
   wrote the change (the normal case for plan tasks, even when commits carry
   your git identity), a second review comes from a *different* agent type,
   harness, or model family than the author:

   | Author | Cross-agent reviewer |
   |---|---|
   | Claude Code | Codex: `codex exec --sandbox read-only --ephemeral -o {out} - < {brief}` |
   | Codex | Claude Code: `claude -p --permission-mode plan < {brief} > {out}` |
   | Cursor | Either of the above |

   Check the CLI exists first (`command -v codex`, `command -v claude`). When
   only one harness is available, use a different role or model tier with fresh
   context (for example the `reviewer` role pinned to a different model than
   the implementer) and record "cross-agent: same harness, {model}" in
   `status.md` Artifacts so you can judge it later.

Both reviews of the same revision run in parallel and count as **one round**.
Put brief and output files under `$(git rev-parse --git-dir)/agent-harness-review/`
so they never show up as untracked files.

Reviewers are read-only: they do not edit files, commit, push, or merge.
Their output comes back to the session running the loop.

## Depth by risk

AI-written code always gets **both** reviewers, in parallel, in every round —
depth changes the number of rounds, never the number of reviewers. The
`orchestrator` agent's Delegation Rules say the same:

- **Small or mechanical** (config, renames, docs, one-value changes): one
  round with both reviewers; it ends there unless a finding is blocking.
- **Risk area** — security and auth, money, data migrations, limits, external
  integrations, or anything `AGENTS.md` lists: review, fix, then a re-review
  by the same reviewers even when the fix looks clean (the one case where
  resuming a reviewer is right). When unsure, treat it as a risk area.

## The brief

```text
Review task/{slug}/{task-path} against plan/{slug}:
`git diff plan/{slug}...task/{slug}/{task-path}`.
Task: .plans/{slug}/{task-path}/task.md (objective, file ownership, testing,
completion criteria). Constraints: AGENTS.md. Risk area: {yes: which | no}.
Check correctness, the task's completion criteria, tests that would fail if the
behavior regressed, file ownership, security, and AGENTS.md rules.
Do not modify anything. Return:
BLOCKING: - {finding} — {file:line} — {why it breaks}
NOTES:    - {non-blocking suggestion} — {file:line}
VERDICT:  pass | changes-needed
```

Plan reviews (`create-plan`, `create-bug-plan`) swap the diff for the plan
directory and the checks for the ones that skill lists.

## Rounds

1. Run both reviewers on the current revision (round N).
2. `pass` from both, or only NOTES → the loop ends: set `**Review**: passed`,
   add a Status History row, commit it on the task branch, and list the notes
   in the report. The task branch then merges into the plan branch (lifecycle
   section 6, "Merging a task into the plan branch").
3. Any BLOCKING finding → a fix round: a **fresh** `implementer` agent gets a
   short brief (the findings, the files, the constraints), fixes them on the
   same task branch, runs tests and `pre-commit-check`, and makes a **new
   commit** — never `--amend` (the git guard blocks it, and reviewers need the
   fix as its own diff). That new revision is round N+1. A finding you reject
   needs a one-line reason in `status.md`; it does not need another round.
4. **At most 3 rounds.** If round 3 still has blocking findings, stop. Set
   `**Review**: escalated` and the task to `blocked` with the blocker
   "review: {n} unresolved findings", and bring the user the open findings with
   the options: merge into the plan branch with follow-ups (each finding
   becomes a defect task via `add-defect`, or an issue), narrow the scope, or
   change the approach. Nothing merges until you choose. New findings in late rounds mean
   the approach is not converging; another round will not fix that.

Record every round in `status.md` Artifacts:
`Review round {N}: {reviewers} — {b} blocking, {n} notes — {fixed | open}`.

A merge of the plan branch into the task branch whose conflict resolution
changed code is a new revision too: it gets one more round, counted toward the
cap.

Unattended runs follow the same loop; an escalation is a `halted` run-log row,
never an improvised merge or a silent waiver. Only you set `**Review**: waived`,
with the reason in Status History.
