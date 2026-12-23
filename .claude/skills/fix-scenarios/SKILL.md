---
name: fix-scenarios
description: >-
  Repairs a ticket's existing UI QA scenarios and results files in place when
  the run-scenarios results checker finds a results file INVALID, or a
  scenario BLOCKED, SKIPped without a manual-QA entry, never run, or FAILed
  with Type outdated-scenario. Fixes missing or incorrect assertions, missing
  test data, outdated steps and selectors, and results-file bookkeeping, then
  re-runs run-scenarios. Never adds scenario blocks, never changes
  application code, and never turns a genuine failure into a pass.
---

# fix-scenarios

`write-scenarios` writes scenarios, `run-scenarios` runs and grades them, and
its results checker (`check_qa_results.cjs`) checks the grading. When the
checker says a run proved nothing (INVALID, INCOMPLETE, NOT RUN), this skill
repairs the **existing** scenarios so the next run can give a real PASS or FAIL.

`<run-scenarios-dir>` below is the sibling skill directory `../run-scenarios/`:
the checker and report scripts live in its `scripts/` folder.

Re-running `write-scenarios` for the same ticket appends new scenario blocks
below the old ones (`../write-scenarios/references/ticket-file-format.md`), which
duplicates scenarios. This skill edits the existing blocks instead.

## Context Required

MEDIUM-CONTEXT: the results file, its scenario file, `.qa/config.md`, the
issue or spec, and the plan's success criteria when a plan exists.

## The one rule

A repair may make a scenario **testable**. It may never make it **pass**. Only
a new run by `run-scenarios` produces a PASS.

## Never

1. **Never add, remove, renumber or retitle a scenario block.** Coverage that no
   existing scenario can hold is reported as a gap for `write-scenarios`.
2. **Never take an Expected value from what the app showed.** Expected comes
   from the issue or spec (description and every comment — the latest
   decision wins), the plan's success criteria, or an independent oracle
   computed during data bootstrap (a query or API that is not the feature under
   test). Name the source on the criterion.
3. **Never delete or loosen a criterion to get a pass** — an exact value does
   not become "not empty" or "fewer than". A criterion leaves automation only
   when the driver cannot exercise it, and then it moves to
   `## Deferred / Manual QA` (Step 4d), never silently.
4. **Never edit evidence.** In a results file, never change an Actual value or
   turn a Result into PASS. A correction moves a status only toward what its
   evidence shows: to FAIL or BLOCKED.
5. **Never touch a genuine failure.** A FAIL with Type `application-defect` or
   `plan-deviation` stays exactly as recorded. Never change application code.
6. **Never change the environment:** `.qa/.env`, `.qa/config.md`, credentials,
   account/environment settings or feature flags. Never print a password.
7. **No git writes** — no add, commit, push, branch or stash.

## Triggers

- **Automatic:** `run-scenarios` Step 7b calls this skill when a repair is
  needed (the table in Step 1), at most two repair rounds per run.
- **Manual:** `fix-scenarios {TICKET-ID} [results-file]`, "fix the scenarios
  for {TICKET-ID}", "repair the incomplete scenarios".

`{TICKET-ID}` is whatever key the scenario files use: an issue key such as
`PROJ-123`, a GitHub issue written `gh-123` in file names, or a plan slug.

## Exception Protocol

- Every scenario is PASS, a FAIL typed `application-defect`/`plan-deviation`,
  or a SKIP already listed in `## Deferred / Manual QA` → nothing to repair;
  report the genuine failures and stop.
- `--repair-round` is above 2 → stop repairing and report what is left.
- The scenario file has no blocks for this ticket → this is `write-scenarios`
  work, not a repair; say so and stop.

## Inputs

- `{TICKET-ID}`, and optionally the results file. `run-scenarios` always passes
  it. Without it, default to the newest `.qa/features/*/results/{TICKET-ID}*.md`
  only when the ticket has one scenario file. When it has more (e.g.
  `{TICKET-ID}-scenarios.md` and `{TICKET-ID}-exports-scenarios.md`), ask which
  set to repair.
- `--repair-round {N}` — set by `run-scenarios`; default `1`. Stop when it
  is above `2`.
- The scenario file this results file belongs to: the one its
  `**Scenario file**` header line names or, without that line, the one its
  name gives (`{TICKET-ID}{-set}-{YYYY-MM-DD}[-runN].md` belongs to
  `{TICKET-ID}{-set}-scenarios.md`). Repair only that file, even when other
  scenario files carry the same `{TICKET-ID}` marker. Each such file is a
  separate scenario set.
- The issue or spec (description and comments — `gh issue view {n}
  --comments` for GitHub issues, otherwise ask the user to paste it) and the
  plan, if one exists (`grep -rl "{TICKET-ID}" .plans/`)
- `.qa/config.md` for `driver` and `data-backend`; the `write-scenarios`
  driver and data-backend files for Steps 5–6
  (`../write-scenarios/drivers/{driver}.md`,
  `../write-scenarios/data-backends/{data-backend}.md`). Whatever driver the
  repo configured applies — web, mobile, or a game-engine driver such as
  `unity-android`; this skill uses only what the driver file documents.

## Instructions

### Step 1: Run the checker

```bash
node <run-scenarios-dir>/scripts/check_qa_results.cjs {results-file} \
  --require-evidence --report .qa/evidence/{results-basename}-checker-before-fix.txt
```

`{results-basename}` is the results file name without `.md`, e.g.
`PROJ-1234-exports-2026-12-16-run2`. Each run has its own results file, so each
round's report gets its own name and never overwrites an earlier one.

Decide per scenario, not by the verdict alone. One genuine FAIL makes the
verdict FAIL even when other scenarios in the same file are BLOCKED.

**A repair is needed when any of these is true:**

| Signal | Repair |
|---|---|
| Checker outcome `[INVALID]` | The listed errors |
| A scenario is BLOCKED or TBD, or the outcome is `[NOT RUN]` | That scenario |
| A scenario is FAIL with Type `outdated-scenario` | That scenario |
| A scenario is SKIP, and its flow is not yet listed in `## Deferred / Manual QA` | That scenario |

**Nothing to repair** when every scenario is PASS, a FAIL with Type
`application-defect` or `plan-deviation`, or a SKIP already listed in
`## Deferred / Manual QA`. Stop, and report the genuine failures.

List every problem: each checker error line, plus each scenario the table
selects. Read each block's Notes, Summary row and NOT VERIFIED rows
(`— not reached: {why}`) for its reason.

### Step 2: Classify each problem

| Category | What it is | Fixed in |
|---|---|---|
| **A. Bookkeeping** | The results file contradicts itself | Step 3 — the results file |
| **B. Assertion** | A Pass Criterion is missing, vague, unobservable or wrong | Step 4 — the scenario file |
| **C. Test data** | Data missing, a Check/Create command broken, a premise not induced | Step 5 — Data Setup |
| **D. Wrong step** | A selector, label or flow changed on purpose, or was written wrong in the scenario | Step 6 — Steps / Selectors |
| **E. Needs a person** | Environment, credentials, settings, an app defect, or no source for a value | Step 7 — report only |
| **F. Not executed** | TBD, NOT RUN, or checked at the wrong layer | Step 8 — re-run only |

For each problem, find its category with the two lookup tables in
`references/classification.md`: checker error message to category, and the
reason a scenario was BLOCKED, SKIPped or marked outdated to category.

### Step 3: Fix bookkeeping in the results file (A)

Edit only the results file being checked. Apply `run-scenarios` Step 5a and
Step 7 exactly:

- **Status:** derive it again from the Assertions rows (any FAIL → FAIL; any NOT
  VERIFIED → BLOCKED; all PASS → PASS). A status may move only toward its
  evidence — never up to PASS. A ✗ step changes the status only through the
  rows it affects (`run-scenarios` Step 5a): if it stopped a criterion from
  being observed, that row is NOT VERIFIED (`— not reached: {step failure}`).
  If its output is the app contradicting a criterion, that row is FAIL, with
  the step's recorded output as Actual. A ✗ step that touches no row still
  rules out PASS, so the status is BLOCKED, with the reason in Notes. FAIL
  needs a FAIL row.
- **Status line with a qualifier** (e.g. `PASS (checked at service layer)`):
  the Status line keeps only the bare token, and the qualifier moves to Notes.
  First, check the qualifier against the block's Steps and Evidence, row by
  row:
  - If a row was observed at the source its criterion names (its
    "observe via"), it stays as recorded.
  - If a row was not observed as written (a lower layer, "not verified",
    "deferred", "partially"), its Result becomes NOT VERIFIED. Keep its Actual,
    and add a Notes line saying where it was observed instead. That row is
    category F (re-run).

  Then derive the status again. A qualifier that is only commentary leaves
  every row PASS, so the status stays PASS.
- **Assertions table missing or empty:** rebuild it from the scenario's Pass
  Criteria, verbatim. Fill Actual only with a value the block already records
  in Steps or Evidence, quoted as written. Otherwise Actual is
  `— not recorded in this run` and Result is NOT VERIFIED.
- **Placeholder Actual** ("as expected", "ok"): replace it with the recorded
  value if the block has one; otherwise NOT VERIFIED.
- **Empty Expected:** copy it from the criterion. No value there → category B.
- **Step marks:** a step marked ✓ whose own recorded output, or the block's
  Evidence for it, shows a failure (an error, a timeout, an element not found,
  `— not reached`) becomes ✗ with that output quoted. A ✗ or skipped step never
  becomes ✓.
- **FAIL without Type:** choose it from `run-scenarios` Step 6 definitions using
  the recorded evidence. If unclear, use `application-defect` so a person looks
  at it.
- **Defects, Summary, Verdict:** add one Defects line per FAIL; make each Summary
  row match its block; re-derive the Verdict.
- Add `**Corrected by**: fix-scenarios {YYYY-MM-DD} — bookkeeping only, see the
  Repair Log` under the header.

Run the checker again, with
`--report .qa/evidence/{results-basename}-checker-after-bookkeeping.txt`. The
file must no longer be INVALID. Its verdict now records honestly what that run
proved.

Then rebuild that run's HTML report (`run-scenarios` Step 7c) so it shows the
corrected statuses, not the ones it was built with:

```bash
node <run-scenarios-dir>/scripts/build_qa_report.cjs {results-file} --title "{TICKET-ID} — {feature in a few words}"
```

This overwrites `.qa/evidence/{results-basename}-report.html` with a rebuild
from the corrected file. It re-reads the screenshots the run already listed
and adds none: a missing screenshot can only come from a new run.

### Step 4: Fix assertions in the scenario file (B)

Edit inside the existing block's `### Pass Criteria`. A new criterion (4a) or a
rewritten one (4b) may also need an **observation step** — a reload, a
navigate, a snapshot, an evaluate or a query that reads the value it names.
Add it to `### Steps` without renumbering the existing steps, either inside
the step it follows or as a new step at the end. Confirm any new selector it
uses in the live UI (Step 6.2: existence only, never the expected value), and
add that selector to `### Verified Selectors`. An observation step only reads;
it never changes what the scenario does. Use the format from
`../write-scenarios/references/scenario-authoring.md`:
`{what is checked} — expected: {exact value} — observe via: {independent source} — source: {where the value came from}`.

**4a — Missing assertion.** A requirement from the issue or plan that this
scenario's steps already reach has no criterion: add one, with an observation
step if it needs one (see above). If no existing
scenario reaches that state, do not create one — record a coverage gap.

**4b — Incorrect assertion.** Rewrite the criterion when it is vague, has no
exact value, has no "observe via", uses the feature as its own oracle, uses a
relative check for an exact requirement, or contradicts the issue (the issue
wins). Take the value from, in order:
1. the issue or spec description and comments, then the plan's success criteria;
2. an independent oracle from data bootstrap (Step 5), e.g. a count query.

Never from the feature's own output. When the rewritten criterion needs a
value the old one never observed, add an observation step for it (see above).

If the issue gives part of the expected result but not all of it, assert the
part it gives exactly, and record the rest as observed but not graded. For
example, the issue says "rejected with an alert" but gives no wording: assert
exactly one alert, and record its text in Actual without grading it. List the
missing part under **Needs you**. No source for any part → category E: decide
the value and write it into the issue or spec, or ask whoever reported it.

**4c — Not incorrect.** If the criterion matches the issue and the app does
something else, the criterion is right and the scenario is a genuine FAIL.
Leave it.

**4d — Not automatable.** Move the criterion to the ticket file's
`## Deferred / Manual QA` table with the exact manual check, and leave a line in
the block's Pass Criteria:
`- (moved to Deferred / Manual QA on {date}: {why the driver cannot exercise it})`.
If the block has no automatable criterion left, set its `**Data**` to
`Needs manual setup — see Deferred / Manual QA` so it records SKIP.

A block that already records SKIP (its `**Data**` says `Needs manual setup`)
but has no row in `## Deferred / Manual QA` needs only that row: add one with
the flow (name the scenario), why the driver cannot exercise it (from the
block's Notes or `**Data**` line), and the block's Pass Criteria as the manual
check. Leave the block unchanged. Without the row, `run-scenarios` calls this
skill again for the same SKIP.

Before deferring, check `.qa/shared-steps.md` for a documented step that would
let the driver reach the flow (for example a local-only admin login). Defer
anyway: switching it on changes the environment (Never #6). List it under
**Could be automated** in the Step 9 report so a person can decide.

### Step 5: Fix test data (C)

1. Resolve the optional `TARGET` (the account or environment the data lives
   in) exactly as `run-scenarios` Step 1 does (`.qa/.env` first). A blank
   `TARGET` is a hard stop only when the configured data backend needs one.
2. Read `## Data Setup — {TICKET-ID}` in the scenario file.
3. Follow `../write-scenarios/data-backends/{data-backend}.md` only for the
   states the affected scenarios need: correct a broken Check or Create command
   in place, create missing records, and compute any oracle value Step 4b needs.
4. Update the Registry, the affected blocks' `**Data**` line and Preconditions
   with the live IDs.

If the data needs a setting change, an admin-only toggle or a production write,
stop for that scenario → category E.

### Step 6: Fix outdated steps and selectors (D)

1. **Prove the step is wrong, not the app.** Search the code history for the
   label or selector the step uses (read-only: `git log -S'{text}' -- {source dirs}`, `git log -p`,
   `git diff`) <!-- CUSTOMIZE: your application source directories -->. The step is category D when either:
   - **Outdated:** the app had it, and the issue, the plan or a commit
     explains why it changed; or
   - **Written wrong:** the app never had it (the search finds it only under
     `.qa/`), and the element the scenario means exists under another label.
     Say "written wrong" in the Repair Log, not "outdated".

   If the app once had the element and nothing explains why it changed or
   disappeared, it is an app defect: set the scenario's Type to
   `application-defect` in the results file (Step 3 rules), list it under
   Defects, and leave the scenario file alone.
2. Confirm the current selectors in the live UI with
   `../write-scenarios/drivers/{driver}.md` Steps 0 and 4a–4f. This only proves
   an element exists. It never sets an expected value.
3. Edit only the block's `### Preconditions`, `### Steps` and
   `### Verified Selectors`, and re-date the `Source:` line. The title, number
   and Pass Criteria stay unchanged unless Step 4 applies.

### Step 7: Report what needs a person (E)

Change nothing. A SKIP missing from `## Deferred / Manual QA` is never E: it is
B (Step 4d), even when a person could also automate it later.

For each item, write the exact action, e.g.:

- "Fill `QA_{TARGET}_{PREFIX}PASS` in `.qa/.env`, then re-run."
- "Turn on feature flag `{flag}` for `{target}`."
- "PROJ-1234 does not state the expected count. Decide it and write it into the issue."
- "App defect: {what the app does} vs {what the issue says}."

### Step 8: Record the repair and re-run

**8a — Repair Log.** Append a row for every change to the ticket file, after
`## Deferred / Manual QA` (create the section once):

```markdown
<!-- {TICKET-ID} | Repair Log -->
## Repair Log — {TICKET-ID}

| Date | Scenario | Problem | Change | Source |
|---|---|---|---|---|
| {YYYY-MM-DD} | Scenario 2 | BLOCKED: criterion had no exact count | Expected set to 17 | PROJ-1234 comment, 19 Oct |

<!-- end repair log -->
```

**8b — Re-run.** If any B, C, D or F change was made, or Step 3 left a NOT
VERIFIED row to observe, run:

```
run-scenarios {TICKET-ID} --scenarios {scenario-file} --repair-round {N}
```

`--scenarios` keeps the re-run on the scenario set just repaired when the
ticket has several. The re-run writes a **new** results file and keeps the
earlier one as the record of the earlier run. Its Step 7b runs the checker
and, if needed, calls this skill again with round `N + 1`. After round 2, stop repairing and report what is
left.

If the only changes were bookkeeping with nothing new to observe, or every
problem is category E, do not re-run.

### Step 9: Report

```markdown
| Scenario | Before | Problem | Fix | After re-run |
|---|---|---|---|---|
| Scenario 2 | BLOCKED | criterion had no exact count | Expected 17 (PROJ-1234) | PASS |
| Scenario 4 | FAIL (application-defect) | — | not touched | — |
| Scenario 5 | BLOCKED | QA_{TARGET}_{PREFIX}PASS blank | needs you | — |
```

Then list:
- **Needs you** — the Step 7 actions
- **Could be automated** — deferred flows that a documented shared step could
  reach (Step 4d), with the step's name
- **Coverage gaps** — requirements no existing scenario reaches (for
  `write-scenarios`)
- **Genuine failures** — left as recorded
- **Files changed** — the scenario file, the results file, Data Setup, and
  the rebuilt HTML report when Step 3 corrected a results file
- **Final checker output** — quoted from the last run

The "After re-run" column is only from `run-scenarios`. This skill never
reports a PASS of its own.

## Output

- Existing scenario blocks repaired in place. No block added, removed or
  renumbered.
- Every change has a Repair Log row with its source.
- A corrected results file is no longer INVALID, and no status moved up to PASS.
- `application-defect` and `plan-deviation` failures are untouched.
- A re-run by `run-scenarios` (at most two repair rounds), with its checker
  output quoted.
- A list of what needs a person and any coverage gaps.

## Example

```
run-scenarios PROJ-123 → checker: [FAIL] 2 PASS · 2 BLOCKED · 1 FAIL · 1 SKIP
  (the verdict is FAIL because of Scenario 4, but Scenarios 2 and 3 are BLOCKED)
  → Step 7b calls: fix-scenarios PROJ-123 --repair-round 1

fix-scenarios:
  Scenario 2  BLOCKED  "expected: the right count" (no value)  → B: expected 17 from PROJ-123 comment
  Scenario 3  BLOCKED  task 51201 not found                    → C: recreated as 51340, Data Setup updated
  Scenario 4  FAIL     application-defect                       → not touched
  Scenario 6  SKIP     PDF content                              → already in Deferred / Manual QA
  Repair Log: 2 rows
  → run-scenarios PROJ-123 --repair-round 1 → new results file
  → checker: [FAIL] 4 PASS · 1 FAIL · 1 SKIP

Report: Scenarios 2 and 3 PASS after the re-run; Scenario 4 is a genuine
failure; Scenario 6 needs a manual PDF check.
```
