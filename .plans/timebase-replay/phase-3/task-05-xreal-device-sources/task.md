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
- XREAL facts (local 3.1.9 Preview package): `XREALRGBCameraTexture` (`StartCapture`, `StopCapture`, `OnRGBCameraUpdate`, `GetResolution`, `GetTimeStamp`); internally it reads plane pointers with `XREALPlugin.TryGetRGBCameraDataPlane(frameHandle, plane, out IntPtr, out Vector2Int)` and uploads them to textures. Preferred route for SCS: read the planes on the CPU without paying for texture uploads we do not use. Investigate (read-only) whether the public API gives SCS the frame handle or whether the copy must happen from the texture component's event; choose the least invasive public path and never modify the vendor package. `GetHeadPoseAtTime(ulong, float[])` for poses at frame time if task-03 validated it.
- CAMERA permission must be granted before the USB permission; `foundations` `phase-3/task-05-permissions-and-lifecycle` owns the permission flow — this block assumes it.
- Debug HUD and `ScsLog` from `foundations` `phase-2/task-04-logging-and-session-info`: `ScsLog` is the logging facade in `SCS.Core`; HUD lines are registered through the `HudLines` registry in `SCS.Core` (ROADMAP convention 8), so this assembly never references `SCS.Runtime`.
- Assembly direction (ROADMAP section 2): `SCS.XREAL` references `SCS.Core` only (plus the XREAL and Unity XR packages). Both sources take an `ITimeSource` in their constructor (default `ScsTime.Source`, task-01). They are created and owned by the composition root in `SCS.Runtime` (the recorder in task-07 now; the pipeline wiring in `captions-anchoring` `task-05-m1-pipeline-wiring` later), never by code in `SCS.Core`.

## Before You Start

- [ ] task-01, task-02, task-03 merged into the plan branch
- [ ] This task's `status.md` is not already `in-progress` or `complete`
- [ ] **Revisit**: re-read task-03's results and update the steps below (mapping vs arrival, pose-at-time use) before coding (plan edit, owner OK)
- [ ] Hardware: S25, glasses with Eye, patched Control Glasses; versions recorded

## Scope

### In
- `XrealPoseSource` (per-`Update` head pose as `predicted`, optionally pose-at-frame-time samples as `sensor` if validated)
- `XrealFrameSource` (start/stop capture, copy planes into pooled buffers, map the native timestamp with `ClockMapper`, sequence and drop accounting, `timestampQuality`)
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
| `SCS-Unity-Project/Assets/SCS/XREAL/Runtime/SCS.XREAL.asmdef` | modify | references `SCS.Core` only (already added by task-03; confirm) — never `SCS.Runtime` or `SCS.Android` |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Sensors/NumericsConversionsTests.cs` | create | only if conversions are testable without the SDK (move them to a non-gated assembly if needed) |

### Do NOT Modify

- `SCS-Unity-Project/Assets/SCS/Core/Sessions/*`, `Runtime/Diagnostics/SessionWriteBenchmark.cs`, `docs/ai-knowledge/architecture/session-format.md` — owned by phase-3/task-04-session-format
- `SCS-Unity-Project/Packages/com.xreal.xr/` — vendor, never edited
- `Core/Sensors/*` — frozen contract; amend only via `manage-contracts`

## Implementation Steps

### Step 1: Explain the data path and ownership
Draw the path from the SDK's frame to a `FrameSample` in SCS: who owns which memory when, where the timestamp comes from, where mapping happens. Show the read-only investigation of the public XREAL API for CPU plane access and the chosen route. Alternatives rejected: using the YUV textures and reading them back from the GPU (`AsyncGPUReadback`: adds latency and GPU work for data that started on the CPU); editing the vendor package (forbidden).

### Step 2: `NumericsConversions` and `XrealPoseSource`
Implement Unity `Vector3`/`Quaternion` ↔ `System.Numerics` conversion (same axes, no handedness change) with tests. Implement the pose source: each `Update` reads the head pose (tracked camera or XR input centre-eye), stamps the injected `ITimeSource` (normally `ScsTime.Source`) with quality `predicted`, pushes into its queue. If task-03 validated `GetHeadPoseAtTime`, add a method to query the pose at a given capture time (quality `sensor`) for frame consumers. Explain the predicted-vs-sensor distinction with the probe's numbers.

### Step 3: `XrealFrameSource`
Start capture, copy each new frame's planes into pooled buffers (strides preserved), set `sourceTimestamp`, map to `captureTimeNs` via `ClockMapper` (or arrival with quality `arrival` if the kill-criterion fallback applies), count drops when the consumer queue is full. No allocation per frame; no closures in `Update`. Show the pool sizing rationale (frames in flight).

### Step 4: Diagnostics
Add HUD lines and a periodic stats log (rates, drops, mapping residual p50/p95 over a window). No image content in logs.

### Step 5: Device run
Dev build, deploy (owner OK), run with head movement for an owner-set duration. Logcat must show: sources started, frame rate and pose rate, monotonic sequences, drop count, mapping residual summary consistent with task-03. Record what was observed in `status.md` (this is a functional check, not a measurement for the docs; if numbers are worth keeping, add them to the clock-domains measurement doc with metadata).

## Testing

- [ ] EditMode: conversion tests — `tools/unity/run-tests.sh EditMode`, XML parsed
- [ ] Rung 1: Editor and Android builds compile with and without the XREAL package present (the `SCS_XREAL` gate) — compile without the package by checking the gated assembly is skipped cleanly (document how this was checked)
- [ ] Rung 4: device logcat lines listed in step 5
- [ ] Existing tests still pass; `pre-commit-check` passes
- Test data: none (live sensors; no recording in this block)

## Documentation / KB Updates

- [ ] `docs/ai-knowledge/architecture/timebase.md`: "Device sources" section (how frames and poses are stamped, quality fields) — this doc is not owned by a sibling in phase 3, so editing it here is allowed
- [ ] `SCS-Unity-Project/AGENTS.md`: none needed unless a new rule emerges

## Owner Review Checklist

- [ ] Frame plane bytes are copied before the SDK can reuse them; buffers are released after use
- [ ] Every sample's quality field is honest (predicted vs sensor vs arrival)
- [ ] No allocations, LINQ or closures in `Update` paths
- [ ] The vendor package is untouched
- Questions you should be able to answer:
  - Why is the pose read in `Update` labelled `predicted`?
  - What would happen if we kept the SDK's plane pointer instead of copying?
  - How do you know from the logs that frames are being dropped, and by whom?
  - Why does `SCS.XREAL` compile away in a clone without the SDK?
  - Why may `SCS.XREAL` reference `SCS.Core` but not `SCS.Runtime`?

## Completion Criteria

- [ ] Both sources implemented per the frozen contract
- [ ] Device run shows expected rates, monotonic sequences, honest quality fields and mapping residuals consistent with task-03
- [ ] Changes committed on `task/timebase-replay/phase-3/task-05-xreal-device-sources` (owner approved)
- [ ] `status.md` updated

## Kill Criteria
- If the public XREAL API offers no CPU access to frame planes and texture readback is the only path, stop and bring the options (readback cost measurement, or Y-plane-only via a different public API) to the owner before continuing — it changes `vision-face-tracking` `task-01-frame-preprocessing`.

## Risks, Open Questions, Decisions Needed

- `OnRGBCameraUpdate` timing relative to frame arrival — covered by task-03's arrival analysis.
- Pose world origin vs Unity rig origin — log both; `captions-anchoring` `task-01-camera-geometry` settles conventions.
- Copy cost per frame at full resolution — logged; if high, revisit D5 and the vision downscale path.
- No owner decision needed beyond the revisit step.
