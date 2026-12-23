# Unattended Runs

Rules for `execute-plan` and `execute-task` when nobody is there to answer.
Plan states and git rules: `../create-plan/references/plan-lifecycle.md`.

## When a run is unattended

- It was started with `--unattended`, or
- it runs headless or on a schedule (a `claude -p` or `codex exec` run, CI, a
  scheduled routine) — there is no one to answer a question.

Harnesses cannot time out a pending question, so an interactive run never turns
unattended on its own: it simply waits. If you intend to walk away, start the
run with `--unattended`.

Implementer agents in an `execute-plan` wave (`execute-task --delegated`) are
also non-interactive: every ask-step becomes a halt, exactly as below. They
commit on their own task branch and nothing else: no push, no review, no
merge.

## Eligibility (checked before an `--unattended` start)

Verify from the plan artifacts — never ask anyone to attest:

1. **Open questions** — no open item in the overview's `## Open Questions`
   touches a queued task. A deferred question counts as closed only with a logged
   decision under `## Decisions`.
2. **Contracts** — each contract a queued task builds against is `frozen`, or a
   `draft` whose open items are listed under `## Open Questions` with a logged
   build-ahead decision (lifecycle section 4). Tasks touching a listed open item
   are excluded.
3. **Task specs** — every ready task has concrete `Testing` and
   `Documentation / KB Updates` sections. A vague one is excluded
   (`halted: task definition too vague`).
4. **Clean start** — the base branch resolves, the plan branch `plan/{slug}`
   exists locally with the plan files on it, and the orchestrator's checkout is
   on the plan branch with a clean working tree.

Checks 1–3 exclude individual tasks; each exclusion is a `halted` run-log row.
The run is **ineligible** — refuse to start — when check 4 fails or no task is
left. Record the result in the overview as `**Unattended**: eligible —
verified {YYYY-MM-DD}` or `ineligible — {failed checks}`.

## Stopping rules: halt, don't improvise

- **No prompts.** Every "ask", "confirm" or "wait" step halts the affected
  task instead: commit any work in progress on its task branch (no push), set
  its `status.md` to `blocked` with the question written out in full, append a
  `halted` run-log row, and continue with tasks that do not depend on it. A
  halt is a successful outcome: it surfaces the question earlier than an
  attended session would have.
- **No provisional decisions.** Adaptation narrows to mechanical equivalents —
  a different path to the *identical* outcome. Ambiguous requirements, choices
  between plausible interpretations, and "safe default" picks all halt.
- **Kill criteria.** If one looks tripped, halt the whole run. Never cancel a
  plan unattended.
- **Defects.** The Bug Discovery Protocol still applies; its "inform and stop"
  outcomes become halts, and an inline fix is allowed only when a regression
  test proves it.
- **Tests.** A failure you cannot fix inside the task's file ownership halts
  the task. Never skip, disable, or loosen a test or an assertion to get green.
- **Review.** The review loop runs as usual; an escalation after round 3 halts.
- **Merging.** A task whose review loop ends `passed` is merged locally into
  the plan branch as usual (lifecycle section 6) — that is allowed unattended.
  A merge conflict that needs a judgement call halts that task.
- **Never unattended:** committing on or merging into the base branch,
  pushing anything (task branches or the plan branch), force-pushing, opening
  or merging PRs, deleting an unmerged branch, deploying, touching production
  data, messaging anyone (issue comments, email, chat), spending money, or
  changing credentials. Work lands only as local commits: reviewed tasks merged
  into the plan branch, everything else on its task branch. The completion
  step stops before the push and the plan PR.

Halts are recorded in two places: the run-log row and the task's `status.md`
blocker (each task branch writes only its own files, so parallel halts never
conflict). The run summary lists every halt with its question.

## Next-session review

Fill the `Review verdict` column for each row:

- `accept` — keep the work; continue the review loop or merge as usual.
- `rework` — rerun the task (fresh agent) with the halt answered.
- `discard` — if the task already merged, revert its merge on the plan branch
  (`git revert -m 1 {merge-commit}`, committed through the normal staging
  rules); the task is back to `not-started` there. If it never merged, delete
  its task branch (and worktree): an unmerged branch needs `git branch -D`,
  which the git guard holds for your explicit authorization. Its status lived
  on that branch, so on the plan branch it is still `not-started`.
