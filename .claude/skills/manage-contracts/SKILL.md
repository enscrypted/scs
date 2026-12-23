---
name: manage-contracts
description: >-
  Manages interface contracts within development plans: create, freeze,
  update (change protocol), and deprecate contracts that define shared
  interfaces between the tasks and components of one repo plan, so parallel
  tasks (e.g. an execute-plan wave) can build against an agreed surface. Use
  when parallel tasks need to agree on data shapes, API payloads, file
  formats, or behavioral requirements.
---

# Manage Contracts

## Context Required
HIGH-CONTEXT: Plan overview, existing contracts, AGENTS.md

## Triggers

### Automatic
- None (manual only)

### Manual
- `/manage-contracts`
- `/manage-contracts {plan-slug}`
- "create a contract"
- "freeze the contract"
- "update contract"
- "deprecate contract"

## Where contracts live

`.plans/{plan-slug}/contracts/{name}.md`, next to the plan that owns it.
A contract governs a boundary between tasks or components of that one plan:
modules built by parallel tasks in the same wave, a native plugin and the code
that calls it, a file format one task writes and another reads. Producer and
consumers are tasks (or components) of the plan, never other repositories.

If an interface really is consumed outside this repo (a published API, a file
another project reads), document it in the repo's own docs or KB; the contract
here only covers what this plan's tasks build.

Contract states and their rules (`draft` → `frozen` → `deprecated`, the
amendment change protocol, and when work may build against a `draft`) are
defined in `create-plan/references/plan-lifecycle.md` section 4; the contract
template is `create-plan/references/plan-contract.md`. Write the status words
in lowercase; read legacy `Draft`/`Frozen`/`Deprecated` as the same states.

## Approval model

You are the approver. A freeze or a change to a frozen contract is
**self-approved with a recorded rationale**: every such Change Log entry
records the reason, the consumers affected, and `Approved by: self` (or the
user's name/handle only if they ask for it). When the session is
interactive, show the proposed entry and get the user's confirmation before
writing it. In an unattended run, do not freeze or amend a frozen contract:
record the proposal in the task's `status.md` (Adaptations) and halt that
piece of work, because frozen contracts are what parallel agents rely on.

## Instructions

### Step 1: Determine Action

Identify the requested operation:
- **Create**: new contract for a plan
- **Freeze**: lock a draft contract for implementation
- **Update**: modify a contract (frozen contracts use the change protocol)
- **Deprecate**: mark a contract as superseded or plan-complete

If not specified, ask which action to perform.

### Step 2: Create Contract

1. Gather contract details:
   - Name (descriptive, e.g., "Device Config Contract")
   - Plan slug (which plan this belongs to)
   - Boundary description (what interface this governs)
   - Producer and consumers (task paths or components of this plan)
2. Resolve the contract path: `.plans/{plan-slug}/contracts/` (the plan must
   exist at `.plans/{plan-slug}/overview.md`; if not, stop and report).
3. Select format based on what the contract defines:
   - **TypeScript interfaces**: data structures, API payloads, event schemas (canonical even when the producer is not TypeScript)
   - **JSON Schema**: file formats and config files exchanged between components
   - **Markdown**: behavioral requirements, protocols, conventions, timing/threading rules
   - **OpenAPI**: REST API endpoints
   - Formats can be combined in a single contract
4. Generate the contract from `plan-contract.md` in the `create-plan` skill's `references/` directory (installed alongside this skill, e.g. `.claude/skills/create-plan/references/plan-contract.md` or `.agents/skills/create-plan/references/plan-contract.md`)
5. Place it at the resolved path
6. Set status to `draft`
7. Register the contract: add a row to the Contract References table in `.plans/{plan-slug}/overview.md`

Create, freeze, deprecate, and updates made outside a task are plan edits:
commit them on the plan branch `plan/{plan-slug}` (stage by name, run
`pre-commit-check`, plain `git commit`), never on the base branch
(`../create-plan/references/plan-lifecycle.md` section 6).

### Step 3: Freeze Contract

Before freezing, verify:
1. The **Open Questions** section is empty (all resolved)
2. Every consuming task has reviewed the contract: each one is listed in the contract's `**Reviewed by**` line (task paths, e.g. `phase-1/task-02-config-loader`). A consuming task is "reviewed" when its agent or you read the contract against that task's needs and found nothing missing. Add missing ones before freezing, or ask.
3. Type definitions and behavioral requirements are complete

Then:
1. Update status from `draft` to `frozen`
2. Set the **Frozen** date (`date +%Y-%m-%d`)
3. Add a Change Log entry: date, "Frozen", rationale, consumers, `Approved by: self`
4. Update each consuming task's `task.md` Context section to reference the frozen contract

### Step 4: Update Contract (Change Protocol)

For frozen contracts, every change follows this protocol:

1. **Identify**: what needs to change and why
2. **Assess impact**: which consuming tasks are affected, and whether any already implemented against the current version
3. **Self-approve with rationale**: draft the Change Log entry (date, change, reason, affected consumers, `Approved by: self`). Interactive: show it and confirm with the user. Unattended: stop here (see Approval model).
4. **Update**: modify the contract and write the Change Log entry
5. **Propagate**: note the change in each affected task's `status.md` — on that task's branch (`task/{plan-slug}/{task-path}`) if it has one, else on the plan branch; tasks that already implemented against the old version get a follow-up note in their Adaptations section

Draft contracts can be changed directly, with a Change Log entry.

**Amendment during execution** (raised by `execute-task`'s contract accuracy check):
1. The task's `status.md` Adaptations section carries a marker in exactly this format:
   `- contract-amendment: {contract-name} | {reason} | {task-path}`
2. At the phase gate, `execute-plan` prompts: "Contract {name} needs amendment"
3. `/manage-contracts update` applies the change protocol: update the contract on the raising task's branch and commit it with that task's changes (stage it by name, run `pre-commit-check`, then a plain `git commit`); it reaches the plan branch when the task merges
4. After the amendment, update the context of consuming tasks that have not started yet

### Step 5: Deprecate Contract

1. Set status to `deprecated`
2. Add a completion note explaining why (plan complete, superseded, etc.)
3. If superseded, reference the replacement contract
4. Add a final Change Log entry

### Step 6: Report

Present the result:
- Contract name and current status
- Location (`.plans/{plan-slug}/contracts/{name}.md`)
- Consumers affected
- Next steps (e.g., "Contract is draft — have each consuming task review it, record them under Reviewed by, then freeze before implementation begins")

## Output

- Contract file created or updated at the resolved path
- Registration updated: the plan overview's Contract References table
- A Change Log entry with rationale for every modification
- Status report presented to the user

## Examples

User: "/manage-contracts create device-config for the headset-settings plan"

Agent:
1. Gathers: the companion service produces a device-config JSON file; the app's settings loader and the calibration task consume it. Both are tasks of this plan, so they can run in parallel once it is frozen.
2. Generates a JSON Schema + Markdown contract from the template
3. Places it at `.plans/headset-settings/contracts/device-config.md`
4. Adds a row to the overview.md Contract References table
5. Reports: "Created 'Device Config Contract' (draft). Have phase-1/task-02 and phase-2/task-01 review it, then run `/manage-contracts freeze`."

User: "freeze the device-config contract"

Agent:
1. Reads the contract, verifies Open Questions is empty and both consuming tasks are under Reviewed by
2. Shows the Change Log entry ("Frozen — schema complete, consumers task-02 and task-01, Approved by: self") and confirms
3. Sets status to frozen and the frozen date, writes the entry
4. Reports: "device-config.md frozen. Consuming tasks can implement against it."
