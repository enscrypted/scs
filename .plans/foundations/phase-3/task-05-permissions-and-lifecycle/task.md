# Task: App state machine, permissions, pause/resume

**Plan**: Foundations: SCS runs on the glasses, with tests and a device loop (foundations)
**Phase**: 3
**Task ID (phase-local)**: task-05
**Task Path**: phase-3/task-05-permissions-and-lifecycle
**Depends On**: phase-2/task-03-first-device-run, phase-2/task-04-logging-and-session-info
**Issue**: none
**Milestone**: M0 ([ROADMAP section 1](../../../ROADMAP.md#1-product-goal-and-milestones))
**Verification rung required**: 4 (device: state transitions and permission order in logcat), with EditMode tests (rung 2) for every transition
**Revisit before executing**: none
**Risk area**: permissions and device lifecycle (both reviews, then re-review)

## Objective

Model the app's top-level lifecycle as a small, tested state machine: `Starting`, `WaitingForPermissions`, `WaitingForGlasses`, `Running`, `Paused`, `Error`. Request Android permissions in the order XREAL needs: CAMERA before the USB permission, RECORD_AUDIO when a feature needs it. Handle pause/resume and glasses unplug/replug truthfully, and record how the device actually behaves.

## Why it matters

Camera, audio and XR all depend on permissions and on the glasses being present. A missing permission or a silent pause must show as an honest state, not as frozen captions (TODO.md M1–M3, "make recoverable failures visible"). XREAL's FAQ says CAMERA must be granted before the USB permission for the Eye on Android 16+, and the SDK never asks for CAMERA itself. Getting this right once means the timebase and vision plans can simply require "camera allowed".

## Concepts you will learn

- **Finite-state machines**: a fixed set of states and allowed transitions, each triggered by an event. Writing the lifecycle this way makes impossible states (for example "running without permission") unrepresentable, and lets every transition be unit-tested. Link: [Finite-state machine](https://en.wikipedia.org/wiki/Finite-state_machine).
- **Android runtime permissions**: dangerous permissions (CAMERA, RECORD_AUDIO) are declared in the manifest and requested at runtime; the user can deny them, or deny them permanently. Unity wraps the request in `UnityEngine.Android.Permission` with callbacks. Links: [Request runtime permissions](https://developer.android.com/training/permissions/requesting), [Unity Permission](https://docs.unity3d.com/6000.0/Documentation/ScriptReference/Android.Permission.html).
- **USB host permission**: the Eye is a USB (UVC) device on the glasses, and opening it needs a separate per-device USB permission dialog that runtime-permission APIs cannot pre-grant. Link: [USB host overview](https://developer.android.com/develop/connectivity/usb/host), [XREAL FAQ](https://docs.xreal.com/Frequently%20Asked%20Questions).
- **Unity application lifecycle**: `OnApplicationPause`/`OnApplicationFocus` fire when the activity pauses. With XREAL Multi Resume disabled (a Samsung requirement), locking the phone or leaving the app pauses it. Links: [OnApplicationPause](https://docs.unity3d.com/6000.0/Documentation/ScriptReference/MonoBehaviour.OnApplicationPause.html), [Screen.sleepTimeout](https://docs.unity3d.com/6000.0/Documentation/ScriptReference/Screen-sleepTimeout.html).

## Context

- Manifest permissions come from `XREALSettings.AddtionalPermissions` (sic; the SDK's spelling). `XREALManifestProvider` adds `android.permission.<entry>` per entry. Set it in `XrealSettingsSetup` (SCS > Apply Project Settings), not by hand, from one list `XrealSettingsSetup.ManifestPermissions` (idempotent). This block adds `CAMERA`.
- **Public API for later plans** (this block defines it; `audio-capture` `task-01-android-audio-capture` is the first consumer, registering `RECORD_AUDIO`):
  - `SCS.Core/Permissions/IPermissionGate.cs`: `PermissionState GetState(string androidPermission)` (`Unknown`, `Granted`, `Denied`, `DeniedPermanently`) and an event-free poll model (`bool TryGetChange(out PermissionChange change)`, drained by the controller on the main thread).
  - `SCS.Core/Permissions/PermissionRequirements.cs`: a registry. `PermissionRequirements.Register(string androidPermission, int order, string reason, bool requiredForRunning)`; CAMERA is registered by this block with `order` 0 so it is always requested first. A feature registers its permission from its own composition code in `SCS.Runtime` before `AppController` starts requesting.
  - The manifest side: one added entry in `XrealSettingsSetup.ManifestPermissions` (the later plan owns that one-line edit and calls it out).
  - `SCS.Core/App/AppStateHost.cs` (planning review round 3): an engine-free holder of the current app state, `AppStateHost.Current` (an `AppState`) plus a `Changed` event raised on the main thread. Only `AppController` writes it, and that is enforced, not just a convention: the setter is not public; `AppStateHost.ClaimWriter()` hands out a single `AppStateWriter` token (a second claim throws), `AppController` claims it at startup and sets the state only through it, and tests use an internal reset hook (the `[assembly: InternalsVisibleTo("SCS.Tests.EditMode")]` attribute sits in `AppStateHost.cs` itself, so no shared `AssemblyInfo` file is touched). Dev drivers and probes in `SCS.XREAL`, `SCS.Android` and `SCS.Replay`, which may reference `SCS.Core` only, wait for `AppStateHost.Current == AppState.Running` instead of reaching into `SCS.Runtime` (first consumers: `timebase-replay` `phase-2/task-03-clock-domain-probe`, `phase-3/task-05-xreal-device-sources`, `phase-4/task-07-session-recorder`; `audio-capture` `task-01-android-audio-capture`).
  - Interfaces and the registry live in `SCS.Core` so `SCS.Android` (implementation), `SCS.XREAL` and `SCS.Runtime` can all use them without breaking the reference direction (ROADMAP section 2).
- Who triggers the USB prompt: the XREAL SDK, when the RGB camera starts. The frame source arrives in `timebase-replay` `phase-3/task-05-xreal-device-sources`. To verify the order here, add a **dev-only permission check toggle** that starts and stops `XREALRGBCameraTexture` capture once CAMERA is granted, then logs the result. It never reads, stores or displays frames. Remove it, or keep it dev-only, as the owner prefers.
- Glasses presence: the XR loader state (`XRGeneralSettings.Instance.Manager.isInitializationComplete`, `activeLoader is XREALXRLoader`, as in `LensDimmingReset`), and any XREAL callbacks for glasses connection. Read `XREALCallbackHandler` in the local package to see which events exist (read only, never copy). Record exactly what the SDK reports on unplug/replug, because the behavior is unknown.
- Dev builds keep the screen awake (`Screen.sleepTimeout = SleepTimeout.NeverSleep`), because locking the phone pauses the app and ends mic access (scratch audio-probe note).
- The HUD from task-04 gets a state line; `ScsLog` tag `SCS.App` logs every transition.
- Pre-granting with `adb install -g` or `pm grant` is a device change: ask first, and don't use it for this test, which must exercise the real dialogs.

## Before You Start

- [ ] Every task in `Depends On` is `complete` or `adapted` with review `passed` or `waived` on the plan branch (merged)
- [ ] This task's `status.md` is not already `in-progress` or `complete`
- [ ] Read XREAL FAQ #9 (CAMERA before USB), DEV_SETUP 8 and 8a, `device-debugging.md` "Launching on the glasses", ROADMAP section 7
- [ ] Owner present for dialogs, unplug/replug and lock tests

## Scope

**In**:
- `AppStateMachine` in Core with tests.
- `AppStateHost` in Core (current state + main-thread `Changed` event; single writer enforced by the `ClaimWriter()` token that `AppController` holds) with tests.
- `AppController` in Runtime.
- `IPermissionGate` and the `PermissionRequirements` registry in `SCS.Core`; `PermissionGate` implementation in `SCS.Android` (with an Editor stub); the documented API for later plans.
- The `XrealSettingsSetup` CAMERA entry.
- The dev-only camera permission check.
- NeverSleep in dev.
- HUD state line.
- Device observations recorded.

**Out**:
- Frame capture (`timebase-replay`).
- Audio capture and RECORD_AUDIO declaration (`audio-capture`).
- In-glasses permission UI polish: prompts appear on the phone screen, and the HUD text tells the wearer to look at the phone.

## File Ownership

Paths in this table are repo-relative. Short paths starting with `Assets/`, `Packages/` or `ProjectSettings/` (in Do NOT Modify and the steps) are relative to `SCS-Unity-Project/`.

| File | Action | Notes |
|------|--------|-------|
| `SCS-Unity-Project/Assets/SCS/Core/App/AppState.cs`, `AppEvent.cs`, `AppStateMachine.cs` | create | Pure transitions; events in, state + reason out |
| `SCS-Unity-Project/Assets/SCS/Core/App/AppStateHost.cs` | create | Static `Current` + `Changed` (raised on the main thread); single writer enforced by `ClaimWriter()` → `AppStateWriter` token (second claim throws; internal test reset); engine-free so lower assemblies can read it |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/App/AppStateHostTests.cs` | create | Initial state, change notification, no event when the state is unchanged, a second `ClaimWriter()` throws, reset between tests |
| `SCS-Unity-Project/Assets/SCS/Core/Permissions/IPermissionGate.cs`, `PermissionState.cs`, `PermissionRequirements.cs` | create | Public API for later plans (Context); engine-free |
| `SCS-Unity-Project/Assets/SCS/Android/Permissions/PermissionGate.cs` | create | Implements `IPermissionGate`: requests registered permissions in `order` via Unity `Permission` callbacks, queues results for the main thread; Editor stub always granted |
| `SCS-Unity-Project/Assets/SCS/Runtime/App/AppController.cs` | create | Feeds the machine from Unity callbacks, loader state, gate results; logs `SCS.App` |
| `SCS-Unity-Project/Assets/SCS/XREAL/Runtime/Diagnostics/CameraPermissionCheck.cs` | create | Dev-only; references `SCS.Core` only; exposes a static `Run(...)` that `AppController` calls (Runtime → XREAL, gated by `SCS_XREAL`); start/stop capture; never touches frames |
| `SCS-Unity-Project/Assets/SCS/XREAL/Editor/XrealSettingsSetup.cs` | modify | Introduce `ManifestPermissions` (the single list later plans extend) with `CAMERA`; applied to `AddtionalPermissions` idempotently |
| `SCS-Unity-Project/Assets/SCS/Runtime/App/AppStateHudLine.cs` | create | `IHudLineSource` registered with `HudLines`; `DebugHud.cs` itself is not edited |
| `SCS-Unity-Project/Assets/SCS/Runtime/Bootstrap/ScsBootstrap.cs` | modify | Creates `AppController` at runtime (ScsBootstrap itself is installed by phase-2/task-04's `RuntimeRootContributor`, ROADMAP convention 7, so no new contributor and no scene edit); NeverSleep in dev |
| `SCS-Unity-Project/Assets/SCS/XREAL/Runtime/Session/XrealSessionState.cs` | create | Static, allocation-free query: loader initialized and active loader is XREAL (the check `LensDimmingReset` uses); called by `AppController` under `#if SCS_XREAL` |
| `SCS-Unity-Project/Assets/SCS/Runtime/SCS.Runtime.asmdef` | modify | Add `SCS.XREAL` and `Unity.XR.Management` references plus a `versionDefines` entry (`com.xreal.xr` → `SCS_XREAL`), so XREAL calls compile only with the SDK (ROADMAP section 2). `com.unity.xr.management` is declared directly in `manifest.json` (with its license row) by phase-1/task-02-build-and-deploy, so the reference still resolves in a clone without the SDK |
| `SCS-Unity-Project/Assets/SCS/XREAL/Runtime/SCS.XREAL.asmdef` | modify | Add the `SCS.Core` reference (needed by `CameraPermissionCheck`; later plans must not re-add it) |
| `SCS-Unity-Project/Assets/XR/Settings/XREALSettings.asset` | modify (by the settings script) | Called out |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/App/AppStateMachineTests.cs` | create | Every transition and every rejected transition |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Permissions/PermissionRequirementsTests.cs` | create | Ordering (CAMERA first), duplicates, required-for-running flag |
| `SCS-Unity-Project/Assets/SCS/Tests/PlayMode/App/AppControllerTests.cs` | create | Fakes for gate and loader; a second registered permission is requested after CAMERA |
| `docs/ai-knowledge/development/device-debugging.md` | modify | Observed permission order, pause/resume, unplug/replug behavior |
| `docs/ai-knowledge/architecture/logging-and-diagnostics.md` | modify | `SCS.App` tag and states (or a new `app-lifecycle.md`: choose and index) |

### Do NOT Modify

- `ProjectVersion.txt`, `Packages/*`, `DEV_SETUP.md`, `RESEARCH.md`, `TODO.md`, `.plans/ROADMAP.md`, `docs/measurements/**`: owned by phase-3/task-06-unity-line-decision in this phase
- `Assets/Plugins/Android/**`

## Implementation Steps

### Step 1: Explain states and events
Present the state diagram: `Starting → WaitingForPermissions → WaitingForGlasses → Running ⇄ Paused`, any state `→ Error` with a reason, and recovery paths (permission granted later, glasses replugged). List events: `PermissionsResolved(granted/denied)`, `GlassesReady`, `GlassesLost`, `AppPaused`, `AppResumed`, `Fatal(reason)`. Discuss what "Running" requires. Rejected: scattered booleans (impossible combinations); Unity Animator state machines (designer tool, not testable logic).

### Step 2: `AppStateMachine` with tests first
Write `AppStateMachineTests` as a transition table (valid transitions produce the expected state; invalid ones are rejected and logged, never crash), then the machine. Engine-free. Then `AppStateHostTests` and `AppStateHost`: explain why lower assemblies need a read-only view of the state in `SCS.Core` (they may not reference `SCS.Runtime`, ROADMAP section 2), why there is exactly one writer, and why `Changed` is raised only on the main thread (consumers touch Unity objects).

### Step 3: Permission API and gate
Write `IPermissionGate`, `PermissionState` and `PermissionRequirements` in `SCS.Core` with `PermissionRequirementsTests` first; explain why the API lives in Core (reference direction) and how a later plan uses it (register a requirement + add one manifest entry; no edits to the state machine). Then explain Unity's `Permission.RequestUserPermission` with `PermissionCallbacks`. These are C# delegates, not native callbacks, but they can arrive outside the expected frame, so queue results for the main thread. Implement `PermissionGate`: it asks for the registered permissions in `order` (CAMERA first), and reports granted, denied, or denied-and-don't-ask-again. Editor stub: granted. Add `ManifestPermissions` with `CAMERA` in `XrealSettingsSetup` and re-apply settings. Verify with `aapt2 dump permissions`. Document the API in the KB doc.

### Step 4: `AppController` and the HUD state line
Add the asmdef references (gated `SCS.XREAL`, `Unity.XR.Management`, the `versionDefines` entry) and `XrealSessionState`; explain why the reference is gated and why `ScsBootstrap` (already in the scene) creates the controller instead of a new scene contributor. Wire Unity callbacks, loader polling through `XrealSessionState` (low rate, no allocations; Editor and SDK-less builds report "no glasses") and gate results into the machine; publish every transition to `AppStateHost` (the controller is its only writer); log transitions (`SCS.App`); show the state on the HUD by registering an `IHudLineSource` with `HudLines` (phase-2/task-04); set NeverSleep in dev. PlayMode tests with fake gate and loader. **Dev drivers in the Editor:** later plans add dev-only `[RuntimeInitializeOnLoadMethod]` drivers (ROADMAP convention 7) that also run in Editor PlayMode; they must wait on `AppStateHost.Current == Running` and do nothing in the Editor unless a test opts in, so `AppControllerTests` and every later PlayMode test either tolerates them or disables them through a test switch the driver checks (document the switch in the KB doc). Re-run `tools/unity/check-no-sdk-compile.sh` (phase-1/task-02): the new gated reference must keep the SDK-less clone compiling.

### Step 5: Dev-only camera permission check
`CameraPermissionCheck` (`SCS.XREAL`, dev builds only): after `Running` and CAMERA granted, start capture once, wait for the USB dialog outcome or the first update event, log success/failure, stop. Explain why it never touches frame data (privacy; the frame source is a later block).

### Step 6: Device observations
Fresh install (owner OK; no `-g`), then run the dialog sequence. Record: dialog order (CAMERA, then the USB device prompt or prompts; re-enumeration can cause two), deny paths, re-grant via settings (owner), phone lock and unlock, home and back, glasses unplug while running, replug, Control Glasses restart. For each case, record the states and the SDK/loader signals seen in logcat. Write the results into `device-debugging.md` as observations with the full version set.

## Testing

- [ ] `AppStateMachineTests` (EditMode): every valid and invalid transition → "Permissions and lifecycle"
- [ ] `AppStateHostTests` (EditMode): `Current` follows the controller's transitions; `Changed` fires once per real change; only the claimed writer token can set the state and a second claim throws
- [ ] `AppControllerTests` (PlayMode) with fakes
- [ ] `run-tests.sh EditMode` / `PlayMode` PASS (total > 0)
- [ ] Device: logcat shows CAMERA granted before the USB prompt; the state sequence for each observed case is recorded (rung 4)
- [ ] `aapt2` shows CAMERA declared
- [ ] `check-no-sdk-compile.sh` passes after the gated `SCS.Runtime` → `SCS.XREAL` reference (rung 1)
- [ ] `pre-commit-check` passes
- Test data: none (camera started without reading frames)

## Documentation / KB Updates

- [ ] `device-debugging.md` observations (with versions and date from `date`)
- [ ] Lifecycle states, the `SCS.App` tag and the permission API for later plans documented; `check-kb-index` if a new doc is added

## Owner Review Checklist

- [ ] No state can be "Running" while CAMERA is denied
- [ ] Invalid transitions are logged and ignored, never thrown into Unity's loop
- [ ] The camera check never reads, stores or shows frames, and exists only in dev builds
- [ ] All settings changes went through `XrealSettingsSetup` and are called out
- [ ] `AppStateHost` has exactly one writer (`AppController`, holding the `ClaimWriter()` token; enforced by a test) and no Unity types
- [ ] The permission API (`IPermissionGate`, `PermissionRequirements`, `XrealSettingsSetup.ManifestPermissions`) and `AppStateHost` are documented in the KB for later plans, and `SCS.XREAL`/`SCS.Android` reference only `SCS.Core`
- Questions you should be able to answer:
  - Why must CAMERA be granted before the USB permission, and who triggers each dialog?
  - What happens to SCS when you lock the phone, and why (Multi Resume)?
  - What did the SDK report when you unplugged the glasses, and which state did SCS show?
  - How would a later plan add RECORD_AUDIO without editing the state machine?
  - How does a dev driver in `SCS.XREAL` know the app is `Running` without referencing `SCS.Runtime`?

## Completion Criteria

- [ ] Tests pass with parsed totals; device observations recorded for every case in Step 6
- [ ] Docs updated
- [ ] Changes committed on `task/foundations/phase-3/task-05-permissions-and-lifecycle` (after the owner's review)
- [ ] `status.md` updated

## Kill Criteria

- The USB prompt appears before CAMERA can be granted, or the camera never starts even with CAMERA granted first, after the diagnosis steps. Stop and record it as a defect against the XREAL/Android 17 setup. Camera-dependent plans wait for the owner's decision.

## Risks, Open Questions, Decisions Needed

- Risk: the SDK gives no explicit glasses-lost event. Mitigation: infer from loader/subsystem state, and record what is and isn't observable.
- Risk: reinstalling revokes USB permissions (device-debugging KB). Mitigation: expected; record it.
- Open: should `Error` be recoverable without restarting the app? Provisional: yes for permission and glasses errors (re-check loop); no for loader failure (needs a restart; HUD says so).
- Decision needed: keep `CameraPermissionCheck` after this block (dev-only diagnostic) or remove it? Owner, at review.
