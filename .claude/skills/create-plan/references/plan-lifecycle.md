# Plan Lifecycle

The single definition of plan states, status words, ownership of each
transition, and the git rules plans follow. Every planning skill and template
links here instead of restating it: `create-plan`, `create-bug-plan`,
`add-defect`, `execute-task`, `execute-plan`, `transition-plan`,
`manage-contracts`.

Plans are per repo: everything a plan needs lives in that repo's
`.plans/{slug}/`.

If a skill and this file disagree, this file wins; fix the skill.

## 1. Vocabulary

Plan artifacts use exactly these words (lowercase, hyphenated); nothing else
is valid in these fields. Other files keep their own vocabularies (for example
an investigation's `confirmed`/`disproved` hypotheses, or scenario PASS/FAIL).

| Artifact | Field | Values |
|---|---|---|
| Repo plan | `overview.md` `**Status**` | `not-started` `in-progress` `complete` `cancelled` |
| Task (incl. defect) | `status.md` `**Current Status**` | `not-started` `in-progress` `blocked` `complete` `adapted` |
| Task review | `status.md` `**Review**` | `pending` `passed` `escalated` `waived` |
| Contract | contract `**Status**` | `draft` `frozen` `deprecated` |
| Plan type | `**Type**` | `product` `technical` `bug` |
| Severity (bugs, defects) | `**Severity**` | `P0` `P1` `P2` `P3` (scale: `../../create-bug-plan/references/workflow.md` Step 1b) |
| Plan branch | `overview.md` `**Plan branch**` | `plan/{slug}` (section 6) |
| Run log mode | `run-log.md` Mode | `attended` `unattended` |
| Run log result | `run-log.md` Result | `complete` `adapted` `halted` |
| Run log verdict | `run-log.md` Review verdict | `accept` `rework` `discard` (you fill it) |

**Reading older plans.** Treat these legacy words as the canonical one, and
write the canonical word the next time you touch the field: `completed` /
`done` → `complete`; `Draft` / `Frozen` / `Deprecated` → lowercase; `agreed` →
`frozen`.

"Ready" and "archived" are not stored states. *Ready* is derived (section 2).
*Archived* is an action: the plan directory is removed (section 8).

## 2. Tasks (including defect tasks)

`status.md` is the only authoritative record of a task's state. Each task branch
writes only its own `status.md`.

| From | To | Who, and when |
|---|---|---|
| `not-started` | `in-progress` | `execute-task`, right after the task branch is cut or checked out. **No one else marks a task in-progress** — task templates must not ask for it. |
| `in-progress` | `complete` | `execute-task`, after verification passes. Sets `**Review**: pending`. |
| `in-progress` | `adapted` | Same, when at least one Adaptations entry exists (required). |
| `in-progress` | `blocked` | `execute-task` (escalation, Bug Discovery Protocol, unattended halt) or the review loop after round 3 (`**Review**: escalated`). |
| `not-started` / `in-progress` | `blocked` | `add-defect --blocks` for a task with no branch yet (on the plan branch); otherwise `execute-task`, when its pre-flight finds an open defect that `Blocks` it. |
| `blocked` | `in-progress` | `execute-task`, once every blocker is resolved; move the blocker lines into Status History. |
| `complete` / `adapted` | — | Terminal. A regression found later becomes a new defect task; never reopen by editing. |

Review field: `pending` → `passed` (review loop clean; the task branch then
merges into the plan branch, section 6) or `escalated` (round 3
still has blocking findings; task also goes `blocked`), or `waived` (you
explicitly accept without review — record why in Status History).

A task is **ready** when its status is `not-started`, or `blocked` with every
blocker resolved, **and** every task in `Depends On` is `complete` or `adapted`
with `**Review**` `passed` or `waived` as read **from the plan branch** — that
is, reviewed and merged into it.

Every status change appends a Status History row. Status edits ride with the
task's own commits on its task branch — no separate status-only commits on the
plan or base branch, and no `[skip ci]` commits.

## 3. Repo plans (`.plans/{slug}/`)

| From | To | Who, and when |
|---|---|---|
| — | `not-started` | `create-plan`, `create-bug-plan` (on the new plan branch) |
| `not-started` | `in-progress` | `execute-task` for the first task that starts: change only the `**Status**` line (identical edits in parallel task branches merge cleanly). |
| `in-progress` | `complete` | The completion step (section 8) — all tasks merged into the plan branch with reviews `passed`/`waived`, success criteria checked. It then opens the plan PR. |
| any non-terminal | `cancelled` | You, or `execute-task`/`execute-plan` after a kill criterion trips and you confirm (`transition-plan --to cancelled`). Record the reason under `## Kill Criteria` as `Tripped: {criterion} — {date}`, on the plan branch. |

A `complete` plan is archived on its plan branch and ships in the plan PR; a
`cancelled` plan does not ship (section 8).

**Derived status.** Readers that need a plan's status — `execute-plan`,
`transition-plan` — derive it from the `status.md` files on the plan branch
(an unmerged task branch's copy only tells you that task is still open) rather
than trusting the overview line: `cancelled` if the overview says so; otherwise
`not-started` if every task is `not-started`; `complete` if every task is
`complete`/`adapted`; else `in-progress`.

**Shared tables carry no per-task status.** The overview's Task Summary and
Defects tables and the `.plans/README.md` index have no status column, so
parallel task branches never edit the same lines. They change only on
single-writer events committed on the plan branch: plan creation, `add-defect`
(also used by the Bug Discovery Protocol), cancellation, and completion. If a
merge still conflicts in one of them, take the plan branch's version and
re-apply your own row; never hand-merge statuses.

## 4. Contracts (`.plans/{slug}/contracts/{name}.md`)

| From | To | Rule |
|---|---|---|
| — | `draft` | `create-plan` / `manage-contracts` |
| `draft` | `frozen` | Every `## Open Questions` item resolved and each consuming task listed under `**Reviewed by**`. |
| `frozen` | `frozen` | An amendment follows the change protocol: identify → record in the Change Log with the reason → update → propagate to each consuming task's `status.md` Adaptations (`contract-amendment: {name} \| {reason} \| {task-path}`). |
| any | `deprecated` | Plan archived, or contract superseded (Change Log says by what). |

Building against a `draft`: attended runs ask you; unattended runs may build
only the settled surface, and only when the open items are listed under
`## Open Questions` **and** a decision to build ahead is logged in the
overview's `## Decisions`. Tasks touching a listed open question halt.

## 5. Defects

A defect is a task: `task-{NN}-defect-{slug}`, numbered after the highest task
number anywhere in the plan, placed in the phase of the task it blocks (or the
latest phase), using the same statuses as any task plus `**Severity**`,
`**Found During**`, and `**Blocks**`. Both entry points emit the same schema
from `defect-task.md` in this directory:

- found by you or a reviewer → `add-defect`
- found by an agent mid-task → `execute-task` Step 5a (Bug Discovery Protocol),
  which runs `add-defect` on the plan branch (or, delegated, halts so the
  orchestrator does)

The defect task's files and overview rows are committed on the plan branch;
its fix is an ordinary task branch `task/{slug}/{defect-task-path}` cut from the
plan branch and merged back after review. `execute-task`'s pre-flight marks a
task `blocked` while the plan branch's Defects table lists an unmerged defect
that `Blocks` it; once the fix is merged, the task resumes by merging the plan
branch into its own branch (section 6, step 1).

Each defect gets a Task Summary row (its `Blocks` column names the blocked
task; `Depends On` stays `—` unless it really depends on something) and a
Defects table row. A pre-existing bug that does not block the plan gets a
Defects table row marked `not tasked` with its issue reference. An unrelated
bug gets an issue only.

## 6. Git and integration

One plan, one plan branch, one pull request. Tasks never open PRs: each task
branch is reviewed, then merged locally into the plan branch. When the plan is
done, the plan branch goes to the base branch in a single PR that you merge.

**Base branch.** Resolve in order: the user → overview `**Base branch**` →
the repo `AGENTS.md` `Main branch` row → `git symbolic-ref --short
refs/remotes/origin/HEAD` minus `origin/` (run `git remote set-head origin
--auto` first if unset) → ask. Never assume `main` or `develop`.

**Branches.**

| What | Branch | Cut from | Lifetime |
|---|---|---|---|
| The plan (plan files + all merged task work) | `plan/{slug}` | `origin/{base}` (the local `{base}` when there is no remote) | Until its PR merges, or the plan is cancelled |
| A task or defect task | `task/{slug}/{task-path}` | the current tip of `plan/{slug}` | Deleted right after it merges into the plan branch |

Task branches live under `task/`, not `plan/{slug}/…`: git cannot hold a
branch `plan/{slug}` and a branch below it at the same time.

**Who commits where.**

- **Never commit on the base branch.** Only your merge of the plan PR reaches it.
- **The plan branch** takes the plan files at creation, and later only
  single-writer plan edits (`add-defect`, a cancellation reason, the
  completion step's archive commit) and `--no-ff` merges of reviewed task
  branches. No task work is committed on it directly.
- **A task branch** takes the task's code, tests, docs, its own `status.md`,
  and its run-log row. Each task branch writes only its own `status.md`.
- To commit on the plan branch, use the checkout that has it checked out
  (`git worktree list`), or switch to it when none does. Never carry
  uncommitted work across a switch, and never stash or discard someone's work.

**Task branch point.** A task starts when it is ready (section 2). Its
dependencies count as merged when their `status.md` **on the plan branch**
shows `complete`/`adapted` with `**Review**` `passed`/`waived` — a task's
status edits ride its branch, so the plan branch shows them only after the
merge. Cut the task branch from the plan branch tip at that point:
`git switch -c task/{slug}/{task-path} --no-track plan/{slug}`, or for parallel waves
`git worktree add --no-track -b task/{slug}/{task-path} {path} plan/{slug}`. There is no
stacking on unmerged dependencies: a dependency that is complete but not yet
reviewed and merged makes the task wait.

**Merging a task into the plan branch.** After the task's review loop ends
`passed` (or you `waived` it), whoever ran the loop merges it — `execute-task`
standalone, the orchestrator in `execute-plan`. No confirmation is needed: it
is local, and the plan PR is your gate.

1. **Bring the task branch up to date — conflicts are resolved on the task
   branch, never on the plan branch.** If the plan branch moved since the task
   branch was cut (`git merge-base --is-ancestor plan/{slug}
   task/{slug}/{task-path}` fails), merge it into the task branch in the
   task's checkout: `git merge plan/{slug}`. On a conflict: plan bookkeeping
   follows the rules below; code conflicts get resolved to keep both sides'
   intent. Then stage the resolved files by name, run `pre-commit-check`, and
   conclude the merge with `git commit --no-edit` (not `git merge --continue`:
   the git guard holds both to the same check, but one documented way keeps
   agents consistent).
2. **Re-verify when the update brought changes.** Run the project tests and
   `pre-commit-check` on the task branch. If resolving a conflict changed code
   (not just plan bookkeeping), that resolution is a new revision: run one more
   review round on it (it counts toward the 3-round cap).
3. **Merge**, from the plan branch's checkout:
   `git merge --no-ff -m "plan({slug}): merge {task-path}" task/{slug}/{task-path}`.
   After step 1 the task branch already contains the plan branch, so this
   cannot conflict; `--no-ff` still records one merge commit per task, which
   keeps each task revertable (`git revert -m 1 {merge}`).
4. **Clean up**: `git worktree remove {path}` if the task had a worktree, then
   `git branch -d task/{slug}/{task-path}` (safe delete; it is merged). Never
   force-delete here.

Parallel tasks of a wave merge one at a time, in wave order; each later task
repeats step 1 against the moved plan branch.

**Plan bookkeeping conflicts** are mechanical — never hand-merge statuses:
`run-log.md` is append-only, so keep every row from both sides; the overview
and `.plans/README.md` take the plan branch's version, then re-apply your own
row; identical `**Status**` line edits merge on their own.

**Staging.** Stage the files you mean by name (`git add path/a path/b`), run
`pre-commit-check`, then commit with a plain `git commit -m "…"` — no paths
after the message, no `-a`: the commit must be exactly the index the check
passed. Never `git add -A`, `git add .`, `git add --all`, or a whole directory.

**Pushing.** Task branches stay local. The plan branch is pushed when the plan
PR is opened (section 8), or earlier when you want a remote copy. Attended:
ask for explicit confirmation immediately before each push. Unattended runs
never push.

**The plan PR.** Opened once, by the completion step (section 8), from
`plan/{slug}` into `{base}`. If `gh` is installed, authenticated (`gh auth
status`), and `origin` is on GitHub: `gh pr create --base {base} --head
plan/{slug} --title … --body-file …`. Otherwise print the compare URL — for
GitHub `https://github.com/{owner}/{repo}/compare/{base}...plan/{slug}?expand=1`
— or, for other hosts, the exact "open a merge request from `plan/{slug}` into
`{base}`" instruction. Derive `{owner}/{repo}` from the remote URL, which may be
HTTPS or SSH and may end in `.git` (POSIX `sh`, also safe pasted into zsh):

```sh
base="{base}"; head="plan/{slug}"
url=$(git remote get-url origin)
case "$url" in
  git@*:*) rest=${url#*@}; host=${rest%%:*}; repo_path=${rest#*:} ;;   # git@github.com:owner/repo.git
  ssh://*|http://*|https://*)
    rest=${url#*://}; rest=${rest#*@}; host=${rest%%/*}; host=${host%%:*}; repo_path=${rest#*/} ;;
  *) host=""; repo_path="" ;;
esac
repo_path=${repo_path%/}; repo_path=${repo_path%.git}
if [ "$host" = github.com ] && [ -n "$repo_path" ]; then
  echo "https://github.com/$repo_path/compare/$base...$head?expand=1"
else
  echo "Open a merge request from $head into $base on ${host:-your git host}."
fi
```

The body
covers the outcome, the tasks merged (with their review results), verification
and any pending manual checks, and the issue reference when there is one
(`Closes #123` for a GitHub issue, `Refs PROJ-123` otherwise). Merging it is
yours, attended or not. Prefer a merge commit (or rebase) so the plan's
history stays reachable from the base branch; a squash keeps it only in the PR.

## 7. Run log and unattended runs

Every `execute-task` run appends one row to `.plans/{slug}/run-log.md`
(created on first use, committed on the task branch with the task, so it
reaches the plan branch with the merge; the file is append-only, so merge
conflicts in it keep both sides' rows):

```markdown
# Run Log: {slug}

| Run started (UTC) | Mode | Task | Result | Halted on | Review verdict |
|---|---|---|---|---|---|
```

`Halted on` names the question, conflict, or failing check (blank otherwise).
`Review verdict` stays blank until you review the run in a later session.
Unattended rules, eligibility, and stopping rules:
`../../execute-plan/references/unattended.md`. The
eligibility result is recorded in the overview as `**Unattended**: eligible —
verified {YYYY-MM-DD}` or `ineligible — {failed checks}` (committed on the
plan branch).

## 8. Completion, the plan PR, and cancellation

The completion step runs once, on the plan branch, after the last task is
`complete`/`adapted`:

1. **Everything merged.** Every task's `status.md` on the plan branch is
   `complete`/`adapted` with `**Review**` `passed`/`waived`, and no task branch
   is left (`git branch --list 'task/{slug}/*'` is empty). If not, list what
   remains (unfinished, unreviewed or unmerged tasks) and stop; rerun later.
2. **Verify the integrated result.** Run the project's full test command on
   the plan branch tip — the merges are the first time all tasks run together.
   Check each Success Criteria box the plan branch proves; leave manual checks
   unchecked and say so. A failure keeps the plan `in-progress`: record it and
   offer `add-defect`.
3. **Bug plans:** ask you to verify the fix with the original reproduction
   steps from `investigation.md`, on a build of the plan branch — before
   anything is deleted.
4. **Knowledge capture:** prompt for `document-solution` — before deletion.
5. **Archive commit** on the plan branch: set the overview `**Status**` to
   `complete` (stage `overview.md` by name, `pre-commit-check`, commit), then
   remove the plan (`git rm -r -q -- .plans/{slug}`,
   which retires its contracts with it) and its `.plans/README.md` row; stage
   `.plans/README.md` by name, run `pre-commit-check`, and commit
   (`plan({slug}): archive complete plan`). The plan PR's net diff is now the
   work itself; the plan stays in the branch history (`git log --all --
   .plans/{slug}/`).
6. **Push and open the plan PR** (section 6): ask immediately before pushing
   `plan/{slug}`, then open the PR or print the compare URL. Unattended runs
   stop before this step and list it in the run summary.

If the PR review asks for more than a small fix, restore the plan with `git
revert {archive-commit}`, add defect tasks (`add-defect`), run them, and
complete again. A small fix still goes through a short-lived task branch off
the plan branch, reviewed and merged like any task (no plan files needed).

**Cancellation** (`transition-plan --to cancelled`, never unattended): on the
plan branch, set `**Status**: cancelled`, record the reason (section 3),
commit; offer `document-solution`. Then list the task worktrees and unmerged
task branches and ask before removing them (`git worktree remove`; an unmerged
branch needs `git branch -D`, which the git guard holds for your explicit
authorization). The plan branch itself is not merged: keep it as the record
(default), or delete it after confirmation (also its remote copy, if pushed).
To ship part of a cancelled plan anyway, complete it instead with the unfinished
tasks recorded as dropped in `## Decisions`.

Who runs completion: `execute-task` (standalone) after the last task, or the
orchestrator at the end of `execute-plan`. If step 1 stopped, rerun it with
`execute-plan {slug}` or `transition-plan {slug} --to complete`; cancel with
`transition-plan {slug} --to cancelled`.
