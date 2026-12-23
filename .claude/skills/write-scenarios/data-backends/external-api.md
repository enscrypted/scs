# Data Backend: External API

This file provides External-API-specific instructions for the
`write-scenarios` skill's data bootstrap phase (SKILL.md Step 4a-0).

Use this backend when the target environment (typically dev or staging) has
no local console access, but the app exposes an HTTP API rich enough
to create and query the records scenarios need.

<!-- CUSTOMIZE: External API base path and authentication header -->
Replace `{API_BASE_PATH}` throughout this file with your app's external API
base path (e.g. `/external/api/v1`, `/api/v2`). Replace `{API_KEY_HEADER}`
with the authentication header name your API uses (e.g. `Api-Key`,
`Authorization: Bearer`, `X-API-Key`). The API key decides which account's
data the requests can see; this backend sends no separate scope parameter.
<!-- end CUSTOMIZE -->

Read `BASE_URL` as resolved in Step 1 of the main skill. Do **not**
hard-code a host value — use `{BASE_URL}` everywhere in the commands below.
This backend does not scope data itself; ignore `data-scope`.

---

## Step 4a-0: Data Bootstrap (External API)

### Step 1: Identify required data states

From the plan (SKILL.md Step 2) and code diff (SKILL.md Step 3), list every
distinct data state the scenarios will need, in terms of *page states*, not
raw records.

```
State A: project with no tasks → to test the empty state
State B: project with an open task → to test the edit flow
State C: task assigned to a member, with two comments
```

### Step 2: Resolve the API key

This backend needs an API key for `{BASE_URL}`. Resolve it in this order:

1. If `.qa/config.md` sets an `api-key-env` field (e.g.
   `api-key-env: QA_API_KEY`), read the key from that environment variable.
2. Otherwise, ask the developer once per session:
   > "Enter the API key for `{BASE_URL}` (used to bootstrap QA data via the
   > External API). Leave blank to fall back to the configured backend or
   > manual setup."
3. If no key is available either way, stop this backend and fall back:
   use the backend from `.qa/config.md` if it can create data, or mark every
   state `**Data**: Needs manual setup`.

**Never** write the key value itself into any scenario file, results file,
or log. Only record that this backend was used (`**Backend**: external-api`)
— never the credential.

### Step 3: Query for existing records matching each required state

Prefer reusing existing records over creating new ones. Use the API's GET
endpoints with filter query params.

<!-- CUSTOMIZE: verify the actual filter params against your controller source -->
The available filters vary by app. Check your API controller's permit list
before relying on a filter — API docs can drift from the controller.

```bash
# Example: find records by status or parent ID
curl -s -H "{API_KEY_HEADER}: ${API_KEY}" \
  "{BASE_URL}{API_BASE_PATH}/tasks?status=open"
```

```bash
# Example: check a specific record still exists
curl -s -o /dev/null -w "%{http_code}" -H "{API_KEY_HEADER}: ${API_KEY}" \
  "{BASE_URL}{API_BASE_PATH}/tasks/{ID}"
# 200 = OK, 404 = MISSING
```

### Step 4: Create missing records

If a required state has no matching record, create it via POST. Example chain
for an assigned task with comments (adapt to your app's API):

```bash
# 1. Create (or reuse) the primary entity, tagged with the ticket
curl -s -X POST -H "{API_KEY_HEADER}: ${API_KEY}" -H "Content-Type: application/json" \
  "{BASE_URL}{API_BASE_PATH}/projects" \
  -d '{"project": {"name": "QA-{TICKET-ID}"}}'

# 2. Create child entities as needed
curl -s -X POST -H "{API_KEY_HEADER}: ${API_KEY}" -H "Content-Type: application/json" \
  "{BASE_URL}{API_BASE_PATH}/projects/{project_id}/tasks" \
  -d '{"task": {"title": "QA-{TICKET-ID} Task 1", "status": "open", "assignee_id": {member_user_id}}}'

# 3. Create grandchildren targeting the created records
curl -s -X POST -H "{API_KEY_HEADER}: ${API_KEY}" -H "Content-Type: application/json" \
  "{BASE_URL}{API_BASE_PATH}/tasks/{task_id}/comments" \
  -d '{"comment": {"body": "QA-{TICKET-ID} comment 1"}}'
```

<!-- CUSTOMIZE: record the fixture entity's naming tag -->
Name the primary fixture entity `QA-{TICKET-ID}` in its `name` field so
re-runs can find it by tag (the Naming Convention in `rails-runner.md` applies
to every backend that creates data).

If creation fails with any 4xx response:
- Read the response body's error message before retrying — it usually names
  the exact missing/invalid field or disabled feature.
- Do NOT retry blindly or guess alternate field names.
- If the API has no endpoint capable of creating the required state, mark the
  scenario `**Data**: Needs manual setup` with the exact gap noted, or fall
  back to a console-based backend if the developer has console access.

Capture the `id` from each JSON response to build the live Registry. Re-run
the Step 3 GET to confirm the record now exists before proceeding.

### Step 5: Compose the Data Setup section for the ticket scenario file

For each data state, produce a structured block that becomes the first
section of the ticket file `{TICKET-ID}-scenarios.md` in SKILL.md Step 8. Same
three parts as every data-creating backend — human-readable description,
existence Check, and Create-if-missing — with every command a `curl` call:

````markdown
### State {Letter} — {human description}
**Key**: `{registry_key}` — ID: {id_or_TBD}
**Check**:
```bash
curl -s -o /dev/null -w "%{http_code}" -H "{API_KEY_HEADER}: ${API_KEY}" \
  "{BASE_URL}{API_BASE_PATH}/tasks/{ID}"
# 200 = OK: {ID}, 404 = MISSING
```
**Create if missing**:
```bash
curl -s -X POST -H "{API_KEY_HEADER}: ${API_KEY}" -H "Content-Type: application/json" \
  "{BASE_URL}{API_BASE_PATH}/projects/{project_id}/tasks" \
  -d '{"task": {...}}'
# response JSON: {"task": {"id": ...}}
```
````

Assemble the full `## Data Setup` section with `Backend: external-api` in its
header line so `run-scenarios` knows to execute curl at run time:

```markdown
## Data Setup — {TICKET-ID}
_Written: {YYYY-MM-DD} · Backend: external-api · Branch: {branch}_
_Re-run write-scenarios if API field names/enums change — these commands are frozen at write time._

### Registry
| Key | ID | Status | Written |
|---|---|---|---|
| project_qa | 9001 | Created | {YYYY-MM-DD} |
| task_assigned | 441 | Created | {YYYY-MM-DD} |
| comment_1 | 51201 | Created | {YYYY-MM-DD} |

### Feature Flags
| Flag | Value | Source |
|---|---|---|
| feature_flag | true | Inferred — create succeeded with feature-gated param |

{State A block}
{State B block}
{State C block}
```

If a required feature flag cannot be confirmed via any API response (no GET
exposes it directly), note it as `Unconfirmed — no API-readable equivalent;
verify manually` rather than guessing.

Use the Registry IDs everywhere in Steps 4b–4f and in every scenario written
in Step 6. This section is written to the ticket file `{TICKET-ID}-scenarios.md`
in SKILL.md Step 8 and consumed by `run-scenarios` at runtime.
