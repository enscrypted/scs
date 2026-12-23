---
name: write-scenarios
description: >-
  Writes UI test scenarios for a feature before opening a PR. Driver-agnostic:
  reads .qa/config.md to select the automation driver (playwright, appium-ios,
  unity-android) and data backend (none, external-api, rails-runner). Reads
  the plan and the branch diff to understand what was built, then verifies
  selectors against the live UI. Produces scenarios with exact Pass Criteria
  and explicit driver tool annotations per step, ready for run-scenarios to
  execute without ambiguity. Invoke as: write-scenarios {TICKET-ID} [base-url]
---

# write-scenarios

`{TICKET-ID}` is whatever identifies the work: a plan slug (`user-auth`), a
GitHub issue (`#123`, written `GH-123` in file names), or a tracker key
(`PROJ-123`).

## Driver Selection

This skill is driver-agnostic. Before doing any browser or device work, read
`.qa/config.md` from the consuming repo to determine which driver and data
backend to use.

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
drivers/{driver}.md              — UI automation instructions for this driver
data-backends/{data-backend}.md  — data setup instructions for this backend
```

These files provide the platform-specific steps for Steps 0, 1b, 3, 4a-0 and
4a–4f, and the tool vocabulary used in scenario annotations.

**The generic steps in this SKILL.md drive the overall workflow. The driver and
data-backend files provide the platform details. Follow both.**

## Driver Tool Rule

Use ONLY the tools defined in `drivers/{driver}.md` — no fallback to other
automation tools, browser extensions, or platform-specific tools not listed
there. If the required driver is not available, stop immediately and report the
error as described in `drivers/{driver}.md` Step 0.

## Context Required
HIGH-CONTEXT: the plan (`.plans/` or issue), the branch diff and
changed source files, locale/string files, .qa/shared-steps.md, existing
.qa/features/{area}/{TICKET-ID}-scenarios.md, the area index
.qa/features/{area}/scenarios.md, .qa/.env (if present — see Credential
Resolution in shared-steps.md), and the live UI via driver tools

## Source Approach

Pass criteria and expected results come from exactly one place: the plan or
ticket read in Step 2 (or the developer description from the fallback, or the
`## Preliminary Tests` seeds extracted in Step 2b). Nothing else may set what
a scenario expects to see.

| Source | What it provides | Sets expected results? |
|---|---|---|
| **Plan / ticket / developer description** | Acceptance criteria, success criteria, Preliminary Tests seeds | **Yes — the only source** |
| **Code change** (branch diff + source files) | Selector candidates: routes, button labels, field IDs, locale strings, component props, GameObject names | No — candidates only |
| **Driver** (live UI) | Confirms a candidate selector actually exists and is reachable | No — confirmation only, never a source for what a scenario should assert |

When Preliminary Tests are present they act as **seeds**: the skill maps each
item to a scenario (KEPT), adapts it when the implementation differs but the
intent still holds (MODIFIED), flags it when the plan and the build genuinely
disagree (**DEFECT-FLAG** — see `references/scenario-authoring.md` 6A-1), or
discards it only when it duplicates another scenario or is explicitly out of
scope (REMOVED, with reason). The final ticket file documents every decision.

## Triggers

### Manual
- `write-scenarios {TICKET-ID}` (e.g. `write-scenarios PROJ-123`)
- `write-scenarios {TICKET-ID} {base-url}` (e.g. `write-scenarios PROJ-123 http://localhost:3000`)
- `/write-scenarios {TICKET-ID}`
- "write scenarios for {TICKET-ID}"
- "generate test scenarios for this feature"

### Not for repairs
To fix scenarios that a run left BLOCKED, unrun, INVALID or outdated, use
`fix-scenarios {TICKET-ID}`. Re-running this skill for the same ticket appends
new scenario blocks; `fix-scenarios` repairs the existing ones in place.

## Instructions

### Step 1: Parse Arguments and Read Config

Extract:
- **Ticket ID** — e.g. `PROJ-123`, `GH-123`, or a plan slug when no tracker
  key exists
- **Base URL / app** — the argument takes priority if given; otherwise follow
  **Credential Resolution** in `.qa/shared-steps.md` (`.qa/.env`
  `QA_{TARGET}_BASE_URL` first, `.qa/config.md` `base-url` as the default
  fallback). Device drivers use `app-id` instead.

Read `.qa/config.md` as described in the Driver Selection section above.
Store `DRIVER` and `DATA_BACKEND` for all later steps.

**Base branch.** Resolve `BASE_BRANCH` once for Steps 2–3: the branch the user
names → the `Main branch` row in the repo's AGENTS.md → the remote default
(`git symbolic-ref --short refs/remotes/origin/HEAD`, stripping `origin/`).
Never assume `main` or `develop`.

**Data scope (only when the backend uses one).** If
`data-backends/{DATA_BACKEND}.md` says it scopes data, resolve `DATA_SCOPE`
per **Credential Resolution** in `.qa/shared-steps.md`: if `.qa/.env` exists,
`DATA_SCOPE` = `QA_{TARGET}_SCOPE` — **blank there is a hard stop, not a
fallback** to `.qa/config.md`'s `data-scope` field (creating data in the wrong
partition is a silent-corruption risk, not a minor gap). Report the exact
`.qa/.env` var to fill and stop before any data or UI work. Use `.qa/config.md`'s
`data-scope` as-is only when `.qa/.env` doesn't exist at all. For any other
backend, skip this paragraph.

Also resolve **login credentials** for Step 4 now, following the same
Credential Resolution section — the default role (first row of the Role Env
Prefix table, e.g. `Admin`) unless the feature needs another role. Do not ask
interactively if `.qa/.env` exists: if the resolved `USER`/`PASS` pair for the
role this feature needs is blank, stop and tell the user which `.qa/.env` var
to fill before continuing (write-scenarios needs a working login to verify
selectors in the live UI — it cannot proceed without one). Only ask
interactively when `.qa/.env` does not exist at all. Apps with no login skip
this.

### Step 0: Verify the Driver is Available

**Run this right after Step 1, before any data bootstrap or UI work. Do not
skip.** Probing first means no fixtures are created for a run that cannot then
verify a single selector.

Follow the availability probe described in `drivers/{DRIVER}.md` Step 0.

If the driver is not available, stop immediately and output the error block
defined in that file. Do not proceed until the user resolves the issue.

### Step 1b: Data-Scope Validation and Backend Choice

If the backend scopes data, follow its Step 0 (data-scope validation). It
confirms `DATA_SCOPE` and `BASE_URL` refer to the same partition before any
data bootstrap or UI work happens. STOP immediately if it reports a mismatch;
do not proceed to Step 2 until it reports OK. Other backends have no Step 0.

**External API auto-offer**: if `.qa/config.md` sets an `api-key-env` field
and that named environment variable is set and non-empty, do not silently
switch backends and do not require editing `data-backend` by hand — ask the
user:
> "Found an External API key (env var `{NAME}`) for `{BASE_URL}`. Use it to
> bootstrap QA data via the External API instead of `{DATA_BACKEND}` for
> this run?"

- **Yes** → use `external-api` for this run only (do not edit
  `.qa/config.md`); read the key value from that environment variable.
- **No**, or `api-key-env` unset, or the variable is empty/unset → proceed
  with `DATA_BACKEND` exactly as read from `.qa/config.md`. No prompt at all
  appears in this case.

Ask this once per skill invocation (not before every internal step). Never
hard-code or persist the key value to any file — only the field name and
which backend was chosen are recorded in output.

### Step 2: Locate the Plan

Look for the plan in this order and stop at the first hit:

1. **This repo's `.plans/`:**
   ```bash
   [ -d .plans ] && grep -rl --include='*.md' -F "{TICKET-ID}" .plans 2>/dev/null
   ```
   A plan slug passed as the ticket ID matches `.plans/{slug}/` directly.
2. **Issue tracker / developer description** — follow
   `references/plan-source-fallback.md` (GitHub issue via `gh issue view`, an
   optional tracker provider, then the developer's own description).

**If a plan file IS found**, read it and extract:
- **Feature area** — infer from the plan's title, scope, or changed file paths
- **What was built** — the outcome / "What We're Building" section
- **Success criteria** — the `- [ ]` checklist items under "Success Criteria"
  (or acceptance criteria)
- **URLs / screens / scenes affected** — paths, screen or scene names
  mentioned in the plan
- **Edge cases** — anything in "Out of Scope" or kill criteria

Then continue to Step 2b.

### Step 2b: Check for Preliminary Tests

After reading the plan, look for a `## Preliminary Tests` section:

```bash
grep -n "## Preliminary Tests" {plan_file_path}
```

**If the section EXISTS:**

Extract every `- [ ]` item under `## Preliminary Tests` as a numbered list.
These are the **preliminary test seeds**. Store them separately from the success
criteria.

Example extraction:
```
Seed 1: Task list row shows a relative due date ("Today") for a task due today
Seed 2: Task list row shows "Yesterday" for a task due yesterday
Seed 3: Due date matches what the task detail page shows for the same task
Seed 4: Legacy task with a null due_at shows "No due date" (not blank/error)
Seed 5: Clicking a task row still opens the task (no regression)
Seed 6: Delete icon still works on each row (no regression)
```

Set flag: **`PRELIMINARY_TESTS_PRESENT = true`**

These seeds will drive Step 6. Each seed must be classified as KEPT, MODIFIED,
DEFECT-FLAG, or REMOVED after the code and UI analysis in Steps 3 and 4.

**If the section is ABSENT:**

Set flag: **`PRELIMINARY_TESTS_PRESENT = false`**

Proceed with the standard approach in Step 6 — success criteria + code + UI
drive the scenarios.

### Step 3: Read the Code Change

List everything this branch changed — committed work since it left the base
branch, plus uncommitted and untracked files. (`git diff HEAD` alone shows only
uncommitted changes, so it returns nothing for a feature already committed on
its branch.)

```bash
git fetch origin "$BASE_BRANCH" --quiet 2>/dev/null || true
MERGE_BASE="$(git merge-base HEAD "origin/$BASE_BRANCH" 2>/dev/null || git merge-base HEAD "$BASE_BRANCH")"
{
  git diff --name-only "$MERGE_BASE"...HEAD   # committed on this branch
  git diff --name-only HEAD                   # staged + unstaged
  git ls-files --others --exclude-standard    # untracked
} | sort -u
```

If `MERGE_BASE` is empty (no base branch locally or remotely), say so and fall
back to the working-tree lists only.

For each changed file, follow the **source-reading instructions in
`drivers/{DRIVER}.md` Step 3** — the driver file specifies how to extract
selector candidates from the relevant source formats (ERB/JSX for web,
SwiftUI/UIKit for iOS, C# and scene/prefab YAML for Unity, etc.).

Build a **selector candidate list** from this step — labels, IDs, roles,
accessibility identifiers, GameObject names, and container IDs that should
appear in the UI.

**If PRELIMINARY_TESTS_PRESENT:** For each seed, note which parts of the code
change are relevant to it (or if no code change maps to that seed — a signal it
may need removal).

### Step 3b: Map E2E Impact

The selector candidates from Step 3 describe one screen. Before writing
scenarios, map how far the change actually reaches — a scenario that only hits
the diffed screen misses regressions in what leads to it and what depends on
it.

**Upstream** — trace the real navigation chain a user takes to reach the
changed screen (e.g. Dashboard → Projects → Project → Task edit), not just the
direct URL or scene load. Step 6 must include at least one scenario that
exercises this full chain rather than only a direct navigate to the target
path — a URL-only scenario cannot catch a broken nav link or a guard redirect.

**Downstream — required.** From the code diff and plan, list every
consequence of the change that must be verified in this pass:
- The save/persist cycle — feeds the Persistence Check in Step 6
- Any other screen that reads the same data (list view, summary, dependent
  widget) and must reflect the change — list-view parity
- Any offline/mobile sync or merge path the change touches
- Edge cases exposed by the diff (null branches, feature-flag gates)

**Downstream — deferred.** List consequences the driver cannot exercise in
this run — PDF/report generation, an async background job, an outbound email
or webhook, a realtime banner, a headset-only view — anything gated behind
infrastructure this driver doesn't reach. **Deferred flows are never silently
dropped:** they carry into the ticket file's `## Deferred / Manual QA` section
(Step 8) so a person knows exactly what to check by hand.

Record the map as three short lists — Upstream / Downstream Required /
Downstream Deferred. Mode A's gap analysis (6A-2) and Mode B's scenario design
both draw from it.

### Step 4: Verify Selectors in the Live UI with the Driver

This step uses the driver to navigate the running app and confirm that every
selector from Step 3 actually exists in the rendered UI.

**4a-0 — Data Bootstrap (runs before any UI navigation):**

You cannot verify a selector you cannot see. If required data does not exist,
the UI state does not exist either — any scenario written for that state is a
guess that `run-scenarios` cannot verify. Create all required data before
opening the UI.

Follow the full data bootstrap procedure in `data-backends/{DATA_BACKEND}.md`:
- Identify required data states
- Check feature flags (if applicable)
- Query for existing records matching each state
- Create missing records
- Compose the Data Setup section for the ticket file

Use `{DATA_SCOPE}` only if Step 1 resolved one — never hard-code a scope value
in scenarios or data setup commands.

**After data bootstrap is complete, follow Steps 4a–4f from
`drivers/{DRIVER}.md`** to:
- Log in (if the app has a login)
- Navigate to each affected URL, screen or scene
- Cross-check selector candidates against the live UI snapshot / object tree
- Discover platform-specific component structures (component-library widgets,
  native pickers, Unity UI hierarchies)
- Take reference screenshots (subject to the driver's privacy rule)
- Build the verified selector map

### Step 5: Read Shared Context

```bash
cat .qa/shared-steps.md
cat .qa/features/{area}/{TICKET-ID}-scenarios.md 2>/dev/null  # this ticket's own scenarios, if any
cat .qa/features/{area}/scenarios.md 2>/dev/null              # the area index — sibling tickets
```

Note:
- Which shared login/navigation steps to reference — don't duplicate them
- Which scenarios already exist for this ticket (its own
  `{TICKET-ID}-scenarios.md`) — if they exist, ask whether to add supplemental
  scenarios or replace
- Which sibling tickets the area index lists — avoid duplicating their coverage

### Step 6: Write Scenarios

**Choose the mode based on the flag set in Step 2b.**

Read `references/scenario-authoring.md` in full before writing any scenario
blocks. It contains:
- **Persistence Check** — required for every scenario ending in a save/update/create
- **MODE A** (Preliminary Tests present) — 6A-1 classify seeds (KEPT/MODIFIED/DEFECT-FLAG/REMOVED), 6A-2 identify gaps, 6A-3 reconciliation table, 6A-4 write scenarios
- **MODE B** (No Preliminary Tests) — happy path, validation, edge cases, regression guard, persistence check, E2E impact coverage; no reconciliation table
- **Scenario format** — full markdown template with `Source`, `Data`, `Verified Selectors` fields and annotation rules

### Step 7: Create Results Stub

Get today's date from the system clock (`date +%F`). Create the file at
`.qa/features/{area}/results/{TICKET-ID}-{YYYY-MM-DD}.md`:

```markdown
# Test Results: {TICKET-ID}
**Date**: {YYYY-MM-DD}
**Branch**: {current branch — git rev-parse --abbrev-ref HEAD}
**Commit**: {git rev-parse --short HEAD — re-stamped by run-scenarios}
**Runner**: — (fill when run-scenarios executes)
**Base URL / App**: {base_url or app-id from Step 1}
**Driver**: {DRIVER}
**Selectors verified**: {YYYY-MM-DD} via driver snapshot
**Scenario file**: [{scenario file name}](../{scenario file name})
**Verdict**: TBD (derived by run-scenarios — PASS | FAIL | INCOMPLETE)

## Summary

| Scenario | Status |
|---|---|
| {Scenario title} | TBD |
...

---

{one section per scenario, populated by run-scenarios}
```

### Step 8: Write the Ticket Scenario File and Update the Area Index

Each ticket owns one file: `.qa/features/{area}/{TICKET-ID}-scenarios.md`
(e.g. `.qa/features/tasks/PROJ-123-scenarios.md`). Never append a ticket's
scenarios into a shared file — one file per ticket keeps the file small and
avoids merge conflicts between concurrent tickets.

Follow `references/ticket-file-format.md` for the exact markdown templates for
both 8-1 (`{TICKET-ID}-scenarios.md` with Data Setup, optional reconciliation
table, optional Deferred/Manual QA) and 8-2 (area index row and full index
template when the file is new).

### Step 9: Report

Tell the user:
- How many scenarios written
- **Driver**: which driver was used
- **Data bootstrap summary** — how many scenarios are Ready (existing data),
  Created (new records), or Needs manual setup; list created record IDs
- How many selectors verified live vs. how many had to be flagged as
  unconfirmed
- Which file scenarios were written to (`{TICKET-ID}-scenarios.md`) and that the
  area index `scenarios.md` row was upserted
- Path to the results stub
- Any discrepancies found between code-reading and live UI
- **If preliminary tests were present:** reconciliation summary — how many
  seeds kept, removed, added, and the key reasons
- **If Step 3b found Downstream — Deferred flows:** list them and confirm they
  were written to the ticket file's `## Deferred / Manual QA` section
- Next step: `run-scenarios {TICKET-ID}`

**Example data bootstrap summary line:**
```
Driver: playwright · Data bootstrap: 7 Ready (existing) · 6 Created 2026-12-23
(project 512, tasks 441-443) · 4 Needs manual setup (assignment email — Scenarios 14-17)
```

## Output

- `.qa/features/{area}/{TICKET-ID}-scenarios.md`: driver probed first, data
  bootstrapped with concrete IDs (each scenario's `**Data**:` line), verified
  selectors per scenario, a persistence check after every save, a
  reconciliation table when preliminary tests existed, and a
  `## Deferred / Manual QA` section for flows the driver cannot exercise
  (never silently dropped)
- The ticket's row upserted in the area index `.qa/features/{area}/scenarios.md`
- Results stub `.qa/features/{area}/results/{TICKET-ID}-{YYYY-MM-DD}.md`

## Examples

See `references/examples.md` for a full worked invocation tracing all steps
from argument parsing through final report.
