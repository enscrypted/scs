# Data Backend: External API (run-scenarios)

This file provides External-API-specific instructions for the
`run-scenarios` skill's pre-flight data verification phase (SKILL.md Step
4b).

Read `BASE_URL` as resolved in Step 4 of the main skill. Do **not** hard-code
a host value — use `{BASE_URL}` in all commands. This backend does not scope
data itself: the API key decides which account's data it can see, so ignore
`data-scope`.

<!-- CUSTOMIZE: External API base path and authentication header -->
Replace `{API_BASE_PATH}` throughout this file with your app's external API
base path (e.g. `/external/api/v1`, `/api/v2`). Replace `{API_KEY_HEADER}`
with the authentication header name your API uses (e.g. `Api-Key`,
`Authorization: Bearer`, `X-API-Key`).
<!-- end CUSTOMIZE -->

---

## Step 4b: Pre-flight Data Verification (External API)

### 4b-1 — Read the Data Setup section

In the ticket scenario file located in Step 2
(`.qa/features/{area}/{TICKET-ID}-scenarios.md`), find the `## Data Setup —
{TICKET-ID}` section:

```bash
# {scenario-file} is the path returned by SKILL.md Step 2
grep -n "## Data Setup" {scenario-file}
```

Confirm the section's header line reads `Backend: external-api` — the Check
and Create commands in the file were frozen at write-scenarios time for one
specific backend, so the SKILL.md Step 4 "external-api auto-offer" prompt
can only be honored if the file actually contains external-api commands.

- If the header says `Backend: external-api`, proceed with this file.
- If it names another backend (or has no Backend field at all) but
  the user answered "Yes" to the auto-offer prompt, tell them: "This
  ticket's Data Setup was written for {backend}, not external-api — the
  commands in the file won't work against the External API. Re-run
  `write-scenarios {TICKET-ID}` and choose external-api when prompted to
  regenerate it, or answer No here to use {backend}." Do not attempt to
  translate another backend's commands into curl calls on the fly.
- If the original backend is unavailable too, mark all scenarios with missing
  precondition data BLOCKED with the same message.

### 4b-2 — Resolve the API key and check feature flags

Resolve the API key the same way `write-scenarios` did: read `api-key-env`
from `.qa/config.md` if set, otherwise ask the developer for the API key
for `{BASE_URL}`. Never hard-code, log, or persist the key value in
any results file.

For each flag in the `### Feature Flags` table:
- If the row's Source says "Confirmed via {endpoint}", re-check it with the
  same GET call used when the scenarios were written.
- If the row says "Unconfirmed — no API-readable equivalent", this flag
  cannot be checked through this backend — surface it to the developer as a
  reminder to confirm manually, but do not block scenarios solely for this
  reason (the flag may have already been true when scenarios were written).

If a required flag is confirmed OFF and scenarios depend on it:
- List the affected scenarios
- Print: `⚠ Feature flag '{flag}' appears OFF (last create attempt for a
  dependent record returned an error). Turn it on before running affected
  scenarios.`
- Mark those scenarios BLOCKED (not SKIP)

### 4b-3 — Run each Check command

For every state block in `## Data Setup`, run the **Check** curl command
exactly as written. Record the result: `OK: {id}` or `MISSING` (derived from
the documented HTTP status code mapping, typically 200 = OK, 404 = MISSING).

```
State A (project_empty):     OK: 512
State B (task_assigned):     MISSING
State C (comments):          MISSING
```

### 4b-4 — Run Create if missing for any MISSING states

For each state that returned MISSING, run the **Create if missing** curl
command from the Data Setup section exactly as written, substituting
`${API_KEY}` with the key resolved in 4b-2.

Capture the `id` field from each JSON response to build a live Registry.
Re-run the Step 4b-3 Check command to confirm the record now exists before
proceeding.

If creation fails (4xx response):
- Read the response body's error message — do NOT retry or guess an
  alternate payload.
- Mark affected scenarios BLOCKED:
  `"Data creation failed via external-api: {error}. Re-run write-scenarios
  {TICKET-ID} to regenerate setup, or confirm the API key has the required
  permissions/feature flags."`
- If the response is 401/403, stop and report the API key is invalid or
  expired for `{BASE_URL}` — do not continue attempting other states with the
  same key without the developer's confirmation.

### 4b-5 — Build the live Registry

Combine original Registry IDs (from Data Setup) with any newly created IDs,
the same way every backend does:

```
LIVE REGISTRY (run: {YYYY-MM-DD HH:MM})
  project_empty:       512    ✓ verified
  task_assigned:       9304   ✓ created now  (was 9301 — recreated after reset)
  comment_1:           447    ✓ created now
  comment_2:           448    ✓ created now
```

Use live Registry IDs for all scenario steps in Step 5 — not the IDs
written in the scenario file if they differ.
