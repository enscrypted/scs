---
last_updated: 2026-12-28
owner: maintainer
scope: Verifying the Unity project without the GUI (batchmode compile, tests, exit codes, Editor lock, license, offline APK check, YAML merge)
---

# Headless Unity verification

Context: batchmode, -runTests, exit 132, SIGILL shutdown crash, Pi-hole, cdp.cloud.unity3d.com, Analytics DataDispatcher, run-tests.sh, EditMode, PlayMode, NUnit XML, exit codes, zero tests, -quit, UnityLockfile, stale lock, SIGILL, Unity CLI, Personal license, aapt2, INTERNET permission, UnityYAMLMerge.

## Overview

How an agent verifies Unity work without pressing Play, and how to read the results honestly. Rungs refer to the verification ladder in the root `AGENTS.md`. Rungs 1–3 were first run on this project on 2026-12-27 (`foundations` `phase-1/task-01-test-infrastructure`); the observations are in [First-run facts](#first-run-facts-2026-12-27). The Android player-test command and the Unity CLI have not been run yet.

## Preconditions

- **Editor**: 6000.0.85f2 with Android Build Support (see `DEV_SETUP.md`). Set `UNITY` to `<Hub installs location>/6000.0.85f2/Unity.app/Contents/MacOS/Unity`.
- **License**: Unity Personal is activated only by signing in to Unity Hub; command-line serial and manual `.alf`/`.ulf` activation do not apply to Personal ([Unity: manage your license through the command line](https://docs.unity.com/en-us/engine/6000.7/manual/get-started/install-and-upgrade/licenses-and-activation/managing-your-unity-license)). Batchmode on the same macOS user then works per community reports, not per explicit Unity docs (unverified). Consequence: no Unity in GitHub-hosted CI; Unity verification is local.
- **Project lock**: batchmode cannot open a project the GUI Editor has open. Check `SCS-Unity-Project/Temp/UnityLockfile`; if it exists, close the Editor or drive the running Editor through the Unity CLI (below).
- **Tests need assemblies**: tests cannot reference `Assembly-CSharp`; test code lives in test `.asmdef`s referencing the Test Framework (`com.unity.test-framework` 1.6.0, the editor-bundled line, is in `Packages/manifest.json`) ([Test Framework: create a test assembly](https://docs.unity3d.com/Packages/com.unity.test-framework@1.4/manual/workflow-create-test-assembly.html)). This project has `SCS.Tests.EditMode` and `SCS.Tests.PlayMode` (`SCS-Unity-Project/AGENTS.md`, assembly reference direction).

## Running tests: `tools/unity/run-tests.sh`

Rungs 2 and 3 use the script, never a bare Unity call:

```sh
export UNITY="<Hub installs location>/6000.0.85f2/Unity.app/Contents/MacOS/Unity"
tools/unity/run-tests.sh EditMode                    # rung 2
tools/unity/run-tests.sh PlayMode                    # rung 3 (Editor PlayMode, no XR)
tools/unity/run-tests.sh EditMode --filter SCS.Tests.EditMode.Versioning   # passed to -testFilter
```

It refuses to start without `UNITY` or while `SCS-Unity-Project/Temp/UnityLockfile` exists (and says whether a process holds the lock or it is stale), runs Unity without `-quit` (`-nographics` for EditMode only), and judges the run from the XML. Every run writes its own files, `artifacts/test-runs/{editmode|playmode}-{UTC timestamp}-{pid}.{xml,log}` at the repo root, which are never overwritten or deleted (prune the gitignored folder by hand when it grows). Before reading the counts it checks that the XML belongs to this run: the file did not exist before launch, and its `<test-run start-time>` (UTC) is not earlier than the launch time. Output and exit status:

| Script exit | Printed | Meaning |
|---|---|---|
| 0 | `PASS: N tests (total=… passed=… failed=0 skipped=…; Unity exit 0)` | `total > 0`, `passed > 0`, `failed = 0` and Unity exit 0 |
| 1 | `FAIL: …` | Failures, no test executed, a missing, foreign (`not from this run`) or unreadable XML, or a non-zero Unity exit even with a clean XML |
| 2 | `usage:` / `error:` | Bad arguments, `UNITY` unset or not executable, project locked |

Shared helpers (locate Unity, lock check, artifacts folder) are in `tools/unity/unity-env.sh`, which later scripts source. Report the printed counts, not just "tests pass".

## Commands

```bash
P="$PWD/SCS-Unity-Project"; mkdir -p artifacts          # artifacts/ is gitignored
RUN=$(date -u +%Y%m%dT%H%M%SZ)-$$   # one name per run (time + shell PID): never reuse a results path (run-tests.sh does this for rungs 2-3)

# Rung 1: import + compile (also creates .meta files for new assets)
"$UNITY" -batchmode -nographics -quit -projectPath "$P" -logFile artifacts/import.log

# Rung 2: EditMode tests. Do NOT pass -quit: the runner exits by itself
"$UNITY" -batchmode -nographics -projectPath "$P" -runTests -testPlatform EditMode \
  -testResults "$PWD/artifacts/editmode-$RUN.xml" -logFile "artifacts/editmode-$RUN.log"

# Rung 3: PlayMode tests in the Editor (omit -nographics if rendering is involved)
"$UNITY" -batchmode -projectPath "$P" -runTests -testPlatform PlayMode \
  -testResults "$PWD/artifacts/playmode-$RUN.xml" -logFile "artifacts/playmode-$RUN.log"

# Player tests on the phone (builds and installs a player: ask first, see root constraint 12)
"$UNITY" -batchmode -projectPath "$P" -runTests -testPlatform Android -buildTarget Android \
  -testResults "$PWD/artifacts/device-$RUN.xml" -playerHeartbeatTimeout 600 -logFile "artifacts/device-$RUN.log"
```

Other runner options: `-testFilter`, `-testCategory`, `-assemblyNames`, `-runSynchronously` (EditMode), `-orderedTestListFile`, `-testSettingsFile`, `-randomOrderSeed`, `-retry`, `-repeat` ([Test Framework 1.4 command line](https://docs.unity3d.com/Packages/com.unity.test-framework@1.4/manual/reference-command-line.html)). An Android build needs an Editor build script invoked with `-executeMethod` (none exists yet).

## Exit codes and the zero-test trap

From the Test Framework source (`Executer.cs` in 1.4.6, [mirror](https://github.com/needle-mirror/com.unity.test-framework)), not from its docs: `0` ok, `2` tests failed, `3` run error, `4` platform not found. These apply once the runner is running: compile errors abort batchmode earlier, during the import, with exit `1` and no results XML (see [First-run facts](#first-run-facts-2026-12-27)). A run in which **no test executed also exits 0**, so a typo in `-testFilter` or a missing test assembly looks like a pass. Always parse the NUnit XML:

```sh
xml=artifacts/test-runs/editmode-<run>.xml   # the file the run itself named
total=$(sed -n 's/.*<test-run [^>]*total="\([0-9]*\)".*/\1/p' "$xml" | head -n 1)
failed=$(sed -n 's/.*<test-run [^>]*failed="\([0-9]*\)".*/\1/p' "$xml" | head -n 1)
if [ -n "$total" ] && [ "$total" -gt 0 ] && [ "${failed:-1}" -eq 0 ]; then
  echo "PASS: $total tests"; else echo "FAIL: total=${total:-missing} failed=${failed:-missing}"; fi
```

Report the counts, not just "tests pass". Rung 1 also needs a clean log: search `artifacts/import.log` for `error CS` and `Scripts have compiler errors`.

## First-run facts (2026-12-27)

Single observations from `foundations` `phase-1/task-01-test-infrastructure`, not benchmarks: an Apple silicon Mac on macOS 15.3, Unity 6000.0.85f2, Test Framework 1.6.0, active target Android, a git worktree of the project, run by an agent, first inside a command sandbox and then outside it; Unity's cloud endpoints were unreachable in both cases (`Curl error 7`). The test runs were repeated with the XREAL SDK present, with the same results.

- **Exit codes seen**: passing run `0` (`Exiting with code 0 (Ok). Run completed.`); a failing test `2` (`Exiting with code 2 (Failed)`); **no test executed `0`** (`Exiting with code 0 (Ok). No tests were executed.`, XML `result="Passed" total="0"`); **compile errors `1`, not `3`**: batchmode aborts during the import (`Aborting batchmode due to failure: Scripts have compiler errors.`) before the test runner starts, so no results XML is written. The runner's own codes (`Executer.cs` in 1.6.0: `Ok=0, Failed=2, RunError=3, PlatformNotFound=4`, with "no test executed" mapped to `Ok`) apply only once the runner is running.
- **`-quit` with `-runTests`**: exit `0`, no results XML, no test ran (Unity quit right after the import). The zero-test trap and the `-quit` trap both look like a pass by exit code; the XML check catches both.
- **Licensing**: batchmode worked on the same macOS user as the signed-in Hub, with no extra activation. The log shows `[Licensing::Module] Error: Access token is unavailable; failed to update` (network blocked) followed by `Successfully resolved entitlement details`; the error did not stop the run.
- **Stale lock files**: an aborted run (compile errors) and a crashed run leave `Temp/UnityLockfile` behind with no process holding it; the next run refuses to start until it is deleted (`run-tests.sh` reports it as stale).
- **Intermittent shutdown crash (exit `132`)**: 5 rung-1 imports compiled cleanly, logged `Batchmode quit successfully invoked`, then exited `132` (SIGILL during shutdown) and left a stale lock; a controlled comparison afterwards had 0 crashes in 30 forced-recompile imports. Root-caused on 2026-12-28: see [Shutdown crash: root cause](#shutdown-crash-root-cause-2026-12-28). (An earlier note here called the 2026-12-24 crash a GUI session; its report runs `NoGraphicsMain`, i.e. batchmode.)
- **Run times** (wall clock, whole script, warm `Library/`): EditMode (61 tests) 3–4 s, PlayMode (1 test) 3–4 s. The first import into an empty `Library/` (280 assets, compile 3.1 s) took 9 s in total.

## Shutdown crash: root cause (2026-12-28)

**What happens.** Unity's own Editor usage analytics posts to `config.uca.cloud.unity3d.com` and `cdp.cloud.unity3d.com` during every batchmode run. On this network a Pi-hole DNS blocker answers `0.0.0.0` for both hosts, so each request fails at once (`Curl error 7: Failed to connect to … after 1 ms`). When the second (cdp) request is still being handled as the Editor starts shutting down, Unity's analytics dispatcher recurses without bound on a background worker thread, and the process dies with `EXC_CRASH (SIGILL)`, exit `132`. It is an engine bug triggered by the instant connection failure; no SCS code or package is involved.

**Evidence** (macOS crash reports in `~/Library/Logs/DiagnosticReports/Unity-*.ips`, parsed as JSON; Unity logs under `artifacts/`):

- All 11 Unity crash reports on this machine (2026-12-23 to 2026-12-28) are batchmode runs (`NoGraphicsMain`) whose main thread is in the quit path (`Application::CoreShutdown` → `EditorApplicationProxy::Internal_EditorApplicationQuit`, 9 of 9 symbolized reports). The main thread's top frames differ every time (JIT, `strcmp`, `bzero`, GC), its saved ESR is a stale syscall or page fault, and `termination.byProc` is Unity itself: the main thread is a bystander.
- In all 9 symbolized reports one `Background Job.Worker` thread is in `UnityEngine::Analytics::DataDispatcher` running the cycle `HandlePostRequestDone` → `RequestToProcessDispatcherState` → `HandleDispatcherProcessingStep` → `WebRequestRestClient::Abort` → `HandlePostRequestDone` …, at least 127 cycles deep and cut off at the crash reporter's 511-frame limit: a runaway recursion (aborting the request at shutdown fires its completion callback, which re-runs the dispatcher, which aborts again). The other 2 reports carry no symbols.
- Across the 30 batchmode logs on disk, every run has exactly two curl errors (config, then cdp). All 4 crashed runs logged the cdp error **after** `Batchmode quit successfully invoked`; all 26 clean runs logged it **before**. The window is a few milliseconds wide, which is why crashes come in bursts and short runs (warm plain imports, the SDK-less check) are exposed while longer runs (builds, tests) have so far always finished the request before quitting.
- `dscacheutil -q host -a name cdp.cloud.unity3d.com` → `0.0.0.0` (from the local Pi-hole DNS server); `packages.unity.com` resolves normally.

**Network A/B (2026-12-28, same machine, outside the agent sandbox).** On a Wi-Fi network without the DNS blocker (DNS 1.1.1.1; `cdp.cloud.unity3d.com` resolved to a real address and answered HTTP 200 in about 0.2 s), 21 runs of the most exposed kind (5 `check-no-sdk-compile.sh` runs with fresh copies, 1 warm-up and 15 warm plain imports) all exited `0` and wrote no crash report. No `Curl error 7` appeared; instead 11 of the 21 runs logged `Curl error 42: Callback aborted` (9) or `Curl error 23` (2) **after** `Batchmode quit successfully invoked`: Unity aborting a live analytics request at shutdown, the same timing that crashed every time under the blocker (4 of 4). So aborting an in-flight request that is still connecting or sending is handled; the runaway recursion needs a request that has already failed to connect. Small samples, not a rate measurement.

**Not proven.** The crash was not reproduced on demand: about 40 plain imports right after the analytics finding were all clean, including runs with `-diag-send-analytics-events-immediately`. Neither the EditorPrefs keys `EnableEditorAnalytics`/`EnableEditorAnalyticsV2` = 0 nor `submitAnalytics: 0` in a project copy stopped the two requests (Editor analytics cannot be turned off on Unity Personal), so there is no in-Editor switch to flip for an A/B test. The step from the stack overflow on the worker thread to a SIGILL attributed to the main thread happens inside Unity's and Mono's signal handling and was not traced.

**Mitigations.** (1) Allow `config.uca.cloud.unity3d.com` and `cdp.cloud.unity3d.com` for the development Mac in the DNS blocker (or work on a network without it), so the requests get a real answer (dev-time Editor telemetry; root constraint 1 allows network for dev tools, never for the app). Supported by the network A/B above (0 crashes in 21 runs, 11 of them with a request aborted at shutdown). The agent command sandbox also blocks Unity's network, so runs inside it still fail to connect: run batchmode outside the sandbox to benefit. (2) Chosen for this project (the owner keeps the DNS blocker): `tools/unity/unity-env.sh` `scs_is_analytics_shutdown_crash <exit> <log>` matches exactly this signature (exit `132`, `Batchmode quit successfully invoked`, no `error CS`, and `Curl error 7: Failed to connect to cdp.cloud.unity3d.com` after the quit line). `build.sh` and `check-no-sdk-compile.sh` re-run on a match, up to `SCS_SHUTDOWN_CRASH_MAX_ATTEMPTS` = 3 runs in total (a new run for builds; the same copy for the check), print a `NOTE` per crash, list the crashed logs in the result, and fail if the last run crashes too. Three runs because the crash came at most twice in a row in the 2026-12-28 burst; three in a row would still fail, visibly. Any other exit `132` still fails at once. `run-tests.sh` has no re-run (no test run has crashed; the runner exits by itself). For a manual rung-1 import, apply the same rule by hand.

## When the Editor is open: Unity CLI

The standalone Unity CLI (`unity`) can drive a running Editor: `unity command test run --wait --timeout 1200` exits 8 on failing tests, `unity command script recompile --wait` exits 6 on a compile failure, and 14 means timeout ([Unity CLI editor/project commands](https://docs.unity.com/en-us/unity-cli/reference/editor-project-commands)). Install it with `UNITY_CLI_SKIP_SETUP=1` so it does not auto-configure agents and plugins. Its `script eval` runs arbitrary C# in the Editor and cannot be disabled, only hidden from `unity mcp` with `--exclude-tools` ([Unity CLI security](https://docs.unity.com/en-us/unity-cli/unity-cli-security)). Not installed or adopted yet.

## Offline check of an APK

- Manifest: record `aapt2 dump permissions <apk>` (Android SDK build-tools bundled with the Unity Android module) for every build that is tested. `android.permission.INTERNET` is allowed and required: the XREAL SDK needs it for its socket to the glasses' USB-Ethernet link (root `AGENTS.md` constraint 1, amended 2026-12-24). The XREAL AARs do not declare it and Unity adds it only to Development Builds, so `ProjectSettingsSetup` sets Internet Access to Require (`forceInternetPermission`; [build and deploy](./build-and-deploy.md)). A build without `INTERNET` cannot reach the glasses. What matters is that the app sends no traffic except on the glasses link and does no off-device processing.
- Behavior: run a session with the phone in airplane mode (glasses still attached). Toggling airplane mode from the Mac (`adb shell cmd connectivity airplane-mode enable`) is a settings change: ask first.

## Unity YAML merges

`.gitattributes` maps Unity YAML to the `unityyamlmerge` driver. Define it in **local** git config only, because the path depends on where the editor is installed (Smart Merge ships at `Unity.app/Contents/Tools/UnityYAMLMerge`; [Unity Smart Merge](https://docs.unity.com/en-us/engine/6000.0/manual/get-started/project-configuration/version-control/smart-merge)):

```sh
git config merge.unityyamlmerge.name "Unity SmartMerge"
git config merge.unityyamlmerge.driver "'<editor>/Unity.app/Contents/Tools/UnityYAMLMerge' merge -h -p --force %O %B %A %A"
git config merge.unityyamlmerge.recursive binary
```

The driver line is a community pattern, not an official snippet. Without it git uses its normal text merge. Either way, agents stop and ask on a conflict in `.unity`/`.prefab`/`.asset`.

## Related Documentation

- [Device debugging](./device-debugging.md): wireless adb, logcat, profiler, Control Glasses launch
- [DEV_SETUP.md](../../../DEV_SETUP.md): editor install and version decision
- [TECHNICAL_DESIGN.md](../../../TECHNICAL_DESIGN.md): what the tests should eventually cover

Last Updated: 2026-12-28
