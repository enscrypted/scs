# Task: Face tracker with stable IDs

**Plan**: Vision: faces in Eye frames, tracking, and visual speech activity (vision-face-tracking)
**Phase**: —
**Task ID (phase-local)**: task-04
**Task Path**: task-04-face-tracker
**Depends On**: task-03-session-face-annotation
**Issue**: none
**Milestone**: [M1 one speaker, quiet room](../../ROADMAP.md#1-product-goal-and-milestones)
**Verification rung required**: 2 (EditMode synthetic trajectories) and 3 (PlayMode replay of an annotated session)
**Revisit before executing**: ⚠ task-02 measurements (actual result rate and dropped-frame pattern set the coasting and timeout defaults); task-03 parity (how noisy boxes are)

What may change: default timeouts and filter noise settings; whether a constant-velocity model is needed at all at the measured result rate.

## Objective

Turn per-frame face observations into tracks with stable IDs that survive jitter, missed detections and short occlusions, each with a smoothed position, velocity, lifecycle state and confidence, all in capture time.

## Why it matters

Captions follow a *person*, not a detection. A caption that jumps when a detection is missed, or switches to another person's ID, breaks M1's anchored caption and, worse, causes mis-attribution (AGENTS.md constraint 5). Visual speech activity (task-05) is also computed per track over time, so it needs stable IDs.

## Concepts you will learn

- **Data association.** Each new frame brings unlabeled detections; we decide which existing track each belongs to by a cost (1 − IoU of boxes, or normalised centre distance). Greedy matching (best pair first) is simple; the Hungarian algorithm finds the globally cheapest assignment. With 1–3 faces, both are cheap; the choice is about correctness at crossings.
  Links: [SORT: Simple Online and Realtime Tracking (paper)](https://arxiv.org/abs/1602.00763), [Hungarian algorithm](https://en.wikipedia.org/wiki/Hungarian_algorithm)
- **Kalman and alpha-beta filters.** A filter keeps a running estimate of position and velocity, predicts where the face will be at the next observation time, then blends the prediction with the new measurement according to how much it trusts each. The alpha-beta filter is a fixed-gain simplification of the Kalman filter. Because frames arrive at uneven intervals, prediction uses the real time difference between capture timestamps, not "one frame".
  Links: [Kalman filter](https://en.wikipedia.org/wiki/Kalman_filter), [Alpha beta filter](https://en.wikipedia.org/wiki/Alpha_beta_filter)
- **Track management.** New detections start as *tentative* tracks and become *confirmed* after enough consistent hits; a track not seen for a while is *coasting* (predicted only) and is deleted after a timeout. This hides one-frame false detections and short occlusions. All timeouts are in capture time.
  Links: [SORT paper](https://arxiv.org/abs/1602.00763)

## Context

- Input: `FaceFrameResult` per the frozen `face-observations` contract (task-02), drained from an `IFaceResultSource` — the device driver (task-02) or the replay source (task-03); the tracker does not know which.
- Output (consumed by task-05 and `captions-anchoring`): `FaceTrack` snapshots — track id, state (tentative/confirmed/coasting/lost), smoothed normalised bbox and centre, velocity, last-observed capture time, latest observation reference (landmarks/blendshapes), confidence. Define the type here; document it in the vision KB doc (it is internal to SCS, not a cross-plan contract file, but `captions-anchoring` reads it — keep it stable and note changes in the KB doc).
- Pipeline events: the tracker emits `vision/track` events through `IEventSink` (`SCS.Core`, from `timebase-replay` `phase-4/task-08-pipeline-event-log`; data keys `state`, `cx`, `cy`, `size` per `.plans/timebase-replay/contracts/pipeline-events.md`, whose `state` values include `coasting` alongside tentative/confirmed/lost), one per track per tracker update and one on every state transition. Because both live in `SCS.Core`, the tracker takes the sink as a constructor argument (a null sink by default).
- Code lives in `SCS.Core` (engine-free, `System.Numerics`), so it is fully testable in EditMode. No allocations per update in steady state (constraint 10 applies to the caller's `Update`).
- No identity: tracks are anonymous and live only in memory for the session; no face embeddings (privacy, model-card scope). Re-entry after long absence gets a new ID in M1 (M2 `multi-speaker-tracking` revisits).
- Debug overlay: track IDs are drawn by a new `TrackOverlayLayer` registered with task-02's `FaceOverlayLayers` registry (it installs itself in development builds through a `[RuntimeInitializeOnLoadMethod]` driver inside `#if DEVELOPMENT_BUILD`); `FaceDebugOverlay.cs` itself is not edited (ROADMAP conventions 7 and 10).
- Execution gates: [ROADMAP section 7](../../ROADMAP.md#7-how-blocks-are-executed-learning-mode). Risk area: speaker attribution (indirectly) — both reviews.

## Before You Start

- [ ] task-03 is `complete`/`adapted` with review `passed`/`waived` on the plan branch (merged)
- [ ] This task's `status.md` is not already `in-progress` or `complete`
- [ ] Read task-02's measurement record (result rate, gaps) and task-03's parity notes; set default parameters from them (⚠ revisit)
- [ ] Read `.plans/vision-face-tracking/contracts/face-observations.md` and `docs/ai-knowledge/architecture/vision-pipeline.md`

## Scope

**In**: assignment (greedy first, Hungarian if the crossing tests need it), constant-velocity filter on box centre and size, lifecycle with capture-time thresholds, per-track confidence, configuration object with documented defaults, synthetic trajectory generator for tests, PlayMode replay test, a dev overlay layer showing track IDs plus a `HudLines` track count.
**Out**: appearance features or re-identification; 3D/world-space tracking (anchoring does projection); multi-speaker tuning (M2); visual activity (task-05).

## File Ownership

| File | Action | Notes |
|------|--------|-------|
| `SCS-Unity-Project/Assets/SCS/Core/Vision/FaceTrack.cs` | create | Track snapshot type and state enum |
| `SCS-Unity-Project/Assets/SCS/Core/Vision/FaceTracker.cs` | create | Update(FaceFrameResult) → tracks; Predict(timeNs) |
| `SCS-Unity-Project/Assets/SCS/Core/Vision/TrackAssignment.cs` | create | Cost matrix, greedy and (if needed) Hungarian solver |
| `SCS-Unity-Project/Assets/SCS/Core/Vision/ConstantVelocityFilter.cs` | create | Alpha-beta or small Kalman filter with variable dt |
| `SCS-Unity-Project/Assets/SCS/Core/Vision/FaceTrackerSettings.cs` | create | Thresholds and timeouts in nanoseconds of capture time |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Vision/SyntheticFaceTrajectories.cs` | create | Test helper generating observation streams |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Vision/FaceTrackerTests.cs` | create | Crossing, occlusion, jitter, birth/death, uneven frame intervals; `vision/track` events checked with `MemoryEventSink` |
| `SCS-Unity-Project/Assets/SCS/Tests/PlayMode/Vision/FaceTrackerReplayTests.cs` | create | Replays an annotated session; counts ID switches and lost tracks |
| `SCS-Unity-Project/Assets/SCS/Runtime/Vision/TrackOverlayLayer.cs` | create | `IFaceOverlayLayer` drawing track IDs and states; registers with `FaceOverlayLayers` from a dev-only `[RuntimeInitializeOnLoadMethod]` driver |
| `docs/ai-knowledge/architecture/face-tracker.md` | create | This task's KB doc: tracking model, `FaceTrack` fields (consumed by `captions-anchoring`), settings and how defaults were derived; links to `architecture/vision-pipeline.md` |

### Do NOT Modify

- Contract types (`FaceObservation.cs`, `LandmarkSubset.cs`) — frozen; amendments go through `manage-contracts`
- `ReplayFaceObservationSource.cs` (task-03), `FaceDebugOverlay.cs` and `IFaceOverlayLayer.cs` (task-02), and the KB docs of tasks 01–03 — consume or link only

## Implementation Steps

### Step 1: Explain the tracking loop
Walk through predict → associate → update → manage lifecycle with a timeline diagram of uneven frame times and one missed detection. State why capture time (not frame count) drives everything. Rejected: "closest box wins" without a gate (switches IDs at crossings); optical flow tracking between detections (more CPU; unnecessary at the measured result rate unless step 6 shows otherwise).

### Step 2: Synthetic trajectories and failing tests
Write `SyntheticFaceTrajectories` (linear and curved motion, Gaussian jitter with a fixed seed, dropouts, two faces crossing, uneven frame intervals) and `FaceTrackerTests` that express the expected behaviour (one ID per synthetic person, coasting through a short dropout, new ID after a long absence, tentative tracks for one-frame false positives never confirmed). They fail until steps 3–5.

### Step 3: Filter
Implement `ConstantVelocityFilter` with variable dt; tests: stationary input converges, constant velocity is tracked without lag after settling, a jump is followed within a bounded number of updates. Explain the gain/noise trade-off (smooth vs responsive) and why caption smoothing later (`captions-anchoring`) is a separate layer.

### Step 4: Assignment
Implement the cost matrix with a gate (maximum cost) and greedy assignment; run the crossing tests. If greedy fails them, implement Hungarian (small matrices only) and show the difference on the failing case.

### Step 5: Lifecycle and confidence
Implement tentative → confirmed (N hits within a capture-time window), coasting (predicted, confidence decaying with time since last observation), lost/deleted after a timeout; emit `vision/track` events through the injected `IEventSink` on each update and each state transition (`capture_ns` = the frame's capture time), with a test using `MemoryEventSink`; expose confidence as a documented function of hits, age and detector presence. All thresholds in `FaceTrackerSettings` with defaults derived from task-02's measured result interval (write down the derivation, not invented numbers).

### Step 6: Replay test and HUD
PlayMode replay on an annotated session (synthetic or, with permission, recorded): count ID switches and lost tracks; record the counts in `status.md` as observations (with session id and model id). Add `TrackOverlayLayer` (track IDs on the face overlay) and a track-count line through `HudLines`; on device (optional, rung 4) the owner watches IDs stay stable while a consenting person moves.

## Testing

- [ ] `FaceTrackerTests` (EditMode) pass — crossing, occlusion, jitter, birth/death, uneven intervals (serves "tracker correctness")
- [ ] `FaceTrackerReplayTests` (PlayMode) pass on an annotated session; ID-switch and lost-track counts recorded
- [ ] `tools/unity/run-tests.sh EditMode` and `PlayMode`: total > 0, failed = 0
- [ ] No per-update allocations in steady state (test with a GC allocation assertion such as `Assert.That(() => ..., Is.Not.AllocatingGCMemory())` from the Test Framework, if available in the installed version; otherwise a profiler check)
- [ ] Existing tests still pass; `pre-commit-check` passes

## Documentation / KB Updates

- [ ] Create `docs/ai-knowledge/architecture/face-tracker.md` (frontmatter `last_updated` from `date`, Context keywords): tracking model, `FaceTrack` fields (consumed by `captions-anchoring`), settings and how defaults were derived; link to the earlier vision docs instead of editing them
- [ ] Run `check-kb-index`

## Owner Review Checklist

Check:
- [ ] All time thresholds are in capture-time nanoseconds, none in frames
- [ ] `vision/track` events carry the frame's capture time and every state transition appears once
- [ ] Tests include two faces crossing and a dropout
- [ ] Default parameters trace back to measured result intervals
- [ ] No identity data stored

Questions you should be able to answer:
1. What does the filter's prediction step use as "elapsed time", and why not one frame?
2. Why are new tracks tentative before they are confirmed?
3. When would greedy assignment pick the wrong pairing, and how does the Hungarian algorithm fix it?
4. What should the caption do when its track is coasting?

## Completion Criteria

- [ ] EditMode and PlayMode tests pass (rungs 2–3)
- [ ] `FaceTrack` documented for consumers
- [ ] Documentation / KB updates done
- [ ] Changes committed on `task/vision-face-tracking/task-04-face-tracker`
- [ ] `status.md` updated

## Risks, Open Questions, Decisions Needed

- Low or bursty result rate (task-02) makes prediction dominate — provisional: longer coasting with faster confidence decay; association v1 abstains on low-confidence tracks.
- Box jitter from the landmarker differs between Mac and device — replay tests assert counts and stability, not coordinates.
- Decision needed: greedy vs Hungarian (step 4, from test evidence).

## Conflict Avoidance Notes

- Strict ownership within this flat plan (ROADMAP section 3, convention 10): no file in this table is modified by another task of the plan. The overlay is extended by adding `TrackOverlayLayer` through task-02's registry; task-05 adds its own layer the same way.
