# Classifying problems (fix-scenarios Step 2)

Categories A to F are defined in `SKILL.md` Step 2. Use these tables to place
each problem.

**Checker message → category:**

| Checker message begins with | Category |
|---|---|
| `marked PASS but its assertions derive …` / `marked PASS but this step failed …` | A |
| `marked BLOCKED` / `marked SKIP` `… but an assertion FAILed` | A |
| `marked FAIL but no assertion FAILed …` | A |
| `the Status line must hold only the status …` / `PASS is qualified …` / `PARTIAL is not a status …` | A |
| `Summary row … says …` / `Summary has N rows …` / `No "## Summary" table` | A |
| `Header Verdict is …` / `No **Verdict** line …` | A |
| `FAIL without **Type**` / `**Type** … is not one of …` | A |
| `… no "## Defects" section …` / `… fixed during the run, but no "## Defects" entry …` | A |
| `no "### Assertions" table` / `… has no rows` / `… needs Criterion, Expected, Actual and Result columns` / `assertion result … is not PASS, FAIL or NOT VERIFIED` | A |
| `Actual is "…" — record the value actually observed …` | A (the row becomes NOT VERIFIED unless the block records the value) |
| `Expected is empty …` | A if the scenario's criterion holds the value; otherwise B |
| `still TBD …` / outcome `[NOT RUN]` | F |
| `No scenario blocks found …` | F if the scenario file has blocks; E if it has none (needs `write-scenarios`) |

**Reason of a BLOCKED, SKIP or outdated-scenario scenario → category:**

| Reason | Category |
|---|---|
| Criterion has no exact value, no "observe via", or names the feature as its own oracle | B |
| Relative check ("not empty", "fewer than") where the issue implies a number or list | B |
| An issue requirement this scenario already exercises has no criterion | B |
| The driver cannot exercise it (PDF content, email, push, native app on a web driver) | B (Step 4d) |
| SKIP: the block's `**Data**` says `Needs manual setup`, or the driver cannot reach it, and its flow is missing from `## Deferred / Manual QA` | B (Step 4d) — never E |
| Record missing, creation failed, Check command errored, ID not found | C |
| Premise not induced (an error state, an expired record) that data can create | C |
| Element not found, label renamed, control moved, flow restructured | D (after the Step 6 check) |
| Element or label in the step never existed in the app (written wrong in the scenario) | D (after the Step 6 check) |
| Checked in a spec, model or SQL when the criterion names the UI or HTTP response | F |
| `.qa/.env` value blank, target mismatch, environment flag off, login refused | E |
| Driver/MCP unavailable, site down, timeout on every attempt | E |
| No issue, plan or independent source states the expected value | E |
| The app contradicts the issue (a real bug) | E — the scenario is a genuine FAIL |
