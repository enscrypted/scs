# Bug Plan Completion

Runs from `execute-task` Step 11 (or `execute-plan` Step 8) when
`investigation.md` exists and every task is `complete` or `adapted`. It is the
bug-plan form of the completion step in
`../../create-plan/references/plan-lifecycle.md` section 8 and runs on the plan
branch `plan/{slug}`. Order matters: nothing is deleted until the fix is
verified and the knowledge is captured, because `investigation.md` holds the
reproduction steps.

## Step 1: Preconditions

Every task's `status.md` on the plan branch is `complete`/`adapted` with
`**Review**` `passed` or `waived`, and no task branch is left (`git branch
--list 'task/{slug}/*'` is empty) — every task is merged into the plan branch.
If not, list what remains (unfinished, unreviewed or unmerged tasks) and stop;
rerun later (`/execute-plan {slug}` or `/transition-plan {slug} --to
complete`).

## Step 2: Success criteria and completion checklist

Run the project's full test command on the plan branch tip — the merges are
the first time all tasks run together. Then, for each box in `overview.md`
Success Criteria and Completion Checklist:

- provable from the plan branch (tests, red-green record in `status.md`
  Artifacts) → check it
- needs a manual check (a deployed environment, a device) → leave it unchecked
  and list it as pending
- "Investigation root cause matches the actual fix" → compare
  `investigation.md` Root Cause with the plan branch diff
  (`git diff {base}...plan/{slug}`); drift is a finding

If an automated criterion fails, the plan stays `in-progress`: record the
blocker, offer `add-defect`, and stop.

## Step 3: Verify with the original reproduction

Ask: "Bug plan `{slug}`: all {N} tasks are merged into `plan/{slug}`. Please
verify the fix with the original reproduction steps from `investigation.md`
(quoted below), on a build of the plan branch (or an environment deployed from
it)." Quote the steps. Wait for the result
(unattended: halt here and list it in the run summary). A failed reproduction
means the plan is not done: record it and offer `add-defect`.

## Step 4: Knowledge capture

Ask whether the root cause, origin analysis, or test gap is worth a KB doc
(`document-solution`) — these are exactly what the next investigation of this
area needs. Wait for the answer.

## Step 5: Issue update (optional)

If the plan has an issue reference and the plan PR body will not close it
(`Closes #n`), offer to post the investigation's `## Summary for the issue`
section (`gh issue comment {n} --body-file …`) and to close the issue. Post
only after confirmation; never unattended.

## Step 6: Archive commit

On the plan branch (lifecycle section 8, step 5): set the overview
`**Status**` to `complete` and commit it; then remove the plan and its index
row:

```bash
git rm -r -q -- .plans/{slug}
# remove the plan's row from .plans/README.md, then:
git add .plans/README.md
```

Run `pre-commit-check`, then `git commit -m "plan({slug}): archive complete bug
plan"`. The plan PR's net diff is now the fix itself; the plan stays in the
branch history.

## Step 7: Push and open the plan PR

Ask immediately before `git push -u origin plan/{slug}`, then open the one PR
from `plan/{slug}` into `{base}` (lifecycle section 6): `gh pr create` or the
printed compare URL. The body covers the root cause, the fix, the red-green
record, verification (including whether the reproduction check passed), and
the issue reference. Unattended runs stop before this step and list it in the
run summary. Merging is yours. Tell the user: "Plan archived on `plan/{slug}`.
Recover it with `git log --all -- .plans/{slug}/`."
