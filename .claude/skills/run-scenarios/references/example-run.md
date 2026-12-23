# Worked example: run-scenarios

```
Developer: run-scenarios PROJ-123

→ Step 1:  .qa/config.md → driver: playwright, data-backend: rails-runner
           rails-runner is configured without a data scope → no DATA_SCOPE needed
           Reads drivers/playwright.md and data-backends/rails-runner.md

→ Step 2:  Finds 6 scenarios in .qa/features/tasks/PROJ-123-scenarios.md tagged PROJ-123

→ Step 3:  Locates results stub .qa/features/tasks/results/PROJ-123-2026-12-23.md

→ Step 0:  Playwright MCP confirmed active (per playwright.md Step 0) — before any data work

→ Step 4:  BASE_URL resolved via .qa/.env QA_LOCAL_BASE_URL (http://localhost:3000);
           Admin creds resolved (default role); Member creds resolved because Scenario 5 logs in as Member

→ Step 4a: No data scope → nothing to validate; no api-key-env → no auto-offer

→ Step 4b: Reads ## Data Setup — PROJ-123 (per rails-runner.md)
           Feature flags: none required
           Check: Project.find_by(name: 'QA-PROJ-123') → OK: 512
           LIVE REGISTRY: project=512 (QA-PROJ-123), task=9301
           Pre-flight: 2 verified · 0 recreated · 0 blocked · 0 skipped

→ Step 5:  Opens browser, logs in as Admin (per playwright.md execution loop)
           Executes 6 scenarios using live Registry IDs
           Scenario 4 (defect-flagged): plan expects a confirm dialog before removing an assignee;
           build removes immediately on click — assertion fails against the plan's Pass Criteria

→ Step 6:  Records Scenario 4: FAIL — Type: plan-deviation (DEFECT-FLAG scenario from write-scenarios)
           Records remaining 5 scenarios: PASS

→ Step 7:  Summary table updated; Defects list prepended:
             ## Defects
             - Scenario 4: Assignee Removal Confirmation — plan-deviation: build removes immediately,
               no confirm dialog (plan vs. build mismatch flagged at write time)
           **Runner**: Claude Code (run-scenarios 2026-12-23); **Commit** re-stamped to the commit under test
           Deferred / Manual QA section carried forward from the scenario file — not executed here:
             - Assignment email — check the assignee's inbox manually, confirm the task title appears

→ Step 7b: check_qa_results.cjs → [FAIL] (consistent; no [INVALID]); no repair (plan-deviation is final)

→ Step 7c: build_qa_report.cjs → .qa/evidence/PROJ-123-2026-12-23-report.html

→ Reports: "5/6 scenarios passed. Driver: playwright. Data bootstrap: 2 verified.
            1 FAIL — plan-deviation (Scenario 4). 1 flow deferred to manual QA (assignment
            email) — not executed by this run. Results at
            .qa/features/tasks/results/PROJ-123-2026-12-23.md"
```
