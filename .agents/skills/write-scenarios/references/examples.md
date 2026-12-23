# write-scenarios — Full Worked Example

Reference for `write-scenarios`. This traces a complete skill invocation from
argument parsing through final report.

---

## Example: Assignee Picker Fix (PROJ-123)

```
Developer: write-scenarios PROJ-123 http://localhost:3000
           (.qa/config.md: driver: playwright, data-backend: rails-runner — unscoped)

→ Step 1:  .qa/config.md → driver: playwright, data-backend: rails-runner
           BASE_BRANCH from AGENTS.md "Main branch" row; login creds resolved for Admin (default role)
           Reads drivers/playwright.md and data-backends/rails-runner.md

→ Step 0:  Playwright MCP confirmed active (per playwright.md Step 0) — before any data work

→ Step 1b: rails-runner is unscoped → no data-scope validation; no api-key-env → no auto-offer

→ Step 2:  Finds .plans/assignee-picker-fix/overview.md mentioning PROJ-123
           Extracts: success criteria (members of a project's sub-teams appear in the picker),
           URLs: /projects/:id/tasks/:id/edit

→ Step 2b: Checks for ## Preliminary Tests section
           FOUND — 5 seeds extracted (PRELIMINARY_TESTS_PRESENT = true)

→ Step 3:  Branch diff since merge-base with origin/<base> + working tree:
           app/models/project.rb, app/services/tasks/form_builder.rb, app/javascript/AssigneePicker.tsx
           Finds: `members_including_teams` scope, `projectId` prop threaded to AssigneePicker

→ Step 3b: Map E2E Impact
           Upstream: Dashboard → Projects → Project → Task edit (assignee picker)
           Downstream — Required: task detail page's assignee list reads the same projectId
             (list-view parity)
           Downstream — Deferred: assignment email names the assignee — no mailbox access for
             this driver

→ Step 4a-0 (Data Bootstrap — per rails-runner.md):
           Feature flags: none required
           Check: Project.find_by(name: 'QA-PROJ-123') → MISSING
             → Create: project 512, task 9301, team 77, member_user 22 (reference)
           DATA REGISTRY: project=512 (QA-PROJ-123), task=9301

→ Step 4b: navigate → /projects/512/tasks/9301/edit → snapshot confirms assignee picker present,
           team member listed ✓
           navigate → /projects/512/tasks/9301 (detail page) → snapshot confirms same member listed ✓
           (E2E downstream check from Step 3b)

→ Step 6A: Classify seeds — 3 KEPT, 1 MODIFIED (selector renamed), 1 DEFECT-FLAG (plan requires a
           confirm dialog before removing an assignee; build removes immediately — kept, Pass
           Criteria set from the plan, not the screen)
           Plus 1 ADDED (detail-page parity, from Step 3b's Downstream — Required)
           Reconciliation: 5 seeds | Kept: 3 | Modified: 1 | Defect-flagged: 1 | Added: 1

→ Step 8:  Reconciliation table + 6 scenario blocks written
           to .qa/features/tasks/PROJ-123-scenarios.md
           Deferred / Manual QA section added: assignment email — check the assignee's inbox after
           Scenario 2, confirm the task title appears
           Row upserted in the area index .qa/features/tasks/scenarios.md

→ Reports: "6 scenarios written. Driver: playwright. Data bootstrap: 1 Created (project 512,
            task 9301). 1 seed defect-flagged, 1 flow deferred to manual QA (assignment email) —
            see reconciliation and Deferred / Manual QA section. Run: run-scenarios PROJ-123"
```
