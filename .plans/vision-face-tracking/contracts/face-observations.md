# Face Observations Contract

**Status**: draft
**Created**: 2026-12-24
**Frozen**: N/A
**Last Updated**: 2026-12-24
**Source of Truth**: this file (after the plan merges: the `SCS.Core` types and the vision KB doc)
**Plan**: Vision: faces in Eye frames, tracking, and visual speech activity (vision-face-tracking)
**Consumed By**: task-02-face-landmarker-bridge (produces, device), task-03-session-face-annotation (produces, Mac `faces.jsonl`; reads it back through `ReplayFaceObservationSource`), task-04-face-tracker (reads), task-05-visual-speech-activity (reads), `captions-anchoring` `task-02-face-to-world-anchoring` and `task-04-association-v1` (read)
**Reviewed by**: —

---

## Overview

Defines what one face observation is, for one source Eye frame, regardless of who produced it (the Android landmarker bridge live, or the Mac annotator offline for a recorded session), and the one interface consumers read it through, `IFaceResultSource`. The tracker, visual activity and anchoring code read only this shape through that interface, so device and replay paths are interchangeable.

---

## Type Definitions

Canonical shape (TypeScript notation per the harness template; the C# types live in `SCS.Core`, engine-free, `System.Numerics` where vectors are needed). JSON follows the ROADMAP cross-plan conventions (section 3, item 4): `snake_case` keys, all `*_ns` values are JSON integers (int64 values below 2^53), and the C# types use PascalCase names for the same fields. **Deliberate exception:** keys inside `blendshapes` keep MediaPipe's own camelCase names (`jawOpen`, `mouthClose`, …) unchanged (Behavioral Requirement 6), because they are model vocabulary, not SCS field names; renaming them would break the mapping to the model's documentation.

```typescript
/**
 * All face observations from one processed source frame.
 * Producer: Android landmarker bridge (task-02) or Mac annotator (task-03).
 * Consumer: face tracker, visual activity, anchoring.
 */
interface FaceFrameResult {
  frame_capture_ns: number;     // capture time of the SOURCE Eye frame on the SCS MonotonicClock (CLOCK_BOOTTIME ns), mapped per timebase-replay
  frame_index: number;          // source frame sequence number from the frame source (gaps allowed)
  result_ns: number;            // time the result became available on the same clock (device only; Mac annotator writes -1)
  image_width: number;          // width of the ORIGINAL Eye frame in pixels; 0 = unknown (synthetic sessions without a real frame size)
  image_height: number;         // height of the ORIGINAL Eye frame in pixels; 0 = unknown
  model_input_width: number;    // width of the downscaled image fed to the model
  model_input_height: number;
  producer: "android-mediapipe" | "mac-mediapipe" | "synthetic";
  model_id: string;             // model file name + SHA-256 prefix, e.g. "face_landmarker.task@ab12cd34"
  faces: FaceObservation[];     // empty array = no face found (still emitted, so "no face" is distinguishable from "not processed")
}

interface FaceObservation {
  index: number;                // order within this frame result (NOT a track id; tracks come from task-04)
  bbox: NormRect;               // tight box around all landmarks, normalised to the ORIGINAL frame
  presence: number;             // 0..1 face presence/confidence as reported by the model (or derived; document which)
  landmarks: NamedPoint[];      // subset only (see Behavioral Requirements 4)
  blendshapes: { [name: string]: number }; // subset incl. "jawOpen", "mouthClose", "mouthFunnel", "mouthPucker" when enabled; empty if disabled
  head_yaw_deg?: number;        // optional, from the model's facial transformation matrix when enabled; null otherwise
}

interface NormRect { x: number; y: number; w: number; h: number; } // top-left origin, x right, y down, 0..1 of original frame

interface NamedPoint {
  name: string;                 // stable SCS name, e.g. "lip_upper_inner", "lip_lower_inner", "mouth_left", "mouth_right", "eye_left_outer", "eye_right_outer", "nose_tip"
  mp_index: number;             // MediaPipe face mesh landmark index it came from (documented mapping table in the KB doc)
  x: number; y: number;         // normalised to the ORIGINAL frame, top-left origin
  z: number;                    // model's relative depth value, unitless; not metric
}
```

### Consumer interface

```typescript
/**
 * The only way consumers receive face results. Same drain/release semantics as
 * ISampleSource<T> in timebase-replay's sensor-samples contract.
 * Implemented by: FaceDetectionDriver (task-02, live device), ReplayFaceObservationSource (task-03, replay).
 * Defined in SCS.Core (Vision/IFaceResultSource.cs), created by task-02.
 */
interface IFaceResultSource extends ISampleSource<FaceFrameResult> {}
```

Consumers (tracker, visual activity, `captions-anchoring` wiring) depend only on `IFaceResultSource`; the composition root in `SCS.Runtime` chooses the live or replay implementation.

On disk (Mac annotator, and optionally the device recorder later): one `FaceFrameResult` per line in `faces.jsonl` inside the session directory, sorted by `frame_capture_ns`.

### Session track registration

The faces file is an added session track under the `timebase-replay` `session-format` contract's track-extension rule (readers skip tracks they do not know; a known track with a bad format fails):

| Field | Value |
|---|---|
| Track `name` | `faces` |
| Track `format` | `faces-jsonl-v1` (bump the suffix on any non-additive change to this contract) |
| File | `faces.jsonl` in the session directory |
| Written by | `tools/vision/annotate_session.py` (task-03). It registers one `TrackInfo` entry for `faces` in the session's `manifest.json` through `scs_eval.sessions.tracks` (the logic behind `tools/sessions/session_tracks.py`, from `timebase-replay` `phase-3/task-04-session-format`; never by hand-editing the manifest), replacing an existing `faces` entry and never touching other tracks, rewriting the manifest atomically (write a temp file, then rename). The entry records `model_id` and the annotator version. |
| Read by | `SCS.Replay` `ReplayFaceObservationSource` (task-03), on the replay clock |

Field names inside `TrackInfo` follow the session-format contract as frozen by `timebase-replay` `phase-3/task-04-session-format`; this table only fixes the values.

---

## Behavioral Requirements

1. `frame_capture_ns` is the source frame's capture time, never the time the result arrived. Consumers match observations to audio and pose by this field only.
2. A processed frame with no faces produces a `FaceFrameResult` with `faces: []`. A frame that was dropped (worker busy) produces nothing; consumers infer gaps from `frame_index`/time.
3. Coordinates are normalised to the original Eye frame (not the downscaled model input), top-left origin, so anchoring can apply camera intrinsics measured for the original resolution. Producers undo any letterboxing/cropping.
4. The landmark subset is fixed by name; the mapping from MediaPipe mesh indices to SCS names is defined once (KB doc table) and shared by Java and Python producers. Adding a point is an additive change (Change Log).
5. Mirroring: no horizontal flip anywhere. If a producer's image source is mirrored, it un-mirrors before emitting.
6. Blendshape names use MediaPipe's names unchanged (camelCase, the stated exception to the snake_case JSON rule); values are 0..1 as reported.
7. Producers never include face crops, embeddings or any identity information.
8. Device producer: results are delivered to C# through a polled queue drained on the main thread; no per-result JNI callback into managed code.
9. `model_id` changes whenever the model file changes; replay tests record it.
10. Unknown original resolution is written as `image_width` = `image_height` = 0 (synthetic sessions only; device and recorded sessions always carry the real size). Normalised coordinates stay valid; a consumer that needs pixel geometry (anchoring with intrinsics) treats 0 as "cannot project" and abstains.
11. Live and replay producers implement `IFaceResultSource`; `droppedCount` counts frames the live runner skipped because the model was busy (replay reports 0).

---

## Examples

### Happy Path

```json
{"frame_capture_ns": 81234567890123, "frame_index": 1520, "result_ns": 81234612000000, "image_width": 0, "image_height": 0,
 "model_input_width": 0, "model_input_height": 0, "producer": "android-mediapipe", "model_id": "face_landmarker.task@ab12cd34",
 "faces": [{"index": 0, "bbox": {"x": 0.41, "y": 0.22, "w": 0.18, "h": 0.27}, "presence": 0.97,
   "landmarks": [{"name": "lip_upper_inner", "mp_index": 13, "x": 0.50, "y": 0.40, "z": -0.01}],
   "blendshapes": {"jawOpen": 0.12}, "head_yaw_deg": -8.0}]}
```

(Width/height 0 here means "unknown" (Behavioral Requirement 10); real sessions carry the size measured by `timebase-replay` `phase-2/task-03-clock-domain-probe`. The landmark index shown is illustrative; the authoritative mapping is fixed in task-02.)

### Edge Case: no face in a processed frame

```json
{"frame_capture_ns": 81234601223456, "frame_index": 1521, "result_ns": -1, "image_width": 0, "image_height": 0,
 "model_input_width": 0, "model_input_height": 0, "producer": "mac-mediapipe", "model_id": "face_landmarker.task@ab12cd34", "faces": []}
```

---

## Producer and Consumers

| Task or component | Role | Key Files |
|------|------|-----------|
| task-02-face-landmarker-bridge | Producer (device); defines `IFaceResultSource` and implements it live | `SCS-Unity-Project/Assets/Plugins/Android/ScsVision.androidlib/`, `SCS-Unity-Project/Assets/SCS/Android/Vision/`, `SCS-Unity-Project/Assets/SCS/Core/Vision/IFaceResultSource.cs`, `SCS-Unity-Project/Assets/SCS/Runtime/Vision/FaceDetectionDriver.cs` |
| task-03-session-face-annotation | Producer (Mac, `faces.jsonl` + manifest entry) and replay implementation of `IFaceResultSource` | `tools/vision/annotate_session.py`, `SCS-Unity-Project/Assets/SCS/Sensors/Replay/ReplayFaceObservationSource.cs` |
| task-04-face-tracker | Consumer | `SCS-Unity-Project/Assets/SCS/Core/Vision/` |
| task-05-visual-speech-activity | Consumer | `SCS-Unity-Project/Assets/SCS/Core/Vision/` |
| `captions-anchoring` `task-02-face-to-world-anchoring`, `task-04-association-v1` | Consumer | `SCS-Unity-Project/Assets/SCS/Core/Association/`, anchoring code |

---

## Verification Approach

- EditMode test parses the example JSON lines into the C# types and round-trips them
- task-03 validation script checks every line of a `faces.jsonl` against this contract (field presence, ranges, sorted timestamps, integer `*_ns` values) and that the manifest's `faces` entry has format `faces-jsonl-v1`
- task-03 parity script compares device-logged and Mac-produced observations for the same recorded frames
- Review checklist: coordinates normalised to the original frame, capture time used, no identity data, consumers depend only on `IFaceResultSource`

---

## Change Log

| Date | Change | Reason | Affected Consumers | Approved By |
|------|--------|--------|--------------------|-------------|
| 2026-12-24 | Initial draft | -- | -- | -- |
| 2026-12-24 | Planning review: JSON conventions stated (snake_case, integer ns); `faces` session track registration (`faces-jsonl-v1`, manifest entry written by the annotator, reader named); exact consumer task paths | Review round 1 | task-03, `captions-anchoring` | lead (planning) |
| 2026-12-24 | `IFaceResultSource` named as the one consumer interface (live and replay); unknown-resolution sentinel settled (0 = unknown, former open question 4); camelCase blendshape keys stated as a deliberate exception to the JSON rule | Review round 2 | task-02, task-03, task-04, task-05, `captions-anchoring` | lead (planning) |

---

## Open Questions

1. Exact landmark subset and MediaPipe index mapping — resolve in task-02 step 1 from the current Face Landmarker docs/model.
2. Whether `presence` comes from the model directly or is derived (Face Landmarker exposes face presence via confidence thresholds) — resolve in task-02.
3. Whether `head_yaw_deg` (from the facial transformation matrix output) is cheap enough to enable — resolve in task-02 by measurement; keep optional.
