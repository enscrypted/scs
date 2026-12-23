# Data Backend: Rails Runner (run-scenarios) — optional example

This file provides Rails-runner instructions for the `run-scenarios` skill's
pre-flight data verification phase (SKILL.md Step 4b). It is an **example
backend** for Rails apps with local console access; adapt the CUSTOMIZE blocks
or copy the pattern for another framework's script runner.

<!-- CUSTOMIZE: how scripts run, and whether this app scopes data -->
**Runner command.** Every command below uses `{RUNNER}`. Set it to the command
that runs a Ruby script in your app's environment, e.g. `bin/rails runner` or
`bundle exec rails runner` (prefix your version manager if you use one).

**Data scope (optional).** Leave this block as "unscoped" if your app has one
shared dataset. If it partitions data (per account, workspace, organization
or tenant), set:
- `{SCOPE_ENV}` — how the runner selects the partition, e.g. an environment
  variable your app reads (`APP_SCOPE={DATA_SCOPE} {RUNNER} …`), or empty if
  the selection happens inside the script
- `{CURRENT_SCOPE_EXPRESSION}` — the Ruby expression that returns the current
  partition object inside a runner script (it must respond to the method used
  in Step 0 to compare with the URL, e.g. `.slug`)
- `{SCOPE_FROM_URL}` — Ruby that extracts the partition name from `BASE_URL`
  (a host label or a path segment, depending on how your app routes)

Status: unscoped
<!-- end CUSTOMIZE -->

When the CUSTOMIZE block says unscoped, skip Step 0 and drop `{SCOPE_ENV}` from
every command. When it is scoped, read `DATA_SCOPE` as resolved in Step 1 of
the main skill (`.qa/.env` `QA_{TARGET}_SCOPE` when `.qa/.env` exists,
`.qa/config.md` `data-scope` otherwise). Never hard-code a scope value. If Step
1 halted because `QA_{TARGET}_SCOPE` was blank, this file does not run at all.

---

## Step 0: Data-Scope Validation (scoped apps only)

**Run this before Step 4b or any UI navigation.** `DATA_SCOPE` (where data is
created) and `BASE_URL` (what the browser shows) must refer to the same
partition, or data gets verified/created where the UI cannot see it.

```bash
{SCOPE_ENV} {RUNNER} "
  configured = {CURRENT_SCOPE_EXPRESSION}
  expected = {SCOPE_FROM_URL}
  if configured.nil?
    puts \"NO_SCOPE: '{DATA_SCOPE}' did not resolve to any partition\"
  elsif configured.slug != expected
    puts \"MISMATCH: '{DATA_SCOPE}' is '#{configured.slug}', but BASE_URL names '#{expected}'\"
  else
    puts \"OK: '{DATA_SCOPE}' matches BASE_URL\"
  end
"
```

- **`NO_SCOPE` or `MISMATCH`** — STOP immediately, before Step 4b or any UI
  work:
  ```
  STOPPED: Data scope / base URL mismatch.
  DATA_SCOPE='{DATA_SCOPE}' (QA_{TARGET}_SCOPE) does not match the partition
  serving BASE_URL='{BASE_URL}' (QA_{TARGET}_BASE_URL). Fix whichever value is
  wrong in .qa/.env before continuing — proceeding would verify/create data
  where the UI cannot see it.
  ```
- **`OK`** — proceed to Step 4b.

---

## Step 4b: Pre-flight Data Verification (Rails Runner)

### 4b-1 — Read the Data Setup section

In the ticket scenario file located in Step 2
(`.qa/features/{area}/{TICKET-ID}-scenarios.md`), find the `## Data Setup —
{TICKET-ID}` section:

```bash
# {scenario-file} is the path returned by SKILL.md Step 2
grep -n "## Data Setup" {scenario-file}
```

If no `## Data Setup` section exists (scenarios were written before this skill
was updated):
- Skip 4b-2 through 4b-5
- Mark all scenarios with missing precondition data as BLOCKED with message:
  `"No Data Setup section found. Re-run write-scenarios {TICKET-ID} to generate data bootstrap."`

### 4b-2 — Check feature flags

For each flag in the `### Feature Flags` table, verify the current state with
the command write-scenarios recorded, for example:

```bash
{SCOPE_ENV} {RUNNER} "puts \"flag_name: #{FeatureFlag.enabled?(:flag_name)}\""  # CUSTOMIZE: your flag lookup
```

If a required flag is OFF and scenarios depend on it:
- List the affected scenarios
- Print: `⚠ Feature flag '{flag}' is OFF. Turn it on before running affected scenarios.`
- Mark those scenarios BLOCKED (not SKIP) with that reason

### 4b-3 — Run each Check command

For every state block in `## Data Setup`, extract and run the **Check** bash
command exactly as written. Per the write-scenarios Naming Convention, fixture
entities are checked by their `QA-{TICKET-ID}` tag, not a frozen numeric ID —
record the result: `OK: {live_id}` or `MISSING`.

```
State A (project, tag QA-{TICKET-ID}):    OK: 512
State B (task, via project):             OK: 9301
State C (comment_1, tagged):             MISSING
```

Reference/lookup rows (no QA Tag — e.g. an existing `member_user` used only as
an assignee) still use whatever Check command write-scenarios recorded for them
(typically an existence check on the specific reference ID, since those aren't
re-created per ticket).

### 4b-4 — Run Create if missing for any MISSING states

For each state that returned MISSING, extract and run the **Create if missing**
bash command from the Data Setup section exactly as written:

```bash
# Run exactly as written in the Data Setup block — stamps QA-{TICKET-ID} on the
# fixture entity's name field per the Naming Convention
{SCOPE_ENV} {RUNNER} "
  ...creation script...
  puts \"project: #{project.id}\"
"
```

Capture the `key: id` output lines to build a live Registry. Re-run the Check
command (the tag-based lookup, not the old ID) to confirm the record now
exists before proceeding.

If creation fails (validation error, model mismatch):
- Do NOT retry or guess — the creation template may be stale
- Mark affected scenarios BLOCKED:
  `"Data creation failed: {error}. Re-run write-scenarios {TICKET-ID} to regenerate setup."`

### 4b-5 — Build the live Registry

Combine original Registry entries (from Data Setup) with any newly created
IDs. Because fixture rows are found by their `QA-{TICKET-ID}` tag rather than by
ID, a deleted-and-recreated record just shows a different live ID under the
same tag — no separate "was X, now Y" bookkeeping needed:

```
LIVE REGISTRY (run: {YYYY-MM-DD HH:MM})
  project (QA-{TICKET-ID}):              512    ✓ created now  (tag unchanged; DB reset since last run)
  task (via project):                    9301   ✓ created now
  comment_1 (QA-{TICKET-ID} ...):        447    ✓ created now
  comment_2 (QA-{TICKET-ID} ...):        448    ✓ created now
  member_user (reference):               22     ✓ verified
```

Use live Registry IDs for all scenario steps in Step 5 — not any ID written
in the scenario file if it differs. The tag is what identifies the record;
the ID is only ever a live lookup result.
