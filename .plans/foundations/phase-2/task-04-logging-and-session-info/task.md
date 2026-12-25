# Task: Logging facade, device/session info, debug HUD

**Plan**: Foundations: SCS runs on the glasses, with tests and a device loop (foundations)
**Phase**: 2
**Task ID (phase-local)**: task-04
**Task Path**: phase-2/task-04-logging-and-session-info
**Depends On**: phase-1/task-01-test-infrastructure
**Issue**: none
**Milestone**: M0 ([ROADMAP section 1](../../../ROADMAP.md#1-product-goal-and-milestones))
**Verification rung required**: 3 (EditMode + PlayMode tests), plus 4 on device (log line with versions; HUD visible). Owner confirms HUD readability (rung 5)
**Revisit before executing**: none
**Risk area**: privacy (logging of transcripts) and native interop (the first JNI bridge)

## Objective

Give SCS one logging facade (`ScsLog`) with levels, tags and a privacy rule for transcript and bystander text. Add a device/session info collector behind an interface, with the first `SCS.Android` bridge and an Editor stub. Add a head-locked debug HUD shown only in dev builds, whose lines any assembly can contribute through the `HudLines` registry in `SCS.Core` (ROADMAP section 3, convention 8).

## Why it matters

Every later block reports through logs: device rungs are proven from logcat, and measurements need the metadata of AGENTS.md constraint 2. One facade keeps tags consistent and enforces privacy in one place: no verbose bystander transcripts (constraints 3 and 2; ROADMAP section 4, privacy). The device info collector feeds the session manifest (`timebase-replay` `phase-3/task-04-session-format`) and every measurement doc. The HUD is the agent-free way for the owner to see app state in the glasses; later blocks (clock, frame and audio rates, ASR text, vision state) add their own lines through `HudLines` without referencing `SCS.Runtime`.

## Concepts you will learn

- **Logging facades and sinks**: code logs through a small interface (level, tag, message, content category). Sinks decide where messages go: Unity's logger (which reaches logcat as tag `Unity`), a test sink, later a file. Keeping the facade in engine-free `SCS.Core` means core logic can log without depending on Unity. Links: [ILogHandler](https://docs.unity3d.com/6000.0/Documentation/ScriptReference/ILogHandler.html), [Debug.unityLogger](https://docs.unity3d.com/6000.0/Documentation/ScriptReference/Debug-unityLogger.html).
- **Privacy by construction**: instead of trusting every call site, messages carry a content category (`Diagnostic`, `Transcript`). The facade drops `Transcript` content unless the build is a dev build **and** the level is Debug. That turns the privacy rule into a tested property.
- **Calling Android APIs from C#**: `AndroidJavaClass`/`AndroidJavaObject` call Java through JNI. Each object holds a JNI reference and must be disposed (`using`). Platform code sits behind `#if UNITY_ANDROID && !UNITY_EDITOR` with an Editor stub (constraint 8). Links: [AndroidJavaObject](https://docs.unity3d.com/6000.0/Documentation/ScriptReference/AndroidJavaObject.html), [Build.FINGERPRINT](https://developer.android.com/reference/android/os/Build#FINGERPRINT), [PackageManager](https://developer.android.com/reference/android/content/pm/PackageManager).
- **Build-time information**: some facts (the XREAL package version, the git commit) exist only in the Editor at build time. A build preprocessor (`IPreprocessBuildWithReport`) can write them into an asset the player loads. Where that asset lives matters: on Android, `StreamingAssets` files sit inside the compressed APK, so `System.IO` cannot read them (only `UnityWebRequest`, asynchronously), whereas a `ScriptableObject` under a `Resources` folder is loaded synchronously with `Resources.Load`. Links: [IPreprocessBuildWithReport](https://docs.unity3d.com/6000.0/Documentation/ScriptReference/Build.IPreprocessBuildWithReport.html), [Streaming Assets](https://docs.unity3d.com/6000.0/Documentation/Manual/StreamingAssets.html), [Resources.Load](https://docs.unity3d.com/6000.0/Documentation/ScriptReference/Resources.Load.html).
- **Registries as extension points across assemblies**: a lower assembly (`SCS.Core`) owns a small registry; any assembly that references it can register providers, and the one assembly that renders (`SCS.Runtime`) reads them. This keeps references pointing one way (ROADMAP section 2) while letting features plug in. Link: [Assembly definitions](https://docs.unity3d.com/6000.0/Documentation/Manual/ScriptCompilationAssemblyDefinitionFiles.html).
- **Text in XR with TextMeshPro**: TextMeshPro renders signed-distance-field text that stays sharp when scaled, which matters for captions later. A head-locked HUD is parented to the camera at a fixed distance. Link: [TextMeshPro in uGUI 2.0](https://docs.unity3d.com/Packages/com.unity.ugui@2.0/manual/TextMeshPro/index.html).

## Context

- Assemblies from task-01: `SCS.Core` (engine-free), `SCS.Runtime`, test asmdefs. This task creates `SCS.Android` (`Assets/SCS/Android/`, `includePlatforms: Android, Editor`, references `SCS.Core` **only**, per the reference direction in ROADMAP section 2; `SCS.Runtime` references `SCS.Android`, never the reverse) following SCS-Unity-Project/AGENTS.md "Native bridge": C# interface + Editor stub + Android implementation, `AndroidJavaObject` in `using`.
- Existing log conventions to preserve: `SCS.NetBind` (Java tag, not touched) and `[SCS.XREAL]` (lens reset). `ScsLog` tags follow `SCS.{Area}`. The Unity sink prefixes `[SCS.{Area}]` because Unity writes everything under the logcat tag `Unity`.
- Device info fields (DEV_SETUP section 11): `Build.MODEL`, `Build.FINGERPRINT`, Android release and SDK int, SCS `versionName`/`versionCode`, Control Glasses `versionName` (package `com.xreal.glassescontrol`; Android 11+ package visibility may require a `<queries>` entry in the manifest: check, and if needed add it through a manifest mechanism that keeps Unity's main manifest generated, e.g. a tiny `.androidlib` or Unity's manifest options; explain the choice), Unity version, XREAL package version (build time), git commit (build time). Glasses firmware is not readable here; it stays an owner-recorded field.
- Build info (chosen design): a committed `BuildInfoAsset : ScriptableObject` class in `SCS.Runtime`; a preprocessor creates an instance with the build-time values at `Assets/SCS/Generated/Resources/scs-build-info.asset`, and a postprocessor deletes it (and its folder) after the build and refreshes the AssetDatabase. `Assets/SCS/Generated/` and `Assets/SCS/Generated.meta` are gitignored, so the per-build asset and the `.meta` files Unity generates for it never show up as untracked changes (a documented, deliberate exception to constraint 6, because the asset is a build artifact). The player loads it with `Resources.Load<BuildInfoAsset>("scs-build-info")`; Editor play mode reads the same values directly. Rejected: a JSON file in `StreamingAssets` (unreadable with `System.IO` inside the APK, and the generated folder leaves untracked `.meta` files); a generated C# constants file (dirties the tree on every build); `PlayerSettings` fields (only version strings).
- HUD: TextMeshPro needs the "TMP Essential Resources" once. This block is the **only** TMP Essentials import in the project (ROADMAP convention 8); later blocks (for example captions) reuse it. In the scratch project the batchmode import was asynchronous and did nothing, so import through the Editor UI (Window > TextMeshPro > Import TMP Essential Resources) with the owner. Its license row was recorded in `RESEARCH.md` by phase-1/task-02-build-and-deploy before this import (convention 9); confirm the imported font's license file matches that row, and note it in this task's KB doc. If it does not match, stop and correct the row first (through a plan edit, since `RESEARCH.md` belongs to task-03 in this phase).
- `HudLines` (in `SCS.Core`, engine-free): `HudLines.Register(string key, IHudLineSource source)`, `HudLines.Unregister(string key)`, and `IHudLineSource.Write(StringBuilder line)`. Registration and rendering are main-thread only (documented in XML comments). Sources write into a reused `StringBuilder`, so refreshing the HUD allocates nothing. The HUD's own lines (app version, XR loader state, smoothed frame time from `Time.unscaledDeltaTime`, uptime) are registered the same way. Later blocks: the timebase plan replaces uptime with the monotonic clock; phase-3/task-05 adds the app state line.
- Scene: add an `ScsBootstrap` component on the `SCS` root (installs the Unity log sink, collects device info at start, logs one `SCS.Session` line) and the HUD under the camera. Do this with a new `IBootstrapSceneContributor` (`RuntimeRootContributor`, from task-02's extension point); every build regenerates the gitignored scene (ROADMAP convention 7), so the scene is never committed, and the builder's rig code and scene YAML are never edited.

## Before You Start

- [ ] Every task in `Depends On` is `complete` or `adapted` with review `passed` or `waived` on the plan branch (merged); task-02 is merged too (this task extends its scene builder through a contributor)
- [ ] This task's `status.md` is not already `in-progress` or `complete`
- [ ] Read SCS-Unity-Project/AGENTS.md (native bridge, patterns), AGENTS.md constraints 3, 8, 10, ROADMAP section 7

## Scope

**In**:
- `ScsLog` (levels, tags, categories, sinks, dev-build flag injected).
- `HudLines` registry and `IHudLineSource` in `SCS.Core`.
- The Unity sink.
- `IDeviceInfoProvider` with Android and Editor implementations, plus the `DeviceInfo` data type.
- The build info pre/post step.
- `ScsBootstrap`, `DebugHud`, the TMP essentials import, and the scene builder update.
- Tests.

**Out**:
- File logging and the pipeline event log (`timebase-replay` `phase-4/task-08-pipeline-event-log`).
- The monotonic clock (`timebase-replay` `phase-1/task-01-monotonic-clock`).
- App state display (task-05 adds a state line to the HUD).
- Remote log upload (never; constraint 1).

## File Ownership

Paths in this table are repo-relative. Short paths starting with `Assets/`, `Packages/` or `ProjectSettings/` (in Do NOT Modify and the steps) are relative to `SCS-Unity-Project/`.

| File | Action | Notes |
|------|--------|-------|
| `SCS-Unity-Project/Assets/SCS/Core/Logging/ScsLog.cs`, `LogLevel.cs`, `LogCategory.cs`, `ILogSink.cs` | create | Engine-free; no allocations on filtered-out messages (check level before formatting) |
| `SCS-Unity-Project/Assets/SCS/Core/Diagnostics/DeviceInfo.cs`, `IDeviceInfoProvider.cs` | create | Uses `ProductVersion` from task-01 |
| `SCS-Unity-Project/Assets/SCS/Core/Diagnostics/HudLines.cs`, `IHudLineSource.cs` | create | Registry (ordered by key or registration order; explain), main-thread only, allocation-free writes |
| `SCS-Unity-Project/Assets/SCS/Android/SCS.Android.asmdef` | create | Android + Editor |
| `SCS-Unity-Project/Assets/SCS/Android/Diagnostics/AndroidDeviceInfoProvider.cs` | create | `#if UNITY_ANDROID && !UNITY_EDITOR`; Editor stub in the same file or a sibling |
| `SCS-Unity-Project/Assets/SCS/Runtime/Logging/UnityLogSink.cs` | create | |
| `SCS-Unity-Project/Assets/SCS/Runtime/Bootstrap/ScsBootstrap.cs` | create | |
| `SCS-Unity-Project/Assets/SCS/Runtime/Diagnostics/DebugHud.cs` | create | Dev builds only (`Debug.isDebugBuild`); renders every `HudLines` source at a low rate into a reused `StringBuilder`; no allocations per frame |
| `SCS-Unity-Project/Assets/SCS/Runtime/Diagnostics/BuildInfoAsset.cs`, `BuildInfo.cs` | create | `ScriptableObject` type and reader (`Resources.Load` in the player, Editor values in play mode) |
| `SCS-Unity-Project/Assets/SCS/Runtime/SCS.Runtime.asmdef` | modify | Reference `SCS.Android`, `Unity.TextMeshPro` |
| `SCS-Unity-Project/Assets/SCS/Editor/Build/BuildInfoStep.cs` | create | `IPreprocessBuildWithReport` / `IPostprocessBuildWithReport`: creates and deletes the generated asset |
| `SCS-Unity-Project/Assets/SCS/Editor/Build/Contributors/RuntimeRootContributor.cs` | create | `IBootstrapSceneContributor`: `ScsBootstrap` on the `SCS` root, HUD under the camera |
| `SCS-Unity-Project/Assets/SCS/Editor/SCS.Editor.asmdef` | modify | Add references `SCS.Core` and `SCS.Runtime` (first needed here by `BuildInfoStep` and `RuntimeRootContributor`); allowed direction per ROADMAP section 2 |
| `SCS-Unity-Project/Assets/Plugins/Android/ScsQueries.androidlib/` (`AndroidManifest.xml`, `build.gradle`, `.meta` files) | create (only if needed) | A `<queries><package android:name="com.xreal.glassescontrol"/></queries>` entry if package visibility hides Control Glasses (Step 4); same layout as `ScsGlassesNet.androidlib`, so Unity's main manifest stays generated |
| `SCS-Unity-Project/Assets/TextMesh Pro/**` | create (import) | With `.meta` files; license recorded |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Logging/ScsLogTests.cs`, `Diagnostics/DeviceInfoTests.cs` | create | |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Diagnostics/HudLinesTests.cs` | create | Register/unregister, ordering, duplicate keys |
| `SCS-Unity-Project/Assets/SCS/Tests/PlayMode/DebugHudTests.cs` | create | Includes a fake `IHudLineSource` registered from test code |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/SCS.Tests.EditMode.asmdef`, `PlayMode/SCS.Tests.PlayMode.asmdef` | modify | New references |
| `.gitignore` | modify | `/SCS-Unity-Project/Assets/SCS/Generated/` and `/SCS-Unity-Project/Assets/SCS/Generated.meta` (sole `.gitignore` owner in phase 2) |
| `docs/ai-knowledge/README.md` | modify | Index row for the new logging doc (below), plus anything task-03 reports |
| `docs/ai-knowledge/architecture/logging-and-diagnostics.md` | create | Tags, categories, privacy rule, how to add a sink |

### Do NOT Modify

- `tools/device/**`, `DEV_SETUP.md`, `TODO.md`, `docs/ai-knowledge/development/device-debugging.md`, `docs/measurements/**`, `Assets/SCS/XREAL/Runtime/LensDimmingReset.cs`, `RESEARCH.md`: owned by phase-2/task-03-first-device-run in this phase (the font license row was already recorded by phase-1/task-02-build-and-deploy)
- `Assets/SCS/Editor/Build/BootstrapSceneBuilder.cs`, `IBootstrapSceneContributor.cs`, `BootstrapSceneContext.cs`: from phase-1/task-02; extend through a contributor only
- `Assets/Plugins/Android/ScsGlassesNet.androidlib/**`

## Implementation Steps

### Step 1: Explain the facade and the privacy rule
Draw the flow from call site through `ScsLog` (level check, category check, format) to sinks. Explain why the category check lives in one place, and why `SCS.Core` gets the dev-build flag injected rather than reading `Debug.isDebugBuild` itself (it is engine-free). Rejected: calling `Debug.Log` everywhere (no privacy control, no engine-free logging); a third-party logging library (dependency for little gain).

### Step 2: `ScsLog` and tests
Write the Core types and `ScsLogTests`:
- level filtering;
- no formatting work when filtered;
- `Transcript` dropped unless dev and Debug;
- sink fan-out;
- a test sink capturing messages.

Show the tests first, then the code.

### Step 3: The Unity sink and the bootstrap
`UnityLogSink` maps levels to `Debug.unityLogger`. `ScsBootstrap.Awake` installs it and passes the dev-build flag. Explain where messages appear (Editor console; logcat tag `Unity`).

### Step 4: Device info: interface, Editor stub, Android implementation
Write `DeviceInfo`, `IDeviceInfoProvider` and `AndroidDeviceInfoProvider`, which uses `using` blocks for every `AndroidJavaObject`, `android.os.Build` static fields, and `PackageManager.getPackageInfo` (catch `NameNotFoundException` → "not installed"). Check whether package visibility needs a `<queries>` entry on target SDK 30+; if it does, add it in the small `ScsQueries.androidlib` this task owns (never a custom main manifest). Explain JNI references and why disposal matters. The Editor stub returns Editor values. EditMode `DeviceInfoTests` cover formatting and the "unknown" cases.

> **Split point** (ROADMAP convention 16): after Step 4 the logging facade, Unity sink and device info are complete and tested; the owner may commit here on the same task branch and continue Steps 5–7 in a new session.

### Step 5: Build info step
Write `BuildInfoAsset`, `BuildInfoStep` (fills the asset: XREAL package version via `UnityEditor.PackageManager.PackageInfo.FindForAssetPath`, git commit via a `git rev-parse` call that tolerates failure, build profile) and `BuildInfo` (reader). Add the gitignore entries. Explain why `StreamingAssets` + `System.IO` fails on Android and the other alternatives considered. Build once and confirm: the device log shows the values (so the asset made it into the APK), `Assets/SCS/Generated/` is gone afterwards, and `git status` is clean.

> **Split point**: after Step 5 the build info path is verified; a second natural stop before the HUD and TMP import.

### Step 6: `HudLines` and the debug HUD
Write `HudLines`/`IHudLineSource` with `HudLinesTests` first. Import TMP Essentials with the owner (Editor UI), check the font license against the `RESEARCH.md` row (KB doc + `status.md`), and write `DebugHud`, which renders every registered source: a world-space canvas child of the camera about 1.5–2 m ahead, small and off-center so it does not block the view, updated a few times per second without per-frame allocations. Add `RuntimeRootContributor`; the build regenerates the gitignored scene (ROADMAP convention 7), so nothing scene-related is committed. The PlayMode test instantiates the HUD, registers a fake source, and asserts the source's text appears after the next refresh and disappears after unregistering. Explain head-locked vs world-locked and why debug text is head-locked.

### Step 7: Device check
Build dev, deploy (owner OK), launch. Logcat shows one `[SCS.Session]` line with model, fingerprint, Control Glasses version, XREAL SDK version, Unity version and commit. The owner checks HUD visibility and readability in the glasses. Then build release: confirm no HUD and no transcript-category output (a dev-only test message, set up for this check, does not appear).

## Testing

- [ ] `ScsLogTests` (EditMode): level filter, category gating (dev/non-dev × levels), sink fan-out → "Logging privacy"
- [ ] `DeviceInfoTests` (EditMode) → "Device/session info"
- [ ] `HudLinesTests` (EditMode) and `DebugHudTests` (PlayMode, with a registered fake source) → "Debug HUD"
- [ ] `run-tests.sh EditMode` and `PlayMode` PASS (total > 0)
- [ ] Device: `[SCS.Session]` line present with all fields; release build has no HUD; owner sees the HUD (rung 5)
- [ ] `pre-commit-check` passes
- Test data: none

## Documentation / KB Updates

- [ ] New `docs/ai-knowledge/architecture/logging-and-diagnostics.md` (frontmatter, Context keywords: ScsLog, LogCategory, Transcript, privacy, SCS.Session, DebugHud, BuildInfo)
- [ ] `docs/ai-knowledge/README.md` index; `check-kb-index`
- [ ] TMP font license checked against the `RESEARCH.md` row and noted in the KB doc; the KB doc documents `HudLines` for later plans

## Owner Review Checklist

- [ ] The privacy rule is enforced in `ScsLog`, not at call sites, and is tested both ways
- [ ] Every `AndroidJavaObject` is in a `using` block; the Editor build compiles without Android code
- [ ] The HUD allocates nothing per frame and is absent in release builds
- [ ] The generated build info asset never lands in git, and `git status` is clean after a build
- [ ] `SCS.Android` references only `SCS.Core`; features add HUD lines through `HudLines`
- Questions you should be able to answer:
  - What happens to a `Transcript` message in a release build at Debug level, and why?
  - Why does `SCS.Core` not call `Debug.isDebugBuild` directly?
  - What is a JNI local reference, and what goes wrong if you don't dispose `AndroidJavaObject`s?
  - Why must glasses firmware still be recorded by hand?
  - Why can't the player read a `StreamingAssets` file with `File.ReadAllText` on Android?
  - How does a later block (say, in `SCS.XREAL`) show a line on the HUD without referencing `SCS.Runtime`?

## Completion Criteria

- [ ] All listed tests pass headlessly with parsed totals; device session line and owner HUD check recorded in `status.md`
- [ ] KB doc and index updated; font license checked against `RESEARCH.md`
- [ ] Changes committed on `task/foundations/phase-2/task-04-logging-and-session-info` (after the owner's review)
- [ ] `status.md` updated

## Kill Criteria

- None specific to this block.

## Risks, Open Questions, Decisions Needed

- Risk: TMP Essentials adds many assets to the diff. Mitigation: commit them as a separate commit within the task (owner OK), and list them.
- Risk: package visibility hides Control Glasses. Mitigation: the `<queries>` entry (Step 4), or record "unknown" and keep the owner-recorded version.
- Open: should the HUD be toggleable at runtime (e.g. by a phone tap)? Provisional: no, dev-build-only and always on; revisit when the HUD gets in the way.
- Decision needed: none.
