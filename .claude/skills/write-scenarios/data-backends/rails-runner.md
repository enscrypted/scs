# Data Backend: Rails Runner — optional example

This file provides Rails-runner instructions for the `write-scenarios`
skill's data bootstrap phase (SKILL.md Step 4a-0). It is an **example
backend** for Rails apps with local console access, written against the
neutral task-tracker sample domain (`Project`, `Task`, `Comment`, `User`).
Replace the model code with your own; keep the structure (tagged fixtures,
Check / Create-if-missing pairs, live Registry). The same pattern works with
any framework's script runner.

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

When the CUSTOMIZE block says unscoped, skip Step 0, drop `{SCOPE_ENV}` from
every command, and leave scope out of the Data Setup header. When it is
scoped, read `DATA_SCOPE` as resolved in Step 1 of the main skill (`.qa/.env`
`QA_{TARGET}_SCOPE` when `.qa/.env` exists, `.qa/config.md` `data-scope`
otherwise). Never hard-code a scope value. If Step 1 halted because
`QA_{TARGET}_SCOPE` was blank, this file does not run at all.

---

## Step 0: Data-Scope Validation (scoped apps only)

**Run this before Step 4a-0 (data bootstrap) or any UI navigation.**
`DATA_SCOPE` (where data is created) and `BASE_URL` (what the browser shows)
must refer to the same partition, or data gets created where the UI cannot
see it. Use the same command as
`../../run-scenarios/data-backends/rails-runner.md` Step 0, and STOP on
`NO_SCOPE` or `MISMATCH` with its error block ("proceeding would create data
where the UI cannot see it"). On `OK`, proceed to Step 4a-0.

---

## Step 4a-0: Data Bootstrap (Rails Runner)

### Step 1: Identify required data states

From the plan (SKILL.md Step 2) and code diff (SKILL.md Step 3), list every
distinct DB state the scenarios will need. Think in terms of *page states*, not
raw records:

```
State A: project with no tasks → to test the empty state
State B: project with an open task → to test the edit flow
State C: open task assigned to a member, with two comments
State D: same as C but with ≥2 tasks (for a bulk-action test)
```

### Step 2: Check feature flags

Run a single runner call to verify all required feature flags:

```bash
{SCOPE_ENV} {RUNNER} "puts \"flag_name: #{FeatureFlag.enabled?(:flag_name)}\""  # CUSTOMIZE: your flag lookup
```

If a required flag is OFF and cannot be toggled programmatically (admin-only
setting):
- Record it as `FEATURE FLAG OFF — needs an admin toggle before running`
- Note it in the affected scenario's `### Preconditions` with the exact admin UI path
- Mark `**Data**: Needs manual setup` for that scenario only

---

## Naming Convention

Every fixture entity created for a ticket carries a `QA-{TICKET-ID}` tag in its
name/label field — never a bare numeric ID as the thing that identifies it.
This makes each ticket's data traceable, safe to re-find on a rerun (Step 3
below), and immune to two problems raw IDs have: colliding with another
ticket's fixture, and going stale silently when a record is deleted and
recreated with a new ID (databases don't reuse the old one).

**Format**: `QA-{TICKET-ID}` (e.g. `QA-PROJ-123`)

Apply to:
- The primary named entity (e.g. `Project#name`): `QA-{TICKET-ID}`
- Sub-entities with their own name/label field: `QA-{TICKET-ID} {description}`
  (e.g. `QA-PROJ-123 Task 1`)
- Any other entity with its own name/label field created for this ticket:
  prefix with `QA-{TICKET-ID}`

Entities with no name field of their own (child records found via their tagged
parent) don't need a separate tag — they're found via their tagged parent.

**Only entities created *for this ticket* get tagged.** Reference/lookup data
— a catalog row, a pre-existing user used purely as an assignee, a feature
flag — is never renamed. It isn't the ticket's fixture, it's a dependency of
it, and the scenario doesn't assert on it directly.

---

### Step 3: Check for this ticket's fixture data

Split every required data state into the same two tiers before deciding how to
look it up:

- **Reference/lookup data** — query and reuse freely:

```bash
# Example: find (don't create) an existing member to use as an assignee
{SCOPE_ENV} {RUNNER} "
  u = User.where(role: :member).first
  puts u ? \"#{u.id}: #{u.email}\" : 'NONE'
"
```

- **Fixture data under test** (any entity the scenario navigates to or asserts
  against) — **never** query for "any matching record." Check whether *this
  ticket* already has its own tagged record from a prior write-scenarios run:

```bash
# Example: does this ticket already have its own project + task?
{SCOPE_ENV} {RUNNER} "
  p = Project.find_by(name: 'QA-{TICKET-ID}')
  if p.nil?
    puts 'MISSING: project'
  else
    t = p.tasks.first
    puts t ? \"OK: project=#{p.id} task=#{t.id}\" : \"OK: project=#{p.id} task=MISSING\"
  end
"
```

  - **Found** → reuse it. Record it in the Registry as `Existing — reused from
    prior run`. Skip creation for that entity in Step 4.
  - **Not found** → proceed to Step 4 and create it, tagged `QA-{TICKET-ID}`.

**Scoped apps:** before reusing any record a scenario will modify, confirm it
belongs to the current partition (compare its owner with
`{CURRENT_SCOPE_EXPRESSION}`); never modify a record from another partition.

### Step 4: Create missing records

If a required fixture entity has no `QA-{TICKET-ID}`-tagged record yet, create
it with direct model calls, tagged per the Naming Convention above (or with
your app's own factories/seed helpers if they exist outside the test suite).

```bash
# Template: tagged project + assigned task + comments
{SCOPE_ENV} {RUNNER} "
member = User.where(role: :member).first or raise 'No member user found'

project = Project.find_or_create_by!(name: 'QA-{TICKET-ID}')

task = project.tasks.create!(
  title: 'QA-{TICKET-ID} Task 1', status: :open, assignee: member
)

2.times do |i|
  c = task.comments.create!(body: \"QA-{TICKET-ID} comment #{i+1}\", author: member)
  puts \"comment_#{i+1}: #{c.id}\"
end

puts \"project: #{project.id}\"
puts \"task: #{task.id}\"
puts \"member_user: #{member.id}\"
"
```

After creation, re-run the Step 3 check to confirm records saved correctly and
are found by their tag.

If creation fails (validation error, unknown attribute), read the model file
before guessing — do not trial-and-error model attributes. If still
unresolvable, mark the scenario `**Data**: Needs manual setup` with step-by-step
instructions.

### Step 5: Compose the Data Setup section for the ticket scenario file

For each data state, produce a structured block that becomes the first section
of the ticket file `{TICKET-ID}-scenarios.md` in SKILL.md Step 8. This block
carries three things: a human-readable description, a fast existence check
command, and a full creation command. `run-scenarios` uses this block at
runtime — it runs the check, and if the record is missing, runs the creation
command automatically.

**The Check command is keyed on the `QA-{TICKET-ID}` tag, not a numeric ID** —
this is what makes re-runs self-healing: if the tagged record was deleted
(DB reset, manual cleanup), the Check reports MISSING, Create-if-missing makes
a new one, and the *new* ID is picked up automatically. A frozen numeric ID
can't do that — it just goes stale.

Format each state block as:

````markdown
### State {Letter} — {human description}
**Key**: `{registry_key}` — QA Tag: `QA-{TICKET-ID}` — ID: {id_or_TBD}
**Check**:
```bash
{SCOPE_ENV} {RUNNER} "
  # Existence check keyed on the QA tag — prints OK (with the live ID) or MISSING
  p = Project.find_by(name: 'QA-{TICKET-ID}')
  puts p ? \"OK: #{p.id}\" : 'MISSING'
"
```
**Create if missing**:
```bash
{SCOPE_ENV} {RUNNER} "
  # Full creation script — always stamps QA-{TICKET-ID} on the fixture entity's
  # name field, prints key: id for each created record
  ...
  puts \"project: #{project.id}\"
  puts \"task: #{task.id}\"
"
```
````

Write the commands with `{SCOPE_ENV}` and `{RUNNER}` already substituted, so
`run-scenarios` can run them exactly as written.

Reference/lookup data (a reused user, a catalog row) gets a Registry row
too, but no QA Tag column value — mark it `— (reference data, not tagged)`
since it was never created for this ticket.

After composing all state blocks, assemble the full `## Data Setup` section:

```markdown
## Data Setup — {TICKET-ID}
_Written: {YYYY-MM-DD} · Backend: rails-runner · Scope: {DATA_SCOPE or "—"} · Branch: {branch}_
_Re-run write-scenarios if model attributes change — these commands are frozen at write time._
_Every fixture entity is tagged `QA-{TICKET-ID}`; the Check command below looks
up by that tag, not by ID, so a deleted-and-recreated record self-heals
instead of going stale._

### Registry
| Key | QA Tag | ID (live) | Status | Written |
|---|---|---|---|---|
| project | QA-{TICKET-ID} | 512 | Created | {YYYY-MM-DD} |
| task | QA-{TICKET-ID} Task 1 | 9301 | Created | {YYYY-MM-DD} |
| comment_1 | — (via task) | 441 | Created | {YYYY-MM-DD} |
| comment_2 | — (via task) | 442 | Created | {YYYY-MM-DD} |
| member_user | — (reference data, not tagged) | 22 | Ready (existing) | {YYYY-MM-DD} |

### Feature Flags
| Flag | Value | Source |
|---|---|---|
| flag_name | true | Confirmed via rails runner {YYYY-MM-DD} |

{State A block}
{State B block}
{State C block}
```

Use the Registry's live IDs in Steps 4b–4f and in every scenario written in
Step 6, but treat the **QA Tag**, not the ID, as the durable identifier —
`run-scenarios` re-derives the live ID from the Check command on every run.
This section is written to the ticket file `{TICKET-ID}-scenarios.md` in
SKILL.md Step 8 and consumed by `run-scenarios` at runtime.
