# Status: Assemblies and headless test infrastructure

**Current Status**: adapted
**Review**: passed
**Last Updated**: 2026-12-27
**Agent**: Claude Code (Opus 5.5), attended standalone
**Branch**: task/foundations/phase-1/task-01-test-infrastructure

<!-- Current Status: not-started | in-progress | blocked | complete | adapted
     Review: — until the task completes, then pending | passed | escalated | waived
     Rules: plan-lifecycle.md section 2. Only execute-task marks a task
     in-progress. Branch: task/foundations/phase-1/task-01-test-infrastructure. Status edits ride with
     this task's own commits on its task branch; there are no separate
     status-only commits. -->

## Status History

| Timestamp (UTC) | Status | Agent | Notes |
|-----------|--------|-------|-------|
| 2026-12-24 | not-started | — | Task created |
| 2026-12-27 23:10 | in-progress | Claude Code (Opus 5.5) | Task branch cut from plan/foundations (8c85db0); worked in a worktree because the open Editor locks the main checkout |
| 2026-12-28 00:58 | adapted | Claude Code (Opus 5.5) | Steps 1-6 done; EditMode 61/61 and PlayMode 1/1 pass with the SDK; zero-test check fails the script; owner reviewed and approved the commit with the intermittent import crash tracked (KB). Review: pending |
| 2026-12-28 07:48 | adapted | Claude Code (Opus 5.5) | Review passed in round 2 (reviewer + Codex, 0 blocking) |

<!-- Append a row for every status or review change. Never delete rows. -->

## Blockers

None

## Artifacts

Runs on 2026-12-27 in the task worktree (no XREAL SDK; agent command sandbox, network blocked). Logs and XML in the gitignored `artifacts/`.

- Rung 1, `"$UNITY" -batchmode -nographics -quit -projectPath … [-buildTarget Android] -logFile artifacts/import.log`: 0 `error CS` / `Scripts have compiler errors`; assemblies built: `SCS.Core`, `SCS.Runtime`, `SCS.Editor`, `SCS.Tests.EditMode`, `SCS.Tests.PlayMode` (`SCS.XREAL*` gated out, no SDK). Unity exit `132` on both runs: SIGILL during shutdown after `Batchmode quit successfully invoked` (see KB first-run facts)
- Rung 2, `tools/unity/run-tests.sh EditMode`: `PASS: 61 tests (total=61 passed=61 failed=0 skipped=0; Unity exit 0)`, all in `SCS.Tests.EditMode.Versioning.ProductVersionTests`
- Rung 3, `tools/unity/run-tests.sh PlayMode`: `PASS: 1 tests (total=1 passed=1 failed=0 skipped=0; Unity exit 0)`, `RuntimeInfo_AfterOneFrame_ReportsVersionsAndPlatform`
- Zero-test check, `run-tests.sh EditMode --filter NoSuchTestAnywhere`: `FAIL: no test executed (total=0 passed=0 failed=0 skipped=0; Unity exit 0)`, script exit 1
- Failing-test probe (one expectation broken temporarily, then reverted byte-identical): `FAIL: total=61 passed=60 failed=1 skipped=0 (Unity exit 2 …)`, script exit 1
- Compile-error probe (syntax error appended temporarily, then reverted): Unity exit 1, no XML, `FAIL: no results XML`, script exit 1; left a stale lock, which the next run refused with exit 2
- `-quit` with `-runTests` probe: Unity exit 0, no results XML, no test ran
- With the XREAL SDK provisioned in the worktree (owner-run copy) and outside the agent sandbox: rung-1 import 0 compile errors, all 7 SCS assemblies built incl. `SCS.XREAL` and `SCS.XREAL.Editor` (existing code still compiles), Unity exit 132 again; `run-tests.sh EditMode` `PASS: 61 tests (… Unity exit 0)`, `run-tests.sh PlayMode` `PASS: 1 tests (… Unity exit 0)`
- Rung-1 import of the unchanged plan-branch code (= master) in the main checkout, with the SDK: Unity exit 0, 0 compile errors. The worktree's exit-132 crash stack matches a 2026-12-24 GUI crash from before this block
- Crash A/B (outside the sandbox, 10 forced-recompile imports each): master code 0/10, a throwaway copy with this block's code 0/10, the task branch 0/10; 36 consecutive clean plain imports after the last crash. The 5 crashes clustered while another heavy process ran beside batchmode; cause unknown (KB first-run facts)
- After the per-run results change (owner correction): `run-tests.sh EditMode` `PASS: 61 tests (… Unity exit 0)`, `run-tests.sh PlayMode` `PASS: 1 tests (… Unity exit 0)`, zero-test filter `FAIL: no test executed`; with a stub `UNITY` that drops an old results file at the requested path: `FAIL: … is not from this run`; a non-numeric count: `FAIL: could not read the <test-run> counts`
- Review round 1: reviewer (Claude, fresh context) + Codex (read-only) — 2 blocking (empty `--filter` silently ran the whole suite; KB still said compile errors exit 3), 10 notes — blocking fixed; notes taken: hash tests (`default` vs `0`, `3.1.0.0` vs `3.1`), ordering rows (`a1` < `b1`, `alpha` < `beta`, digit runs longer than a long), `1.2 3` parse, `RuntimeInfo` allocation note, PID in the KB manual run name, KB pointer in the Unity-exit failure message. Declined: a stronger `Platform` assertion (the suggested one compares the expression with itself); `SceneTemplateSettings.json` left to the owner
- After the round-1 fixes: `run-tests.sh EditMode` `PASS: 66 tests (total=66 passed=66 failed=0 skipped=0; Unity exit 0)`, `run-tests.sh PlayMode` `PASS: 1 tests (… Unity exit 0)`, zero-test filter `FAIL`, `--filter ""` and a missing filter value exit 2 (usage)
- Review round 2: reviewer (Claude, fresh context) + Codex (read-only) — 0 blocking, 3 notes — passed. Taken: KB wording of the exit-1 row. Declined: a whitespace-only `--filter` check — run with real Unity, `--filter " "` is a real filter (it matched the 11 cases whose names contain a space: `PASS: 11 tests`), not an empty one that runs the whole suite; the `Review` line is updated here

## Adaptations

- Worked in a git worktree of the task branch: the owner's Editor had the main checkout open (lock held), and batchmode needs an unlocked project. The XREAL SDK (gitignored) was first absent from the worktree, so the first runs compiled `SCS.XREAL` out; the owner then copied it in and all runs were repeated with it
- `run-tests.sh` is stricter than Step 5: PASS also needs `passed > 0` (a run of only skipped tests is not a pass) and Unity exit 0 even when the XML is clean; setup errors exit 2, test failures exit 1
- The rung-1 import passed `-buildTarget Android`: a fresh worktree `Library/` would otherwise start on the macOS standalone target, while the main checkout's active target is Android
- Step 3's in-Editor Test Runner demo was not shown: the owner was away; the headless runs above stand in until the owner opens the Test Runner
- KB correction: compile errors exit 1 (batchmode aborts before the runner starts), not 3 as the doc stated from the runner source
- `SCS-Unity-Project/AGENTS.md`: besides the reference-direction section, the scope summary now lists the new assemblies, and the layout line for `SCS.Core` says engine-free without "where possible" (ROADMAP section 2 rule 4)
- Owner correction after the first commit: fixed result paths with "delete the old XML first" were replaced by per-run files (`artifacts/test-runs/{platform}-{UTC timestamp}-{pid}.{xml,log}`, never deleted) and a provenance check (the file did not exist before launch; the XML `start-time` is not earlier than the launch). Logged in the mistake log (testing)
- `ProjectSettings/SceneTemplateSettings.json` appears untracked after Unity imports (Unity creates it); not committed here because `ProjectSettings/*` is Do-NOT-Modify. Owner to decide: commit it as a reviewed settings change or gitignore it
- Follow-up for the owner (root AGENTS.md is not changed by this block): "Key commands" says "no wrapper scripts or tests exist yet"; suggested line: "Tests: `tools/unity/run-tests.sh EditMode|PlayMode` (parses the results XML; details in headless-verification.md)"
