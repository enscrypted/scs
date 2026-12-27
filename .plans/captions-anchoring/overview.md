# Plan: Captions anchored to one speaker, with a stable panel and abstain

**Status**: not-started
**Type**: product
**Created**: 2026-12-24
**Target Date**: none
**Issue**: none
**Base branch**: master
**Plan branch**: plan/captions-anchoring
**Unattended**: not checked
**Roadmap**: [ROADMAP](../ROADMAP.md) — milestone M1 (one speaker, quiet room)

## Outcome

**Before**: SCS can capture frames, pose and audio, recognize speech and track a face (earlier M1 plans), but nothing turns those into captions in the glasses. No caption is tied to a person, nothing decides whether the visible face actually produced the words, and the wearer's own speech would be indistinguishable from the speaker's.
**After**: In the glasses, recognized speech from one visible speaker appears as a caption beside that speaker's face and stays on them while the wearer moves their head. When the face is lost, out of frame, silent, or the evidence is weak (including the wearer speaking), the text goes to a stable panel with an honest "unknown speaker" or "off-screen" label instead. The whole M1 pipeline runs live on the S25 offline, and in the Editor from a replayed session.
**Measure**: (1) The owner's rung-5 checks on device: the anchored caption stays on a stationary speaker while the wearer turns their head, it is readable, and the panel takes over when the face is lost. (2) Placement outcomes on scripted, labelled replay sessions in seven categories (correct anchor, wrong anchor, wearer anchored, correct abstain, missed anchor, `wearer_hidden`, `real_speech_hidden`), counted by task-04 against the canonical `labels.csv` (ROADMAP section 3, convention 3) and reported by `m1-evaluation` `task-01-metrics-scripts`. (3) A full-pipeline device run whose queues stay bounded (no continuous drops) with the airplane-mode check passed.
**Hypothesis**: Projecting the tracked face through the measured camera geometry, using the head pose at the frame's capture time, and gating placement on audio–visual agreement within each ASR segment's capture-time window is enough to anchor a single speaker's captions without visible drift and to abstain whenever the evidence disagrees.

## Objective

Deliver the presentation and attribution half of M1: camera geometry, face-to-world anchoring, caption and stable-panel rendering, association v1 with explicit abstain and a wearer-voice safeguard, and the end-to-end wiring of every M1 stage in the app scene.

## Scope

### In Scope
- Camera geometry provider (XREAL intrinsics, camera-from-head pose, IMU→camera extrinsic, resolution) and an engine-free pinhole model with tests
- Face-to-world anchoring: ray through the face centre at the frame's capture time, head pose interpolated at that time, depth from apparent face size, One Euro smoothing and rate limiting
- World-space caption and stable panel rendering (TextMeshPro), partial vs stable styling, readable defaults (no settings UI)
- Association v1 for a single visible speaker: confidence, abstain, hysteresis, wearer-voice heuristic, placement-outcome accounting
- Composition of the whole M1 pipeline through a Bootstrap scene contributor (the scene itself is a generated, uncommitted artifact) with a device/replay source switch, a record-mode/pipeline-mode guard, an end-to-end replay PlayMode test, a live device run and the airplane-mode check

### Out of Scope
- Two or three simultaneous speakers, overlap handling — M2 (`multi-speaker-tracking`, `association-v2`)
- Readability settings UI, correction/dismiss gestures, multi-caption layout — M2 (`caption-ux-room`)
- Voice continuity / speaker embeddings — M2 (`voice-continuity`)
- Lens distortion calibration beyond a reprojection check — only if task-01's check shows it matters (⚠)
- Computing M1 acceptance metrics and the acceptance run — `m1-evaluation` `task-01-metrics-scripts` / `task-03-m1-acceptance` (this plan emits the events and outcome counts they consume)
- Focus mode and head-aim target selection — M3 (`focus-mode`)

## Kill Criteria

- After pose-at-frame-time compensation (task-02), the anchored marker or caption visibly lags or drifts off a stationary speaker while the wearer turns their head, beyond what the owner accepts in the rung-5 check (acceptance wording recorded in task-02 **before** the check). Stop: revisit the clock mapping (`timebase-replay` `phase-2/task-03-clock-domain-probe`, `phase-3/task-05-xreal-device-sources`) and camera geometry (task-01) before building on anchoring.
- On scripted, labelled replay sessions, the wrong-placement rate stays above the owner-set maximum (recorded in task-04 **before** measuring) even when thresholds are raised until anchored coverage falls below the owner-set minimum. Stop: ship M1 wiring with panel-only placement and take association back to planning (feeds decision D10).
- In the full-pipeline device run (task-05), the system cannot keep up: frame or audio queues drop continuously, or the recognizer's input queue grows without bound (sustained RTF ≥ 1 including queueing) while vision, ASR and stereo render run together. Stop: apply the load levers from `asr-integration` `phase-3/task-06-device-load-test` and `vision-face-tracking` `task-02-face-landmarker-bridge` before any M1 acceptance run.

## Verification Strategy

- Pinhole model correctness → EditMode round-trip and convention tests (task-01), run with `tools/unity/run-tests.sh EditMode`, results XML parsed (`total > 0`, `failed = 0`)
- Camera geometry values on device → rung-4 device run logging intrinsics, resolution and camera-from-head pose; values recorded in `docs/measurements/camera-geometry-{date}.md` with constraint-2 metadata (task-01)
- Anchoring math and latency compensation → EditMode tests: a static face seen while the head rotates gives a static anchor in tracking space; a stale-pose variant measurably fails; `AnchorFeed` hand-over tested; `caption/anchor` events checked with `MemoryEventSink` (task-02)
- Anchor stability on device → owner rung-5 check with acceptance wording written before the check (task-02). **Timebase risk area: both reviews plus re-review**
- Caption/panel layout rules → PlayMode tests with a test camera, `caption/shown` events (with `revision`, `decision_seq`, `final`) checked with `MemoryEventSink` (task-03); readability → owner rung-5 check on device (task-03)
- Association rules and abstain → EditMode tests on scripted timelines and file-based replay of annotated, labelled sessions (rung 2); placement outcome counts reported in seven categories (including `wearer_hidden` and `real_speech_hidden`) with the M1 `pN` → track mapping rule; `association/decision` events (with `revision`, `decision_seq`, `final`) checked with `MemoryEventSink` (task-04). **Speaker attribution risk area: both reviews plus re-review, no waiver**
- End-to-end M1 pipeline → EditMode test of the segment-identity mapping and a PlayMode replay test asserting captions, placements, the emitted pipeline events and that every `caption/shown` matches exactly one `association/decision` by (`segment_id`, `revision`, `decision_seq`) (task-05, rung 3); `M1ReplayRunner` batch run over a synthetic session writes `events/replay-NNN/` (task-05); live device run with captions in the glasses (rung 4) and owner check (rung 5); airplane-mode run per AGENTS.md constraint 1 (task-05). **Frame-budget risk area: frame timing captured in the device run**
- Reviewed by fresh-context reviewer agents (Claude) and a cross-agent reviewer (Codex) on 2026-12-24 during the planning PR: 3 rounds; rounds 1–2 findings fixed and re-reviewed; round-3 findings fixed in a final pass that was not re-reviewed (3-round cap reached; see the planning PR summary)

## Task Summary

| Task Path | Title | Phase | Depends On | Blocks |
|-----------|-------|-------|------------|--------|
| task-01-camera-geometry | Camera geometry: intrinsics, extrinsics and a pinhole model | — | — (plan deps: `timebase-replay` incl. `phase-4/task-08-pipeline-event-log`, `vision-face-tracking`) | task-02-face-to-world-anchoring |
| task-02-face-to-world-anchoring | Face-to-world anchoring at the frame's capture time | — | task-01-camera-geometry | task-05-m1-pipeline-wiring |
| task-03-caption-and-panel-rendering | Caption and stable-panel rendering | — | — (plan deps: `asr-integration`, `foundations`) | task-05-m1-pipeline-wiring |
| task-04-association-v1 | Association v1: anchor or abstain for one speaker | — | — (plan deps: `asr-integration`, `vision-face-tracking`, `audio-capture`) | task-05-m1-pipeline-wiring |
| task-05-m1-pipeline-wiring | End-to-end M1 pipeline wiring | — | task-01-camera-geometry, task-02-face-to-world-anchoring, task-03-caption-and-panel-rendering, task-04-association-v1 | — |

Execution order in learning mode: 01 → 02 → 03 → 04 → 05. Task-03 and task-04 do not depend on 01/02 and may run earlier if the owner prefers.

## Branch Convention

Plan branch: `plan/captions-anchoring`, cut from `origin/master` once the plan files are on `master` (ROADMAP section 7, planning-PR deviation); holds every merged task. Task branches: `task/captions-anchoring/{task-path}`, cut from the plan branch tip and merged back (`--no-ff`) after review and the owner's OK. One PR, plan branch → base, at completion (plan-lifecycle.md sections 6 and 8).

## Contract References

This plan defines no new contract. It consumes:

| Contract | Purpose | Consumed By |
|----------|---------|-------------|
| `timebase-replay/contracts/sensor-samples.md` | `FrameSample`, `PoseSample`, `TimedRingBuffer<T>`, pose interpolation | task-01, task-02, task-05 |
| `vision-face-tracking/contracts/face-observations.md` | `FaceFrameResult`/`FaceObservation` (normalised to the original Eye frame, top-left origin) | task-02, task-04 |
| `asr-integration/contracts/recognizer-events.md` | `RecognizerResult` segments with capture-time spans | task-03, task-04 |
| `timebase-replay/contracts/pipeline-events.md` | `IEventSink`; `association/decision` and `caption/shown` with `final`, `revision` (transcript segment revision) and `decision_seq` (re-emit counter within a revision), reasons incl. `multiple_faces`; `caption/anchor` (tracking-space metres) | task-02 (anchor), task-03 (shown), task-04 (decision), task-05 (wires the session sink, maps decision → placement input) |
| `timebase-replay/contracts/session-format.md` | Canonical `labels.csv` speaking intervals (`speaker` incl. `wearer`, `start_ns`, `end_ns`) and the M1 `pN` → track mapping rule | task-04, task-05 |

After those plans merge, their code and KB docs are the source of truth; re-read them when a task starts.

## Key Files

| File/Directory | Relevance |
|----------------|-----------|
| `SCS-Unity-Project/Assets/SCS/Core/Geometry/` | Pinhole model, rigid transforms (task-01) |
| `SCS-Unity-Project/Assets/SCS/XREAL/Runtime/Camera/` | XREAL camera geometry provider (task-01) |
| `SCS-Unity-Project/Assets/SCS/Core/Anchoring/` | Anchor estimator, depth prior, One Euro filter (task-02) |
| `SCS-Unity-Project/Assets/SCS/Runtime/Captions/` | Caption and panel views (task-03) |
| `SCS-Unity-Project/Assets/SCS/Core/Captions/` | Engine-free layout rules (task-03) |
| `SCS-Unity-Project/Assets/SCS/Core/Association/` | Association v1 (task-04) |
| `SCS-Unity-Project/Assets/SCS/Runtime/Pipeline/`, `SCS-Unity-Project/Assets/SCS/Core/Pipeline/` | M1 composition root, source switch, `SourceModeGate` use, provisioning order, segment-identity mapper (task-05) |
| `SCS-Unity-Project/Assets/SCS/Editor/Replay/M1ReplayRunner.cs` | Editor batch replay runner (`-executeMethod SCS.Editor.Replay.M1ReplayRunner.Run -session <dir>`) that writes a recorded session's pipeline events to `events/replay-NNN/` for `m1-evaluation` `task-03-m1-acceptance` (task-05) |
| `SCS-Unity-Project/Assets/SCS/Editor/Build/BootstrapSceneBuilder.cs` (from `foundations` `phase-1/task-02-build-and-deploy`) | Generates the Bootstrap scene into the gitignored `SCS-Unity-Project/Assets/Scenes/Generated/` before every build (ROADMAP convention 7); task-05 adds `M1PipelineContributor` (an `IBootstrapSceneContributor`); the builder is not edited and the scene is never committed |
| `docs/measurements/` | Camera geometry record (task-01) |
| `docs/ai-knowledge/architecture/` | New KB docs, one per block: `camera-geometry.md` (task-01), `face-anchoring.md` (task-02), `association-v1.md` (task-04), `m1-pipeline.md` (task-05) |
| `docs/ai-knowledge/ui-patterns/caption-rendering.md` | Caption rendering KB doc (task-03) |
| `TECHNICAL_DESIGN.md`, `TODO.md` | Updated where implemented behaviour refines the design, including association v1; TODO annotated (task-05 only) |

## Defects

| Defect Task | Title | Severity | Found During | Blocks |
|-------------|-------|----------|--------------|--------|

## Open Questions

- Which coordinate convention do `GetCameraIntrinsic` and `GetExtrinsicImuTCameraMain` use (image y-down, right-handed camera frame as in OpenCV, or Unity's)? — provisional: image y-down/right-handed for intrinsics; established empirically on device in task-01 and recorded in the KB doc.
- Are the intrinsics for the capture resolution `XREALRGBCameraTexture.GetResolution()` reports, or for `GetDeviceResolution(RGB_CAMERA)`? — provisional: whichever task-01 measures; the provider scales intrinsics to the frame's actual width/height.
- Does lens distortion matter at the frame edges? — provisional: no for M1 (faces near the centre for one speaker); task-01's reprojection check decides (⚠).
- Hide and suspect thresholds for the wearer's own speech and the maximum acceptable `real_speech_hidden` rate — provisional: owner sets them in task-04 before measuring (the policy itself is decided, see Decisions).
- Does association decide on the first partial or wait for evidence? — provisional: a partial starts in the panel and moves to the anchor once the evidence threshold is met; a final never moves (no jumping after it is stable). Revisited in task-04 with replay data.

## Decisions

| Date | Decision | Reason |
|------|----------|--------|
| 2026-12-24 | M1 association abstains whenever more than one face is visible | M1 is one speaker; multi-face attribution is M2 work and must not be half-built here |
| 2026-12-24 | Depth from apparent face size with a cited population prior, clamped to an owner-set range | Single RGB camera, no depth mesh (RESEARCH.md); captions only need plausible depth beside the face |
| 2026-12-24 | Rendering is TextMeshPro from `com.unity.ugui` 2.0 (already in the manifest), reusing the TMP Essential Resources imported by `foundations` `phase-2/task-04-logging-and-session-info`; no XR Interaction Toolkit | Avoids new packages and a second import/license record; lazy-follow is implemented in a few lines in `SCS.Runtime` |
| 2026-12-24 | File ownership (ROADMAP convention 10, strict after review round 2): no file is owned by two tasks. One KB doc per block; `RESEARCH.md` and the `SCS.XREAL.asmdef` edit (add `SCS.Core` only if missing) owned by task-01; `TECHNICAL_DESIGN.md`, `TODO.md` and every other `.asmdef` edit (`SCS.Runtime`, `SCS.Editor`, test assemblies, each only if a reference is missing) owned by task-05; task-05 integrates with tasks 01–04 only through their public APIs (`AnchorFeed`, `CaptionDemoGate`, emitters, views) and never edits their dev drivers; KB index rows are mechanical bookkeeping | A flat plan is one phase; extension points instead of shared files |
| 2026-12-24 | Segment identity: `revision` is the transcript segment revision on both `association/decision` and `caption/shown`; `decision_seq` counts association re-emits within a revision; `CaptionPlacementInput` (task-03) and `AssociationDecision` (task-04) both carry `segment_id`/`revision`/`decision_seq`/`final`; task-05's `PlacementInputMapper` copies them | Review round 2 found three conflicting definitions; one definition makes the evaluation join exact |
| 2026-12-24 | Placement outcomes use seven categories (correct anchor, wrong anchor, wearer anchored, correct abstain, missed anchor, wearer_hidden, real_speech_hidden); `pN` labels map to tracks with the session-format contract's M1 rule (greatest overlap, ambiguous excluded) | Correct abstain and missed anchor mean opposite things; hiding needs its own error class; `m1-evaluation` reports the same seven |
| 2026-12-24 | Wearer's own speech (owner, roadmap D17): design target is self-speaker recognition and hiding. M1 hides only confident wearer speech from heuristic cues (level vs non-wearer baseline, forward-pickup signature if measured useful, visible face inactive) as placement `hidden`/reason `wearer`; doubtful cases go to the panel labelled possibly-wearer; `real_speech_hidden` is measured as an error; M2 `voice-continuity` adds opt-in enrollment of the wearer's voice | Owner wants own speech hidden, but never at the cost of dropping others' speech |
| 2026-12-24 | Anchors are XR tracking-space positions; views apply the XR Origin transform at render time | Stays correct if the XR Origin moves or recenters |
| 2026-12-24 | Installation (ROADMAP convention 7): permanent components via task-05's `M1PipelineContributor` (the generated scene is never committed); dev aids via dev-only `[RuntimeInitializeOnLoadMethod]` installers owned by their blocks; record mode and pipeline mode are mutually exclusive (convention 13) | Review round 2: components needed a defined path into the app |
| 2026-12-24 | Assemblies (ROADMAP section 2): `SCS.Core` holds geometry, anchoring, caption layout and association; `XrealCameraGeometryProvider` in `SCS.XREAL` references `SCS.Core` only; views, debug overlay and the composition root live in `SCS.Runtime` | Avoids the `SCS.XREAL` ↔ `SCS.Runtime` cycle found in review |
| 2026-12-24 | Final pass after review round 3: `M1Pipeline` enters pipeline mode through `SourceModeGate` (`timebase-replay` `phase-4/task-07-session-recorder`), waits for `AppStateHost.Current == Running`, runs `ModelProvisioner` to completion before starting the recognizer and `FaceDetectionDriver`, calls `SessionContext.SetModels`, installs `AsrQueueReporter`; task-05 adds `M1ReplayRunner` (batch replay via `SessionContext.BeginReplay`, events in `events/replay-NNN/`); task-04 calls the shared `MapSpeakersToTracks` and reports `unmapped` | Review round 3: the composition root was the only permanent call site for provisioning and queue reporting, and `m1-evaluation` needed a defined replay path for WER and placement |
| 2026-12-24 | Planning review round 4: `M1ReplayRunner` steps an engine-free `M1PipelineCore` in batchmode (sets `AppStateHost`, enters the gate, creates the writer, calls `SetModels`), takes the session directory explicitly and is tested via the real command; `app/models` carries model metadata; wearer rules: no forward-pickup cue in M1, the no-face wearer case uses the audio cue alone, the non-wearer baseline cannot lock in errors, a later `hidden` decision retracts an earlier displayed partial; correct abstain = `wearer` (not hidden) or `offscreen` | Reviewer and Codex round-4 findings; roadmap D17 |

## Risks

- Unknown XREAL coordinate conventions make the projection mirrored or offset — task-01 establishes them with a physical check before anchoring is built.
- Frame timestamps mapped with a residual error make anchors lag during head turns — task-02's stale-pose test shows the size of the effect; kill criterion 1.
- Depth errors make captions appear doubled or at the wrong depth in the stereo view (vergence mismatch) — clamp depth, place captions beside rather than on the face, owner check.
- The wearer's own voice gets anchored onto the visible person, or a real speaker's words get hidden as wearer speech — task-04 hide/suspect thresholds (owner-set, stricter for hiding) plus explicit outcome accounting (`wearer_anchored`, `real_speech_hidden`); if hiding cannot be made safe, M1 disables it and self-recognition moves to M2.
- The full pipeline exceeds the frame budget — kill criterion 3; frame timing captured in task-05.
- TextMeshPro font assets need TMP Essential Resources — imported once by `foundations` `phase-2/task-04-logging-and-session-info`; task-03 checks they are present and reuses them.

## Success Criteria

- [ ] Camera geometry is read on device, recorded with constraint-2 metadata, and the pinhole model passes its tests
- [ ] A face seen while the head rotates produces a stable world anchor in tests; on device the owner accepts anchor stability (rung 5)
- [ ] Captions render beside the face without covering it, the panel shows unknown/off-screen text, and the owner finds the defaults readable (rung 5)
- [ ] Association v1 anchors only with agreeing audio–visual evidence, abstains otherwise, never anchors suspected wearer speech, hides only confident wearer speech, and reports placement outcomes (including `wearer_hidden` and `real_speech_hidden`) on replay sessions
- [ ] The whole M1 pipeline runs live on device offline (airplane-mode check) and end to end from a replayed session in the Editor
- [ ] All tests pass
- [ ] Required KB / documentation updates are complete or explicitly marked not needed
- [ ] No regressions in existing functionality

## References

- **Related plans**: `timebase-replay`, `audio-capture`, `asr-integration`, `vision-face-tracking`, `m1-evaluation`; outline plans `caption-ux-room`, `association-v2` (ROADMAP section 9)
- **Design / spec docs**: [TECHNICAL_DESIGN — caption presentation](../../TECHNICAL_DESIGN.md#caption-presentation), [vision and speaker association](../../TECHNICAL_DESIGN.md#vision-and-speaker-association), [RESEARCH](../../RESEARCH.md), [ROADMAP](../ROADMAP.md)
- Concept links in the task files were checked on 2026-12-24 (HTTP 200 after redirects). OpenCV and ACM pages refused automated checks and are not cited.
