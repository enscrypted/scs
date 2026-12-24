# Plan: Vision: faces in Eye frames, tracking, and visual speech activity

**Status**: not-started
**Type**: technical
**Created**: 2026-12-24
**Target Date**: none
**Issue**: none
**Base branch**: master
**Plan branch**: plan/vision-face-tracking
**Unattended**: not checked
**Roadmap**: [ROADMAP](../ROADMAP.md) — milestone M1 (one speaker, quiet room)

## Outcome

**Before**: SCS can receive XREAL Eye frames on one capture timebase (from `timebase-replay`), but nothing in the app knows where a face is, whether it is the same face as a moment ago, or whether its mouth is moving. Captions cannot be anchored to a person, and the wearer's own voice cannot be told apart from the visible speaker's.
**After**: For every processed Eye frame, SCS produces face observations (box, a landmark subset, mouth blendshapes, confidence) stamped with the source frame's capture time, keeps stable track IDs across frames and short occlusions, and outputs a per-track visual speech activity score with an explicit "unknown" state. The same observations can be produced on the Mac for recorded sessions, so Editor replay tests use realistic faces without the phone.
**Measure**: (1) On the S25 with the XREAL session and stereo render running: face-result throughput and frame-capture→result latency distributions (`docs/measurements/vision-landmarker-{date}.md`). (2) Tracker ID-switch and lost-track counts on synthetic trajectories (EditMode) and on an annotated replay session (PlayMode). (3) Visual activity separation of speaking vs silent segments on hand-labelled scripted clips (ROC curve and the chosen operating point, `docs/measurements/visual-activity-{date}.md`).
**Hypothesis**: A downscaled frame through MediaPipe Face Landmarker on a worker thread gives enough face geometry and mouth signal per frame for a simple tracker and a mouth-motion activity score to tell "this visible person is speaking" from "they are silent" well enough for association v1 to anchor or abstain.

## Objective

Deliver the vision half of the M1 pipeline: Eye frame preprocessing, a MediaPipe Face Landmarker bridge on Android, a Mac-side annotator for recorded sessions, a multi-face-capable tracker, and visual speech activity per track. M1 tunes everything for one speaker; nothing in the design limits it to one face.

## Scope

### In Scope
- YUV_I420 → downscaled RGB conversion with pooled buffers, CPU vs GPU path comparison on device
- `ScsVision.androidlib` wrapping MediaPipe Tasks Vision Face Landmarker; C# bridge with a polled result queue; Editor stub
- The `face-observations` contract shared by the device bridge, the Mac annotator and all consumers
- Mac-side session annotation (`tools/vision/`) producing a `faces.jsonl` track per the contract
- Face tracker (assignment, constant-velocity filter, track lifecycle) in `SCS.Core`
- Visual speech activity score per track with confidence and an explicit unknown state; evaluation script against hand-labelled scripted clips
- Device measurements recorded per AGENTS.md constraint 2

### Out of Scope
- Lip reading or any word-level visual recognition — not a goal (TECHNICAL_DESIGN, RESEARCH "previous proposal errors")
- Identifying or naming people, face recognition, re-identification across sessions — privacy and model-card scope; M2 re-entry uses position cues only
- Learned active-speaker models (Light-ASD, LR-ASD, TalkNet) — no mobile exports or phone timings; candidates for M2 if the heuristic fails
- Association of audio to tracks and caption anchoring — `captions-anchoring` plan
- Camera intrinsics and projection — `captions-anchoring` task-01
- Tuning for 2–3 simultaneous speakers — M2 `multi-speaker-tracking`
- NPU or GPU-delegate optimisation beyond a measured on/off comparison — NPU track

## Kill Criteria

- If MediaPipe Face Landmarker plus the XREAL session and stereo render cannot deliver face results for a single face at the minimum result rate the owner records in task-02 **before** measuring (e.g. "N results per second at frame-capture→result latency median below M"), on the S25, across the task's measured session → switch to the detection-only fallback (decision D8) and replan task-05 around box-based cues.
- If the visual activity score on hand-labelled scripted clips cannot separate speaking from silent segments better than the owner-set threshold recorded in task-05 before evaluating (e.g. a minimum area under the ROC curve) → association v1 relies on face presence plus audio only, with more abstention, and learned active-speaker models move into M2 planning.
- If adding the MediaPipe AAR breaks the Android build in a way that cannot be resolved with a single shared `libc++_shared.so` and Gradle packaging options (conflict with XREAL or the ASR engine) → stop and bring the options (detection-only model through ONNX Runtime, or a different packaging) to the owner.

## Verification Strategy

- Frame conversion correctness → EditMode tests on synthetic YUV colour bars and gradients (task-01)
- Conversion cost on device (CPU vs GPU path) → device timing log, recorded in task-01's measurement section (rung 4)
- Landmarker bridge works end to end → device run: logcat shows results with source-frame timestamps; debug HUD face box; measurement file (task-02, rung 4)
- Contract parity between device and Mac → task-03 parity script on the same recorded frames, differences documented
- Tracker correctness → EditMode synthetic trajectory tests (crossing, occlusion, jitter, birth/death) + PlayMode replay on an annotated session (task-04, rungs 2–3)
- Visual activity separation → `tools/vision/eval_activity.py` on hand-labelled scripted clips, ROC and operating point recorded (task-05, rung 3); live HUD check by the owner (rung 4–5)
- Risk areas (camera capture, native interop, privacy, licensing) → real device passes in tasks 01–02, both reviews plus a re-review per AGENTS.md; licenses recorded in RESEARCH.md before adding MediaPipe (task-02) and the Python package (task-03)
- Fresh reviewer: pending (planning PR review)

## Task Summary

| Task Path | Title | Phase | Depends On | Blocks |
|-----------|-------|-------|------------|--------|
| task-01-frame-preprocessing | Eye frame preprocessing (YUV → downscaled RGB) | — | — | task-02-face-landmarker-bridge |
| task-02-face-landmarker-bridge | MediaPipe Face Landmarker bridge on Android | — | task-01-frame-preprocessing | task-03-session-face-annotation, task-05-visual-speech-activity |
| task-03-session-face-annotation | Mac-side face annotation of recorded sessions | — | task-02-face-landmarker-bridge | task-04-face-tracker |
| task-04-face-tracker | Face tracker with stable IDs | — | task-03-session-face-annotation | task-05-visual-speech-activity |
| task-05-visual-speech-activity | Visual speech activity per track | — | task-02-face-landmarker-bridge, task-04-face-tracker | — |

Execution order: 01 → 02 → 03 → 04 → 05 (a chain). Task-03 waits for task-02 because task-02 creates the contract's C# types (`FaceObservation.cs`, `LandmarkSubset.cs`) and freezes the contract.

## Branch Convention

Plan branch: `plan/vision-face-tracking`, cut from `origin/master`; holds these plan files and every merged task. Task branches: `task/vision-face-tracking/{task-path}`, cut from the plan branch tip and merged back (`--no-ff`) after review and the owner's OK. One PR, plan branch → base, at completion (plan-lifecycle.md sections 6 and 8; ROADMAP section 7 for the learning-mode gates and the planning-PR deviation).

## Contract References

| Contract | Purpose | Status | Consumed By |
|----------|---------|--------|-------------|
| `contracts/face-observations.md` | Per-frame face observation shape (C# and JSONL), timestamps, coordinate conventions | draft | task-02 (produces), task-03 (produces), task-04, task-05 (read); `captions-anchoring` task-02, task-04 (read) |

## Key Files

| File/Directory | Relevance |
|----------------|-----------|
| `Assets/SCS/Core/Vision/` | Engine-free observation types, tracker, activity (tasks 01 conversion core, 04, 05) |
| `Assets/SCS/Runtime/Vision/` | Main-thread pipeline component that feeds frames and drains results |
| `Assets/SCS/Android/Vision/` | C# bridge to `ScsVision.androidlib` with Editor stub (task-02) |
| `Assets/Plugins/Android/ScsVision.androidlib/` | Java wrapper around MediaPipe Face Landmarker (task-02) |
| `tools/vision/` | Model fetch script, Mac annotator, parity and activity evaluation scripts (tasks 02, 03, 05) |
| `Assets/SCS/Tests/EditMode/Vision/`, `Assets/SCS/Tests/PlayMode/Vision/` | Tests for this plan |
| `timebase-replay` outputs | Frame source interface, frame sample type, session format, replay sources (consumed, not modified except where a task says so) |
| `docs/measurements/` | Measurement records (created on first use) |
| `RESEARCH.md` | Stack table: license rows for MediaPipe Tasks Vision, the Face Landmarker model, the MediaPipe Python package |

## Defects

| Defect Task | Title | Severity | Found During | Blocks |
|-------------|-------|----------|--------------|--------|

## Open Questions

- Eye frame resolution and timestamp units are unknown until `timebase-replay` task-03 measures them — provisional: preprocessing downscales so the long side is at most a value the owner picks in task-01 from that measurement; third-party prior art used about 640 px (unverified for this camera).
- Is the Eye frame source delivering CPU plane pointers or GPU textures after `timebase-replay` task-05? — provisional: CPU planes via the SDK's plane accessor (the SDK reads them internally); the GPU path in task-01 is measured as an alternative, not assumed.
- LIVE_STREAM vs VIDEO running mode — provisional: VIDEO mode on an own single worker thread with "latest frame wins" dropping, so every result maps to a known source frame; decided in task-02 by measurement.
- Does the GPU delegate help on the S25 with the XREAL render also on the GPU? — provisional: measure CPU and GPU delegates in task-02; blendshapes run on CPU either way (third-party/vendor statement, re-check in the docs at execution).
- Mac (Python) vs Android outputs for the same frame will differ slightly — provisional: document tolerances in task-03; replay tests assert behaviour, not exact landmark values.

## Decisions

| Date | Decision | Reason |
|------|----------|--------|
| 2026-12-24 | MediaPipe Face Landmarker is the default face pipeline; a detection-only fallback is decision D8 (ROADMAP) | Apache-2.0 code and model, offline `.task` file, blendshapes incl. `jawOpen`; ML Kit is proprietary and sends usage metrics (RESEARCH stack table) |
| 2026-12-24 | Editor replay uses Mac-precomputed face observations (`faces.jsonl`) rather than running a face model inside the Editor | MediaPipe has no maintained Unity Editor path for macOS arm64; precomputed tracks keep replay deterministic |

## Risks

- `libc++_shared.so` and transitive-dependency conflicts (MediaPipe pulls `tasks-core` and `litertlm-android` 0.18.0 per its POM; XREAL and the ASR engine bring native libs too) — task-02 checks the merged APK's native libs and packaging options; kill criterion 3.
- GPU contention between the landmarker's GPU delegate and XREAL stereo rendering — measure both delegates under render load.
- Frame-rate jitter and dropped frames break temporal features — every observation carries its source frame's capture time; task-05 works in capture time, never in frame counts.
- Face too small, in profile, masked or poorly lit gives misleading mouth signals — task-05 outputs "unknown", which association v1 treats as abstain.
- Privacy: frames contain faces — no frames stored by this plan; recorded sessions come from `timebase-replay`'s consented recorder; agents open media only with the owner's per-case permission (AGENTS.md constraint 3).
- Patent US 12,266,361 (correlating speech and lip movement) — RESEARCH.md licensing note; task-05 records that live captioning appears outside its independent claims per the summary reading (not legal advice); release decision D16.

## Success Criteria

- [ ] Synthetic YUV conversion tests pass; device conversion cost for the chosen path recorded (task-01)
- [ ] Face results on device carry their source frame's capture timestamp; throughput and latency distributions recorded under XREAL render load (task-02)
- [ ] `face-observations` contract frozen with all consumers listed
- [ ] Mac annotator produces a contract-valid `faces.jsonl` for a synthetic session and, with permission, a recorded session; parity differences documented (task-03)
- [ ] Tracker tests pass (EditMode synthetic + PlayMode replay) with ID switches and lost tracks counted (task-04)
- [ ] Visual activity ROC and operating point recorded on hand-labelled scripted clips; unknown state exercised in tests (task-05)
- [ ] All tests pass (`tools/unity/run-tests.sh EditMode` and `PlayMode`, results XML total > 0, failed = 0)
- [ ] Required KB / documentation updates complete (new KB doc for the vision pipeline; RESEARCH.md license rows)
- [ ] No regressions in existing functionality

## References

- **Related plans**: `timebase-replay` (frame source, sessions, replay), `captions-anchoring` (consumer), `m1-evaluation` (event log, metrics), ROADMAP section 9 `multi-speaker-tracking` (M2)
- **Design / spec docs**: [TECHNICAL_DESIGN — Vision and speaker association](../../TECHNICAL_DESIGN.md#vision-and-speaker-association), [RESEARCH — stack table, licensing](../../RESEARCH.md#software-stack-options-december-2026)
- Links in this plan's tasks checked 2026-12-24.
