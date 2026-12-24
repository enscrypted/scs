# Task: Face-to-world anchoring at the frame's capture time

**Plan**: Captions anchored to one speaker, with a stable panel and abstain (captions-anchoring)
**Phase**: —
**Task ID (phase-local)**: task-02
**Task Path**: task-02-face-to-world-anchoring
**Depends On**: task-01-camera-geometry
**Issue**: none
**Milestone**: [M1](../../ROADMAP.md#1-product-goal-and-milestones)
**Verification rung required**: 2 (EditMode) and 5 (owner checks anchor stability on device)
**Revisit before executing**: ⚠ depends on the clock mapping quality from `timebase-replay` `phase-2/task-03-clock-domain-probe` / `phase-3/task-05-xreal-device-sources` (how XREAL frame timestamps map onto `CLOCK_BOOTTIME`, and the `timestampQuality` the frame source reports) and on task-01's conventions and edge check. What may change: if frame times are only `arrival` quality, add a tunable time offset; if task-01 found distortion matters, insert undistortion before the ray step.

## Objective

Turn a tracked face in an Eye frame into a smoothed world-space anchor point: cast a ray from the camera through the face centre using the **head pose at the frame's capture time**, estimate depth from the face's apparent size, then smooth and rate-limit the result so a caption can sit next to the person without jitter.

## Why it matters

M1's core promise is that a caption follows the speaker. The Eye frame is already old when its face result arrives; if anchoring uses the *latest* head pose instead of the pose when the frame was captured, every head turn throws the caption off the person (TECHNICAL_DESIGN: "avoid using the latest visual frame as if it were simultaneous"). This block is where the one-timebase rule pays off visibly.

## Concepts you will learn

- **Latency compensation with timestamps.** Each processing stage adds delay. Instead of guessing it, every sample carries its capture time on one clock (`CLOCK_BOOTTIME`), and the anchor is computed from data *at that time*: the frame's face position plus the head pose interpolated at the same instant. The XR runtime then renders the world-space anchor with its own up-to-date head pose, so the caption stays put in the world. Links: [Android `SystemClock.elapsedRealtimeNanos()`](https://developer.android.com/reference/android/os/SystemClock#elapsedRealtimeNanos()), [Unity `Pose`](https://docs.unity3d.com/6000.0/Documentation/ScriptReference/Pose.html).
- **Pose interpolation (lerp + slerp).** Pose samples arrive at discrete times; the pose at an in-between time is found by linearly interpolating position and spherically interpolating rotation (slerp) between the two neighbouring samples. Outside the buffered range you must not extrapolate silently. Links: [Slerp](https://en.wikipedia.org/wiki/Slerp), [System.Numerics `Quaternion.Slerp`](https://learn.microsoft.com/en-us/dotnet/api/system.numerics.quaternion.slerp).
- **Monocular depth from known size.** One camera cannot measure distance directly, but if you know roughly how big something is (here, the distance between the eyes), its size in pixels gives distance: Z ≈ fx · real_size / pixel_size. The prior varies between people, so the estimate has an uncertainty, and head yaw shrinks the apparent eye distance. Captions only need a plausible depth beside the face; we clamp it to a sensible range. Links: [Pinhole camera model](https://en.wikipedia.org/wiki/Pinhole_camera_model), [Dodgson 2004, "Variation and extrema of human interpupillary distance" (DOI)](https://doi.org/10.1117/12.529999), [Monocular vision](https://en.wikipedia.org/wiki/Monocular_vision).
- **One Euro filter.** A low-pass filter whose cutoff rises with speed: heavy smoothing when the target is nearly still (kills jitter), light smoothing when it moves fast (keeps lag low). Two main parameters (min cutoff, beta) are tuned by eye. Compared with a fixed exponential filter it trades jitter vs lag adaptively; compared with a Kalman filter it needs no motion or noise model. Links: [1€ filter (authors' page, paper and code)](https://gery.casiez.net/1euro/), [Kalman filter](https://en.wikipedia.org/wiki/Kalman_filter).

## Context

- Task-01 provides `ICameraGeometryProvider` (intrinsics scaled to the frame, camera-from-head transform) and `PinholeCamera.Unproject`.
- `timebase-replay` provides `PoseSample` (`timeNs`, Unity world axes, `timeQuality`), `TimedRingBuffer<T>` and pose interpolation (`timebase-replay/contracts/sensor-samples.md`, `phase-1/task-02-sample-types-and-buffers`). Use them; do not write a second pose buffer.
- `vision-face-tracking` provides tracks with IDs (`task-04-face-tracker`) built from `FaceObservation`s whose landmarks include `eye_left_outer`, `eye_right_outer` and the face `bbox`, normalised to the original frame, top-left origin, plus `frame_capture_ns` (`face-observations` contract). Check the landmark names in the merged KB doc; use an eye-centre pair if the contract has one, otherwise outer eye corners with their own prior.
- The population prior for the chosen eye-landmark distance must come from a cited anthropometric source (for example Dodgson 2004 for interpupillary distance). Record the value used, its source, and that it is an **assumption to tune**, in the KB doc. Never present it as measured on this project.
- `SCS.Core` is engine-free; anchoring math lives there. A dev-build-only debug overlay in `SCS.Runtime` shows the anchor as a small marker for the rung-5 check. It gets into the app through its own dev-only `[RuntimeInitializeOnLoadMethod]` installer (ROADMAP convention 7; the same pattern as `LensDimmingReset`), so no scene or builder edit is needed.
- **Anchor space.** Anchors are computed in **XR tracking space** (the space `PoseSample` head poses are reported in). They are not world-space Unity positions until the XR Origin's transform is applied; the overlay here and the caption views (task-03, wired by task-05) apply that transform when placing objects. If the XR Origin is ever moved or recentered, anchors stay correct because the conversion happens at render time. Recorded in the KB doc.
- **Anchor feed.** The overlay draws whatever the engine-free `AnchorFeed` registry (`SCS.Core`, created here) currently provides. Until the M1 pipeline exists, the overlay's own dev driver computes anchors from tracks and frames and publishes them to `AnchorFeed`; when task-05 installs the pipeline, the pipeline publishes its anchors to `AnchorFeed` and this block's driver stops computing (it checks `AnchorFeed.HasExternalSource`). Task-05 therefore uses this block's API and never edits its files (ROADMAP convention 10).
- Hot path rules: no allocations, LINQ or closures in per-frame code (AGENTS.md constraint 10).
- Pipeline events (ROADMAP section 3, convention 1): this block builds the anchoring stage, so it emits `caption/anchor` events (`x`, `y`, `z` in metres, XR tracking space (the contract's "world" coordinates mean tracking space; flagged to the contract owner), `visible`; `capture_ns` = the frame timestamp used) through the `IEventSink` interface in `SCS.Core` from `timebase-replay` `phase-4/task-08-pipeline-event-log`, as defined in `timebase-replay/contracts/pipeline-events.md`. The estimator stays pure; a small engine-free emitter receives the sink by constructor. Task-05 supplies the real session sink.
- Debug output: the overlay's depth/quality lines go to the HUD through the `HudLines` registry in `SCS.Core` (ROADMAP convention 8).

## Before You Start

- [ ] task-01 is `complete`/`adapted` with review `passed`/`waived` on the plan branch
- [ ] This task's `status.md` is not already `in-progress` or `complete`
- [ ] Read: task-01's KB doc and measurement file, the merged `timebase-replay` docs on clock mapping and pose interpolation, the `face-observations` contract or its KB doc
- [ ] Hardware for step 6: S25 + glasses, a person (consenting) or a printed face/photo on a stand at a fixed spot in the room
- [ ] Execution gates: [ROADMAP section 7](../../ROADMAP.md#7-how-blocks-are-executed-learning-mode)

## Scope

**In:** anchor estimator (ray at capture time + depth), depth prior with clamping and yaw handling, One Euro filter, per-track smoother with deadband/rate limit and lost-track behaviour, dev-build debug marker, EditMode tests, owner device check.

**Out:** caption rendering (task-03), deciding *whether* to anchor (task-04), wiring into the app scene (task-05), multi-speaker layout (M2).

## File Ownership

| File | Action | Notes |
|------|--------|-------|
| `SCS-Unity-Project/Assets/SCS/Core/Anchoring/FaceAnchorEstimator.cs` | create | Face observation + frame time + pose buffer + geometry → raw world point with depth and uncertainty |
| `SCS-Unity-Project/Assets/SCS/Core/Anchoring/FaceDepthPrior.cs` | create | Prior value (named constant with source comment), clamp range (owner-set), yaw handling |
| `SCS-Unity-Project/Assets/SCS/Core/Anchoring/OneEuroFilter.cs` | create | Scalar filter; a `Vector3` wrapper |
| `SCS-Unity-Project/Assets/SCS/Core/Anchoring/AnchorSmoother.cs` | create | Per-track smoothing, deadband, max angular speed, hold-then-release on track loss |
| `SCS-Unity-Project/Assets/SCS/Core/Anchoring/AnchorResult.cs` | create | Track id, world position, capture time, quality flags (pose missing, depth clamped, stale) |
| `SCS-Unity-Project/Assets/SCS/Core/Anchoring/AnchorFeed.cs` | create | Engine-free registry of the current anchors (tracking space) plus `HasExternalSource`; the debug overlay reads it, the pipeline (task-05) publishes to it |
| `SCS-Unity-Project/Assets/SCS/Core/Anchoring/AnchorEventEmitter.cs` | create | Maps `AnchorResult` to `caption/anchor` events on an injected `IEventSink`; rate-limited (owner-set constant) so the log is not flooded |
| `SCS-Unity-Project/Assets/SCS/Runtime/Anchoring/AnchorDebugOverlay.cs` | create | Dev builds only (`DEVELOPMENT_BUILD`); marker per anchor from `AnchorFeed`, converted from tracking space through the XR Origin transform; compiled out of release |
| `SCS-Unity-Project/Assets/SCS/Runtime/Anchoring/AnchorProbeDriver.cs` | create | Dev-only installer (`[RuntimeInitializeOnLoadMethod]`, `#if DEVELOPMENT_BUILD`, ROADMAP convention 7): creates the overlay and, while `AnchorFeed.HasExternalSource` is false, computes anchors from the frame/pose sources and tracks and publishes them |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Anchoring/FaceAnchorEstimatorTests.cs` | create | Static-face/rotating-head, stale-pose, missing-pose tests |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Anchoring/OneEuroFilterTests.cs` | create | Step response, jitter reduction, speed adaptation |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Anchoring/AnchorSmootherTests.cs` | create | Deadband, rate limit, track loss |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Anchoring/AnchorFeedTests.cs` | create | Publish/read, external-source flag hands over from the probe driver to an external publisher |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Anchoring/AnchorEventEmitterTests.cs` | create | Event fields, capture time = frame time, rate limit; uses `MemoryEventSink` (from `timebase-replay` `phase-4/task-08-pipeline-event-log`) |
| `docs/ai-knowledge/architecture/face-anchoring.md` | create | Anchoring pipeline, anchor space, prior and its source (assumption to tune), clamp range, tuned filter values, known limits; links to task-01's `camera-geometry.md` (not edited here; ROADMAP convention 10) |

### Do NOT Modify

- `SCS-Unity-Project/Assets/SCS/Core/Geometry/**`, `SCS-Unity-Project/Assets/SCS/XREAL/Runtime/Camera/**` — owned by task-01 (merged; changes need an adaptation note)
- `SCS-Unity-Project/Assets/SCS/Runtime/Captions/**`, `SCS-Unity-Project/Assets/SCS/Core/Captions/**` — owned by task-03
- `SCS-Unity-Project/Assets/SCS/Core/Association/**` — owned by task-04
- `SCS-Unity-Project/Assets/SCS/Runtime/Pipeline/**`, `SCS-Unity-Project/Assets/SCS/Core/Pipeline/**`, `SCS-Unity-Project/Assets/SCS/Editor/Build/Contributors/M1PipelineContributor.cs` — owned by task-05
- `docs/ai-knowledge/architecture/camera-geometry.md` — task-01 (link to it, do not edit)
- Generated scenes (`SCS-Unity-Project/Assets/Scenes/Generated/`) — gitignored build artifacts (ROADMAP convention 7), never edited
- Pose buffer, sample types and `IEventSink` from `timebase-replay` — use, do not change
- `TECHNICAL_DESIGN.md`, `RESEARCH.md` — owned by task-05 and task-01 respectively in this plan

## Implementation Steps

### Step 1: The timing story
The agent walks through one frame's life: capture (time T on the Eye), mapping to `CLOCK_BOOTTIME`, landmarker latency, result arrival, anchoring, render. It shows with numbers *symbolically* (no invented latencies) why using the head pose at arrival time instead of T moves the anchor by roughly the head's angular speed × delay. Alternatives rejected: anchoring in screen space (captions would swim with every head motion); using the latest pose (lag during turns).

### Step 2: Tests for the estimator first
Write the EditMode tests before the estimator: a face fixed in the world, viewed while a synthetic head rotates at constant speed; the frames carry their capture times and a pose buffer holds the rotating poses. Assert the world anchor stays put within a tolerance derived from the synthetic setup (not a product target). Add a variant that deliberately uses the pose at *arrival* time and assert it drifts: the test documents why the design matters. Add: frame time outside the pose buffer → result flagged `PoseMissing`, no extrapolation.

### Step 3: `FaceDepthPrior` and the estimator
Implement depth from the eye-landmark pixel distance (`fx · prior / pixels`), corrected for head yaw when the observation provides it (otherwise flag lower confidence), clamped to an owner-set range (decided in this step and written as named constants with a comment). Then `FaceAnchorEstimator`: face centre (from landmarks or bbox centre; explain the choice) → `PinholeCamera.Unproject` → CV→Unity camera conversion (task-01's single place) → camera-from-head → head pose interpolated at `frame_capture_ns` → world point at the estimated depth. Show each line's frame-of-reference in comments.

### Step 4: One Euro filter
Implement from the authors' description (cite the page in a comment), scalar first, then a `Vector3` wrapper. Tests: a step input converges; a jittery stationary signal has lower variance after filtering; a fast ramp has less lag with a higher beta. The agent explains how min cutoff and beta change behaviour and what the owner will tune in step 6.

### Step 5: `AnchorSmoother` and the debug overlay
Per track: One Euro on the world point, a small angular deadband (as seen from the head) so tiny changes do not move the caption, a maximum angular speed, and on track loss hold the last anchor for an owner-set time and then release. Add `AnchorFeed`, `AnchorDebugOverlay` (dev builds only) that draws a small marker at each anchor (tracking space → XR Origin transform) and registers depth/quality lines with `HudLines`, and `AnchorProbeDriver`, the dev-only installer that feeds anchors until an external source takes over. Show `AnchorFeedTests` for the hand-over. Then `AnchorEventEmitter`: show the event mapping against the contract, its test with `MemoryEventSink`, and why anchors are rate-limited in the log while the caption itself updates every frame. The probe driver reads tracks and frames through the existing interfaces; once task-05's pipeline publishes to `AnchorFeed`, the driver stops computing and the overlay simply shows the pipeline's anchors.

### Step 6: Owner device check (rung 5) and tuning
Before the check, the owner writes the acceptance wording into `status.md` (for example "the marker stays on the face while I turn my head left and right at a normal pace"). Then: speaker (consenting person, or a printed face on a stand) stationary; wearer turns their head slowly and briskly, steps sideways, leans in. Tune min cutoff, beta, deadband and the depth clamp with the owner. Record the final values and the qualitative result in the KB doc. If the marker visibly lags during turns even after tuning, that is kill criterion 1 of the plan: stop and report.

## Testing

- [ ] EditMode: `FaceAnchorEstimatorTests`, `OneEuroFilterTests`, `AnchorSmootherTests`, `AnchorFeedTests`, `AnchorEventEmitterTests` via `tools/unity/run-tests.sh EditMode`, XML parsed (`total > 0`, `failed = 0`) → overview "Anchoring math and latency compensation"
- [ ] Device: development build (the probe driver installs the overlay); logcat shows anchor quality flags; owner rung-5 check against the pre-written acceptance wording → overview "Anchor stability on device"
- [ ] Existing tests still pass; `pre-commit-check` passes
- Test data: synthetic poses and faces; for the device check, a consenting person or a printed face. No recording needed; if the owner wants one for later replay, use the `timebase-replay` recorder with consent

## Documentation / KB Updates

- [ ] New `face-anchoring.md`: pipeline, anchor space (tracking space, XR Origin transform at render), prior value and source marked as an assumption, clamp range, tuned filter values, known limits (yaw, children/large faces, depth error); links to `camera-geometry.md`
- [ ] `check-kb-index`

## Owner Review Checklist

- [ ] The estimator takes the pose at `frame_capture_ns`, never "current" pose; the stale-pose test exists and fails when it should
- [ ] No extrapolation beyond the pose buffer; missing pose is flagged
- [ ] The depth prior has a cited source and is labelled as an assumption
- [ ] The debug overlay and probe driver cannot appear in release builds
- [ ] Anchors are documented and handled as tracking-space positions; the XR Origin transform is applied at render time only
- [ ] No allocations in per-frame paths (look for `new`, LINQ, lambdas in loops)
- Questions you should be able to answer:
  - Why does using the latest head pose make captions drift during head turns?
  - How does slerp differ from interpolating quaternion components linearly?
  - What happens to the depth estimate when the speaker turns their head, and how does the code cope?
  - What do min cutoff and beta do in the One Euro filter, and what did you trade when tuning them?

## Completion Criteria

- [ ] Estimator, depth prior, filter and smoother exist with passing EditMode tests, including the stale-pose variant
- [ ] The owner accepts anchor stability against the acceptance wording written before the check (rung 5), or the kill criterion is reported
- [ ] Tuned parameters and the prior's source recorded in the KB doc
- [ ] Documentation / KB updates done
- [ ] `caption/anchor` events emitted through `IEventSink` and covered by `AnchorEventEmitterTests`
- [ ] Changes committed on `task/captions-anchoring/task-02-face-to-world-anchoring` with the owner's OK
- [ ] `status.md` updated

## Kill Criteria

- Plan kill criterion 1: after pose-at-frame-time compensation and tuning, the marker still visibly lags or drifts off a stationary face during head turns beyond the owner's acceptance wording. Stop: revisit the clock mapping (`timebase-replay` `phase-2/task-03-clock-domain-probe`, `phase-3/task-05-xreal-device-sources`) and geometry (task-01).

## Risks, Open Questions, Decisions Needed

- Frame timestamps of only `arrival` quality add an unknown delay — provisional: expose a single tunable offset, logged; the owner tunes it in step 6 and the value is recorded.
- Depth errors put the caption at the wrong stereo depth (it can look doubled) — provisional: clamp depth, prefer slightly far over too near; owner check. See [vergence-accommodation conflict](https://en.wikipedia.org/wiki/Vergence-accommodation_conflict) for why depth mismatch is uncomfortable.
- Face centre choice (bbox centre vs nose/eye landmarks) — provisional: eye-midpoint, offset downward later by the layout rules in task-03.
- Decision needed from the owner in step 3: depth clamp range; in step 5: hold time after track loss.

## Conflict Avoidance Notes

- Every file in the table above is owned only by this task within the plan (ROADMAP convention 10, strict). Anchoring documentation lives in this task's own `face-anchoring.md`; task-01's `camera-geometry.md` is linked, not edited.
- Task-05 integrates through this block's public API (`AnchorFeed`, `AnchorEventEmitter`, the estimator and smoother) and does not modify `AnchorDebugOverlay.cs` or `AnchorProbeDriver.cs`.
- KB index rows added by `check-kb-index` are mechanical bookkeeping.
