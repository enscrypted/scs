# Task: Camera geometry: intrinsics, extrinsics and a pinhole model

**Plan**: Captions anchored to one speaker, with a stable panel and abstain (captions-anchoring)
**Phase**: —
**Task ID (phase-local)**: task-01
**Task Path**: task-01-camera-geometry
**Depends On**: None within the plan (plan dependencies: `timebase-replay` and `vision-face-tracking` merged)
**Issue**: none
**Milestone**: [M1](../../ROADMAP.md#1-product-goal-and-milestones)
**Verification rung required**: 2 (EditMode) and 4 (device values logged and recorded)
**Revisit before executing**: ⚠ if `timebase-replay` `phase-2/task-03-clock-domain-probe` already recorded Eye resolution or intrinsics, start from those values. ⚠ If this task's reprojection check shows large error toward the frame edges, add a distortion step before task-02 (owner decision).

## Objective

Read the Eye camera's geometry from the XREAL SDK on the device (focal length, principal point, resolution, camera pose relative to the head, IMU→camera extrinsic) and build an engine-free pinhole camera model that projects 3D points into the image and turns image points back into rays, with the coordinate conventions pinned down and tested.

## Why it matters

Anchoring a caption to a face (task-02) means turning "the face is at pixel (u, v)" into "the face is in that direction in the world". That conversion is only as good as the camera model and the conventions behind it. A sign error here mirrors every caption; a wrong principal point offsets every caption. M1's "anchored" criterion depends on this block.

## Concepts you will learn

- **Pinhole camera model.** A camera is modelled as a single point (the optical centre) and an image plane. A 3D point (X, Y, Z) in the camera frame lands at pixel u = fx·X/Z + cx, v = fy·Y/Z + cy, where fx, fy are focal lengths in pixels and (cx, cy) is the principal point. Going backwards, a pixel gives a *ray*, not a point: depth is lost. Links: [Pinhole camera model](https://en.wikipedia.org/wiki/Pinhole_camera_model), [Camera resectioning (intrinsic/extrinsic parameters)](https://en.wikipedia.org/wiki/Camera_resectioning).
- **Intrinsics vs extrinsics.** Intrinsics describe the camera itself (fx, fy, cx, cy, and distortion, which the XREAL API does not expose). Extrinsics describe where the camera sits relative to something else: here, the head (`GetDevicePoseFromHead(XREAL_COMPONENT_RGB_CAMERA)`) and the IMU (`GetExtrinsicImuTCameraMain`). Intrinsics are tied to an image resolution; if frames come at another resolution the values scale with it. Link: [Camera resectioning](https://en.wikipedia.org/wiki/Camera_resectioning).
- **Coordinate frames and handedness.** Unity's world is left-handed with Y up and the camera looking along +Z. Computer-vision image coordinates usually put the origin at the top-left with y pointing *down*, and the common camera frame (OpenCV style) is right-handed with y down. Converting between them is a fixed axis flip that must be applied exactly once. The vision contract already uses top-left, y-down normalised coordinates. Links: [Unity Transform](https://docs.unity3d.com/6000.0/Documentation/Manual/class-Transform.html), [Unity rotation and orientation](https://docs.unity3d.com/6000.0/Documentation/Manual/QuaternionAndEulerRotationsInUnity.html), [XREAL: access the RGB camera](https://docs.xreal.com/Camera/Access%20RGB%20Camera).
- **Homogeneous transforms (and matrix conventions).** A 4×4 matrix combines rotation and translation so poses chain by multiplication. Beware conventions: `GetExtrinsicImuTCameraMain` returns column-major 16 floats; Unity's `Matrix4x4` uses column vectors; `System.Numerics.Matrix4x4` (used in engine-free `SCS.Core`) uses *row* vectors, so the same transform appears transposed. Links: [Homogeneous coordinates](https://en.wikipedia.org/wiki/Homogeneous_coordinates), [Unity Matrix4x4](https://docs.unity3d.com/6000.0/Documentation/ScriptReference/Matrix4x4.html), [System.Numerics.Matrix4x4](https://learn.microsoft.com/en-us/dotnet/api/system.numerics.matrix4x4).

## Context

- XREAL 3.1.9 Preview API (local package; never copy vendor code): `XREALPlugin.GetCameraIntrinsic(XREALComponent, ref Vector2 focalLength, ref Vector2 principalPoint)` (no distortion), `XREALPlugin.GetDevicePoseFromHead(XREALComponent, ref Pose)`, `XREALPlugin.GetExtrinsicImuTCameraMain(float[16])` (column-major), `XREALPlugin.GetDeviceResolution(XREALComponent, ref Vector2Int)`, `XREALRGBCameraTexture.GetResolution()`. All return `false` in the Editor (compiled out).
- Units and conventions are undocumented. Field tests recorded about 30 fps YUV frames but not resolution ([RESEARCH](../../../RESEARCH.md#platform-evidence)).
- `FrameSample` carries `width`, `height` and an optional `intrinsicsId` referencing intrinsics recorded in the session manifest (`timebase-replay/contracts/sensor-samples.md`). Replay must use the recorded geometry, so the provider interface has a device implementation and a fixed implementation fed from the session manifest.
- Face observations are normalised to the **original** Eye frame, top-left origin, x right, y down (`vision-face-tracking/contracts/face-observations.md`).
- `SCS.Core` is engine-free (`noEngineReferences: true`): use `System.Numerics` there; Unity types appear only in `SCS.XREAL`/`SCS.Runtime`. The conversion between `System.Numerics` and Unity types lives in one helper in `SCS.Runtime` (or `SCS.XREAL`), not scattered.
- `SCS.XREAL` is gated by `SCS_XREAL` (`versionDefines`), so clones without the SDK still compile (AGENTS.md constraint 8). It may need a reference to `SCS.Core` added (add only if `timebase-replay` `phase-3/task-05-xreal-device-sources` did not already). Per ROADMAP section 2, `SCS.XREAL` references `SCS.Core` only, never `SCS.Runtime`; logging and HUD output go through the `SCS.Core` facades (`ScsLog`, `HudLines`).

## Before You Start

- [ ] Every task in `Depends On` is `complete` or `adapted` with review `passed` or `waived` on the plan branch (merged); `timebase-replay` and `vision-face-tracking` plan PRs are merged to `master`
- [ ] This task's `status.md` is not already `in-progress` or `complete` (if it is, investigate first)
- [ ] Read: `timebase-replay/contracts/sensor-samples.md` (or its merged KB doc), `vision-face-tracking/contracts/face-observations.md`, `docs/measurements/` entries from `timebase-replay` `phase-2/task-03-clock-domain-probe`, `docs/ai-knowledge/development/device-debugging.md`
- [ ] Hardware: S25 + One Pro + Eye, Control Glasses patched and running, wireless adb up; the owner is available for the physical convention check (step 5)
- [ ] Execution gates: [ROADMAP section 7](../../ROADMAP.md#7-how-blocks-are-executed-learning-mode)

## Scope

**In:** engine-free intrinsics/pinhole types with project/unproject and resolution scaling; a rigid-transform helper; a camera geometry provider interface; the XREAL device provider; a fixed provider for tests/replay; a device log of all values; a physical convention check; a measurement record.

**Out:** lens distortion correction (only if step 6 shows it is needed, as an owner-approved follow-up); anchoring (task-02); calibration with a checkerboard (not needed unless the SDK values prove wrong).

## File Ownership

| File | Action | Notes |
|------|--------|-------|
| `SCS-Unity-Project/Assets/SCS/Core/Geometry/CameraIntrinsics.cs` | create | fx, fy, cx, cy, reference width/height; `ScaledTo(width, height)` |
| `SCS-Unity-Project/Assets/SCS/Core/Geometry/PinholeCamera.cs` | create | `Project`, `Unproject` (pixel → unit ray), normalised ↔ pixel helpers |
| `SCS-Unity-Project/Assets/SCS/Core/Geometry/RigidTransform.cs` | create | Rotation + translation (`System.Numerics`), compose, inverse, apply |
| `SCS-Unity-Project/Assets/SCS/Core/Geometry/CameraConventions.cs` | create | The one place that converts CV camera frame (y down) ↔ Unity camera frame (y up), documented |
| `SCS-Unity-Project/Assets/SCS/Core/Geometry/ICameraGeometryProvider.cs` | create | `TryGetGeometry(out CameraGeometry)`: intrinsics + camera-from-head transform + source label |
| `SCS-Unity-Project/Assets/SCS/Core/Geometry/FixedCameraGeometryProvider.cs` | create | Values given in code or read from a session manifest (replay, tests) |
| `SCS-Unity-Project/Assets/SCS/XREAL/Runtime/Camera/XrealCameraGeometryProvider.cs` | create | Device implementation; logs every value once with prefix `[SCS.Camera]` |
| `SCS-Unity-Project/Assets/SCS/XREAL/Runtime/Camera/CameraGeometryProbe.cs` | create | Dev-only driver (ROADMAP convention 7): a `[RuntimeInitializeOnLoadMethod]` installer compiled only into development builds (`#if DEVELOPMENT_BUILD`) that creates the provider once the XREAL session runs, logs the values and registers a `HudLines` source; this is how the step-5/6 device runs get the provider into the app without touching the scene |
| `SCS-Unity-Project/Assets/SCS/XREAL/Runtime/SCS.XREAL.asmdef` | modify (only if needed) | Add `SCS.Core` reference (no `SCS.Runtime` reference: ROADMAP section 2) |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Geometry/PinholeCameraTests.cs` | create | Round trip, scaling, convention tests |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Geometry/RigidTransformTests.cs` | create | Compose/inverse, column-major import |
| `docs/measurements/camera-geometry-{YYYY-MM-DD}.md` | create | Device values with constraint-2 metadata (date from `date`) |
| `docs/ai-knowledge/architecture/camera-geometry.md` | create | Conventions, frames, provider, measured-values link. This task is its only writer in this plan; task-02 writes its own doc and links here (ROADMAP convention 10) |
| `docs/ai-knowledge/README.md` | modify | Index row via `check-kb-index` (mechanical bookkeeping, ROADMAP convention 10) |
| `RESEARCH.md` | modify | Platform-evidence row: Eye resolution/intrinsics availability. This task is the plan's single `RESEARCH.md` owner (ROADMAP conventions 9, 10); no task in this plan adds a dependency (TMP is reused from `foundations`), so no license rows are expected; if one becomes necessary it is recorded here first |

Folder and asset `.meta` files are created by a Unity import, never by hand (AGENTS.md constraint 6).

### Do NOT Modify

- `SCS-Unity-Project/Assets/SCS/Core/Anchoring/**` — owned by task-02
- `SCS-Unity-Project/Assets/SCS/Runtime/Captions/**`, `SCS-Unity-Project/Assets/SCS/Core/Captions/**` — owned by task-03
- `SCS-Unity-Project/Assets/SCS/Core/Association/**` — owned by task-04
- `SCS-Unity-Project/Assets/SCS/Runtime/Pipeline/**`, `SCS-Unity-Project/Assets/SCS/Core/Pipeline/**`, `SCS-Unity-Project/Assets/SCS/Editor/Build/Contributors/M1PipelineContributor.cs` — owned by task-05
- `docs/ai-knowledge/architecture/face-anchoring.md` — task-02
- Generated scenes (`SCS-Unity-Project/Assets/Scenes/Generated/`) — gitignored build artifacts (ROADMAP convention 7)
- `SCS-Unity-Project/Packages/com.xreal.xr/**` — vendor SDK, never edited or committed
- Sample types and pose buffer in `SCS-Unity-Project/Assets/SCS/Core/` from `timebase-replay` — read-only here
- `TECHNICAL_DESIGN.md` — single owner in this plan is task-05

## Implementation Steps

### Step 1: Frames and conventions on paper
Before code, the agent draws (in text) the frames involved: image (pixels, top-left, y down), CV camera (right-handed, y down, z forward), Unity camera (left-handed, y up, z forward), head, world. It shows the single axis flip between CV and Unity camera frames and explains why it must happen in exactly one place (`CameraConventions`). Alternatives rejected: converting ad hoc in each consumer (the classic source of mirrored overlays); keeping everything in Unity convention including image coordinates (the vision contract is already y-down).

### Step 2: `CameraIntrinsics` and `PinholeCamera` with tests first
Show the EditMode tests first: project a point straight ahead → principal point; project/unproject round trip for points across the image; a point to the camera's right lands at larger u; a point *below* the optical axis lands at larger v; scaling intrinsics to half resolution halves fx, fy, cx, cy. Then the implementation (`System.Numerics.Vector3`, no allocations in `Project`/`Unproject`). Explain why `Unproject` returns a unit ray and never a point.

### Step 3: `RigidTransform` and importing a column-major 4×4
Implement compose/inverse/apply and a factory from the 16-float column-major array. Tests: inverse ∘ transform = identity; a known rotation+translation imported from a column-major array matches the expected point mapping. The agent explains the row-vector (`System.Numerics`) vs column-vector (Unity, the XREAL array) difference with one worked example.

### Step 4: Provider interface, fixed provider, device provider
`ICameraGeometryProvider` returns intrinsics scaled to the actual frame resolution plus the camera-from-head transform and a label saying where the values came from (`xreal-sdk`, `session-manifest`, `test`). `XrealCameraGeometryProvider` calls the SDK after the XREAL session is running (retry like `LensDimmingReset` does), logs each raw value once (`[SCS.Camera] intrinsics fx=… fy=… cx=… cy=… res=…`, `headFromCamera pos=… rot=…`, `imuTCamera=[…]`, and which resolution API returned what), and returns `false` until values are valid. Editor: compiled-out paths return `false`; tests use the fixed provider.

### Step 5: Device run and the physical convention check (rung 4, owner)
Build a development build (so `CameraGeometryProbe` installs itself) and deploy with the foundations scripts (ask before install). With the owner wearing the glasses: hold a bright object (or the phone torch) at the right edge, then the bottom edge, of the Eye's view while the debug HUD (from `foundations` `phase-2/task-04-logging-and-session-info`, fed through the `HudLines` registry) shows the projected pixel of a world point placed at that object, or simply logs the face box from the vision bridge for a face at the left/right/top/bottom. The agent explains what each outcome means (mirrored x → flip missing; inverted y → flip applied twice). No frames are opened by the agent unless the owner grants permission for that case (AGENTS.md constraint 3).

### Step 6: Reprojection sanity check and the measurement record
Using a face at several positions (centre and near each edge), compare where task-02's ray would point with where the owner sees the person (owner reports "on / off by about a face width"). If edges are clearly worse than the centre, record "distortion matters" and stop for an owner decision (⚠). Write `docs/measurements/camera-geometry-{date}.md`: raw values, the resolution pair, conventions found, the edge observation, and constraint-2 metadata (device model, Android build fingerprint, glasses firmware, SDK and Control Glasses versions, Unity editor version, conditions, sample count).

### Step 7: KB doc
Create `camera-geometry.md` (frames diagram, conventions, provider, measured values link); run `check-kb-index`.

## Testing

- [ ] EditMode: `PinholeCameraTests`, `RigidTransformTests` via `tools/unity/run-tests.sh EditMode`; results XML parsed, `total > 0`, `failed = 0` (rung 2) → overview "Pinhole model correctness"
- [ ] Batchmode compile clean with and without the XREAL package present (the `SCS_XREAL` gate): at least a compile with the package, and a reasoned check that the provider file is inside the gated assembly
- [ ] Device run (development build with `CameraGeometryProbe`): `adb logcat -s Unity | grep SCS.Camera` shows all values once (rung 4) → overview "Camera geometry values on device"
- [ ] Release-config compile: `CameraGeometryProbe` is compiled out
- [ ] Owner convention check (step 5) and edge check (step 6) recorded
- [ ] Existing tests still pass; `pre-commit-check` passes
- Test data: synthetic points only; no recordings needed

## Documentation / KB Updates

- [ ] `docs/ai-knowledge/architecture/camera-geometry.md` created
- [ ] `docs/measurements/camera-geometry-{date}.md` created
- [ ] RESEARCH.md platform-evidence row updated with Eye resolution/intrinsics availability (field test, date)
- [ ] `check-kb-index` run

## Owner Review Checklist

- [ ] The CV↔Unity flip exists in exactly one file, and the tests would fail if it were applied twice or not at all
- [ ] Intrinsics are scaled to the resolution of the frames actually delivered
- [ ] Nothing in `SCS.Core` references `UnityEngine`
- [ ] The measurement file has every constraint-2 field and no number that was not observed
- Questions you should be able to answer:
  - Why does a pixel give a ray and not a point, and where will task-02 get depth from?
  - What would a mirrored caption tell you about the conventions?
  - Why do intrinsics depend on resolution, and what happens if the Eye streams at a different size from the one the intrinsics were given for?
  - How does the same rigid transform look in `System.Numerics` vs Unity's `Matrix4x4`?

## Completion Criteria

- [ ] Pinhole model, transform helper and providers exist with passing EditMode tests
- [ ] Device values logged and recorded in `docs/measurements/` with constraint-2 metadata
- [ ] Conventions confirmed by the owner's physical check and written in the KB doc
- [ ] Edge observation recorded and the distortion question answered (needed / not needed for M1)
- [ ] Documentation / KB updates done
- [ ] Changes committed on `task/captions-anchoring/task-01-camera-geometry` with the owner's OK
- [ ] `status.md` updated

## Kill Criteria

- The SDK returns no intrinsics or no camera-from-head pose on device (calls keep returning `false` with the session running). Stop: owner decides between a one-time checkerboard calibration (new block) and approximating from the field of view; anchoring waits.

## Risks, Open Questions, Decisions Needed

- Coordinate conventions of the XREAL values are undocumented — provisional: CV convention for intrinsics; step 5 settles it.
- Which resolution the intrinsics refer to — provisional: scale to the delivered frame size; log both resolution APIs.
- Lens distortion — provisional: not needed for one centred speaker; step 6 decides.
- `GetDevicePoseFromHead` vs `GetExtrinsicImuTCameraMain`: which one task-02 uses — provisional: camera-from-head, because head pose is what the XR camera and pose source report; the IMU extrinsic is logged for reference.

## Conflict Avoidance Notes

- Every file in the table above is owned only by this task within the plan (ROADMAP convention 10, strict). Task-02 documents anchoring in its own KB doc (`face-anchoring.md`) and links to `camera-geometry.md` instead of editing it.
- `SCS.XREAL.asmdef` is edited here only if the `SCS.Core` reference is missing; no other task in this plan edits it.
- KB index rows added by `check-kb-index` are mechanical bookkeeping.
