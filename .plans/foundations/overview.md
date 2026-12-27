# Plan: Foundations: SCS runs on the glasses, with tests and a device loop

**Status**: not-started
**Type**: technical
**Created**: 2026-12-24
**Target Date**: none
**Issue**: none
**Base branch**: master
**Plan branch**: plan/foundations
**Unattended**: not checked
**Roadmap**: [ROADMAP](../ROADMAP.md): milestone M0

## Outcome

**Before**: The Android 17 workarounds (glasses-network binding, Gradle flag, lens reset) have only been proven in throwaway sample apps. SCS has no scene, no build or deploy script, no test assembly, no logging and no permission handling. The owner cannot build SCS, put it on the glasses, or test its logic headlessly.
**After**: One command builds the SCS APK and one script deploys it over wireless adb. The app starts an XREAL session on the S25 + One Pro, and its logs prove the workarounds work inside SCS itself. EditMode and PlayMode tests run headlessly and their results are parsed. A logging facade, a device/session info collector and a dev-build debug HUD exist. Permissions and app lifecycle run through a tested state machine. The Unity line is decided (D1).
**Measure**: The TODO.md gate "SCS's own APK with the Android 17 workarounds…" is checked with logcat evidence. `tools/unity/run-tests.sh EditMode` and `PlayMode` report `total > 0, failed = 0`. `docs/measurements/first-device-run-{date}.md` exists with the full metadata (AGENTS.md constraint 2). D1 is recorded in DEV_SETUP section 2.
**Hypothesis**: Proving the device loop and the test loop first makes every later block verifiable at rungs 2–4 instead of by guesswork, and catches Android 17/XREAL regressions in SCS's own build before any feature depends on them.

## Objective

Deliver the M0 skeleton every later plan builds on: assemblies and test infrastructure, build and deploy scripts, the first SCS device run (closing the TODO gate), logging and device/session info, permissions and lifecycle, and the Unity line decision.

## Scope

### In Scope
- `SCS.Core`, `SCS.Runtime`, `SCS.Android` assemblies and the EditMode/PlayMode test assemblies, created with real first content
- `tools/unity/run-tests.sh` (XML-parsing test runner) and `tools/unity/build.sh`; `tools/device/` deploy, device-info and log scripts
- Editor build entry points (dev and release profiles) and a generated Bootstrap scene with a minimal XR rig, built only by `BootstrapSceneBuilder` with an `IBootstrapSceneContributor` extension point (ROADMAP convention 7)
- The assembly reference-direction rule (ROADMAP section 2) written into `SCS-Unity-Project/AGENTS.md`, and a "compiles without the XREAL SDK" check
- `RESEARCH.md` license rows for every dependency this plan adds, recorded before adding it (convention 9)
- First SCS APK on device: XREAL session, `SCS.NetBind` ordering, lens reset, a Wi-Fi-off and airplane-mode run, a network-traffic record, and a reusable device check list
- `ScsLog` facade with privacy levels, device/session info collector, dev-only head-locked debug HUD fed by the `HudLines` registry in `SCS.Core` (convention 8), and the project's single TextMeshPro Essentials import
- App state machine, permission flow (CAMERA before USB) behind a public permission API (`IPermissionGate`, `PermissionRequirements`, `XrealSettingsSetup.ManifestPermissions`) that later plans use, pause/resume and glasses unplug/replug behavior
- Decision D1 (Unity 6000.0.85f2 vs the current 6.3 LTS), based on a throwaway build

### Out of Scope
- The timebase, sensor interfaces, recorder and replay: `timebase-replay` plan
- Audio, ASR, vision and captions: later M1 plans
- Migrating to Unity 6.3 if D1 chooses it: added afterwards as its own owner-approved task (plan edit), because it touches `ProjectVersion.txt`, settings and the lock file
- Release signing, notices and distribution: `release-licensing` (outline)
- Control Glasses patching: local, never committed (DEV_SETUP 8a)

## Kill Criteria

- After the full diagnosis list in `docs/ai-knowledge/development/device-debugging.md` ("Android 17 glasses-link diagnosis"), on two separate cold starts, the SCS APK still cannot create an XREAL session (`Failed to create XREAL session`, or no `Loader init success`) with the documented workarounds. Stop and revisit the Android 17 approach with the owner (wait for an XREAL release, or a different binding strategy).
- On this machine, `tools/unity/run-tests.sh` cannot produce an NUnit results XML with `total > 0` in batchmode (license or batchmode failure that persists after the headless-verification doc's checks). Stop and switch the verification ladder to driving an open Editor with the Unity CLI; record the change in the KB.
- In the Bootstrap scene, content is not world-locked on device with either the legacy `TrackedPoseDriver` rig or the Input System fallback. Stop: the rig assumptions are wrong and need XREAL-specific setup research before any later plan builds on head pose.

## Verification Strategy

- Assemblies and test runner work → `tools/unity/run-tests.sh EditMode` and `PlayMode`, results XML parsed (`total > 0`, `failed = 0`), output pasted in task-01's status (rung 2, PlayMode smoke rung 3)
- Build is scripted and reproducible → `tools/unity/build.sh dev` and `release` exit 0 with a clean log (`error CS` absent); `aapt2 dump permissions` of both APKs recorded; the scene builder writes the gitignored generated scene, regenerates an equivalent scene on rerun, a throwaway contributor appears in it, and `git status` stays clean (task-02, rung 1 + artifact)
- A clone without the XREAL SDK compiles → `tools/unity/check-no-sdk-compile.sh` passes (task-02, rung 1)
- Licenses before dependencies → `RESEARCH.md` rows for `com.unity.xr.legacyinputhelpers` and the TMP font exist before the manifest change and the TMP import (task-02; reviewed in the diff)
- SCS runs on the glasses with the workarounds → device logcat shows `SCS.NetBind` `bindProcessToNetwork(...) -> true` before `Loader init success`, no `nr_leopard_mcu_id`, a `[SCS.XREAL] Lens dimming…` line; the owner confirms world-locked content and clear lenses on device (task-03, rungs 4 and 5; risk area: native interop, so a real device pass with no waiver)
- Offline rule (as amended, D2) → Wi-Fi-off and airplane-mode runs plus a `dumpsys netstats` per-UID record showing app traffic only on the glasses interface (task-03)
- Logging privacy → EditMode tests prove transcript-category messages are dropped outside dev builds and below debug level (task-04)
- Device/session info → EditMode tests on formatting; device log line with fingerprint, Control Glasses and XREAL SDK versions (task-04, rung 4)
- Debug HUD → `HudLinesTests` (EditMode) and a PlayMode test that a fake `IHudLineSource` registered from test code appears on the HUD; owner sees it head-locked in the glasses (task-04, rungs 3 and 5)
- Build info reaches the player → device `[SCS.Session]` line shows the XREAL package version and commit from the generated `Resources` asset, and `git status` is clean after a build (task-04, rung 4)
- Permissions and lifecycle → EditMode tests of every state transition and of `PermissionRequirements` ordering; a PlayMode test that a second registered permission is requested after CAMERA; device run showing CAMERA granted before the USB prompt and correct pause/resume/unplug states in logcat (task-05, rung 4; risk area: permissions, so a real device pass)
- Measurement convention exists → `docs/measurements/README.md` with the constraint-2 template, created before the first measurement file (task-03; reviewed in the diff)
- Unity line decided → decision record with build/run evidence from both editors in `docs/measurements/unity-line-{date}.md`, DEV_SETUP section 2 and RESEARCH updated (task-06, rung 4)
- Reviewed by fresh-context reviewer agents (Claude) and a cross-agent reviewer (Codex) on 2026-12-24 during the planning PR: 3 rounds; rounds 1–2 findings fixed and re-reviewed; round-3 findings fixed in a final pass that was not re-reviewed (3-round cap reached; see the planning PR summary)

## Phases

| Phase | Name | Tasks | Dependencies | Description |
|-------|------|-------|--------------|-------------|
| 1 | Loops | task-01, task-02 | None | Test infrastructure; build, scene and deploy scripts |
| 2 | First device run | task-03, task-04 | Phase 1 | SCS on the glasses; logging, device info, HUD |
| 3 | Lifecycle and editor line | task-05, task-06 | Phase 2 | Permissions and app states; Unity line decision |

## Task Summary

| Task Path | Title | Phase | Depends On | Blocks |
|-----------|-------|-------|------------|--------|
| phase-1/task-01-test-infrastructure | Assemblies and headless test infrastructure | 1 | — | phase-2/task-04-logging-and-session-info |
| phase-1/task-02-build-and-deploy | Build entry points, Bootstrap scene, deploy scripts | 1 | — | phase-2/task-03-first-device-run |
| phase-2/task-03-first-device-run | First SCS device run with the Android 17 workarounds | 2 | phase-1/task-02-build-and-deploy | phase-3/task-05-permissions-and-lifecycle, phase-3/task-06-unity-line-decision |
| phase-2/task-04-logging-and-session-info | Logging facade, device/session info, debug HUD | 2 | phase-1/task-01-test-infrastructure | phase-3/task-05-permissions-and-lifecycle |
| phase-3/task-05-permissions-and-lifecycle | App state machine, permissions, pause/resume | 3 | phase-2/task-03-first-device-run, phase-2/task-04-logging-and-session-info | — |
| phase-3/task-06-unity-line-decision | Unity line decision (D1) | 3 | phase-2/task-03-first-device-run | — |

## Branch Convention

Plan branch: `plan/foundations`, cut from `origin/master` when this plan starts (the plan files are already on `master` after the planning PR; ROADMAP section 7). Task branches: `task/foundations/{task-path}`, cut from the plan branch tip and merged back (`--no-ff`) after review and the owner's OK. One PR, plan branch to `master`, at completion (plan-lifecycle.md sections 6 and 8).

## Key Files

| File/Directory | Relevance |
|----------------|-----------|
| `SCS-Unity-Project/AGENTS.md` | Planned assembly layout, native bridge pattern, XREAL runtime facts |
| `SCS-Unity-Project/Assets/SCS/Editor/ProjectSettingsSetup.cs` | Reviewed settings; build scripts call it before building |
| `SCS-Unity-Project/Assets/SCS/XREAL/Editor/XrealSettingsSetup.cs` | XREAL loader on Android, Support Multi Resume off; task-05 adds manifest permissions here |
| `SCS-Unity-Project/Assets/SCS/XREAL/Runtime/LensDimmingReset.cs` | Lens reset proven for the first time in SCS by task-03 |
| `SCS-Unity-Project/Assets/Plugins/Android/ScsGlassesNet.androidlib/` | Glasses-network binding (`SCS.NetBind`) proven by task-03 |
| `SCS-Unity-Project/Assets/Plugins/Android/gradleTemplate.properties` | `android.uniquePackageNames=false` for the XREAL AARs |
| `SCS-Unity-Project/Packages/manifest.json` | test-framework 1.6.0 already present; task-02 may declare `com.unity.xr.legacyinputhelpers` explicitly at its locked version |
| `docs/ai-knowledge/development/headless-verification.md` | Test commands, exit codes, zero-test trap; updated with first-run facts |
| `docs/ai-knowledge/development/device-debugging.md` | Wireless adb, logcat, Android 17 diagnosis; gains the device check list |
| `tools/unity/run-tests.sh` | Test runner, `EditMode`/`PlayMode` (task-01); every later block's rung-2/3 command |
| `tools/unity/build.sh` | `build.sh dev|release` (task-02) |
| `tools/unity/check-no-sdk-compile.sh` | SDK-less compile check (task-02); re-run by blocks that touch XREAL references |
| `tools/device/deploy.sh` | Confirmed install over wireless adb (task-02) |
| `tools/device/device-info.sh` | Read-only device/version facts (task-02) |
| `tools/device/logcat.sh` | Tag-filtered logcat, live or `-d` dump (task-02) |
| `tools/device/check-session.sh` | PASS/FAIL check of the XREAL session start in a log (task-03); part of the device check list |
| `docs/measurements/README.md` | Naming and the constraint-2 metadata template for every measurement file (task-03) |
| `SCS-Unity-Project/Assets/Scenes/Generated/Bootstrap.unity` | Generated, gitignored build artifact (task-02; ROADMAP convention 7); never committed |

### Public API this plan provides to later plans

| API | Where | Created by |
|-----|-------|-----------|
| `ScsLog`, `LogLevel`, `LogCategory`, `ILogSink` | `SCS.Core/Logging/` | phase-2/task-04-logging-and-session-info |
| `HudLines`, `IHudLineSource` (HUD lines from any assembly) | `SCS.Core/Diagnostics/` | phase-2/task-04-logging-and-session-info |
| `IDeviceInfoProvider`, `DeviceInfo`, `BuildInfo` | `SCS.Core/Diagnostics/`, `SCS.Runtime/Diagnostics/` | phase-2/task-04-logging-and-session-info |
| `ProductVersion` | `SCS.Core/Versioning/` | phase-1/task-01-test-infrastructure |
| `IBootstrapSceneContributor`, `BootstrapSceneContext` (add objects to the Bootstrap scene) | `SCS.Editor/Build/` | phase-1/task-02-build-and-deploy |
| `IPermissionGate`, `PermissionRequirements`, `XrealSettingsSetup.ManifestPermissions` (request and declare permissions) | `SCS.Core/Permissions/`, `SCS.XREAL.Editor` | phase-3/task-05-permissions-and-lifecycle |
| `AppStateMachine`, `AppState` | `SCS.Core/App/` | phase-3/task-05-permissions-and-lifecycle |
| `AppStateHost` (read-only current app state + main-thread `Changed`; single writer `AppController` enforced by a `ClaimWriter()` token; lower assemblies wait on `Running` through it) | `SCS.Core/App/` | phase-3/task-05-permissions-and-lifecycle |
| Direct package declarations `com.unity.xr.core-utils` 2.6.0, `com.unity.xr.management` 4.6.1 (SDK-less clones still resolve them) | `Packages/manifest.json` | phase-1/task-02-build-and-deploy |
| `XrealSessionState` (is the XREAL session up?) | `SCS.XREAL/Session/` | phase-3/task-05-permissions-and-lifecycle |
| Assembly references: `SCS.Editor` → `SCS.Core`, `SCS.Runtime` (task-04); `SCS.Runtime` → gated `SCS.XREAL`, `Unity.XR.Management` with `versionDefines` → `SCS_XREAL` (task-05); `SCS.XREAL` → `SCS.Core` (task-05) | `.asmdef` files | Later plans must not re-add these references |

## Defects

| Defect Task | Title | Severity | Found During | Blocks |
|-------------|-------|----------|--------------|--------|

## Open Questions

- Does Unity's legacy `TrackedPoseDriver` (`com.unity.xr.legacyinputhelpers`, already resolved transitively at 2.1.12) drive the camera from XREAL head pose with the legacy input handler (`activeInputHandler: 0`)? Provisional: yes, through the XR input subsystem. If task-03 shows otherwise, add `com.unity.inputsystem` (current version and license checked at that time) and use the Input System `TrackedPoseDriver`.
- Does Unity's Build And Run auto-launch (an `adb shell am start`) enter the glasses session? Provisional: unverified, so `deploy.sh` installs only and the owner launches from Control Glasses; task-03 tries `am start` once and records the result.
- How should build-time versions (XREAL package version, git commit) reach the runtime? Decided (2026-12-24 review): a build preprocessor generates a `BuildInfoAsset` (`ScriptableObject`) under the gitignored `Assets/SCS/Generated/Resources/`, the player reads it with `Resources.Load`, and a postprocessor deletes it. A `StreamingAssets` JSON was rejected: unreadable with `System.IO` inside the APK, and it leaves untracked `.meta` files (task-04).
- Can the Wi-Fi-off check be observed without wireless adb? Provisional: yes, by reading the device's logcat buffer after Wi-Fi reconnects (`adb logcat -d`), with a larger buffer if the owner approves (task-03).
- Is a TextMeshPro Essentials import needed for the HUD in batchmode? Provisional: yes, once, and only here (convention 8). Import it in the Editor UI (the batchmode import is asynchronous and was unreliable in the scratch project) and commit the assets with their `.meta` files; the font license row is recorded in `RESEARCH.md` beforehand by task-02 (convention 9).

## Decisions

| Date | Decision | Reason |
|------|----------|--------|
| 2026-12-24 | Bootstrap rig uses XR Core Utils `XROrigin` with the legacy `TrackedPoseDriver` and no XR Interaction Toolkit | Avoids adding XRI, Input System and hand-tracking samples for a captioning app that needs only head pose; the fallback is recorded under Open Questions |
| 2026-12-24 | `deploy.sh` never installs without an explicit owner confirmation, and never runs `adb tcpip`/`adb usb` | AGENTS.md constraint 12 |
| 2026-12-24 | A Unity 6.3 migration, if chosen, becomes its own task | Keeps task-06 a spike with kill criteria (fallback: stay on 6000.0.85f2); editor changes are separate reviewed commits |
| 2026-12-24 | The Bootstrap scene is extended only through `IBootstrapSceneContributor` classes, and the scene itself is a gitignored build artifact regenerated by every build | One builder, no patched scenes, no scene YAML merges when plan branches meet, no `EditorBuildSettings` churn (ROADMAP convention 7; planning review round 2) |
| 2026-12-24 | Each block that adds an asmdef reference owns that `.asmdef` edit (task-04: `SCS.Editor`; task-05: `SCS.Runtime`, `SCS.XREAL`) | ROADMAP section 2; review round 2 found unowned references |
| 2026-12-24 | `AppController` is created at runtime by `ScsBootstrap`, not by a new scene contributor | `ScsBootstrap` is already installed by task-04's contributor; one fewer scene object to keep in sync |
| 2026-12-24 | HUD lines, permissions and (later) the event sink are registries/interfaces in `SCS.Core` | Keeps assembly references one-way (ROADMAP section 2; planning review) |
| 2026-12-24 | License rows for `legacyinputhelpers` and the TMP font are recorded by task-02 (phase 1) | AGENTS.md constraint 4 requires them before adding; `RESEARCH.md` belongs to task-03 in phase 2 (planning review) |
| 2026-12-24 | D1 compares 6000.0.85f2 with 6.3 LTS only; 6000.7 LTS is excluded | Newest line, not XREAL-listed, and 6.3 is supported past the demo (task-06) |
| 2026-12-24 | `AppStateHost` in `SCS.Core` exposes the app state to `SCS.XREAL`/`SCS.Android`/`SCS.Replay` dev drivers | They may reference `SCS.Core` only; without it they would need a forbidden `SCS.Runtime` reference (planning review round 3) |
| 2026-12-24 | task-02 declares `com.unity.xr.core-utils` and `com.unity.xr.management` directly at their locked versions, with license rows | Both arrive today only through the gitignored XREAL package, so an SDK-less clone would not compile; `xr.management` is declared in phase 1 because `Packages/*` and `RESEARCH.md` belong to task-06 in phase 3 (planning review round 3) |
| 2026-12-24 | Owner approved the generated-artifact exception: gitignored generated build artifacts (`SCS-Unity-Project/Assets/Scenes/`, `SCS-Unity-Project/Assets/SCS/Generated/`) are allowed; root AGENTS.md constraint 6 says so | Generated scenes and build info are rebuilt by the build script and never merged by hand; task-01's `SCS-Unity-Project/AGENTS.md` note only points to the rule |
| 2026-12-24 | Round-4 review: `AppStateHost`'s single writer is enforced by a `ClaimWriter()` token held by `AppController` (second claim throws, internal test reset), not only by convention | Claude round-4 note (cross-assembly writer could not otherwise be restricted) |

## Risks

- Batchmode license or lock problems block headless tests → the headless-verification doc's checks; kill criterion 2
- A Unity build regenerates or reorders `ProjectSettings/*` → every settings change is called out in the task report (AGENTS.md "Things to Avoid" 3), and settings are changed only through `ProjectSettingsSetup`/`XrealSettingsSetup`
- The Android 17 workarounds behave differently inside SCS than in the samples (manifest merge order, provider authority) → task-03 checks the merged manifest with `aapt2 dump xmltree`, and runs the diagnosis list
- Wireless adb drops during device tests → `tools/device/` scripts detect a missing device and print the mDNS/`dns-sd` recovery steps from the KB
- PlayMode tests in the Editor with the Android target and XR loader configured behave unexpectedly → the PlayMode smoke test runs without XR; XR-dependent behavior is verified on device

## Success Criteria

- [ ] `tools/unity/run-tests.sh EditMode` and `PlayMode` report `total > 0`, `failed = 0`
- [ ] `tools/unity/build.sh dev|release` produce APKs; `aapt2` permissions recorded
- [ ] `tools/unity/check-no-sdk-compile.sh` passes; the reference-direction rule is in `SCS-Unity-Project/AGENTS.md`
- [ ] License rows recorded in `RESEARCH.md` before each dependency was added
- [ ] TODO.md gate "SCS's own APK with the Android 17 workarounds…" checked with logcat evidence
- [ ] Wi-Fi-off and airplane-mode runs and the per-UID traffic record are in `docs/measurements/first-device-run-{date}.md`
- [ ] Device check list in `device-debugging.md`, reusable after any SDK, Control Glasses, firmware or Android update
- [ ] `ScsLog` privacy gating, device/session info, `HudLines` and the HUD tested (EditMode/PlayMode) and seen on device
- [ ] App state machine and permission API tested; CAMERA-before-USB order and pause/resume/unplug behavior recorded from the device; the permission API documented for later plans
- [ ] D1 decided and recorded (DEV_SETUP section 2, RESEARCH, ROADMAP D1 row)
- [ ] All tests pass
- [ ] Required KB / documentation updates are complete or explicitly marked not needed
- [ ] No regressions in existing functionality (settings scripts, lens reset, network binding)

## References

- **Related plans**: [ROADMAP](../ROADMAP.md); next: [`timebase-replay`](../timebase-replay/overview.md)
- **Design / spec docs**: [TECHNICAL_DESIGN](../../TECHNICAL_DESIGN.md), [DEV_SETUP](../../DEV_SETUP.md) sections 2, 8a, 11, [RESEARCH](../../RESEARCH.md) hardware gates and Unity versions, [TODO](../../TODO.md) section 0
- Concept links in the task files were checked on 2026-12-24
