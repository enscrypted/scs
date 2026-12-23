# Scenario Authoring — Persistence Check, Mode A, Mode B, Format

Reference for `write-scenarios` Step 6. Read this file in full before writing
any scenario blocks.

---

## Persistence Check (applies to both modes)

If a scenario's flow ends in a create/update/save action, don't stop at the
immediate on-screen reaction (a preview, a success toast, a redirect). Add one
follow-up assertion that the change actually took effect: reload the page and
re-check, or navigate to another screen that depends on this data (a list
view, summary, or detail page) and confirm it reflects the change. This
catches a distinct class of bug that an immediate-screen assertion cannot —
the screen reacts correctly but the write didn't really persist, or a
different screen still shows stale data.

Skip this for scenarios that don't end in a persisted write (pure
navigation/validation checks, or a preview step that intentionally stops
short of saving) — note why in the scenario's Notes/Source line.

---

## MODE A — Preliminary Tests Present (`PRELIMINARY_TESTS_PRESENT = true`)

### 6A-1: Classify each seed

Go through every seed from Step 2b. Using the code analysis (Step 3) and live
UI findings (Step 4), assign one of four decisions to each:

| Decision | When to use |
|---|---|
| **KEPT** | The seed maps cleanly to implemented code + a confirmed selector. Turn it into a full scenario. |
| **MODIFIED** | The seed's intent is valid but the implementation differs from what the seed assumed (e.g. different element name, different URL, broader/narrower scope). Adapt it and document what changed. |
| **DEFECT-FLAG** | The plan and the build genuinely disagree — the feature behaves differently than the plan or preliminary test describes, and it is not simply a duplicate or out of scope. Keep the scenario. Write its Pass Criteria from the *plan's* expected behaviour, not from what the screen showed, so `run-scenarios` fails it visibly instead of the mismatch silently disappearing. Document what the plan said vs. what the build actually does. |
| **REMOVED** | The seed does not apply at all: it duplicates another scenario exactly, or it is explicitly out of scope per the plan. This is the only path that discards a seed — never use REMOVED just because "the feature works differently"; that case is DEFECT-FLAG. |

### 6A-2: Identify gaps — scenarios to ADD

After classifying all seeds, review the code diff and live UI for scenarios the
preliminary list missed. Add new scenarios for:
- Behaviour confirmed in the code that no seed covers
- Edge cases revealed by reading the implementation (null-safety branch,
  fallback, conditional render)
- Regression guards for adjacent behaviour touched by the diff
- Anything in the plan's success criteria not covered by any seed
- A create/update/save flow whose seed stops at the immediate screen reaction
  without a persistence check (see Persistence Check above)
- A Downstream — Required consequence from Step 3b's E2E impact map that no
  seed covers (list-view parity, sync/merge, the upstream nav chain)

For each ADDED scenario document the reason it was not in the preliminary list.

### 6A-3: Produce the reconciliation table

Before writing the scenario blocks, produce a reconciliation summary:

```markdown
## Preliminary Test Reconciliation
_Source: `## Preliminary Tests` section of the plan — {N} seeds evaluated against
code diff and live UI on {YYYY-MM-DD}_

| # | Preliminary Test | Decision | Maps To | Reason |
|---|---|---|---|---|
| 1 | Task row shows "Today" for a task due today | KEPT | Scenario 1 | Confirmed in TaskRow.tsx diff and live snapshot |
| 2 | Due date matches the calendar view for the same task | REMOVED | — | Calendar view is a separate route not touched by this change; cross-view parity out of scope per plan |
| 3 | null due_at shows "No due date" | KEPT | Scenario 4 | Fallback branch confirmed in dueDate.ts:72-74 |
| 4 | Delete icon shows a confirmation dialog before removing | DEFECT-FLAG | Scenario 5 | Plan requires a confirm step; build deletes immediately on click — kept with the plan's expected behaviour as Pass Criteria |
| — | — | ADDED: Scenario 6 | Regression: task list scroll | Code diff touches task row layout; scroll regression not in preliminary list |
```

### 6A-4: Write each scenario

Write one scenario block per KEPT, MODIFIED, or DEFECT-FLAG seed, plus one per
ADDED scenario, following the standard format below. Include a **`Source`**
metadata line so it is clear where each scenario originated.

---

## MODE B — No Preliminary Tests (`PRELIMINARY_TESTS_PRESENT = false`)

Use the plan's success criteria, the code analysis from Step 3, the E2E impact
map from Step 3b, and the verified selectors from Step 4 to design scenarios
covering:

1. **Happy path** — primary success flow from the success criteria
2. **Validation / state** — form validation, empty states, error states
3. **Edge cases** — boundary conditions from the plan
4. **Regression guard** — one scenario verifying adjacent behaviour was not broken
5. **Persistence check** — for any scenario ending in a save/create/update,
   confirm the change persisted (see Persistence Check above)
6. **E2E impact coverage** — from Step 3b: one scenario exercising the full
   upstream navigation chain, plus one per Downstream — Required consequence
   (list-view parity, sync/merge, etc.)

No reconciliation table is written.

---

## Scenario format (both modes)

Each step must include the driver tool annotation (as specified in
`drivers/{DRIVER}.md`) so `run-scenarios` executes it directly without
interpretation:

```markdown
<!-- {TICKET-ID} | Scenario {N} -->
## Scenario {N}: {Descriptive Title}
**Plan**: {plan slug or TICKET-ID}
**Area**: {area}
**Added**: {YYYY-MM-DD}
**Feature**: {feature name from plan}
**Source**: {Preliminary Test #{N} (kept) | Preliminary Test #{N} (modified) | Preliminary Test #{N} (defect-flagged — plan vs. build mismatch) | Added — {one-line reason} | Plan success criteria}
**Data**: {Ready — {record description} | Created {YYYY-MM-DD} — {record description} | Needs manual setup — see Preconditions}

### Preconditions
- See: [Login as Admin](../../shared-steps.md#shared-login-as-admin) _(or the role this scenario needs)_
- {Concrete record IDs from Data Registry — no placeholders}

### Steps
1. `{driver_tool}` — `{action or selector}` _(description)_
2. `{driver_tool}` — `{action or selector}`
3. `{driver_tool}` — assert: "{expected state}"
...

### Pass Criteria
- {What is checked} — expected: {exact value: quoted text, count, URL, list} — observe via: {page / HTTP response / query}
- {What is checked} — expected: {exact value} — observe via: {independent source}

### Verified Selectors
- {Element description}: confirmed {role/id/accessibilityId} `"{exact value}"` in live UI
- Source: code reading + driver snapshot on {date}
```

**Rules:**
- In `expected:`, put every exact value in backticks (`` `Dashboard` ``,
  `` `/projects/30/tasks` ``) and write a part that varies as `<name>`
  (`` `Page 1 of <N>` ``, `` `Completed <today>` ``). The run-scenarios
  results checker (`check_qa_results.cjs`) requires each backticked value in the
  results row's Expected and, on a PASS, in its Actual. Give one expected value
  per criterion: split "201 on the first run, 200 on a re-run" into two
  criteria, or state which run the criterion is for.
- Every selector in "Verified Selectors" must appear in the Step 4 confirmed
  map — no unverified selectors
- If a selector could not be confirmed (element hidden until interaction), note
  it explicitly with how to discover it at run time
- Never use selectors that rely on generated class names — use role + name or
  accessibility identifiers instead
- Follow platform-specific selector and interaction rules in `drivers/{DRIVER}.md`
- Pass Criteria must be derived from the plan/ticket (or preliminary test
  intent) — never from what the live UI happened to show. Per the Source
  Approach above, the Driver only confirms a selector exists; it never sets
  what a scenario expects to see
- Every Pass Criterion states an **exact expected value** and **where to
  observe it**. `run-scenarios` copies each criterion into an Assertions row
  and compares the observed value against it (its Step 5a), so a vague
  criterion ("returns only the project's tasks", "shows the right count") cannot
  be failed and will drift into a PASS. Write it as, for example:
  `Open-task badge count — expected: `17` (9 open tasks in Project A + 8 in
  Project B, per the Data Setup query) — observe via: the badge text on the
  dashboard, compared with the Data Setup query output`
- Use a relative criterion ("fewer than the project total", "not empty") only
  when the requirement itself is relative. If the ticket implies a number or a
  list, compute it during data bootstrap and put it in the criterion
- The feature under test is never its own oracle: a page's or an assistant's
  description of itself ("you have 17 open tasks") is the thing being
  checked, so name an independent source to compare it against
- Device drivers: name the oracle concretely (an AltTester property read, a
  filtered logcat line, a backend query), and never one that requires reading
  an image of real people (see the driver's privacy rule)
