# Data Backend: None

This file provides the no-op data backend instructions for the `write-scenarios`
skill's data bootstrap phase (SKILL.md Step 4a-0).

Use this backend when:
- The app uses seeded / fixture data that is always present
- Data setup is handled outside the skill (e.g. a shared test DB, a staging
  environment with known records)
- The repo has no console or API to run setup commands (common for device
  apps: the app's own first-run state is the data)

This backend does not scope data; ignore `data-scope`.

---

## Step 4a-0: Data Bootstrap (None)

### Step 1: Identify required data states

From the plan (SKILL.md Step 2) and code diff (SKILL.md Step 3), list every
distinct data state the scenarios will need.

### Step 2: Verify data exists manually

Because there is no automated data creation, you must confirm that the required
records or app states exist in the target environment before writing selectors.

Navigate to the relevant screens using the driver (Steps 4a–4f in the main
SKILL.md) and confirm:
- The required records are visible in the UI
- Empty-state screens are reachable

If a required state does not exist in the target environment:
- Mark the scenario `**Data**: Needs manual setup`
- Add step-by-step setup instructions to the scenario's `### Preconditions`
  block so a human can create the data before running

### Step 3: Compose the Data Setup section for the ticket file

Because no automated creation commands are available, the Data Setup section is
informational only. Format it as:

```markdown
## Data Setup — {TICKET-ID}
_Written: {YYYY-MM-DD} · Backend: none · Branch: {branch}_
_No automated data setup — uses existing or manually seeded data._

### Registry
| Key | ID / Description | Status | Written |
|---|---|---|---|
| {key} | {id or description from live UI} | Ready (existing) | {YYYY-MM-DD} |
| {key} | — | Needs manual setup | {YYYY-MM-DD} |

### Feature Flags
_(Not checked by this backend — list any the scenarios rely on so a person can confirm them.)_

### Notes
- All scenarios marked **Ready** use records confirmed visible in the live UI
  on {YYYY-MM-DD}.
- Scenarios marked **Needs manual setup** require the precondition data to be
  created in the target environment before running.
- If the environment is reset, re-run `write-scenarios` to reconfirm record IDs.
```

At runtime, `run-scenarios` will find no `## Data Setup` Check/Create blocks
and will rely on the scenarios' `**Data**:` lines to determine readiness.
Scenarios marked `**Data**: Needs manual setup` are marked **SKIP** (not
BLOCKED) unless the user confirms the data has been created. Add each such
flow to the ticket file's `## Deferred / Manual QA` section too, so a SKIP is
final rather than sent to `fix-scenarios`.
