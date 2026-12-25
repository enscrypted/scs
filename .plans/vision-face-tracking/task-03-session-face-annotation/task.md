# Task: Mac-side face annotation of recorded sessions

**Plan**: Vision: faces in Eye frames, tracking, and visual speech activity (vision-face-tracking)
**Phase**: —
**Task ID (phase-local)**: task-03
**Task Path**: task-03-session-face-annotation
**Depends On**: task-02-face-landmarker-bridge (contract frozen, `FaceObservation.cs` and `LandmarkSubset.cs` exist); requires `timebase-replay` merged
**Issue**: none
**Milestone**: [M1 one speaker, quiet room](../../ROADMAP.md#1-product-goal-and-milestones)
**Verification rung required**: 3 (a PlayMode replay test reads the produced track). The Mac scripts report their own results (`pytest: N passed`, validator exit code), not a Unity rung (ROADMAP convention 15)
**Revisit before executing**: ⚠ `timebase-replay` `phase-3/task-04-session-format` (session format: how frames are stored — raw YUV, JPEG or Y only — decision D5; the frozen `TrackInfo` fields and track-extension rule) and task-02 of this plan (contract changes made at freeze, model file and preprocessing assumptions)

What may change: frame decoding in the annotator; whether the parity check can run (needs task-02 merged and a recorded session with device observations logged).

## Objective

Produce a `faces.jsonl` track for any recorded session on the Mac using the MediaPipe Python package and the same model file, so Editor replay and PlayMode tests consume realistic face observations without Android, and document how Mac and device outputs differ.

## Why it matters

The Editor cannot run the Eye camera or the Android landmarker. Without precomputed observations, the tracker, visual activity and association logic could only be tested on hand-made synthetic data. A deterministic, versioned observation track per recorded session gives repeatable replay tests (AGENTS.md "Testing Approach: Record and Replay").

## Concepts you will learn

- **Offline annotation as a replay track.** Instead of running a heavy model during every test, run it once per recording and store its output next to the recording, tagged with the model version. Tests then replay the stored output; when the model changes, the track is regenerated. This trades realism (a recorded model output) for determinism and speed.
  Links: [Face Landmarker for Python](https://ai.google.dev/edge/mediapipe/solutions/vision/face_landmarker/python)
- **Cross-platform model parity.** The same model file on two runtimes (Android Java vs desktop Python, different delegates and image decoding) gives slightly different numbers. We measure the differences on the same frames and set tolerances, so replay tests assert behaviour (a track exists, the mouth opens) rather than exact coordinates.
  Links: [MediaPipe on PyPI](https://pypi.org/project/mediapipe/)
- **Schema validation for data files.** A small validator that checks every JSONL line against the contract (fields, ranges, ordering) catches format drift before a test silently reads garbage.

## Context

- Session format and frame storage: `timebase-replay` `contracts/session-format.md` and `phase-3/task-04-session-format` (D5). The `faces` track is an added track under that contract's track-extension rule; its registration (name `faces`, format `faces-jsonl-v1`, manifest entry written by the annotator, reader `ReplayFaceObservationSource`) is fixed in this plan's `face-observations` contract, section "Session track registration". Frames may be stored as raw YUV, per-frame JPEG or Y plane only; the annotator must decode whatever the session holds and apply the same YUV→RGB matrix/range assumption recorded in task-01 (recorded in task-01's `status.md` and the vision KB doc).
- Python environment: the one shared venv `tools/eval/.venv` (gitignored; DEV_SETUP section 10) with `tools/eval/requirements.txt`, created by `timebase-replay` `phase-2/task-03-clock-domain-probe` (ROADMAP section 3, convention 5); this task adds `mediapipe` to it and is the plan's only owner of `tools/eval/requirements.txt` (ROADMAP convention 10). Never install globally. Verified 2026-12-24: `mediapipe` 1.5.0 on PyPI (Apache 2.0) ships a `py3-none-macosx_11_0_arm64` wheel; its RESEARCH.md row (dev-only) is recorded by task-02, which owns RESEARCH.md for this plan; re-check version and wheel availability at execution and, if they differ from that row, stop and ask (a RESEARCH.md fix is a plan edit, not an edit here).
- Model file: same `face_landmarker.task` and SHA-256 as task-02, fetched by `tools/models/fetch-models.sh` from its `tools/models/models.manifest.json` entry (convention 6); the annotator reads the model path and SHA-256 from that manifest.
- Assembly direction (ROADMAP section 2): `ReplayFaceObservationSource` lives in `SCS.Replay` (folder owned by `timebase-replay`, which has merged by now), references `SCS.Core` only, reads the session through the `timebase-replay` session reader and implements `IFaceResultSource` (task-02), so consumers cannot tell replay from live results.
- Privacy: recorded sessions contain consenting participants only; agents run the annotator on real recordings only with the owner's per-case permission (constraint 3); the script outputs text (JSONL, summary), never images. Synthetic sessions are always fine.
- Execution gates: [ROADMAP section 7](../../ROADMAP.md#7-how-blocks-are-executed-learning-mode).

## Before You Start

- [ ] task-02 is `complete`/`adapted` with review `passed`/`waived` on the plan branch; `timebase-replay` merged into `master`
- [ ] This task's `status.md` is not already `in-progress` or `complete`
- [ ] Confirm task-02 recorded the `mediapipe` (PyPI) row in RESEARCH.md (version, macOS arm64 wheel, license, dev-only) **before** adding it to `tools/eval/requirements.txt` (mandatory: AGENTS.md constraint 4, ROADMAP convention 9); re-check the current version and wheel; if they differ, stop and ask
- [ ] Read:
  - `.plans/vision-face-tracking/contracts/face-observations.md`
  - `.plans/timebase-replay/contracts/session-format.md` (or its merged KB doc)
  - `docs/ai-knowledge/architecture/vision-pipeline.md` if task-01/02 created it
- [ ] A synthetic session exists (from `timebase-replay`'s synthetic generator) for tests; ask the owner which recorded session (if any) may be used

## Scope

**In**: `annotate_session.py` (decode frames, convert, downscale like the device path, run Face Landmarker in VIDEO mode with capture timestamps, write `faces.jsonl` + a text summary, register the `faces` track in `manifest.json`); `validate_faces.py` (contract checks); `parity_faces.py` (compare device-logged and Mac observations for the same frames, when available); the `mediapipe` line in the shared `tools/eval/requirements.txt`; a PlayMode test that loads a session's `faces.jsonl` through the replay path.
**Out**: running the annotator automatically in CI (no hosted Unity/CI); storing faces from live device runs (later, if needed); any image output.

## File Ownership

| File | Action | Notes |
|------|--------|-------|
| `tools/vision/annotate_session.py` | create | CLI: `annotate_session.py <session_dir> [--model PATH] [--every N]`; writes `faces.jsonl` and registers the manifest's `faces` entry via `scs_eval.sessions.tracks` (format `faces-jsonl-v1`, atomic rewrite) Standalone script that imports `scs_eval` (from `tools/eval/`) for session reading, `labels.csv` (`scs_eval.sessions.labels`) and track registration (`scs_eval.sessions.tracks`); no private copies. |
| `tools/vision/validate_faces.py` | create | Contract validator (fields, ranges, sorting, integer `*_ns`, manifest entry); exit code non-zero on violation |
| `tools/vision/parity_faces.py` | create | Device vs Mac comparison report (text) |
| `tools/vision/landmark_subset.json` | create | Name ↔ MediaPipe index table matching `LandmarkSubset.cs` (task-02); an EditMode or pytest check keeps them identical |
| `tools/eval/requirements.txt` | modify | Add `mediapipe` (version looked up at execution) to the shared file (convention 5); this plan's only owner of the file |
| `tools/vision/tests/test_annotate.py` | create | Self-tests on a synthetic session (no model needed for format tests; one smoke test with the model) |
| `SCS-Unity-Project/Assets/SCS/Sensors/Replay/ReplayFaceObservationSource.cs` | create | `SCS.Replay` (references `SCS.Core` only): implements `IFaceResultSource`; finds the manifest's `faces` track, checks format `faces-jsonl-v1`, reads `faces.jsonl` and publishes observations on the replay clock |
| `SCS-Unity-Project/Assets/SCS/Tests/PlayMode/SCS.Tests.PlayMode.asmdef` | modify (only if missing) | Reference to `SCS.Replay`; check first, leave unchanged if `timebase-replay` already added it |
| `docs/ai-knowledge/development/session-face-annotation.md` | create | This task's KB doc: annotation workflow, regeneration rule, landmark table source of truth, parity tolerances; links to `architecture/vision-pipeline.md` and `integrations/face-landmarker.md` |
| `SCS-Unity-Project/Assets/SCS/Tests/PlayMode/Vision/ReplayFaceObservationTests.cs` | create | Replays a synthetic session's `faces.jsonl`; asserts timestamps and ordering |

### Do NOT Modify

- task-02 files (`SCS-Unity-Project/Assets/SCS/Android/Vision/`, `ScsVision.androidlib`, `SCS-Unity-Project/Assets/SCS/Core/Vision/FaceObservation.cs`, `LandmarkSubset.cs`, `IFaceResultSource.cs`, `RESEARCH.md`, `docs/ai-knowledge/integrations/face-landmarker.md`) — read only
- `docs/ai-knowledge/architecture/vision-pipeline.md` (task-01) — link to it, do not edit
- `timebase-replay` session reader/writer — consume only; a needed format change is a plan edit to that plan's merged code via a new small task, agreed with the owner

## Implementation Steps

### Step 1: Explain the replay-track idea
Show where `faces.jsonl` sits in a session directory and how the replay source will publish it on the replay clock alongside frames, audio and pose. Rejected: running MediaPipe inside the Editor (no maintained macOS arm64 Unity path); hand-labelling face boxes (slow, no landmarks/blendshapes).

### Step 2: Validator first
Write `validate_faces.py` and its tests from the contract (required fields, 0..1 ranges, sorted `frame_capture_ns`, integer `*_ns` values, `faces: []` allowed, producer/model_id present, manifest `faces` entry with format `faces-jsonl-v1`). Run it on hand-written example lines from the contract.

### Step 3: Annotator
Implement `annotate_session.py`: read the session manifest and frame index, decode frames per the session format, convert/downscale like the device (same factor rule, same matrix/range assumption), run Face Landmarker in VIDEO mode with each frame's capture time, map landmarks to the SCS subset, write JSONL plus a summary (frames processed, frames with faces, model id), then register the track: rewrite `manifest.json` atomically (temp file + rename) with one `faces` entry (format `faces-jsonl-v1`, `model_id`, annotator version), replacing any earlier `faces` entry and leaving every other track untouched. A test checks that re-running the annotator does not duplicate the entry and that the `timebase-replay` session reader still opens the session. Explain VIDEO-mode timestamp requirements (strictly increasing). Run it on the synthetic session (expected: few or no faces — that is fine; it proves the format) and validate the output.

### Step 4: Replay source and PlayMode test
Add `ReplayFaceObservationSource` in `SCS.Replay`, implementing `IFaceResultSource` (drain/release, `droppedCount` stays 0 in replay), and a PlayMode test that replays a synthetic session including a hand-written `faces.jsonl` and its manifest entry (known boxes moving across frames) and asserts observations arrive in capture-time order with the right values, and that a session without a `faces` track replays its other tracks normally (track-extension rule).

### Step 5: Real session and parity (permission-gated)
With the owner's permission, annotate one recorded consenting session; report only text (counts, per-frame face presence summary). If task-02 is merged and the session includes device-logged observations (or the owner runs a device replay that logs them), run `parity_faces.py`: per matched frame, landmark distance (normalised), bbox IoU, blendshape differences — median and tail — and write the tolerances into the KB doc. If parity data is not available yet, record it as pending in `status.md` (not a blocker for completion).

## Testing

- [ ] `tools/eval/.venv/bin/python -m pytest tools/vision/tests` passes (report as `pytest: N passed`, not as a rung)
- [ ] `validate_faces.py` passes on the synthetic session output and on the real session output (if permitted); re-running the annotator leaves exactly one `faces` manifest entry
- [ ] `ReplayFaceObservationTests` pass (`tools/unity/run-tests.sh PlayMode`, total > 0, failed = 0) — serves Verification Strategy "contract parity" (format) and feeds task-04's replay test
- [ ] Test data: synthetic sessions; real sessions only with consent and per-case permission
- [ ] Existing tests still pass; `pre-commit-check` passes

## Documentation / KB Updates

- [ ] Create `docs/ai-knowledge/development/session-face-annotation.md` (frontmatter `last_updated` from `date`, Context keywords): annotation workflow, regeneration rule (model change → re-annotate), landmark table source of truth, parity tolerances (or "pending"); link to the earlier vision docs instead of editing them
- [ ] Run `check-kb-index`

## Owner Review Checklist

Check:
- [ ] Annotator applies the same preprocessing assumptions as the device path
- [ ] Output is text only; no frames written anywhere
- [ ] Validator would catch unsorted timestamps or out-of-range values
- [ ] `model_id` recorded so stale tracks are detectable

Questions you should be able to answer:
1. Why do replay tests use precomputed observations instead of running the model?
2. When must a session's `faces.jsonl` be regenerated?
3. Why will Mac and device landmarks differ slightly, and how do tests tolerate it?
4. What does an empty `faces` array mean, and how is it different from a missing line?

## Completion Criteria

- [ ] Annotator and validator work on a synthetic session (pytest results reported); replay source passes its PlayMode test (rung 3)
- [ ] Real-session annotation done with permission, or explicitly deferred by the owner
- [ ] Parity measured or recorded as pending
- [ ] Documentation / KB updates done
- [ ] Changes committed on `task/vision-face-tracking/task-03-session-face-annotation`
- [ ] `status.md` updated

## Kill Criteria

- If the MediaPipe Python package has no working macOS arm64 build at execution time → fall back to annotating in an x86_64/Linux environment the owner provides, or to synthetic-only replay tracks; record the decision and revisit task-04/05 test data.

## Risks, Open Questions, Decisions Needed

- Session frame storage (D5) may be lossy (JPEG) or luma-only, which changes model output vs live — provisional: document the effect in the parity section; replay tests stay behavioural.
- Landmark table duplication (C# and JSON) — provisional: the C# table is the source; a test fails if the JSON differs.
- Decision needed: which recorded session may be used (owner, per case).

## Conflict Avoidance Notes

- Strict ownership within this flat plan (convention 10): no file in this table is modified by another task of the plan. RESEARCH.md belongs to task-02 (which records the `mediapipe` row for this task); the vision KB docs of other tasks are linked, not edited.
- Across plans: `tools/eval/requirements.txt` is shared by every Python-using block; add one line, never reorder or re-pin other entries. `ReplayFaceObservationSource.cs` is a new file in `timebase-replay`'s `SCS.Replay` folder; that plan has merged, so no ownership conflict.
