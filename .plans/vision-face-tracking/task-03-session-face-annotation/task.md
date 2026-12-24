# Task: Mac-side face annotation of recorded sessions

**Plan**: Vision: faces in Eye frames, tracking, and visual speech activity (vision-face-tracking)
**Phase**: —
**Task ID (phase-local)**: task-03
**Task Path**: task-03-session-face-annotation
**Depends On**: task-02-face-landmarker-bridge (contract frozen, `FaceObservation.cs` and `LandmarkSubset.cs` exist); requires `timebase-replay` merged
**Issue**: none
**Milestone**: [M1 one speaker, quiet room](../../ROADMAP.md#1-product-goal-and-milestones)
**Verification rung required**: 2 (script self-tests and contract validation) and 3 (a PlayMode replay test reads the produced track)
**Revisit before executing**: ⚠ `timebase-replay` task-04 (session format: how frames are stored — raw YUV, JPEG or Y only — decision D5) and task-02 of this plan (contract changes made at freeze, model file and preprocessing assumptions)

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

- Session format and frame storage: `timebase-replay` `contracts/session-format.md` and task-04 (D5). Frames may be stored as raw YUV, per-frame JPEG or Y plane only; the annotator must decode whatever the session holds and apply the same YUV→RGB matrix/range assumption recorded in task-01 (recorded in task-01's `status.md` and the vision KB doc).
- Python environment: `tools/eval/.venv` (gitignored; DEV_SETUP section 10). Never install globally. Verified 2026-12-24: `mediapipe` 1.5.0 on PyPI (Apache 2.0) ships a `py3-none-macosx_11_0_arm64` wheel; re-check version and wheel availability at execution and record it in RESEARCH.md.
- Model file: same `face_landmarker.task` and SHA-256 as task-02 (`tools/vision/fetch_models.sh`).
- Privacy: recorded sessions contain consenting participants only; agents run the annotator on real recordings only with the owner's per-case permission (constraint 3); the script outputs text (JSONL, summary), never images. Synthetic sessions are always fine.
- Execution gates: [ROADMAP section 7](../../ROADMAP.md#7-how-blocks-are-executed-learning-mode).

## Before You Start

- [ ] task-02 is `complete`/`adapted` with review `passed`/`waived` on the plan branch; `timebase-replay` merged into `master`
- [ ] This task's `status.md` is not already `in-progress` or `complete`
- [ ] Re-check `mediapipe` (PyPI) version, macOS arm64 wheel and license; record in RESEARCH.md stack table (owner approves first)
- [ ] Read:
  - `.plans/vision-face-tracking/contracts/face-observations.md`
  - `.plans/timebase-replay/contracts/session-format.md` (or its merged KB doc)
  - `docs/ai-knowledge/architecture/vision-pipeline.md` if task-01/02 created it
- [ ] A synthetic session exists (from `timebase-replay`'s synthetic generator) for tests; ask the owner which recorded session (if any) may be used

## Scope

**In**: `annotate_session.py` (decode frames, convert, downscale like the device path, run Face Landmarker in VIDEO mode with capture timestamps, write `faces.jsonl` + a text summary); `validate_faces.py` (contract checks); `parity_faces.py` (compare device-logged and Mac observations for the same frames, when available); pinned Python requirements; a PlayMode test that loads a session's `faces.jsonl` through the replay path.
**Out**: running the annotator automatically in CI (no hosted Unity/CI); storing faces from live device runs (later, if needed); any image output.

## File Ownership

| File | Action | Notes |
|------|--------|-------|
| `tools/vision/annotate_session.py` | create | CLI: `annotate_session.py <session_dir> [--model PATH] [--every N]` |
| `tools/vision/validate_faces.py` | create | Contract validator; exit code non-zero on violation |
| `tools/vision/parity_faces.py` | create | Device vs Mac comparison report (text) |
| `tools/vision/landmark_subset.json` | create | Name ↔ MediaPipe index table matching `LandmarkSubset.cs` (task-02); an EditMode or pytest check keeps them identical |
| `tools/vision/requirements.txt` | create | Versions looked up at execution |
| `tools/vision/tests/test_annotate.py` | create | Self-tests on a synthetic session (no model needed for format tests; one smoke test with the model) |
| `Assets/SCS/Sensors/Replay/ReplayFaceObservationSource.cs` | create | Reads `faces.jsonl` from a session and publishes observations on the replay clock (consumer of the contract) |
| `Assets/SCS/Tests/PlayMode/Vision/ReplayFaceObservationTests.cs` | create | Replays a synthetic session's `faces.jsonl`; asserts timestamps and ordering |

### Do NOT Modify

- task-02 files (`Assets/SCS/Android/Vision/`, `ScsVision.androidlib`, `Assets/SCS/Core/Vision/FaceObservation.cs`, `LandmarkSubset.cs`) — read only
- `timebase-replay` session reader/writer — consume only; a needed format change is a plan edit to that plan's merged code via a new small task, agreed with the owner

## Implementation Steps

### Step 1: Explain the replay-track idea
Show where `faces.jsonl` sits in a session directory and how the replay source will publish it on the replay clock alongside frames, audio and pose. Rejected: running MediaPipe inside the Editor (no maintained macOS arm64 Unity path); hand-labelling face boxes (slow, no landmarks/blendshapes).

### Step 2: Validator first
Write `validate_faces.py` and its tests from the contract (required fields, 0..1 ranges, sorted `frame_capture_ns`, `faces: []` allowed, producer/model_id present). Run it on hand-written example lines from the contract.

### Step 3: Annotator
Implement `annotate_session.py`: read the session manifest and frame index, decode frames per the session format, convert/downscale like the device (same factor rule, same matrix/range assumption), run Face Landmarker in VIDEO mode with each frame's capture time, map landmarks to the SCS subset, write JSONL plus a summary (frames processed, frames with faces, model id). Explain VIDEO-mode timestamp requirements (strictly increasing). Run it on the synthetic session (expected: few or no faces — that is fine; it proves the format) and validate the output.

### Step 4: Replay source and PlayMode test
Add `ReplayFaceObservationSource` in `SCS.Replay` and a PlayMode test that replays a synthetic session including a hand-written `faces.jsonl` (known boxes moving across frames) and asserts observations arrive in capture-time order with the right values.

### Step 5: Real session and parity (permission-gated)
With the owner's permission, annotate one recorded consenting session; report only text (counts, per-frame face presence summary). If task-02 is merged and the session includes device-logged observations (or the owner runs a device replay that logs them), run `parity_faces.py`: per matched frame, landmark distance (normalised), bbox IoU, blendshape differences — median and tail — and write the tolerances into the KB doc. If parity data is not available yet, record it as pending in `status.md` (not a blocker for completion).

## Testing

- [ ] `tools/eval/.venv/bin/python -m pytest tools/vision/tests` passes
- [ ] `validate_faces.py` passes on the synthetic session output and on the real session output (if permitted)
- [ ] `ReplayFaceObservationTests` pass (`tools/unity/run-tests.sh PlayMode`, total > 0, failed = 0) — serves Verification Strategy "contract parity" (format) and feeds task-04's replay test
- [ ] Test data: synthetic sessions; real sessions only with consent and per-case permission
- [ ] Existing tests still pass; `pre-commit-check` passes

## Documentation / KB Updates

- [ ] Extend `docs/ai-knowledge/architecture/vision-pipeline.md`: annotation workflow, regeneration rule (model change → re-annotate), landmark table source of truth, parity tolerances (or "pending")
- [ ] RESEARCH.md stack row for the `mediapipe` Python package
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

- [ ] Annotator, validator and replay source work on a synthetic session (rungs 2–3)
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
