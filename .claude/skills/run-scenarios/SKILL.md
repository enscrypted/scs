---
name: run-scenarios
description: >-
  Executes the committed UI test scenarios for a ticket in a real UI using the
  configured automation driver. Driver-agnostic: reads .qa/config.md to select
  the driver (playwright, appium-ios, unity-android) and data backend (none,
  external-api, rails-runner). Reads scenarios from
  .qa/features/{area}/{TICKET-ID}-scenarios.md, runs each step, records an
  evidence-backed Assertions table per scenario in
  .qa/features/{area}/results/{TICKET-ID}-{date}.md, then runs the results
  checker and builds an HTML report. Invoke as: run-scenarios {TICKET-ID}
---

# run-scenarios

`{TICKET-ID}` is whatever identifies the work: a plan slug (`user-auth`), a
GitHub issue (`#123`, written `GH-123` in file names), or a tracker key
(`PROJ-123`). The scripts are ID-agnostic.

## Driver Selection

This skill is driver-agnostic. Before doing any UI work, read `.qa/config.md`
from the consuming repo to determine which driver and data backend to use.

### Reading .qa/config.md

Read `.qa/config.md` (YAML front matter: `driver`, `data-backend`, `base-url`,
optional `app-id`, `data-scope`, `api-key-env`). Field meanings, the
missing-file defaults (`driver: playwright`, `data-backend: none`, with a
warning), and when the optional `data-scope` applies are in
`references/qa-config.md`. Read it the first time in a session.

### Loading driver and data-backend instructions

After resolving `driver` and `data-backend`, read the corresponding reference
files from inside this skill directory:

```
drivers/{driver}.md              — UI execution instructions for this driver
data-backends/{data-backend}.md  — pre-flight data verification instructions
```

These files provide the platform-specific steps for Step 0 (driver probe),
Step 4a (data-scope validation, when the backend uses one), Step 4b
(pre-flight data verification), and the tool vocabulary used in Step 5.

**The generic steps in this SKILL.md drive the overall workflow. The driver and
data-backend files provide the platform details. Follow both.**

## Driver Tool Rule

Use ONLY the tools defined in `drivers/{driver}.md` — no fallback to other
automation tools, browser extensions, or platform-specific tools not listed
there. If the required driver is not available, stop immediately and report the
error as described in `drivers/{driver}.md` Step 0.

## Context Required
HIGH-CONTEXT: .qa/features/{area}/{TICKET-ID}-scenarios.md,
.qa/features/{area}/results/{TICKET-ID}-{date}.md, .qa/shared-steps.md,
.qa/.env (if present — see Credential Resolution in shared-steps.md)

## Triggers

### Manual
- `run-scenarios {TICKET-ID}` (e.g. `run-scenarios PROJ-123`)
- `/run-scenarios {TICKET-ID}`
- "run scenarios for {TICKET-ID}"
- "execute the test scenarios"
- "run the QA scenarios"

## Instructions

### Step 1: Parse Arguments and Read Config

Extract the ticket ID from the argument. If not provided, ask which ticket
to test. Store `REPAIR_ROUND` from an optional `--repair-round {N}` argument
(set by `fix-scenarios` when it re-runs this skill; default `0`). Store
`SCENARIO_FILE` from an optional `--scenarios {path}` argument (also set by
`fix-scenarios`).

Read `.qa/config.md` as described in the Driver Selection section above.
Store `DRIVER` and `DATA_BACKEND` for all later steps.

**Data scope (only when the backend uses one).** If
`data-backends/{DATA_BACKEND}.md` says it scopes data, resolve `DATA_SCOPE`
per **Credential Resolution** in `.qa/shared-steps.md`: if `.qa/.env` exists,
`DATA_SCOPE` = `QA_{TARGET}_SCOPE` — **blank there is a hard stop, not a
fallback** to `.qa/config.md`'s `data-scope` field (creating or verifying data
in the wrong partition is a silent-corruption risk, not a minor gap). Report
the exact `.qa/.env` var to fill and stop before Step 0 or any data work. Use
`.qa/config.md`'s `data-scope` as-is only when `.qa/.env` doesn't exist at
all. For any other backend, skip this paragraph.

`BASE_URL` is resolved separately in Step 4.

### Step 2: Locate Scenarios

Each ticket has its own file at `.qa/features/{area}/{TICKET-ID}-scenarios.md`.
Locate it by grepping for the marker — the search is recursive, so it finds
the file regardless of area:

```bash
grep -rl "<!-- {TICKET-ID}" .qa/features/
```

When `SCENARIO_FILE` is set, use only that file and skip the grep. The area
index `.qa/features/{area}/scenarios.md` lists ticket files but holds no
scenario blocks; never run it.

A ticket can have several per-ticket files, e.g. `{TICKET-ID}-scenarios.md`
and `{TICKET-ID}-exports-scenarios.md`. Each is a separate **scenario set** with
its own Data Setup and its own results files. Never merge sets into one run.
Ask the user which set to run, or whether to run them all one after another.

If no scenarios are found, tell the user: "No scenarios found for {TICKET-ID}.
Run `write-scenarios {TICKET-ID}` first." and **stop**. Do not test the ticket
ad hoc and record a verdict: without a committed scenario file there are no
Pass Criteria fixed before the run, so any PASS is the runner grading criteria
it invented while looking at the result. If the user still wants exploratory
testing, report observations only — no PASS/FAIL, and no results file.

If scenarios span multiple areas, confirm with the user which area to run first
(or run all in sequence).

### Step 3: Locate Results File

A scenario file named `{TICKET-ID}{-set}-scenarios.md` owns the results files
named `{TICKET-ID}{-set}-{YYYY-MM-DD}*.md` (`{-set}` is empty for the plain
`{TICKET-ID}-scenarios.md`). Match the date right after the set name: a plain
`{TICKET-ID}-*` glob also picks up `{TICKET-ID}-exports-*`, another set's files.
```bash
ls .qa/features/{area}/results/ | grep -E '^{TICKET-ID}{-set}-[0-9]{4}-[0-9]{2}-[0-9]{2}'
```
When a results file has a `**Scenario file**` header line, it must name this
scenario file.

If no stub exists, create one using the same format as `write-scenarios` Step 7,
then proceed. Get today's date from the system clock (`date +%F`), never from
memory.

If this set's newest results file already has a Verdict other than TBD (a
re-run, e.g. after `fix-scenarios`), create a new dated file
`{TICKET-ID}{-set}-{YYYY-MM-DD}.md` — do not overwrite previous results. When a
file for today already exists, name the new one
`{TICKET-ID}{-set}-{YYYY-MM-DD}-run{N}.md` (N = 2, 3, …).

### Step 0: Verify the Driver is Available

**Run this before Step 4a/4b data work and before any UI work. Do not skip.**
Probing first means no fixtures are created for a run that cannot execute.

Follow the availability probe described in `drivers/{DRIVER}.md` Step 0.

If the driver is not available, stop immediately and output the error block
defined in that file. Do not proceed until the user resolves the issue.

Also confirm evidence cannot be committed by accident:
`git check-ignore -q .qa/evidence/probe.png`. If it is not ignored, stop and
offer to add `.qa/evidence/` to `.gitignore` (screenshots and logs can hold
personal data).

### Step 4: Resolve Base URL / App and Credentials

Follow **Credential Resolution** in `.qa/shared-steps.md`: `.qa/.env` first,
`.qa/config.md` `base-url` (or `app-id`) / an interactive ask as the default
fallback. Roles come from the Role Env Prefix table in `.qa/shared-steps.md`
(for example `Admin` with no prefix, `Member` with `MEMBER_`). Resolve lazily —
the default role (the first row of that table) up front, any other role only
if a scenario in this file actually needs that role's login step.

- If `.qa/.env` doesn't exist at all: fall back fully — use `BASE_URL` from
  `.qa/config.md` if resolved, otherwise ask the user for the URL, and ask the
  user once for credentials.
- If `.qa/.env` exists but a specific role's `USER`/`PASS` pair is blank: do
  **not** ask interactively and do **not** substitute a different role's
  credentials. Mark every scenario that needs that role **BLOCKED** with:
  `"QA_{TARGET}_{PREFIX}PASS is blank in .qa/.env — fill it in and re-run."`
  (`{PREFIX}` is the role's Env prefix from the Credential Resolution table —
  empty for the default role.)
- Never print a resolved password into chat, the results file, or any
  scenario file.

Apps with no login (many device builds) skip the credential part.

### Step 4a: Data-Scope Validation (scoped backends only)

If the backend scopes data, follow its Step 0 (data-scope validation). It
confirms `DATA_SCOPE` (Step 1) and `BASE_URL` (Step 4) refer to the same
partition before any data verification or UI work happens. STOP immediately
if it reports a mismatch; do not proceed to Step 4b until it reports OK. Other
backends have no Step 0; skip to the auto-offer below.

**External API auto-offer**: if `.qa/config.md` sets an `api-key-env` field
and that named environment variable is set and non-empty, ask the user once
this run:
> "Found an External API key (env var `{NAME}`) for `{BASE_URL}`. Use it to
> bootstrap QA data via the External API instead of `{DATA_BACKEND}` for
> this run?"

- **Yes** → use `external-api` for Step 4b (do not edit `.qa/config.md`);
  read the key value from that environment variable.
- **No**, or `api-key-env` unset, or the variable is empty/unset → proceed
  with `DATA_BACKEND` exactly as read from `.qa/config.md`. No prompt
  appears in this case.

Never hard-code or persist the key value to any file — only the field name
and which backend was chosen are recorded in the results file.

### Step 4b: Pre-flight Data Verification

**Run after Steps 0, 4 and 4a, and before any UI work.**

The goal is to ensure every scenario has live data before the UI opens.
Scenarios should never be blocked by missing data that could have been
created — either the data exists, or this step recreates it.

Follow the pre-flight procedure in `data-backends/{DATA_BACKEND}.md`:
- Read the `## Data Setup — {TICKET-ID}` section from the matched file (the
  path returned by Step 2)
- Verify feature flags (if the Data Setup lists any)
- Run each state's Check command
- Run Create if missing for any MISSING states
- Build the live Registry
- Report pre-flight results

Use `{DATA_SCOPE}` only if Step 1 resolved one — never hard-code a scope value.

**4b-6 — Report the pre-flight result before opening the UI:**

```
Pre-flight data check:
  ✓ 7 scenarios — data verified (existing records)
  ✓ 6 scenarios — data recreated (project 512, tasks 447-449)
  ✗ 2 scenarios — BLOCKED (data creation failed: see Notes)
  – 2 scenarios — SKIP (Needs manual setup: email delivery check)
```

Only proceed to UI execution for scenarios that are neither BLOCKED nor SKIP.

### Step 5: Execute Each Scenario

For each scenario block tagged with the ticket ID, execute step by step using
**only the tools defined in `drivers/{DRIVER}.md`**.

Refer to `drivers/{DRIVER}.md` for:
- The full tool mapping table
- The core execution loop
- Platform-specific interaction notes (component-library quirks, native
  control handling, system dialogs)
- How to handle login shared steps
- Where evidence is written and any privacy limits on capturing it

**Core execution loop (every step):**
1. Read the current UI state using the driver's snapshot/page-source/object-tree tool
2. Find the target element by matching the selector from the scenario's
   "Verified Selectors" section against the current state
3. Execute the action using the element reference
4. Capture the resulting UI state as evidence
5. Check that the expected text, role, or element is present, and record the
   observed value against its Pass Criterion per Step 5a
6. **Screenshot the final assertion**, for PASS and FAIL alike, saved as
   `.qa/evidence/{results-basename}-s{N}-{what}.png` and listed under the
   scenario's `### Evidence`. Every driver writes screenshots there (the
   directory is gitignored) — never to `$TMPDIR` or another location, because
   the report builder only embeds files listed under `### Evidence`. Mask the
   signed-in user's email address first and never capture a password. If the
   screen can show real people (a live camera feed, microphone captions), follow
   the driver's privacy rule instead. Details:
   `references/checker-and-report.md`.
7. If a step fails: record the failure, capture a screenshot for visual
   evidence, then continue to the next scenario — do not abort the whole run.
   Criteria the failure left unreached are NOT VERIFIED, not PASS

Use live Registry IDs built in Step 4b — not the IDs written in the scenario
file if they differ (e.g. after a DB reset).

### Step 5a: Assess Each Pass Criterion

**Read `references/assess-criteria.md` before executing Step 5; its rules are
binding.** In short: assess the criteria exactly as written, record one
Assertions row per criterion with the value actually observed (from raw
evidence saved during the run), compare exactly, and mark any criterion not
exercised as written NOT VERIFIED, never PASS.

**Status is derived, not chosen:**

| Assertions in the scenario | Status |
|---|---|
| Any FAIL row | **FAIL** |
| No FAIL row, and any NOT VERIFIED row | **BLOCKED** |
| Every row PASS and no step failed | **PASS** |

`SKIP` is reserved for scenarios flagged `**Data**: Needs manual setup` whose
setup was not done. It is never used for data that could have been created,
and it is not BLOCKED: BLOCKED means the run tried and could not observe.

### Step 6: Record Results

After each scenario, write its result block to the results file in the format
of `references/result-block.md` (Status, Type, Executed, Assertions, Steps,
Evidence, Notes).

The `**Status**` line holds the bare status and nothing else; qualifiers and
reasons go in Notes and the Summary row. Mark the scenario **PASS** only when
Step 5a derives PASS. Every FAIL sets **Type** to exactly one of
`application-defect`, `plan-deviation` or `outdated-scenario`. The definitions,
and when to mark BLOCKED or SKIP, are in `references/assess-criteria.md`
(Recording the status).

### Step 7: Update Summary Table

After all scenarios are complete, update the Summary table at the top of the
results file:

```markdown
## Summary

| Scenario | Status |
|---|---|
| {Scenario 1 title} | PASS |
| {Scenario 2 title} | FAIL — application-defect: delete submits without confirmation |
| {Scenario 3 title} | BLOCKED — project 512 missing and could not be recreated |
| {Scenario 4 title} | SKIP — Needs manual setup (email delivery check) |
```

One row per scenario block, in the same order, with the same status as the
block. A PASS row is the bare word `PASS`. Every FAIL row must carry its type
and a one-line reason, the same way BLOCKED and SKIP already do — a bare
`FAIL` with no reason forces a reviewer to open every scenario block to find
out what broke.

If any scenario FAILed, prepend a **Defects** list above the Summary table so
those are visible without opening each block:

```markdown
## Defects
- {Scenario 2 title} — application-defect: delete submits without confirmation
```

Also fill in the `**Runner**` field with the harness actually running this
skill, e.g. `Claude Code (run-scenarios 2026-12-23)` or
`Codex (run-scenarios 2026-12-23)`, and re-stamp `**Commit**` with the commit
actually under test right now (`git rev-parse --short HEAD`) — this may differ
from the commit write-scenarios recorded when it created the stub, and the
header must reflect what was really run, not what was true when the file was
created.

Add the verdict and a data bootstrap line to the results file header:

```markdown
**Verdict**: PASS | FAIL | INCOMPLETE
**Data bootstrap**: 7 verified · 6 recreated (project 512, tasks 447-449) · 2 blocked · 2 skipped
**Driver**: {DRIVER}
```

When `REPAIR_ROUND` is above 0, also add
`**Repair round**: {REPAIR_ROUND} — re-run after fix-scenarios; previous run: {previous results file}`.

The verdict is derived from the scenario statuses, never chosen: any FAIL is
**FAIL**; no FAIL but any BLOCKED, SKIP or unexecuted scenario is
**INCOMPLETE**; every scenario PASS is **PASS**.

### Step 7b: Run the Results Checker

```bash
node <skill-dir>/scripts/check_qa_results.cjs .qa/features/{area}/results/{results-basename}.md \
  --require-evidence --report .qa/evidence/{results-basename}-checker.txt
```

`<skill-dir>` is the directory holding this SKILL.md; the scripts ship in its
`scripts/` folder (Node 18+, no dependencies). `{results-basename}` is this
run's results file name without `.md` (Step 3), so a re-run's report never
overwrites an earlier run's. The checker never changes the results file and
reports `[PASS]`, `[FAIL]`, `[INCOMPLETE]`, `[NOT RUN]` or `[INVALID]`.
`references/checker-and-report.md` lists what it verifies.

**Then repair automatically when the run proved too little.** Call
`fix-scenarios` when any of these is true — decide per scenario, because one
genuine FAIL makes the verdict FAIL even when other scenarios are BLOCKED:

- the checker reports `[INVALID]` or `[NOT RUN]`, or a scenario is BLOCKED or TBD
- a scenario is FAIL with Type `outdated-scenario`
- a scenario is SKIP and its flow is not yet listed in `## Deferred / Manual QA`

```
fix-scenarios {TICKET-ID} {results file} --repair-round {REPAIR_ROUND + 1}
```

Only when `REPAIR_ROUND` is below 2. `fix-scenarios` repairs the existing
scenarios in place (it never adds scenario blocks) and re-runs this skill,
which writes a new results file. A status may only become PASS through new
evidence from that re-run, never by editing a Result or a criterion.

No repair when every scenario is PASS, a FAIL with Type `application-defect`
or `plan-deviation`, or a SKIP already in `## Deferred / Manual QA`: those
results are final. At `REPAIR_ROUND` 2, stop and report what is still not
verified, quoting the last checker output in Step 8.

### Step 7c: Build the HTML Report

```bash
node <skill-dir>/scripts/build_qa_report.cjs .qa/features/{area}/results/{results-basename}.md \
  --title "{TICKET-ID} — {feature in a few words}"
```

Writes a self-contained `.qa/evidence/{results-basename}-report.html` with every
screenshot embedded; never hand-write it. When the script's last output line
lists `scenarios without a screenshot` or `missing evidence files`, say so in
Step 8 and do not add screenshots afterwards to fill the gap. Details:
`references/checker-and-report.md`. The report embeds screenshots, so it is
local only: never commit it or upload it anywhere.

### Step 8: Report

Tell the user:
- The **Verdict** (PASS / FAIL / INCOMPLETE) and the Step 7b checker output
- If `fix-scenarios` ran: its repair table, how many repair rounds, and what
  still needs a person
- Total scenarios run
- Pass / Fail / Blocked / Skip counts
- **Driver** used
- Data bootstrap summary: how many verified, how many recreated, created IDs
- Path to the results file
- Path to the HTML report (Step 7c), plus any scenario
  it lists without a screenshot
- If any failures: which scenarios failed, each one's **Type**
  (application-defect / plan-deviation / outdated-scenario), and the first
  error for each
- If any BLOCKED: what the user must do to unblock each one
- If the scenario file has a `## Deferred / Manual QA` section (written by
  `write-scenarios` Step 8 for flows its driver can't exercise): list its
  flows in the report so they aren't forgotten at sign-off — this run does not
  execute them

Only when the checker reports `[PASS]`: "All {N} scenarios passed. Driver: {DRIVER}. Results at
`.qa/features/{area}/results/{TICKET-ID}-{date}.md` — ready to commit with
your PR."

If failures exist: "{N}/{total} scenarios passed. Review failures in the
results file before opening a PR."

If blocked exist: "{N} scenarios blocked — {reason}. Fix the listed issues
and re-run."

## Output

- Results file `.qa/features/{area}/results/{TICKET-ID}-{YYYY-MM-DD}.md`: one
  Assertions table per scenario (Expected verbatim, Actual quoted from the
  evidence files under `### Evidence`), statuses and `**Verdict**` derived per
  Step 5a, `**Commit**` and `**Runner**` filled, Defects list when any FAIL
- `check_qa_results.cjs` agreeing (no `[INVALID]`); BLOCKED/unrun/outdated
  scenarios handed to `fix-scenarios` (at most two rounds)
- Evidence in `.qa/evidence/` (gitignored) and the HTML report
  `.qa/evidence/{results-basename}-report.html`
- The Step 8 report, including created record IDs for cleanup

## Examples

A worked run, step by step, is in `references/example-run.md`.
