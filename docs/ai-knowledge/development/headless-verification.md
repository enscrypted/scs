---
last_updated: 2026-12-27
owner: maintainer
scope: Verifying the Unity project without the GUI (batchmode compile, tests, exit codes, Editor lock, license, offline APK check, YAML merge)
---

# Headless Unity verification

Context: batchmode, -runTests, run-tests.sh, EditMode, PlayMode, NUnit XML, exit codes, zero tests, -quit, UnityLockfile, stale lock, SIGILL, Unity CLI, Personal license, aapt2, INTERNET permission, UnityYAMLMerge.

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
- **Intermittent shutdown crash on plain imports**: 5 rung-1 imports (`-quit` without `-runTests`) compiled cleanly (no `error CS`), logged `Batchmode quit successfully invoked`, then exited `132` (SIGILL during shutdown) and left a stale lock. The macOS crash reports show different Mono/native stacks; one (`HierarchyProperty.SetSearchFilter` → `mono_class_from_name_case`) matches a GUI-session crash from 2026-12-24, before this block's code existed. The crashes came in two bursts, each while another heavy process ran beside batchmode (the GUI Editor on another checkout; a headless Chrome job). A controlled comparison afterwards (10 imports each, every one forced to recompile, outside the sandbox, SDK present) had 0 crashes for the unchanged `master` code, 0 for a copy with this block's code and 0 for the task branch, and every one of the following 36 plain imports exited `0`. No `-runTests` run has crashed. Cause unknown; not reproducible on demand. Until it is explained, judge a rung-1 import by its log (no `error CS`, `Batchmode quit successfully invoked`) as well as its exit code, and avoid running batchmode beside another Editor or heavy job (`foundations` `phase-1/task-02-build-and-deploy` relies on import exit codes).
- **Run times** (wall clock, whole script, warm `Library/`): EditMode (61 tests) 3–4 s, PlayMode (1 test) 3–4 s. The first import into an empty `Library/` (280 assets, compile 3.1 s) took 9 s in total.

## When the Editor is open: Unity CLI

The standalone Unity CLI (`unity`) can drive a running Editor: `unity command test run --wait --timeout 1200` exits 8 on failing tests, `unity command script recompile --wait` exits 6 on a compile failure, and 14 means timeout ([Unity CLI editor/project commands](https://docs.unity.com/en-us/unity-cli/reference/editor-project-commands)). Install it with `UNITY_CLI_SKIP_SETUP=1` so it does not auto-configure agents and plugins. Its `script eval` runs arbitrary C# in the Editor and cannot be disabled, only hidden from `unity mcp` with `--exclude-tools` ([Unity CLI security](https://docs.unity.com/en-us/unity-cli/unity-cli-security)). Not installed or adopted yet.

## Offline check of an APK

- Manifest: record `aapt2 dump permissions <apk>` (Android SDK build-tools bundled with the Unity Android module) for every build that is tested. `android.permission.INTERNET` is allowed: the XREAL SDK adds it and needs it for its socket to the glasses' USB-Ethernet link (root `AGENTS.md` constraint 1, amended 2026-12-24). What matters is that the app sends no traffic except on the glasses link and does no off-device processing.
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

Last Updated: 2026-12-27
