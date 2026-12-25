# Task: XREAL pose and frame sources

**Plan**: Timebase and sensor interfaces with record and replay (timebase-replay)
**Phase**: 3
**Task ID (phase-local)**: task-05
**Task Path**: phase-3/task-05-xreal-device-sources
**Depends On**: phase-1/task-01-monotonic-clock, phase-1/task-02-sample-types-and-buffers, phase-2/task-03-clock-domain-probe
**Issue**: none
**Milestone**: [M0 Foundations](../../../ROADMAP.md#1-product-goal-and-milestones)
**Verification rung required**: 4
**Revisit before executing**: ⚠ task-03 results (timestamp domain and `ClockMapper` form; whether `GetHeadPoseAtTime` returns valid past poses; Eye resolution)

What may change: whether frames are stamped by mapping or by arrival (kill-criterion fallback); whether the pose source samples `GetHeadPoseAtTime` at frame times or only the per-`Update` XR pose; pool sizes.

## Objective

Implement the device implementations of `IPoseSource` and `IFrameSource` over the XREAL SDK, stamping every sample on SCS's `CLOCK_BOOTTIME` timebase using the measured mapping, with copies into pooled buffers and rate/health shown on the debug HUD.

## Why it matters

This is where real glasses data enters SCS through the interfaces that replay also implements. If timestamps are honest here, everything downstream (anchoring captions at frame time, matching speech to faces) inherits correct timing; if not, errors are invisible in the Editor.

## Concepts you will learn

- **Polling a vendor frame API safely.** The SDK hands out plane pointers for the current frame; their memory belongs to the SDK and may be reused on the next frame. Copying the bytes into our own pooled buffer gives the frame a lifetime we control.
  - [Android ImageFormat (YUV_420_888)](https://developer.android.com/reference/android/graphics/ImageFormat)
- **Reading XR head pose in Unity.** Unity exposes the head (centre eye) pose through XR input devices and the tracked camera; the pose sampled in `Update` is predicted for display, so its honest timestamp quality is `predicted`, not `sensor`.
  - [Unity XR input](https://docs.unity3d.com/Manual/xr_input.html)
  - [InputDevice.TryGetFeatureValue](https://docs.unity3d.com/ScriptReference/XR.InputDevice.TryGetFeatureValue.html)
- **Conditional assemblies.** `SCS.XREAL` compiles only when the XREAL package is present (`versionDefines` → `SCS_XREAL`), so clones without the SDK still build (constraint 8).
  - [Unity: assembly definition files](https://docs.unity3d.com/Manual/assembly-definition-files.html)

## Context

- Contract `sensor-samples` (frozen in task-02): ownership, quality fields, drain/release rules. `ClockMapper` and the measured domain from task-03 (`docs/measurements/clock-domains-*.md`, KB timebase doc).
- XREAL facts (local 3.1.9 Preview package, read during planning; never copied here):
  - `XREALRGBCameraTexture` polls a frame in its own `Update`, uploads the planes to textures, **disposes the frame handle, and only then fires `OnRGBCameraUpdate`**. Copying planes from that event is therefore impossible: the handle is already gone.
  - The same polling is public on `XREALPlugin`: `StartRGBCameraDataCapture()`, `TryGetRGBCameraFrame(ref ulong timeStamp)`, `TryAcquireLatestImage(ref int frameHandle, ref Vector2Int resolution, ref ulong timeStamp)`, `TryGetRGBCameraDataPlane(int frameHandle, int planeIndex, out IntPtr dataPtr, out Vector2Int size)`, `IsRGBCameraDataHandleValid(int)`, `DisposeRGBCameraDataHandle(int)`, `StopRGBCameraDataCapture()`. So CPU access to the planes exists; SCS polls these itself and never adds `XREALRGBCameraTexture` to the scene. Re-confirm the names against the pinned package at execution time (read-only).
  - "Latest image" semantics: one consumer acquiring the latest frame can starve another. The plan therefore keeps exactly one poller (this source); if any other component that polls the camera (for example an SDK sample prefab) is present, that is a defect to fix, and Step 3 checks for it.
  - Polling in `Update` cannot see frames that arrived and were replaced between two polls. Dropped frames are derived from gaps in the **source timestamps** (an interval beyond a stated multiple of the measured median frame interval from task-03), not from the SCS sequence counter, which only counts what SCS saw.
  - `GetHeadPoseAtTime(ulong, float[])` for poses at frame time if task-03 validated it.
- CAMERA permission must be granted before the USB permission; `foundations` `phase-3/task-05-permissions-and-lifecycle` owns the permission flow — this block assumes it.
- Debug HUD and `ScsLog` from `foundations` `phase-2/task-04-logging-and-session-info`: `ScsLog` is the logging facade in `SCS.Core`; HUD lines are registered through the `HudLines` registry in `SCS.Core` (ROADMAP convention 8), so this assembly never references `SCS.Runtime`.
- Assembly direction (ROADMAP section 2): `SCS.XREAL` references `SCS.Core` only (plus the XREAL and Unity XR packages). That reference is added by `foundations` `phase-3/task-05-permissions-and-lifecycle`; this block only confirms it.
- Installation for the device run (ROADMAP convention 7): a dev-only `[RuntimeInitializeOnLoadMethod]` driver in `SCS.XREAL` (`XrealSensorsDevDriver`, compiled only with `DEVELOPMENT_BUILD`) creates both sources and the diagnostics once `AppStateHost.Current == Running` (`AppStateHost` in `SCS.Core/App/`, from `foundations` `phase-3/task-05-permissions-and-lifecycle`). It registers both instances in the Core `SensorSourceRegistry` (this block) and is the **only drainer while the app is idle**: it drains each source once and publishes every sample to the registry's fan-out taps, so dev probes in other plans (`vision-face-tracking` `task-01-frame-preprocessing`'s `VisionTimingProbe`, `task-02-face-landmarker-bridge`'s `VisionDevDriver`) consume taps and never drain a source themselves (sources are single-consumer, `sensor-samples` requirement 8). In this block it drains unconditionally (nothing else consumes them yet); phase-4/task-07-session-recorder later adds `SourceModeGate` and makes this driver stop draining unless the gate is `Idle` (ROADMAP convention 13). Mode owners (the recorder in task-07, `M1Pipeline` in `captions-anchoring` `task-05-m1-pipeline-wiring`) take over the **same registered instances** after the driver has stopped draining; they never create a second frame source, because the SDK capture is already started. So this block never edits the Bootstrap scene and does not need `SCS.Runtime`. The permanent owner of the sources is the composition root added later. Both sources take an `ITimeSource` in their constructor (default `ScsTime.Source`, task-01). In dev builds the driver creates and registers them; the permanent creator in every build is the composition root (`captions-anchoring` `task-05-m1-pipeline-wiring`), which registers its instances in the same registry. Code in `SCS.Core` never creates a device source; it only holds the registry and the tap types.

## Before You Start

- [ ] task-01, task-02, task-03 merged into the plan branch
- [ ] This task's `status.md` is not already `in-progress` or `complete`
- [ ] **Revisit**: re-read task-03's results and update the steps below (mapping vs arrival, pose-at-time use) before coding (plan edit, owner OK)
- [ ] Hardware: S25, glasses with Eye, patched Control Glasses; versions recorded

## Scope

### In
- `XrealPoseSource` (per-`Update` head pose as `predicted`, optionally pose-at-frame-time samples as `sensor` if validated)
- `XrealFrameSource` (start/stop capture with `StartRGBCameraDataCapture`/`StopRGBCameraDataCapture`, poll with `TryGetRGBCameraFrame`/`TryAcquireLatestImage`, copy planes into pooled buffers, dispose the handle, map the native timestamp with `ClockMapper`, sequence and drop accounting from source-timestamp gaps, `TimeQuality`)
- `XrealSensorsDevDriver` (dev builds only) that installs the sources and diagnostics for the device run, registers them in `SensorSourceRegistry` and publishes taps while it is the drainer
- `SensorSourceRegistry` and `SampleTaps<T>` in `SCS.Core/Sources/` (frame and pose; like `audio-capture`'s `AudioSourceRegistry` and `AudioTaps`): register/get the current `IFrameSource`/`IPoseSource`, add/remove taps, a drainer `Publish(in sample)` that calls each tap synchronously before the drainer releases the sample (taps copy what they keep; no allocation, interface callbacks, no closures), and a `Drainer` claim so exactly one component drains at a time; EditMode tests
- Conversions Unity ↔ `System.Numerics` in one helper
- HUD lines (via `HudLines`): frame rate, pose rate, drops, mapping residual summary; periodic `ScsLog` stats line

### Out
- Recording (task-07), vision preprocessing (`vision-face-tracking` `task-01-frame-preprocessing`)

## File Ownership

| File | Action | Notes |
|------|--------|-------|
| `SCS-Unity-Project/Assets/SCS/XREAL/Runtime/Sensors/XrealPoseSource.cs` | create | |
| `SCS-Unity-Project/Assets/SCS/XREAL/Runtime/Sensors/XrealFrameSource.cs` | create | |
| `SCS-Unity-Project/Assets/SCS/XREAL/Runtime/Sensors/NumericsConversions.cs` | create | Unity ↔ System.Numerics |
| `SCS-Unity-Project/Assets/SCS/XREAL/Runtime/Sensors/XrealSensorDiagnostics.cs` | create | HUD/log stats |
| `SCS-Unity-Project/Assets/SCS/XREAL/Runtime/Sensors/XrealSensorsDevDriver.cs` | create | `[RuntimeInitializeOnLoadMethod]` driver, `#if DEVELOPMENT_BUILD`; installs sources and diagnostics for device runs (ROADMAP convention 7) |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/XREAL/SCS.Tests.EditMode.XREAL.asmdef` | create | test assembly gated like `SCS.XREAL` (`versionDefines` on `com.xreal.xr` → `SCS_XREAL`, `defineConstraints` `SCS_XREAL` + `UNITY_INCLUDE_TESTS`); references `SCS.XREAL`, `SCS.Core` |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/XREAL/NumericsConversionsTests.cs` | create | conversion tests (need `UnityEngine` and `SCS.XREAL`, so they cannot live in an ungated test assembly) |
| `SCS-Unity-Project/Assets/SCS/Core/Sources/SensorSourceRegistry.cs` | create | current frame/pose source instances, drainer claim, tap list (ROADMAP convention 13) |
| `SCS-Unity-Project/Assets/SCS/Core/Sources/SampleTaps.cs` | create | `ISampleTap<T>` + synchronous fan-out publish; taps copy before return |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Sources/SensorSourceRegistryTests.cs` | create | one drainer at a time, publish reaches every tap before release, takeover by a mode owner keeps the same instance, no allocation per publish |
| `docs/ai-knowledge/architecture/timebase.md` | modify | "Device sources" section (created by phase-1/task-01; the only phase-3 task editing it) |

`SCS.XREAL.asmdef` is not modified here: its `SCS.Core` reference comes from `foundations` `phase-3/task-05-permissions-and-lifecycle` (confirm; if missing, record an Adaptation and add it in this block, which is the only phase-3 task touching it).

### Do NOT Modify

- `SCS-Unity-Project/Assets/SCS/Core/Sessions/*`, `Runtime/Diagnostics/SessionWriteBenchmark.cs`, `docs/ai-knowledge/architecture/session-format.md` — owned by phase-3/task-04-session-format
- `SCS-Unity-Project/Packages/com.xreal.xr/` — vendor, never edited
- `Core/Sensors/*` — frozen contract; amend only via `manage-contracts`

## Implementation Steps

### Step 1: Explain the data path and ownership
Draw the path from the SDK's frame to a `FrameSample` in SCS: who owns which memory when, where the timestamp comes from, where mapping happens. Show (read-only) why the texture component's event cannot be used (handle disposed before the event) and the public polling route SCS uses instead. Alternatives rejected: copying from `OnRGBCameraUpdate` (handle already disposed); reading the YUV textures back from the GPU (`AsyncGPUReadback`: adds latency and GPU work for data that started on the CPU); editing the vendor package (forbidden).

### Step 2: `NumericsConversions` and `XrealPoseSource`
Implement Unity `Vector3`/`Quaternion` ↔ `System.Numerics` conversion (same axes, no handedness change) with tests. Implement the pose source: each `Update` reads the head pose (tracked camera or XR input centre-eye), stamps the injected `ITimeSource` (normally `ScsTime.Source`) with quality `predicted`, pushes into its queue. If task-03 validated `GetHeadPoseAtTime`, add a method to query the pose at a given capture time (quality `sensor`) for frame consumers. Explain the predicted-vs-sensor distinction with the probe's numbers.

### Step 3: `XrealFrameSource`
Start capture with `StartRGBCameraDataCapture()`. Each `Update`: if `TryGetRGBCameraFrame` reports a new frame, `TryAcquireLatestImage`, copy each plane via `TryGetRGBCameraDataPlane` into pooled buffers (strides preserved), and `DisposeRGBCameraDataHandle` in a `finally`. Set `sourceTimestamp`, map to `captureTimeNs` via `ClockMapper` (or arrival with `TimeQuality.Arrival` if the kill-criterion fallback applies). Count two kinds of loss separately: frames missed by polling (source-timestamp gaps) and frames dropped because the consumer queue was full. On start, log a warning if any other camera consumer is active (for example an `XREALRGBCameraTexture` instance exists). No allocation per frame; no closures in `Update`. Show the pool sizing rationale (frames in flight).

### Step 4: Diagnostics
Add HUD lines and a periodic stats log (rates, missed frames from source-timestamp gaps, queue drops, mapping residual p50/p95 over a window). No image content in logs. Add `SensorSourceRegistry` and `SampleTaps<T>` in Core with their EditMode tests (show why the drainer publishes synchronously and releases afterwards: the sample's pooled buffer is reused, so a tap that keeps a reference would see it overwritten). Add `XrealSensorsDevDriver` (dev builds only) that creates the sources and diagnostics once the app is `Running`, registers them, claims the drainer role and publishes every drained sample to the taps. Alternatives rejected: letting each probe drain the source (breaks single-consumer, splits frames between consumers); copying every frame per tap (allocations and copies even when nobody keeps data).

### Step 5: Device run
Dev build, deploy (owner OK), run with head movement for an owner-set duration. Logcat must show: sources started, frame rate and pose rate, monotonic sequences, drop count, mapping residual summary consistent with task-03. Record what was observed in `status.md` (this is a functional check, not a measurement for the docs; if numbers are worth keeping, add them to the clock-domains measurement doc with metadata).

## Testing

- [ ] EditMode: `SensorSourceRegistryTests` (ungated `SCS.Tests.EditMode`, Core only): single drainer, every tap sees each sample before release, takeover keeps the registered instance, no allocation per publish
- [ ] EditMode: conversion tests in the new gated test assembly `SCS.Tests.EditMode.XREAL` (they run only when the XREAL package is present) — `tools/unity/run-tests.sh EditMode`, XML parsed, and the run's total includes them
- [ ] Rung 1: Editor and Android builds compile with and without the XREAL package present (the `SCS_XREAL` gate) — compile without the package by checking the gated assembly is skipped cleanly (document how this was checked)
- [ ] Rung 4: device logcat lines listed in step 5
- [ ] Existing tests still pass; `pre-commit-check` passes
- Test data: none (live sensors; no recording in this block)

## Documentation / KB Updates

- [ ] `docs/ai-knowledge/architecture/timebase.md`: "Device sources" section (how frames and poses are stamped, quality fields) — listed in File Ownership; no phase-3 sibling edits it
- [ ] `SCS-Unity-Project/AGENTS.md`: no edit; the extra gated test assembly `SCS.Tests.EditMode.XREAL` follows the gated-test-asmdef pattern that `foundations` `phase-1/task-01-test-infrastructure` writes there (if that rule is missing, report it rather than editing the file here)

## Owner Review Checklist

- [ ] Frame plane bytes are copied before the SDK can reuse them; buffers are released after use
- [ ] Every sample's quality field is honest (predicted vs sensor vs arrival)
- [ ] No allocations, LINQ or closures in `Update` paths
- [ ] The vendor package is untouched
- Questions you should be able to answer:
  - Why is the pose read in `Update` labelled `predicted`?
  - What would happen if we kept the SDK's plane pointer instead of copying?
  - How do you know from the logs that frames are being dropped, and by whom (missed between polls vs dropped by a full queue)?
  - Why can't SCS copy the planes from `OnRGBCameraUpdate`?
  - Why does `SCS.XREAL` compile away in a clone without the SDK?
  - Why may `SCS.XREAL` reference `SCS.Core` but not `SCS.Runtime`?
  - Why do dev probes use taps instead of draining the frame source, and how does the recorder or pipeline take over the same source instance?

## Completion Criteria

- [ ] Both sources implemented per the frozen contract
- [ ] `SensorSourceRegistry` and taps implemented and tested; the dev driver is the only idle drainer
- [ ] Device run shows expected rates, monotonic sequences, honest quality fields and mapping residuals consistent with task-03
- [ ] Changes committed on `task/timebase-replay/phase-3/task-05-xreal-device-sources` (owner approved)
- [ ] `status.md` updated

## Kill Criteria
- CPU plane access exists in the public API (`TryAcquireLatestImage` / `TryGetRGBCameraDataPlane`), so the earlier "no CPU access" premise does not apply. The kill criterion is: if polling these from SCS fails on device (no frames while capture is started by `StartRGBCameraDataCapture`, invalid handles, or plane data invalid) after checking that no other component consumes the camera, stop and bring the options (start capture through the texture component and accept its upload cost; texture readback with a cost measurement) to the owner before continuing — it changes `vision-face-tracking` `task-01-frame-preprocessing`.
- If missed frames (source-timestamp gaps) exceed what the owner accepts for M1, set as a threshold before the device run, because `Update` polling is too slow, stop and decide with the owner (poll from a dedicated thread if the SDK allows, or accept a lower effective frame rate).

## Risks, Open Questions, Decisions Needed

- Poll timing relative to frame arrival — covered by task-03's arrival analysis.
- Capture started without `XREALRGBCameraTexture` behaves differently from the sample (for example needs a texture-format call first) — Step 3 compares against task-03's probe, which used the same direct calls.
- Pose world origin vs Unity rig origin — log both; `captions-anchoring` `task-01-camera-geometry` settles conventions.
- Copy cost per frame at full resolution — logged; if high, revisit D5 and the vision downscale path.
- No owner decision needed beyond the revisit step.
