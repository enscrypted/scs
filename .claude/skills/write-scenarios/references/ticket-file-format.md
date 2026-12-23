# Ticket File Format — Step 8 Templates

Reference for `write-scenarios` Step 8. Read this file when writing the ticket
scenario file and updating the area index.

---

## 8-1 Template: `.qa/features/{area}/{TICKET-ID}-scenarios.md`

If the file does not exist, create it with a header, then the `## Data Setup`
section (first section — composed in Step 4a-0 via the data-backend
instructions; required, `run-scenarios` reads it at runtime to verify and
recreate data), then the scenario blocks.

```markdown
# Scenarios: {TICKET-ID} — {feature name from plan}

<!-- {TICKET-ID} -->

<!-- {TICKET-ID} | Data Setup | {YYYY-MM-DD} -->
## Data Setup — {TICKET-ID}
_Written: {YYYY-MM-DD} · Backend: {DATA_BACKEND} · Scope: {DATA_SCOPE or "—"} · Branch: {branch}_
...
<!-- end data setup -->

{scenario blocks follow — each tagged `<!-- {TICKET-ID} | Scenario N -->`}
```

**If PRELIMINARY_TESTS_PRESENT:** insert the reconciliation table (from
Step 6A-3) between the Data Setup section and the scenario blocks:

```markdown
<!-- {TICKET-ID} | Preliminary Test Reconciliation | {YYYY-MM-DD} -->
## Preliminary Test Reconciliation — {TICKET-ID}
_Evaluated {N} seeds from the plan's `## Preliminary Tests` on {YYYY-MM-DD}_
_Seeds kept: {X} | Removed: {Y} | Added: {Z}_

| # | Preliminary Test | Decision | Maps To | Reason |
|---|---|---|---|---|
| ... | ... | ... | ... | ... |

<!-- end reconciliation -->
```

**If Step 3b found any Downstream — Deferred flows:** append a
`## Deferred / Manual QA` section after the scenario blocks — required
whenever such flows exist, never silently omitted:

```markdown
<!-- {TICKET-ID} | Deferred Manual QA | {YYYY-MM-DD} -->
## Deferred / Manual QA — {TICKET-ID}
_Flows identified in Step 3b that the {DRIVER} driver cannot exercise_

| Flow | Why deferred | Manual check |
|---|---|---|
| {e.g. exported PDF includes the new field} | {e.g. no PDF-diffing tool available to this driver} | {e.g. open the export after Scenario N, confirm {field} appears} |

<!-- end deferred -->
```

If the file already exists (re-run for the same ticket), append the new
scenario blocks below the last existing scenario — do not overwrite existing
scenarios, and keep the single Data Setup section at the top.

---

## 8-2 Template: area index `.qa/features/{area}/scenarios.md`

The area index is a table of the area's ticket files. Add or update this
ticket's row:

```markdown
| File | Ticket | Notes |
|------|--------|-------|
| [{TICKET-ID}-scenarios.md](./{TICKET-ID}-scenarios.md) | {TICKET-ID} | {one-line summary} — {N} scenarios |
```

If `scenarios.md` does not exist (or is a legacy flat file in the old format),
write it as the area index using this exact template before adding the row:

```markdown
# Scenarios: {Area}

Index of UI test scenarios for the **{area}** feature area.
Each ticket has its own `{TICKET-ID}-scenarios.md` file (Data Setup + scenario blocks),
so files stay small and concurrent tickets never collide.

Run `write-scenarios {TICKET-ID}` to author a ticket's scenarios (creates/updates its file and this index).
Run `run-scenarios {TICKET-ID}` to execute scenarios for a specific ticket.

| File | Ticket | Notes |
|------|--------|-------|
```

`{Area}` is the title-cased area name (e.g. `Task Comments`); `{area}` is the
directory slug (e.g. `task-comments`).
