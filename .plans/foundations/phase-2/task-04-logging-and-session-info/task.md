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

Give SCS one logging facade (`ScsLog`) with levels, tags and a privacy rule for transcript and bystander text. Add a device/session info collector behind an interface, with the first `SCS.Android` bridge and an Editor stub. Add a head-locked debug HUD shown only in dev builds.

## Why it matters

Every later block reports through logs: device rungs are proven from logcat, and measurements need the metadata of AGENTS.md constraint 2. One facade keeps tags consistent and enforces privacy in one place: no verbose bystander transcripts (constraints 3 and 2; ROADMAP section 4, privacy). The device info collector feeds the session manifest (`timebase-replay` task-04) and every measurement doc. The HUD is the agent-free way for the owner to see app state in the glasses.

## Concepts you will learn

- **Logging facades and sinks**: code logs through a small interface (level, tag, message, content category). Sinks decide where messages go: Unity's logger (which reaches logcat as tag `Unity`), a test sink, later a file. Keeping the facade in engine-free `SCS.Core` means core logic can log without depending on Unity. Links: [ILogHandler](https://docs.unity3d.com/6000.0/Documentation/ScriptReference/ILogHandler.html), [Debug.unityLogger](https://docs.unity3d.com/6000.0/Documentation/ScriptReference/Debug-unityLogger.html).
- **Privacy by construction**: instead of trusting every call site, messages carry a content category (`Diagnostic`, `Transcript`). The facade drops `Transcript` content unless the build is a dev build **and** the level is Debug. That turns the privacy rule into a tested property.
- **Calling Android APIs from C#**: `AndroidJavaClass`/`AndroidJavaObject` call Java through JNI. Each object holds a JNI reference and must be disposed (`using`). Platform code sits behind `#if UNITY_ANDROID && !UNITY_EDITOR` with an Editor stub (constraint 8). Links: [AndroidJavaObject](https://docs.unity3d.com/6000.0/Documentation/ScriptReference/AndroidJavaObject.html), [Build.FINGERPRINT](https://developer.android.com/reference/android/os/Build#FINGERPRINT), [PackageManager](https://developer.android.com/reference/android/content/pm/PackageManager).
- **Build-time information**: some facts (the XREAL package version, the git commit) exist only in the Editor at build time. A build preprocessor (`IPreprocessBuildWithReport`) can write them into a small file the player reads. Link: [IPreprocessBuildWithReport](https://docs.unity3d.com/6000.0/Documentation/ScriptReference/Build.IPreprocessBuildWithReport.html).
- **Text in XR with TextMeshPro**: TextMeshPro renders signed-distance-field text that stays sharp when scaled, which matters for captions later. A head-locked HUD is parented to the camera at a fixed distance. Link: [TextMeshPro in uGUI 2.0](https://docs.unity3d.com/Packages/com.unity.ugui@2.0/manual/TextMeshPro/index.html).

## Context

- Assemblies from task-01: `SCS.Core` (engine-free), `SCS.Runtime`, test asmdefs. This task creates `SCS.Android` (`Assets/SCS/Android/`, `includePlatforms: Android, Editor`, references `SCS.Core`) following SCS-Unity-Project/AGENTS.md "Native bridge": C# interface + Editor stub + Android implementation, `AndroidJavaObject` in `using`.
- Existing log conventions to preserve: `SCS.NetBind` (Java tag, not touched) and `[SCS.XREAL]` (lens reset). `ScsLog` tags follow `SCS.{Area}`. The Unity sink prefixes `[SCS.{Area}]` because Unity writes everything under the logcat tag `Unity`.
- Device info fields (DEV_SETUP section 11): `Build.MODEL`, `Build.FINGERPRINT`, Android release and SDK int, SCS `versionName`/`versionCode`, Control Glasses `versionName` (package `com.xreal.glassescontrol`; Android 11+ package visibility may require a `<queries>` entry in the manifest: check, and if needed add it through a manifest mechanism that keeps Unity's main manifest generated, e.g. a tiny `.androidlib` or Unity's manifest options; explain the choice), Unity version, XREAL package version (build time), git commit (build time). Glasses firmware is not readable here; it stays an owner-recorded field.
- Build info file: a preprocessor writes `scs-build-info.json` into a gitignored `Assets/StreamingAssets/BuildInfo/` folder, and a postprocessor deletes it after the build (add the gitignore entry). Alternatives to explain: a generated C# file (dirties the tree), `PlayerSettings` fields (limited). The Editor play mode reads the same values directly.
- HUD: TextMeshPro needs the "TMP Essential Resources" once. In the scratch project the batchmode import was asynchronous and did nothing, so import through the Editor UI (Window > TextMeshPro > Import TMP Essential Resources) with the owner. Then commit the assets with their `.meta` and record the bundled font's license (LiberationSans; check the license file that ships with it) in this task's KB doc and `status.md` Artifacts **before** committing the import. RESEARCH.md is owned by task-03 in this phase, so the RESEARCH stack-table row is added by phase-3/task-06-unity-line-decision (which owns RESEARCH.md in phase 3). HUD content: app version, XR loader state, frame time (from `Time.unscaledDeltaTime`, smoothed), uptime. The timebase plan later replaces uptime with the monotonic clock.
- Scene: add an `SCS` root with an `ScsBootstrap` component (installs the Unity log sink, collects device info at start, logs one `SCS.Session` line) and the HUD under the camera. Do this by modifying `BootstrapSceneBuilder` (from task-02, phase 1) and regenerating the scene, never by editing YAML.

## Before You Start

- [ ] Every task in `Depends On` is `complete` or `adapted` with review `passed` or `waived` on the plan branch (merged); task-02 is merged too (this task modifies its scene builder)
- [ ] This task's `status.md` is not already `in-progress` or `complete`
- [ ] Read SCS-Unity-Project/AGENTS.md (native bridge, patterns), AGENTS.md constraints 3, 8, 10, ROADMAP section 7

## Scope

**In**:
- `ScsLog` (levels, tags, categories, sinks, dev-build flag injected).
- The Unity sink.
- `IDeviceInfoProvider` with Android and Editor implementations, plus the `DeviceInfo` data type.
- The build info pre/post step.
- `ScsBootstrap`, `DebugHud`, the TMP essentials import, and the scene builder update.
- Tests.

**Out**:
- File logging and an event log (`m1-evaluation` task-01).
- The monotonic clock (`timebase-replay` task-01).
- App state display (task-05 adds a state line to the HUD).
- Remote log upload (never; constraint 1).

## File Ownership

| File | Action | Notes |
|------|--------|-------|
| `SCS-Unity-Project/Assets/SCS/Core/Logging/ScsLog.cs`, `LogLevel.cs`, `LogCategory.cs`, `ILogSink.cs` | create | Engine-free; no allocations on filtered-out messages (check level before formatting) |
| `SCS-Unity-Project/Assets/SCS/Core/Diagnostics/DeviceInfo.cs`, `IDeviceInfoProvider.cs` | create | Uses `ProductVersion` from task-01 |
| `SCS-Unity-Project/Assets/SCS/Android/SCS.Android.asmdef` | create | Android + Editor |
| `SCS-Unity-Project/Assets/SCS/Android/Diagnostics/AndroidDeviceInfoProvider.cs` | create | `#if UNITY_ANDROID && !UNITY_EDITOR`; Editor stub in the same file or a sibling |
| `SCS-Unity-Project/Assets/SCS/Runtime/Logging/UnityLogSink.cs` | create | |
| `SCS-Unity-Project/Assets/SCS/Runtime/Bootstrap/ScsBootstrap.cs` | create | |
| `SCS-Unity-Project/Assets/SCS/Runtime/Diagnostics/DebugHud.cs` | create | Dev builds only (`Debug.isDebugBuild`); no allocations per frame (update text at a low rate, reuse a `StringBuilder`/`SetText` with arguments) |
| `SCS-Unity-Project/Assets/SCS/Runtime/Diagnostics/BuildInfo.cs` | create | Reads the JSON (player) or Editor values |
| `SCS-Unity-Project/Assets/SCS/Runtime/SCS.Runtime.asmdef` | modify | Reference `SCS.Android`, `Unity.TextMeshPro` |
| `SCS-Unity-Project/Assets/SCS/Editor/Build/BuildInfoStep.cs` | create | `IPreprocessBuildWithReport` / `IPostprocessBuildWithReport` |
| `SCS-Unity-Project/Assets/SCS/Editor/Build/BootstrapSceneBuilder.cs` | modify | Adds the `SCS` root and HUD |
| `SCS-Unity-Project/Assets/Scenes/Bootstrap.unity` | modify (regenerated) | |
| `SCS-Unity-Project/Assets/TextMesh Pro/**` | create (import) | With `.meta` files; license recorded |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Logging/ScsLogTests.cs`, `Diagnostics/DeviceInfoTests.cs` | create | |
| `SCS-Unity-Project/Assets/SCS/Tests/PlayMode/DebugHudTests.cs` | create | |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/SCS.Tests.EditMode.asmdef`, `PlayMode/SCS.Tests.PlayMode.asmdef` | modify | New references |
| `.gitignore` | modify | `/SCS-Unity-Project/Assets/StreamingAssets/BuildInfo/` (and its `.meta`) |
| `docs/ai-knowledge/README.md` | modify | Index row for the new logging doc (below), plus anything task-03 reports |
| `docs/ai-knowledge/architecture/logging-and-diagnostics.md` | create | Tags, categories, privacy rule, how to add a sink |

### Do NOT Modify

- `tools/device/**`, `DEV_SETUP.md`, `TODO.md`, `docs/ai-knowledge/development/device-debugging.md`, `docs/measurements/**`, `Assets/SCS/XREAL/Runtime/LensDimmingReset.cs`, `RESEARCH.md`: owned by phase-2/task-03-first-device-run in this phase (the font license row is handed to phase-3/task-06)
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
Write `DeviceInfo`, `IDeviceInfoProvider` and `AndroidDeviceInfoProvider`, which uses `using` blocks for every `AndroidJavaObject`, `android.os.Build` static fields, and `PackageManager.getPackageInfo` (catch `NameNotFoundException` → "not installed"). Check whether package visibility needs a `<queries>` entry on target SDK 30+. Explain JNI references and why disposal matters. The Editor stub returns Editor values. EditMode `DeviceInfoTests` cover formatting and the "unknown" cases.

### Step 5: Build info step
Write `BuildInfoStep` (writes JSON: XREAL package version via `UnityEditor.PackageManager.PackageInfo.FindForAssetPath`, git commit via a `git rev-parse` call that tolerates failure, build profile) and `BuildInfo` (reader). Add the gitignore entry. Explain the alternatives considered. Build once and confirm the JSON is inside the APK and removed from `Assets/` afterwards.

### Step 6: Debug HUD
Import TMP Essentials with the owner (Editor UI), record the license (KB doc + `status.md`), and write `DebugHud`: a world-space canvas child of the camera about 1.5–2 m ahead, small and off-center so it does not block the view, updated a few times per second without per-frame allocations. Update `BootstrapSceneBuilder` and regenerate. The PlayMode test instantiates the HUD and asserts its text is non-empty after a frame. Explain head-locked vs world-locked and why debug text is head-locked.

### Step 7: Device check
Build dev, deploy (owner OK), launch. Logcat shows one `[SCS.Session]` line with model, fingerprint, Control Glasses version, XREAL SDK version, Unity version and commit. The owner checks HUD visibility and readability in the glasses. Then build release: confirm no HUD and no transcript-category output (a dev-only test message, set up for this check, does not appear).

## Testing

- [ ] `ScsLogTests` (EditMode): level filter, category gating (dev/non-dev × levels), sink fan-out → "Logging privacy"
- [ ] `DeviceInfoTests` (EditMode) → "Device/session info"
- [ ] `DebugHudTests` (PlayMode) → "Debug HUD"
- [ ] `run-tests.sh EditMode` and `PlayMode` PASS (total > 0)
- [ ] Device: `[SCS.Session]` line present with all fields; release build has no HUD; owner sees the HUD (rung 5)
- [ ] `pre-commit-check` passes
- Test data: none

## Documentation / KB Updates

- [ ] New `docs/ai-knowledge/architecture/logging-and-diagnostics.md` (frontmatter, Context keywords: ScsLog, LogCategory, Transcript, privacy, SCS.Session, DebugHud, BuildInfo)
- [ ] `docs/ai-knowledge/README.md` index; `check-kb-index`
- [ ] TMP font license recorded in the KB doc and `status.md` (RESEARCH row handed to phase-3/task-06)

## Owner Review Checklist

- [ ] The privacy rule is enforced in `ScsLog`, not at call sites, and is tested both ways
- [ ] Every `AndroidJavaObject` is in a `using` block; the Editor build compiles without Android code
- [ ] The HUD allocates nothing per frame and is absent in release builds
- [ ] The generated build info file never lands in git
- Questions you should be able to answer:
  - What happens to a `Transcript` message in a release build at Debug level, and why?
  - Why does `SCS.Core` not call `Debug.isDebugBuild` directly?
  - What is a JNI local reference, and what goes wrong if you don't dispose `AndroidJavaObject`s?
  - Why must glasses firmware still be recorded by hand?

## Completion Criteria

- [ ] All listed tests pass headlessly with parsed totals; device session line and owner HUD check recorded in `status.md`
- [ ] KB doc and index updated; font license recorded for task-06
- [ ] Changes committed on `task/foundations/phase-2/task-04-logging-and-session-info` (after the owner's review)
- [ ] `status.md` updated

## Kill Criteria

- None specific to this block.

## Risks, Open Questions, Decisions Needed

- Risk: TMP Essentials adds many assets to the diff. Mitigation: commit them as a separate commit within the task (owner OK), and list them.
- Risk: package visibility hides Control Glasses. Mitigation: the `<queries>` entry (Step 4), or record "unknown" and keep the owner-recorded version.
- Open: should the HUD be toggleable at runtime (e.g. by a phone tap)? Provisional: no, dev-build-only and always on; revisit when the HUD gets in the way.
- Decision needed: none.
