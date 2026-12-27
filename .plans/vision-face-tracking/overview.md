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
- YUV_I420 → downscaled RGBA conversion (the `ByteBuffer` layout MediaPipe accepts) with pooled buffers, CPU vs GPU path comparison on device
- `ScsVision.androidlib` wrapping MediaPipe Tasks Vision Face Landmarker; C# bridge with a polled result queue; Editor stub
- `IFaceResultSource` in `SCS.Core`: the one interface consumers read face results through, implemented live (task-02) and by the replay source (task-03)
- Runtime installation per ROADMAP convention 7: the face detection driver through a scene contributor; dev-only probe and overlay (one host plus one layer per block) through development-build drivers
- The `face-observations` contract shared by the device bridge, the Mac annotator and all consumers
- Mac-side session annotation (`tools/vision/`) producing a `faces.jsonl` track (format `faces-jsonl-v1`, registered in the session manifest) per the contract
- `vision/frame`, `vision/track` and `vision/activity` pipeline events emitted through `IEventSink` (ROADMAP section 3, convention 1)
- Face tracker (assignment, constant-velocity filter, track lifecycle) in `SCS.Core`
- Visual speech activity score per track with confidence and an explicit unknown state; evaluation script against hand-labelled scripted clips
- Device measurements recorded per AGENTS.md constraint 2

### Out of Scope
- Lip reading or any word-level visual recognition — not a goal (TECHNICAL_DESIGN, RESEARCH "previous proposal errors")
- Identifying or naming people, face recognition, re-identification across sessions — privacy and model-card scope; M2 re-entry uses position cues only
- Learned active-speaker models (Light-ASD, LR-ASD, TalkNet) — no mobile exports or phone timings; candidates for M2 if the heuristic fails
- Association of audio to tracks and caption anchoring — `captions-anchoring` plan
- Camera intrinsics and projection — `captions-anchoring` `task-01-camera-geometry`
- Tuning for 2–3 simultaneous speakers — M2 `multi-speaker-tracking`
- NPU or GPU-delegate optimisation beyond a measured on/off comparison — NPU track

## Kill Criteria

- If MediaPipe Face Landmarker plus the XREAL session and stereo render cannot deliver face results for a single face at the minimum result rate the owner records in task-02 **before** measuring (e.g. "N results per second at frame-capture→result latency median below M"), on the S25, across the task's measured session → switch to the detection-only fallback (decision D8) and replan task-05 around box-based cues.
- If the visual activity score on hand-labelled scripted clips cannot separate speaking from silent segments better than the owner-set threshold recorded in task-05 before evaluating (e.g. a minimum area under the ROC curve) → association v1 relies on face presence plus audio only, with more abstention, and learned active-speaker models move into M2 planning.
- If adding the MediaPipe AAR breaks the Android build in a way that cannot be resolved with a single shared `libc++_shared.so` (via `.androidlib` packaging options if they take effect, or an owner-approved custom launcher Gradle template; ROADMAP convention 11) because of a conflict with XREAL or the ASR engine → stop and bring the options (detection-only model through ONNX Runtime, or a different packaging) to the owner.

## Verification Strategy

- Frame conversion correctness → EditMode tests on synthetic YUV colour bars and gradients (task-01, rung 2)
- Conversion cost on device (CPU vs GPU path) → device timing log, recorded in task-01's measurement section (rung 4)
- Landmarker bridge works end to end → device run: logcat shows results with source-frame timestamps; dev face overlay box; measurement file (task-02, rung 4)
- Pipeline events → EditMode tests with `MemoryEventSink` for `vision/frame` (task-02), `vision/track` (task-04), `vision/activity` (task-05)
- `faces` session track registration → task-03 validator (manifest entry, format `faces-jsonl-v1`, integer ns; reported as `pytest: N passed`, not a Unity rung, per ROADMAP convention 15) and a PlayMode test that a session without a `faces` track still replays (rung 3)
- Device and replay results interchangeable → task-03's `ReplayFaceObservationSource` and task-02's driver both implement `IFaceResultSource`; task-04's tracker tests and replay test read only that interface
- Contract parity between device and Mac → task-03 parity script on the same recorded frames, differences documented
- Tracker correctness → EditMode synthetic trajectory tests (crossing, occlusion, jitter, birth/death) + PlayMode replay on an annotated session (task-04, rungs 2–3)
- Visual activity separation → `tools/vision/eval_activity.py` on hand-labelled scripted clips in the canonical `labels.csv` (ROADMAP convention 3), ROC (NumPy) and operating point recorded (task-05; script results reported separately, replay test rung 3); live overlay check by the owner (rung 4–5)
- Risk areas (camera capture, native interop, privacy, licensing) → real device passes in tasks 01–02, both reviews plus a re-review per AGENTS.md; task-02 records every dependency of the plan in RESEARCH.md (MediaPipe Android, the model, the Python `mediapipe` package task-03 installs) before any is added — mandatory (AGENTS.md constraint 4, ROADMAP convention 9)
- Reviewed by fresh-context reviewer agents (Claude) and a cross-agent reviewer (Codex) on 2026-12-24 during the planning PR: 3 rounds; rounds 1–2 findings fixed and re-reviewed; round-3 findings fixed in a final pass that was not re-reviewed (3-round cap reached; see the planning PR summary)

## Task Summary

| Task Path | Title | Phase | Depends On | Blocks |
|-----------|-------|-------|------------|--------|
| task-01-frame-preprocessing | Eye frame preprocessing (YUV → downscaled RGBA) | — | — | task-02-face-landmarker-bridge |
| task-02-face-landmarker-bridge | MediaPipe Face Landmarker bridge on Android | — | task-01-frame-preprocessing | task-03-session-face-annotation, task-05-visual-speech-activity |
| task-03-session-face-annotation | Mac-side face annotation of recorded sessions | — | task-02-face-landmarker-bridge | task-04-face-tracker |
| task-04-face-tracker | Face tracker with stable IDs | — | task-03-session-face-annotation | task-05-visual-speech-activity |
| task-05-visual-speech-activity | Visual speech activity per track | — | task-02-face-landmarker-bridge, task-04-face-tracker | — |

Execution order: 01 → 02 → 03 → 04 → 05 (a chain). Task-03 waits for task-02 because task-02 creates the contract's C# types (`FaceObservation.cs`, `LandmarkSubset.cs`, `IFaceResultSource.cs`) and freezes the contract.

File ownership: this is a flat plan, so every task is in one phase and no two tasks own the same file (ROADMAP section 3, convention 10, strict). Shared needs use extension points: the dev face overlay is one host owned by task-02 (`FaceDebugOverlay.cs` with the `FaceOverlayLayers` registry) plus one layer class per later block (`TrackOverlayLayer.cs` in task-04, `ActivityOverlayLayer.cs` in task-05); each block writes its own KB doc and links to the earlier ones; single owners for root files: `RESEARCH.md`, `.gitignore`, `link.xml` → task-02 (which records every dependency the plan adds), `tools/eval/requirements.txt` → task-03 (task-05 needs no new package), `TECHNICAL_DESIGN.md` → task-05 (only if behaviour differs).

## Branch Convention

Plan branch: `plan/vision-face-tracking`, cut from `origin/master`; holds these plan files and every merged task. Task branches: `task/vision-face-tracking/{task-path}`, cut from the plan branch tip and merged back (`--no-ff`) after review and the owner's OK. One PR, plan branch → base, at completion (plan-lifecycle.md sections 6 and 8; ROADMAP section 7 for the learning-mode gates and the planning-PR deviation).

## Contract References

| Contract | Purpose | Status | Consumed By |
|----------|---------|--------|-------------|
| `contracts/face-observations.md` | Per-frame face observation shape (C# and JSONL), timestamps, coordinate conventions, `faces` session track registration | draft | task-02-face-landmarker-bridge (produces), task-03-session-face-annotation (produces, reads back), task-04-face-tracker, task-05-visual-speech-activity (read); `captions-anchoring` `task-02-face-to-world-anchoring`, `task-04-association-v1` (read) |
| `.plans/timebase-replay/contracts/pipeline-events.md` (owned by `timebase-replay`) | `vision/*` event types this plan emits | draft (frozen there) | task-02, task-04, task-05 (produce) |
| `.plans/timebase-replay/contracts/session-format.md` (owned by `timebase-replay`) | Session layout, track-extension rule, canonical `labels.csv` | draft (frozen there) | task-03 (adds a track), task-05 (reads labels) |

## Key Files

| File/Directory | Relevance |
|----------------|-----------|
| `SCS-Unity-Project/Assets/SCS/Core/Vision/` | Engine-free observation types, tracker, activity (tasks 01 conversion core, 04, 05) |
| `SCS-Unity-Project/Assets/SCS/Runtime/Vision/` | `FaceDetectionDriver` (implements `IFaceResultSource` live; composition root side, `SCS.Runtime` references `SCS.Android`, never the reverse), dev overlay host and layers, timing probe |
| `SCS-Unity-Project/Assets/SCS/Editor/Build/Contributors/VisionSceneContributor.cs` | Installs the face detection driver in the generated Bootstrap scene (task-02; ROADMAP convention 7) |
| `SCS-Unity-Project/Assets/SCS/Android/Vision/` | C# bridge to `ScsVision.androidlib` with Editor stub (task-02) |
| `SCS-Unity-Project/Assets/Plugins/Android/ScsVision.androidlib/` | Java wrapper around MediaPipe Face Landmarker (task-02) |
| `tools/vision/` | Mac annotator, validator, parity and activity evaluation scripts (tasks 03, 05) |
| `tools/models/fetch-models.sh`, `tools/models/models.manifest.json` | Shared model-fetch tool (ROADMAP convention 6); Face Landmarker entry added by task-02, which creates the tool only if `asr-integration` has not |
| `SCS-Unity-Project/Assets/SCS/Runtime/Models/ModelProvisioner.cs` | Shared StreamingAssets → `persistentDataPath` model copy (same rule) |
| `tools/eval/requirements.txt` | Shared Python requirements (convention 5); task-03 adds `mediapipe` (this plan's only owner) |
| `docs/ai-knowledge/architecture/vision-pipeline.md`, `integrations/face-landmarker.md`, `development/session-face-annotation.md`, `architecture/face-tracker.md`, `architecture/visual-speech-activity.md` | One KB doc per block (tasks 01–05 in that order); later docs link to earlier ones |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Vision/`, `SCS-Unity-Project/Assets/SCS/Tests/PlayMode/Vision/` | Tests for this plan |
| `timebase-replay` outputs | Frame source interface, frame sample type, session format and `labels.csv`, replay sources, `IEventSink` (consumed, not modified; task-03 adds one new file to `SCS.Replay`) |
| `docs/measurements/` | Measurement records (created on first use) |
| `RESEARCH.md` | Stack table: license rows for MediaPipe Tasks Vision, the Face Landmarker model, the MediaPipe Python package — all recorded by task-02, the plan's only RESEARCH.md owner |

## Defects

| Defect Task | Title | Severity | Found During | Blocks |
|-------------|-------|----------|--------------|--------|

## Open Questions

- Eye frame resolution and timestamp units are unknown until `timebase-replay` `phase-2/task-03-clock-domain-probe` measures them — provisional: preprocessing downscales so the long side is at most a value the owner picks in task-01 from that measurement; third-party prior art used about 640 px (unverified for this camera).
- Plane sizes and strides of the frame source after `timebase-replay` `phase-3/task-05-xreal-device-sources`? — settled shape: pooled managed `byte[]` planes per the `sensor-samples` contract (the frame source copies them from the SDK's plane accessor); sizes and strides come from `phase-2/task-03-clock-domain-probe`. The GPU path in task-01 is measured as an alternative, not assumed.
- LIVE_STREAM vs VIDEO running mode — provisional: VIDEO mode on an own single worker thread with "latest frame wins" dropping, so every result maps to a known source frame; decided in task-02 by measurement.
- Does the GPU delegate help on the S25 with the XREAL render also on the GPU? — provisional: measure CPU and GPU delegates in task-02; blendshapes run on CPU either way (third-party/vendor statement, re-check in the docs at execution).
- Mac (Python) vs Android outputs for the same frame will differ slightly — provisional: document tolerances in task-03; replay tests assert behaviour, not exact landmark values.

## Decisions

| Date | Decision | Reason |
|------|----------|--------|
| 2026-12-24 | MediaPipe Face Landmarker is the default face pipeline; a detection-only fallback is decision D8 (ROADMAP) | Apache-2.0 code and model, offline `.task` file, blendshapes incl. `jawOpen`; ML Kit is proprietary and sends usage metrics (RESEARCH stack table) |
| 2026-12-24 | Editor replay uses Mac-precomputed face observations (`faces.jsonl`) rather than running a face model inside the Editor | MediaPipe has no maintained Unity Editor path for macOS arm64; precomputed tracks keep replay deterministic |
| 2026-12-24 | Model input is RGBA, 8 bits per channel, tightly packed rows | MediaPipe's `ByteBuffer` image path accepts only RGBA, RGB and ALPHA (`AndroidPacketCreator.createImage`, source read 2026-12-24), and its RGB path pads rows to 4 bytes; RGBA removes that ambiguity (re-confirmed in task-01 for the pinned release) |
| 2026-12-24 | Planning review: ground truth uses the canonical `labels.csv` (ROADMAP convention 3); each stage emits its own `vision/*` events through `IEventSink` (convention 1); one shared model-fetch tool (convention 6) | Review round 1 findings |
| 2026-12-24 | Planning review round 3: frames arrive as pooled `byte[]` planes and the direct buffer is allocated in Java (`allocateDirect` + `GetDirectBufferAddress` + one `Marshal.Copy`), so no `allowUnsafeCode`; `FaceDetectionDriver` is installed idle and driven only by the source-mode owner (`M1Pipeline`, or the dev-only `VisionDevDriver` while `SourceModeGate` is `Idle`); task-05 maps `pN` labels with the shared `timebase-replay` rule (`unmapped` excluded) and scores via an Editor batch export of the real C# tracker and estimator | Round-3 reviewers: unsafe/pointer assumptions were stale; the face driver drained frames in every mode; label mapping by position diverged from the shared rule |
| 2026-12-24 | Planning review round 2: strict file ownership (overlay host + per-block layers, one KB doc per block, single owners for root files); `IFaceResultSource` in `SCS.Core` shared by live and replay results; unknown resolution = 0; ROC with NumPy (no scikit-learn); runtime installation through a scene contributor and dev-only drivers; task-02 has split points | Review round 2 findings; ROADMAP conventions 7, 10, 15, 16 |
| 2026-12-24 | Round-4 review: vision dev consumers never drain the frame source; `VisionTimingProbe` (task-01) and `FaceDetectionDriver.StartFromTap` via `VisionDevDriver` (task-02) consume taps from `timebase-replay`'s `SensorSourceRegistry`; one Core run policy, `VisionDevRunPolicy` (task-01, EditMode-tested), replaces task-02's separate policy | Claude round-4 finding: several dev consumers drained the single-consumer frame source in `Idle` |

## Risks

- `libc++_shared.so` and transitive-dependency conflicts (MediaPipe pulls `tasks-core` and `litertlm-android` 0.18.0 per its POM; XREAL and the ASR engine bring native libs too) — task-02 checks the merged APK's native libs and whether `.androidlib` packaging options take effect at all (unverified; a custom launcher Gradle template would be an owner-approved `ProjectSettings` change, ROADMAP convention 11); kill criterion 3.
- GPU contention between the landmarker's GPU delegate and XREAL stereo rendering — measure both delegates under render load.
- Frame-rate jitter and dropped frames break temporal features — every observation carries its source frame's capture time; task-05 works in capture time, never in frame counts.
- Face too small, in profile, masked or poorly lit gives misleading mouth signals — task-05 outputs "unknown", which association v1 treats as abstain.
- Privacy: frames contain faces — no frames stored by this plan; recorded sessions come from `timebase-replay`'s consented recorder; agents open media only with the owner's per-case permission (AGENTS.md constraint 3).
- Patent US 12,266,361 (correlating speech and lip movement) — RESEARCH.md licensing note; task-05 records that live captioning appears outside its independent claims per the summary reading (not legal advice); release decision D16.

## Success Criteria

- [ ] Synthetic YUV conversion tests pass; device conversion cost for the chosen path recorded (task-01)
- [ ] Face results on device carry their source frame's capture timestamp; throughput and latency distributions recorded under XREAL render load (task-02)
- [ ] `face-observations` contract frozen with all consumers listed
- [ ] Mac annotator produces a contract-valid `faces.jsonl` and `faces` manifest entry for a synthetic session and, with permission, a recorded session; parity differences documented; the replay source implements `IFaceResultSource` (task-03)
- [ ] `vision/frame`, `vision/track` and `vision/activity` events emitted and tested with `MemoryEventSink` (tasks 02, 04, 05)
- [ ] Tracker tests pass (EditMode synthetic + PlayMode replay) with ID switches and lost tracks counted (task-04)
- [ ] Visual activity ROC and operating point recorded on hand-labelled scripted clips; unknown state exercised in tests (task-05)
- [ ] All tests pass (`tools/unity/run-tests.sh EditMode` and `PlayMode`, results XML total > 0, failed = 0)
- [ ] Required KB / documentation updates complete (one KB doc per block; RESEARCH.md license rows recorded by task-02 before any dependency was added)
- [ ] No regressions in existing functionality

## References

- **Related plans**: `timebase-replay` (frame source, sessions, `labels.csv`, replay, pipeline event log `phase-4/task-08-pipeline-event-log`), `asr-integration` (shared model-fetch tool, `phase-1/task-02-model-provisioning`), `captions-anchoring` (consumer), `m1-evaluation` (consumes `vision/*` events in `task-01-metrics-scripts`; thermal tooling `task-02-perf-thermal-capture`), ROADMAP section 9 `multi-speaker-tracking` (M2)
- **Design / spec docs**: [TECHNICAL_DESIGN — Vision and speaker association](../../TECHNICAL_DESIGN.md#vision-and-speaker-association), [RESEARCH — stack table, licensing](../../RESEARCH.md#software-stack-options-december-2026)
- Links in this plan's tasks checked 2026-12-24.
