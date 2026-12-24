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

Make the SCS APK buildable with one command (dev and release profiles) from an Editor build script. Add the single, extensible Editor builder that generates the Bootstrap scene with a minimal XR rig, a check that the project still compiles without the XREAL SDK, and `tools/device/` scripts that deploy over wireless adb and collect device information read-only.

## Why it matters

Every device rung (4) from now on starts with "build it, put it on the phone". Scripting that loop makes builds reproducible, keeps Unity settings changes out of hand-edited YAML (constraint 7), and turns installs into an explicit, owner-confirmed step (constraint 12). The Bootstrap scene is the first SCS scene; later plans add their components to it through the same builder, by registering scene contributors (ROADMAP section 3, convention 7), never by patching the saved scene.

## Concepts you will learn

- **Unity's Android build pipeline**: Unity compiles C# to IL, and IL2CPP converts it to C++ that the NDK compiles to `libil2cpp.so` for ARM64. Unity then generates a Gradle project (`unityLibrary` + `launcher`) that the Android Gradle Plugin (AGP 9.1.1 / Gradle 9.3.1 here) builds into an APK, merging manifests and `.androidlib`/AAR plug-ins. Links: [Build for Android](https://docs.unity3d.com/6000.0/Documentation/Manual/android-BuildProcess.html), [IL2CPP](https://docs.unity3d.com/6000.0/Documentation/Manual/scripting-backends-il2cpp.html).
- **`-executeMethod` and `BuildPipeline.BuildPlayer`**: batchmode can call any static Editor method, so builds become code you can review. `BuildPlayerOptions` holds the scenes, target, output path and options such as `Development`. Links: [BuildPipeline.BuildPlayer](https://docs.unity3d.com/6000.0/Documentation/ScriptReference/BuildPipeline.BuildPlayer.html), [command-line arguments](https://docs.unity3d.com/6000.0/Documentation/Manual/EditorCommandLineArguments.html).
- **Scenes built by code**: `EditorSceneManager.NewScene` plus `GameObject`/`AddComponent` calls create a scene reproducibly, and re-running the builder regenerates it, instead of editing `.unity` YAML. An extension point (a small interface that other Editor code implements, discovered with `TypeCache`) lets later blocks add objects without editing the builder itself. Links: [EditorSceneManager.NewScene](https://docs.unity3d.com/6000.0/Documentation/ScriptReference/SceneManagement.EditorSceneManager.NewScene.html), [TypeCache](https://docs.unity3d.com/6000.0/Documentation/ScriptReference/TypeCache.html).
- **Conditional compilation without the vendor SDK**: `SCS.XREAL` compiles only when `com.xreal.xr` is present (`versionDefines` → `SCS_XREAL`, `defineConstraints`). A clone without the SDK must still compile (AGENTS.md constraint 8), and the only reliable proof is compiling such a clone. Link: [Assembly definition: version defines and define constraints](https://docs.unity3d.com/6000.0/Documentation/Manual/assembly-definition-includes.html).
- **XR Origin and tracked pose**: an `XROrigin` (XR Core Utils) defines the tracking space; the camera under it is moved by a tracked-pose driver from head pose. You move the origin, never the tracked camera (SCS-Unity-Project/AGENTS.md). Links: [XR Origin](https://docs.unity3d.com/Packages/com.unity.xr.core-utils@2.6/manual/xr-origin.html), [XR Legacy Input Helpers](https://docs.unity3d.com/Packages/com.unity.xr.legacyinputhelpers@2.1/manual/index.html).
- **Manifest merging and `aapt2`**: the final `AndroidManifest.xml` is merged from Unity's generated manifest, XREAL's AARs and our `.androidlib`. `aapt2 dump permissions` / `dump xmltree` show what really shipped. Links: [Manage manifest files (merging)](https://developer.android.com/build/manage-manifests), [aapt2](https://developer.android.com/tools/aapt2), [Unity Android manifest](https://docs.unity3d.com/6000.0/Documentation/Manual/android-manifest.html).
- **Wireless adb**: pairing, mDNS discovery and `adb install`; the glasses occupy the phone's only USB-C port, so all device work goes over Wi-Fi. Links: [adb](https://developer.android.com/tools/adb), repo doc `docs/ai-knowledge/development/device-debugging.md`.

## Context

- `SCS.Editor` (`Assets/SCS/Editor/`) holds `ProjectSettingsSetup` (menu **SCS > Apply Project Settings**, `-executeMethod SCS.Editor.ProjectSettingsSetup.Apply`). `SCS.XREAL.Editor` registers the XREAL step (loader on Android, Support Multi Resume off). The build entry point calls `ProjectSettingsSetup.Apply()` first so every build uses the reviewed settings.
- Resolved packages (packages-lock.json): `com.unity.xr.core-utils` 2.6.0, `com.unity.xr.management` 4.6.1, `com.unity.xr.legacyinputhelpers` 2.1.12 (transitive), `com.unity.ugui` 2.0.0. There is no Input System and no XR Interaction Toolkit; `activeInputHandler: 0` (legacy). The XREAL runtime asmdef only *optionally* uses Input System/XRI (versionDefines), and the XREAL prefabs `XR Interaction Setup`/`XR Interaction Hands Setup` need XRI, so they are not used (overview Decisions).
- Rig: `XROrigin` → `Camera Offset` → `Main Camera` (tagged MainCamera) with `UnityEngine.SpatialTracking.TrackedPoseDriver` (Center Eye). Because `legacyinputhelpers` is only transitive, declare it explicitly in `Packages/manifest.json` **at its locked version 2.1.12** (no upgrade; Unity Companion License, noted in the PR).
- **SDK-less compile needs direct declarations (planning review round 3).** `com.unity.xr.core-utils` 2.6.0 and `com.unity.xr.management` 4.6.1 are resolved today only because the gitignored embedded `com.xreal.xr` package depends on them (depth 1 in `packages-lock.json`). A clone without the SDK would lose both, and `SCS.Editor` (`Unity.XR.CoreUtils`, used by `BootstrapSceneBuilder` for `XROrigin`) and `SCS.Runtime` (`Unity.XR.Management`, added by phase-3/task-05-permissions-and-lifecycle) would stop compiling. So this block also declares both directly in `manifest.json` at their locked versions (re-check at execution; no upgrade). `xr.management` is declared here rather than in task-05 because `Packages/*` and `RESEARCH.md` belong to phase-3/task-06-unity-line-decision in phase 3 (strict ownership, ROADMAP convention 10). If the owner prefers not to, the alternative is the Input System route (see overview Open Questions).
- Scratch-project lessons (DEV_SETUP 8a, scratch notes summarized here):
  - A clean IL2CPP + Gradle build took minutes; warm rebuilds were much faster. These are single observations, not targets.
  - The XR project validator warned about **Run In Background** (head-locked rendering when focus is lost). Fixing it is a `ProjectSettings` change, so do it in `ProjectSettingsSetup` and call it out.
  - XREAL's merged manifest adds INTERNET, FOREGROUND_SERVICE and HIGH_SAMPLING_RATE_SENSORS. INTERNET is acceptable under the amended constraint 1 (D2).
- Assembly names to reference (confirmed 2026-12-24 from the package asmdefs in the local package cache): `Unity.XR.CoreUtils` (XR Core Utils runtime) and `UnityEngine.SpatialTracking` (the `TrackedPoseDriver` assembly inside `com.unity.xr.legacyinputhelpers`; it is an assembly name as well as a namespace). Re-confirm from the asmdef `name` fields at execution; asmdef references use assembly names, never namespaces.
- Assembly reference direction (ROADMAP section 2): `SCS.Editor` may reference the runtime assemblies (`SCS.Core`, `SCS.Runtime`, `SCS.Android`, `SCS.Replay`, gated `SCS.XREAL`), so the builder can add components from any of them; it never references `SCS.XREAL.Editor`, which already references `SCS.Editor`. Runtime assemblies never reference `SCS.Editor`.
- Licenses before dependencies (ROADMAP section 3, convention 9; AGENTS.md constraint 4): this block owns `RESEARCH.md` in phase 1 and records, **before** adding them, `com.unity.xr.legacyinputhelpers` 2.1.12, `com.unity.xr.core-utils` 2.6.0 and `com.unity.xr.management` 4.6.1 (all declared here) and the TextMeshPro Essential Resources font (imported by phase-2/task-04-logging-and-session-info, which cannot edit `RESEARCH.md` because phase-2/task-03-first-device-run owns it in phase 2).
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
- Bootstrap scene builder with its contributor extension point; the generated scene is a gitignored build artifact passed to the build explicitly (no `EditorBuildSettings` change).
- The "compiles without the XREAL SDK" check (`tools/unity/check-no-sdk-compile.sh`).
- `RESEARCH.md` license rows for `com.unity.xr.legacyinputhelpers`, `com.unity.xr.core-utils`, `com.unity.xr.management` and the TMP Essential Resources font, recorded before any is added.
- Direct `manifest.json` declarations of `com.unity.xr.core-utils` 2.6.0 and `com.unity.xr.management` 4.6.1 at their locked versions, so a clone without the XREAL SDK still resolves them.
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

Paths in this table are repo-relative. Short paths starting with `Assets/`, `Packages/` or `ProjectSettings/` (in Do NOT Modify and the steps) are relative to `SCS-Unity-Project/`.

| File | Action | Notes |
|------|--------|-------|
| `SCS-Unity-Project/Assets/SCS/Editor/Build/ScsBuild.cs` | create | `BuildDevelopment()`, `BuildRelease()`; applies settings, validates scenes, writes a build report summary |
| `SCS-Unity-Project/Assets/SCS/Editor/Build/BootstrapSceneBuilder.cs` | create | Menu **SCS > Rebuild Bootstrap Scene** + `-executeMethod`; builds the rig, then runs every registered contributor in `Order` |
| `SCS-Unity-Project/Assets/SCS/Editor/Build/IBootstrapSceneContributor.cs` | create | Extension point: `int Order { get; }`, `void Contribute(BootstrapSceneContext context)` (the context exposes the scene, the `XROrigin`, the camera and an `SCS` root object). Found with `TypeCache.GetTypesDerivedFrom<IBootstrapSceneContributor>()` |
| `SCS-Unity-Project/Assets/SCS/Editor/Build/BootstrapSceneContext.cs` | create | Handles passed to contributors |
| `SCS-Unity-Project/Assets/SCS/Editor/SCS.Editor.asmdef` | modify | Reference `Unity.XR.CoreUtils`, `UnityEngine.SpatialTracking` (assembly names confirmed from the package asmdefs) |
| `SCS-Unity-Project/Assets/SCS/Editor/ProjectSettingsSetup.cs` | modify (only if needed) | Run In Background, if the XR validator requires it; called out in the report |
| `SCS-Unity-Project/Assets/Scenes/Generated/Bootstrap.unity` (+ `.meta`, folder) | generated, gitignored | Build artifact (ROADMAP convention 7): written by the builder, never committed, edited or merged |
| `.gitignore` | modify | `/SCS-Unity-Project/Assets/Scenes/` and `/SCS-Unity-Project/Assets/Scenes.meta` (the whole folder holds only generated scenes; ignoring just `Generated/` would leave `Scenes/` as an empty committed folder, which constraint 6 forbids). Sole `.gitignore` owner in phase 1 |
| `SCS-Unity-Project/Packages/manifest.json` (+ `packages-lock.json` if it changes) | modify | Declare `com.unity.xr.legacyinputhelpers` 2.1.12, `com.unity.xr.core-utils` 2.6.0 and `com.unity.xr.management` 4.6.1 at their locked versions (no upgrade) |
| `tools/unity/build.sh` | create | `build.sh dev|release`; lock-file check; parses the log for `error CS` and the build result |
| `tools/device/deploy.sh` | create | Picks the single connected device (or `-s`), shows APK + device, asks `y/N` before `adb install -r`; never `tcpip`/`usb` |
| `tools/device/device-info.sh` | create | Read-only: model, fingerprint, Android/SDK level, Control Glasses `versionName` (dumpsys package), SCS `versionName`/`versionCode`, `ip -4 addr show eth0` |
| `tools/device/logcat.sh` | create | Filtered live/dump view: `SCS.NetBind`, `Unity`, `AndroidRuntime:E`, XREAL tags; `-d` dumps, extra tags as arguments |
| `tools/unity/check-no-sdk-compile.sh` | create | Copies the project (without `Library/` and without `Packages/com.xreal.xr/`) to a temporary directory outside the repo, runs a batchmode import/compile with `-buildTarget Android`, fails on `error CS`, deletes the copy |
| `RESEARCH.md` | modify | Stack-table rows: `com.unity.xr.legacyinputhelpers` 2.1.12, `com.unity.xr.core-utils` 2.6.0, `com.unity.xr.management` 4.6.1 and the TMP Essential Resources font (name, version, license, source, check date, GPL-3.0 note, shipped), recorded before any is added |
| `docs/ai-knowledge/development/build-and-deploy.md` | create | New KB doc |
| `docs/ai-knowledge/README.md` | modify | Index row for the new doc (+ date refresh for headless-verification) |
| `.meta` files for new assets/folders | create (by import) | Constraint 6 |

### Do NOT Modify

- `Assets/SCS/Core/**`, `Assets/SCS/Runtime/**`, `Assets/SCS/Tests/**`, `SCS-Unity-Project/AGENTS.md`, `tools/unity/run-tests.sh`, `tools/unity/unity-env.sh`, `docs/ai-knowledge/development/headless-verification.md`: owned by phase-1/task-01-test-infrastructure. If task-01's `unity-env.sh` is already merged, source it; otherwise keep the helper logic local and note the follow-up
- `Assets/SCS/XREAL/**` and `Assets/Plugins/Android/**`: shared, read-only here (task-03 verifies them)
- `ProjectVersion.txt`

## Implementation Steps

### Step 1: Explain the pipeline
Walk through C# → IL2CPP → NDK → Gradle/AGP → merged manifest → APK. Show where SCS's `.androidlib` and the Gradle properties template enter, and why `-executeMethod` builds beat GUI clicks (reproducibility, review). No code yet.

### Step 2: Bootstrap scene builder
Write `IBootstrapSceneContributor`, `BootstrapSceneContext` and `BootstrapSceneBuilder`: a new empty scene containing `XROrigin` (tracking origin mode as the XREAL loader expects; read XREAL's Getting Started and the SDK's own rig prefab for settings — read, never copy), `Camera Offset`, and `Main Camera` (MainCamera tag, near clip suitable for close text, `TrackedPoseDriver` Center Eye, solid black clear for passthrough optics), plus a small world-locked reference cube about 1 m ahead for the 6DoF check in task-03. After the rig and an empty `SCS` root exist, the builder runs every contributor (none yet; phase-2/task-04 adds the first) sorted by `Order`. Save to the gitignored `Assets/Scenes/Generated/Bootstrap.unity` (ROADMAP convention 7: the scene is a build artifact; the build script regenerates it and passes it to the build explicitly, so `EditorBuildSettings.asset` is not touched and plan branches never merge scene YAML). Add the `.gitignore` rows for `Assets/Scenes/` and `Assets/Scenes.meta` (only generated scenes live there; a committed `Scenes/` folder holding only an ignored subfolder would be an empty folder in git, constraint 6). PlayMode tests that need the scene call the builder first. Explain each object and why later blocks add contributors instead of editing this file (one builder, no patched scenes, no scene merges). Show the code; run it once in batchmode and confirm `git status` shows nothing under `Assets/Scenes/`. Rejected: XREAL's `XR Interaction Setup` prefab (pulls XRI and samples); hand-editing YAML (constraint 7); a scene-patching script per feature (drifts from the builder and is lost on regeneration).

### Step 3: Record licenses, then declare the XR packages directly
First, re-check the current facts and add the `RESEARCH.md` stack-table rows (mandatory, AGENTS.md constraint 4): `com.unity.xr.legacyinputhelpers` 2.1.12 (license from the package's `LICENSE.md`; Unity Companion License expected) and the TMP Essential Resources font (font name and license from the license file shipped with the TMP essentials in `com.unity.ugui` 2.0.0; SIL OFL 1.1 expected for LiberationSans), each with source, check date and a GPL-3.0 note (proprietary Unity components fall under the linking-exception decision D13). Add rows for `com.unity.xr.core-utils` 2.6.0 and `com.unity.xr.management` 4.6.1 the same way (license from each package's `LICENSE.md`; Unity Companion License expected). Then add `com.unity.xr.legacyinputhelpers` 2.1.12, `com.unity.xr.core-utils` 2.6.0 and `com.unity.xr.management` 4.6.1, each at its locked version, to `manifest.json`. Explain transitive vs direct dependencies, why pinning an already-locked version is not an upgrade, and why the two XR packages must be direct: without the XREAL SDK nothing else pulls them in, and the SDK-less compile check (Step 7) would fail.

### Step 4: Build entry points
Write `ScsBuild`, a shared `Build(profile)`:
1. `ProjectSettingsSetup.Apply()`.
2. Regenerate the scene with `BootstrapSceneBuilder` and pass it explicitly as `BuildPlayerOptions.scenes` (fail if generation fails); the build never reads `EditorBuildSettings`.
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

### Step 7: Compiles without the XREAL SDK
Write `tools/unity/check-no-sdk-compile.sh` and run it. Explain why the copy lives outside the repo (no stray `Library/`, nothing to commit) and what a pass proves: `SCS_XREAL` is undefined, `SCS.XREAL`/`SCS.XREAL.Editor` drop out, and nothing else references them unconditionally. A missing-script warning for `XREALSettings.asset` is expected and is not an error. Record the result (rung 1). Later blocks that add references to XREAL code re-run it.

### Step 8: Build both profiles and inspect the APKs
Run `build.sh dev` and `build.sh release`. Run `aapt2 dump permissions` and `aapt2 dump xmltree --file AndroidManifest.xml` on each, and confirm:
- the `io.github.enscrypted.scs.xreal.GlassesNetworkBinder` provider has `initOrder` 1000, above XREAL's providers;
- `debuggable` is true only for dev;
- the permission list.

Record the outputs (text) in the KB doc and in `status.md` Artifacts. Install only if the owner wants it now; otherwise task-03 installs.

## Testing

- [ ] `build.sh dev` and `build.sh release` exit 0; logs have no `error CS` → "Build is scripted and reproducible"
- [ ] Re-running the scene builder produces an equivalent scene (same objects and components; compare a dumped object list, since the file is gitignored); a throwaway test contributor (not committed) shows up in the regenerated scene, proving the extension point; `git status` stays clean under `Assets/Scenes/`
- [ ] `check-no-sdk-compile.sh` passes (no `error CS` in the SDK-less copy) → "Clone without the XREAL SDK compiles"
- [ ] `RESEARCH.md` rows for `legacyinputhelpers`, `xr.core-utils`, `xr.management` and the TMP font exist in the same commit as (or before) the manifest change
- [ ] With `Packages/com.xreal.xr/` removed (the SDK-less copy), `packages-lock.json` in the copy still resolves `com.unity.xr.core-utils` and `com.unity.xr.management` as direct dependencies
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

- [ ] The scene is produced only by `BootstrapSceneBuilder` into a gitignored folder, regenerated by every build, and later blocks extend it through `IBootstrapSceneContributor`
- [ ] The SDK-less compile check passed, and the license rows were recorded before the package was declared
- [ ] The dev and release profiles differ exactly in debugging flags
- [ ] `deploy.sh` cannot install without a confirmation and never uses `tcpip`/`usb`
- [ ] The merged manifest shows our provider before XREAL's
- [ ] No machine-specific path is committed
- Questions you should be able to answer:
  - What does IL2CPP do, and why does XREAL require it with ARM64?
  - Where does the final manifest come from, and how do you prove what permissions shipped?
  - Why move the XR Origin rather than the camera?
  - How does a later block add an object to the Bootstrap scene without editing the builder, and why is the scene not committed?
  - What does the SDK-less compile check prove, and why can't the normal build prove it?
  - What is the difference between a Development Build and a release build here?

## Completion Criteria

- [ ] Both APKs build headlessly with clean logs; sizes, hashes and `aapt2` outputs recorded
- [ ] Bootstrap scene generated by code into the gitignored `Assets/Scenes/Generated/` (with the contributor extension point) and passed to the build explicitly
- [ ] SDK-less compile check passes; `RESEARCH.md` license rows recorded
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
- Decision needed from the owner: declaring `legacyinputhelpers` explicitly (recommended) vs adding Input System now (whichever is chosen, its license row goes into `RESEARCH.md` first).
