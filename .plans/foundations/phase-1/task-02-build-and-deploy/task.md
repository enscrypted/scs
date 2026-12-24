# Task: Build entry points, Bootstrap scene, deploy scripts

**Plan**: Foundations: SCS runs on the glasses, with tests and a device loop (foundations)
**Phase**: 1
**Task ID (phase-local)**: task-02
**Task Path**: phase-1/task-02-build-and-deploy
**Depends On**: None
**Issue**: none
**Milestone**: M0 ([ROADMAP section 1](../../../ROADMAP.md#1-product-goal-and-milestones))
**Verification rung required**: 1 (clean batchmode import/compile and build), plus a built APK whose permissions are recorded. Installing on the phone happens only with the owner's OK; the device run itself is task-03
**Revisit before executing**: none

## Objective

Make the SCS APK buildable with one command (dev and release profiles) from an Editor build script. Add an Editor script that generates the Bootstrap scene with a minimal XR rig, and add `tools/device/` scripts that deploy over wireless adb and collect device information read-only.

## Why it matters

Every device rung (4) from now on starts with "build it, put it on the phone". Scripting that loop makes builds reproducible, keeps Unity settings changes out of hand-edited YAML (constraint 7), and turns installs into an explicit, owner-confirmed step (constraint 12). The Bootstrap scene is the first SCS scene; later plans add their components to it through the same builder.

## Concepts you will learn

- **Unity's Android build pipeline**: Unity compiles C# to IL, and IL2CPP converts it to C++ that the NDK compiles to `libil2cpp.so` for ARM64. Unity then generates a Gradle project (`unityLibrary` + `launcher`) that the Android Gradle Plugin (AGP 9.1.1 / Gradle 9.3.1 here) builds into an APK, merging manifests and `.androidlib`/AAR plug-ins. Links: [Build for Android](https://docs.unity3d.com/6000.0/Documentation/Manual/android-BuildProcess.html), [IL2CPP](https://docs.unity3d.com/6000.0/Documentation/Manual/scripting-backends-il2cpp.html).
- **`-executeMethod` and `BuildPipeline.BuildPlayer`**: batchmode can call any static Editor method, so builds become code you can review. `BuildPlayerOptions` holds the scenes, target, output path and options such as `Development`. Links: [BuildPipeline.BuildPlayer](https://docs.unity3d.com/6000.0/Documentation/ScriptReference/BuildPipeline.BuildPlayer.html), [command-line arguments](https://docs.unity3d.com/6000.0/Documentation/Manual/EditorCommandLineArguments.html).
- **Scenes built by code**: `EditorSceneManager.NewScene` plus `GameObject`/`AddComponent` calls create a scene reproducibly, and re-running the builder regenerates it, instead of editing `.unity` YAML. Link: [EditorSceneManager.NewScene](https://docs.unity3d.com/6000.0/Documentation/ScriptReference/SceneManagement.EditorSceneManager.NewScene.html).
- **XR Origin and tracked pose**: an `XROrigin` (XR Core Utils) defines the tracking space; the camera under it is moved by a tracked-pose driver from head pose. You move the origin, never the tracked camera (SCS-Unity-Project/AGENTS.md). Links: [XR Origin](https://docs.unity3d.com/Packages/com.unity.xr.core-utils@2.6/manual/xr-origin.html), [XR Legacy Input Helpers](https://docs.unity3d.com/Packages/com.unity.xr.legacyinputhelpers@2.1/manual/index.html).
- **Manifest merging and `aapt2`**: the final `AndroidManifest.xml` is merged from Unity's generated manifest, XREAL's AARs and our `.androidlib`. `aapt2 dump permissions` / `dump xmltree` show what really shipped. Links: [Manage manifest files (merging)](https://developer.android.com/build/manage-manifests), [aapt2](https://developer.android.com/tools/aapt2), [Unity Android manifest](https://docs.unity3d.com/6000.0/Documentation/Manual/android-manifest.html).
- **Wireless adb**: pairing, mDNS discovery and `adb install`; the glasses occupy the phone's only USB-C port, so all device work goes over Wi-Fi. Links: [adb](https://developer.android.com/tools/adb), repo doc `docs/ai-knowledge/development/device-debugging.md`.

## Context

- `SCS.Editor` (`Assets/SCS/Editor/`) holds `ProjectSettingsSetup` (menu **SCS > Apply Project Settings**, `-executeMethod SCS.Editor.ProjectSettingsSetup.Apply`). `SCS.XREAL.Editor` registers the XREAL step (loader on Android, Support Multi Resume off). The build entry point calls `ProjectSettingsSetup.Apply()` first so every build uses the reviewed settings.
- Resolved packages (packages-lock.json): `com.unity.xr.core-utils` 2.6.0, `com.unity.xr.management` 4.6.1, `com.unity.xr.legacyinputhelpers` 2.1.12 (transitive), `com.unity.ugui` 2.0.0. There is no Input System and no XR Interaction Toolkit; `activeInputHandler: 0` (legacy). The XREAL runtime asmdef only *optionally* uses Input System/XRI (versionDefines), and the XREAL prefabs `XR Interaction Setup`/`XR Interaction Hands Setup` need XRI, so they are not used (overview Decisions).
- Rig: `XROrigin` → `Camera Offset` → `Main Camera` (tagged MainCamera) with `UnityEngine.SpatialTracking.TrackedPoseDriver` (Center Eye). Because `legacyinputhelpers` is only transitive, declare it explicitly in `Packages/manifest.json` **at its locked version 2.1.12** (no upgrade; Unity Companion License, noted in the PR). If the owner prefers not to, the alternative is the Input System route (see overview Open Questions).
- Scratch-project lessons (DEV_SETUP 8a, scratch notes summarized here):
  - A clean IL2CPP + Gradle build took minutes; warm rebuilds were much faster. These are single observations, not targets.
  - The XR project validator warned about **Run In Background** (head-locked rendering when focus is lost). Fixing it is a `ProjectSettings` change, so do it in `ProjectSettingsSetup` and call it out.
  - XREAL's merged manifest adds INTERNET, FOREGROUND_SERVICE and HIGH_SAMPLING_RATE_SENSORS. INTERNET is acceptable under the amended constraint 1 (D2).
- Output: `artifacts/builds/scs-dev.apk` and `artifacts/builds/scs-release.apk` (`artifacts/` is gitignored). A release build here is unsigned or debug-signed; real signing is `release-licensing`.
- Device rules: read-only adb is fine; `install` needs the owner's OK; never `tcpip`/`usb` (AGENTS.md constraint 12). mDNS recovery with `dns-sd` is in the device-debugging KB.

## Before You Start

- [ ] Every task in `Depends On` is `complete` or `adapted` with review `passed` or `waived` on the plan branch (merged)
- [ ] This task's `status.md` is not already `in-progress` or `complete`
- [ ] Read `docs/ai-knowledge/development/headless-verification.md`, `device-debugging.md`, DEV_SETUP sections 5, 7, 8a, ROADMAP section 7
- [ ] XREAL SDK 3.1.9 Preview embedded locally at `SCS-Unity-Project/Packages/com.xreal.xr/` (gitignored); the Editor is closed for batchmode

## Scope

**In**:
- Build entry points (dev: Development Build + script debugging; release: neither).
- Bootstrap scene builder and the generated scene; added to build settings.
- `tools/unity/build.sh`, `tools/device/deploy.sh`, `tools/device/device-info.sh` and `tools/device/logcat.sh`.
- `aapt2` permission and manifest dumps of both APKs.
- New KB doc.

**Out**:
- Running on the glasses and verifying XREAL (task-03).
- SCS runtime components in the scene (task-04 adds them through this builder).
- Signing keys.
- Unity CLI.
- Build And Run auto-launch (unverified; task-03 tries it once).

## File Ownership

| File | Action | Notes |
|------|--------|-------|
| `SCS-Unity-Project/Assets/SCS/Editor/Build/ScsBuild.cs` | create | `BuildDevelopment()`, `BuildRelease()`; applies settings, validates scenes, writes a build report summary |
| `SCS-Unity-Project/Assets/SCS/Editor/Build/BootstrapSceneBuilder.cs` | create | Menu **SCS > Rebuild Bootstrap Scene** + `-executeMethod` |
| `SCS-Unity-Project/Assets/SCS/Editor/SCS.Editor.asmdef` | modify | Reference `Unity.XR.CoreUtils`, `UnityEngine.SpatialTracking` (legacy input helpers) |
| `SCS-Unity-Project/Assets/SCS/Editor/ProjectSettingsSetup.cs` | modify (only if needed) | Run In Background, if the XR validator requires it; called out in the report |
| `SCS-Unity-Project/Assets/Scenes/Bootstrap.unity` (+ folder) | create (generated) | Never hand-edited |
| `SCS-Unity-Project/ProjectSettings/EditorBuildSettings.asset` | modify (generated) | Bootstrap as scene 0; called out |
| `SCS-Unity-Project/Packages/manifest.json` (+ `packages-lock.json` if it changes) | modify | Declare `com.unity.xr.legacyinputhelpers` at 2.1.12 |
| `tools/unity/build.sh` | create | `build.sh dev|release`; lock-file check; parses the log for `error CS` and the build result |
| `tools/device/deploy.sh` | create | Picks the single connected device (or `-s`), shows APK + device, asks `y/N` before `adb install -r`; never `tcpip`/`usb` |
| `tools/device/device-info.sh` | create | Read-only: model, fingerprint, Android/SDK level, Control Glasses `versionName` (dumpsys package), SCS `versionName`/`versionCode`, `ip -4 addr show eth0` |
| `tools/device/logcat.sh` | create | Filtered live/dump view: `SCS.NetBind`, `Unity`, `AndroidRuntime:E`, XREAL tags |
| `docs/ai-knowledge/development/build-and-deploy.md` | create | New KB doc |
| `docs/ai-knowledge/README.md` | modify | Index row for the new doc (+ date refresh for headless-verification) |
| `.meta` files for new assets/folders | create (by import) | Constraint 6 |

### Do NOT Modify

- `Assets/SCS/Core/**`, `Assets/SCS/Runtime/**`, `Assets/SCS/Tests/**`, `tools/unity/run-tests.sh`, `tools/unity/unity-env.sh`, `docs/ai-knowledge/development/headless-verification.md`: owned by phase-1/task-01-test-infrastructure. If task-01's `unity-env.sh` is already merged, source it; otherwise keep the helper logic local and note the follow-up
- `Assets/SCS/XREAL/**` and `Assets/Plugins/Android/**`: shared, read-only here (task-03 verifies them)
- `ProjectVersion.txt`

## Implementation Steps

### Step 1: Explain the pipeline
Walk through C# → IL2CPP → NDK → Gradle/AGP → merged manifest → APK. Show where SCS's `.androidlib` and the Gradle properties template enter, and why `-executeMethod` builds beat GUI clicks (reproducibility, review). No code yet.

### Step 2: Bootstrap scene builder
Write `BootstrapSceneBuilder`: a new empty scene containing `XROrigin` (tracking origin mode as the XREAL loader expects; read XREAL's Getting Started and the SDK's own rig prefab for settings — read, never copy), `Camera Offset`, and `Main Camera` (MainCamera tag, near clip suitable for close text, `TrackedPoseDriver` Center Eye, solid black clear for passthrough optics), plus a small world-locked reference cube about 1 m ahead for the 6DoF check in task-03. Save it to `Assets/Scenes/Bootstrap.unity` and set it as build scene 0. Explain each object. Show the code; run it once in batchmode, then let the import create the `.meta` files. Rejected: XREAL's `XR Interaction Setup` prefab (pulls XRI and samples); hand-editing YAML (constraint 7).

### Step 3: Declare the legacy input helpers package
Add `com.unity.xr.legacyinputhelpers` at the locked 2.1.12 to `manifest.json`. Explain transitive vs direct dependencies, and why pinning the already-locked version is not an upgrade. Record the license in the PR description (and in RESEARCH's stack table if the owner wants it tracked there).

### Step 4: Build entry points
Write `ScsBuild`, a shared `Build(profile)`:
1. `ProjectSettingsSetup.Apply()`.
2. Scene list from build settings (fail if Bootstrap is missing).
3. Android target and output path.
4. `BuildOptions.Development | AllowDebugging` for dev only.
5. Log `BuildReport` summary fields (result, total size, duration, error count). Exit non-zero on failure (`EditorApplication.Exit(1)` in batchmode).

Explain profiles and why release builds have no debugging. Run the core-utils project validation and fix issues only through the settings scripts. Rejected: Unity Build Profiles assets (GUI-centric; may revisit after D1).

### Step 5: `tools/unity/build.sh`
`build.sh dev|release`: lock check, call `-executeMethod SCS.Editor.Build.ScsBuild.BuildDevelopment|BuildRelease -buildTarget Android -batchmode -quit -logFile artifacts/build-{profile}.log`, grep for `error CS`, print the APK path, its size and its SHA-256. Show and explain.

### Step 6: Device scripts
- **`device-info.sh`** is read-only. It prints exactly what DEV_SETUP section 11 asks to record, except glasses firmware (read on the glasses by the owner; note it).
- **`deploy.sh`** prints the device, APK and package, asks for confirmation, then runs `adb install -r`. It needs no `-g`, because permissions come from the app flow (task-05). Recovery help on "no devices" points to the KB `dns-sd` procedure.
- **`logcat.sh`** is a tag-filtered `logcat`, with `-d` for dumps.

Explain the safety rules each script encodes. Never run `install` without the owner's OK.

### Step 7: Build both profiles and inspect the APKs
Run `build.sh dev` and `build.sh release`. Run `aapt2 dump permissions` and `aapt2 dump xmltree --file AndroidManifest.xml` on each, and confirm:
- the `io.github.enscrypted.scs.xreal.GlassesNetworkBinder` provider has `initOrder` 1000, above XREAL's providers;
- `debuggable` is true only for dev;
- the permission list.

Record the outputs (text) in the KB doc and in `status.md` Artifacts. Install only if the owner wants it now; otherwise task-03 installs.

## Testing

- [ ] `build.sh dev` and `build.sh release` exit 0; logs have no `error CS` → "Build is scripted and reproducible"
- [ ] Re-running the scene builder produces no diff in `Bootstrap.unity` (idempotent)
- [ ] `aapt2` dumps recorded: permissions, provider order, debuggable flag
- [ ] `device-info.sh` runs read-only against the connected phone (if available) and prints the fields
- [ ] `run-tests.sh EditMode` (if task-01 is merged) still passes; otherwise the import log is clean
- [ ] `pre-commit-check` passes
- Test data: none

## Documentation / KB Updates

- [ ] New `docs/ai-knowledge/development/build-and-deploy.md` with frontmatter (`last_updated` from `date`), a "Context" keyword line, commands, profiles, the APK inspection procedure, and the safety rules
- [ ] `docs/ai-knowledge/README.md` index row; run `check-kb-index`
- [ ] The report calls out every `ProjectSettings/*` and `manifest.json` change

## Owner Review Checklist

- [ ] The scene is produced only by `BootstrapSceneBuilder`, and re-running it is idempotent
- [ ] The dev and release profiles differ exactly in debugging flags
- [ ] `deploy.sh` cannot install without a confirmation and never uses `tcpip`/`usb`
- [ ] The merged manifest shows our provider before XREAL's
- [ ] No machine-specific path is committed
- Questions you should be able to answer:
  - What does IL2CPP do, and why does XREAL require it with ARM64?
  - Where does the final manifest come from, and how do you prove what permissions shipped?
  - Why move the XR Origin rather than the camera?
  - What is the difference between a Development Build and a release build here?

## Completion Criteria

- [ ] Both APKs build headlessly with clean logs; sizes, hashes and `aapt2` outputs recorded
- [ ] Bootstrap scene generated by code and listed as build scene 0
- [ ] Device scripts exist and enforce the safety rules
- [ ] KB doc and index updated
- [ ] Changes committed on `task/foundations/phase-1/task-02-build-and-deploy` (after the owner's review)
- [ ] `status.md` updated

## Kill Criteria

- None specific; a persistent build failure with the documented Gradle flag is a defect against the Android 17 setup (record and stop).

## Risks, Open Questions, Decisions Needed

- Risk: the release profile pulls in Development-only XREAL behavior or fails the XREAL validator. Mitigation: run the validators for both profiles.
- Risk: two adb binaries fight (DEV_SETUP section 7). Mitigation: the scripts print `adb version` and the path they use.
- Open: does the XREAL loader require a specific `XROrigin` tracking origin mode? Provisional: follow the SDK's own rig settings (read only); verified on device in task-03.
- Decision needed from the owner: declaring `legacyinputhelpers` explicitly (recommended) vs adding Input System now.
