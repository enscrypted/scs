# Session Format Contract

**Status**: draft
**Created**: 2026-12-24
**Frozen**: N/A
**Last Updated**: 2026-12-24
**Source of Truth**: this file until `timebase-replay` merges; then `SCS-Unity-Project/Assets/SCS/Core/Sessions/` and `docs/ai-knowledge/architecture/session-format.md`
**Plan**: Timebase and sensor interfaces with record and replay (timebase-replay)
**Consumed By**: phase-3/task-04-session-format (defines, writer/reader), phase-4/task-06-replay-sources (reads), phase-4/task-07-session-recorder (writes); later plans: `audio-capture` task-05 (adds the audio track), `vision-face-tracking` task-03 (reads frames, adds a face-observations track), `m1-evaluation` (reads, fills `events.jsonl`), `tools/sessions/*` (reads/writes on the Mac)
**Reviewed by**: —

---

## Overview

Defines the on-disk layout of a recorded or synthetic session: one directory with a manifest and one file (or file group) per track. It is the boundary between the device recorder, the Editor replay sources, and the Mac-side tools. Sessions are never committed (AGENTS.md constraints 3 and 11); they live in the app's private storage on the phone and in a gitignored `recordings/` folder on the dev drive.

---

## Type Definitions

```typescript
/** session-YYYYMMDD-HHMMSS/manifest.json (UTF-8 JSON, written last, rewritten on close) */
interface SessionManifest {
  schemaVersion: number;          // starts at 1; bump on any incompatible change (Change Log below)
  sessionId: string;              // directory name
  createdUtc: string;             // ISO 8601, from the device wall clock (informational only)
  closedCleanly: boolean;         // false if the app died mid-recording
  kind: "device" | "synthetic";
  consent: {
    confirmed: boolean;           // recorder UI consent step completed (device sessions)
    participantCount: number;     // people in view who agreed; never names
    notes: string;                // free text without personal data
  };
  versions: {
    deviceModel: string;          // ro.product.model
    buildFingerprint: string;     // ro.build.fingerprint
    androidRelease: string;
    glassesFirmware: string;      // "unknown" unless readable or entered by the owner
    xrealSdk: string;             // e.g. "3.1.9"
    controlGlasses: string;       // versionName from PackageManager, or "unknown"
    unity: string;                // Application.unityVersion
    appVersion: string;           // Application.version + git short hash if embedded
  };
  conditions: string;             // room, lighting, distance, noise; free text
  clock: {
    timebase: "CLOCK_BOOTTIME";
    startNs: number;              // first sample time in the session
    endNs: number;
    frameClockMapping?: { offsetNs: number; driftPpm: number; residualP50Ns: number; residualP95Ns: number }; // from ClockMapper (task-03)
  };
  camera?: {
    width: number; height: number;
    focalLengthPx: [number, number]; principalPointPx: [number, number]; // GetCameraIntrinsic
    cameraFromHead?: number[];    // 4x4 column-major, from GetDevicePoseFromHead / GetExtrinsicImuTCameraMain (task-03 decides which)
  };
  tracks: TrackInfo[];
}

interface TrackInfo {
  name: "pose" | "frames" | "audio" | "events" | string; // later plans add tracks (e.g. "faces")
  path: string;                   // relative to the session directory
  format: string;                 // e.g. "pose-csv-v1", "frames-y8-raw-v1", "audio-pcm-f32le-v1"
  sampleCount: number;
  droppedCount: number;           // samples the recorder could not write
}

/** pose.csv — header row then one row per PoseSample */
// time_ns,time_quality,px,py,pz,qx,qy,qz,qw,tracking

/** frames/index.csv + frames/NNNNNNNN.{y8|i420|jpg} (encoding decided under D5 in task-04) */
// sequence,capture_time_ns,source_timestamp,time_quality,format,width,height,file

/** audio/pcm.f32 (interleaved little-endian float32) + audio/index.csv; added by audio-capture task-05 */
// sequence,first_sample_time_ns,time_quality,sample_rate_hz,channels,frame_count,byte_offset

/** events.jsonl — reserved; schema owned by m1-evaluation task-01 (pipeline-events contract) */
```

---

## Behavioral Requirements

1. **Append-only tracks.** Track files are written sequentially by a background writer thread; the main thread only enqueues. A crash leaves readable prefixes; the reader tolerates a truncated last row and reports `closedCleanly: false`.
2. **Timestamps are canonical.** Every time column is `CLOCK_BOOTTIME` nanoseconds as produced by the sources (`sensor-samples` contract); the writer never re-stamps.
3. **Payload fidelity.** PCM is stored exactly as delivered (no resampling, no gain). Frames are stored in the encoding recorded in the track's `format`; lossy encodings are allowed only if D5 chooses them, and the format string says so.
4. **No personal data in metadata.** Manifest fields hold no names, emails or identifiers of participants.
5. **Versioned.** Readers check `schemaVersion` and each track `format`; unknown versions fail loudly.
6. **Size caps.** The recorder enforces a configurable maximum duration and size and stops cleanly when reached or when free storage drops below a threshold (task-07).
7. **Synthetic sessions** use `kind: "synthetic"` and include a `ground_truth.json` describing what was generated (onsets, trajectories, frame content), so tests can assert against it.

---

## Examples

### Happy Path (manifest excerpt)

```json
{
  "schemaVersion": 1,
  "sessionId": "session-20270110-143002",
  "closedCleanly": true,
  "kind": "device",
  "consent": { "confirmed": true, "participantCount": 1, "notes": "scripted reading, quiet room" },
  "clock": { "timebase": "CLOCK_BOOTTIME", "startNs": 0, "endNs": 0 },
  "tracks": [
    { "name": "pose", "path": "pose.csv", "format": "pose-csv-v1", "sampleCount": 0, "droppedCount": 0 },
    { "name": "frames", "path": "frames/index.csv", "format": "frames-y8-raw-v1", "sampleCount": 0, "droppedCount": 0 }
  ]
}
```

Counts and times are zero placeholders: no session has been recorded yet.

### Edge Case: app killed mid-recording

```json
{ "schemaVersion": 1, "sessionId": "session-20270110-150511", "closedCleanly": false, "tracks": [] }
```

The manifest's final rewrite never happened; the reader rebuilds `tracks` from the files present, uses complete rows only, and flags the session.

---

## Producer and Consumers

| Task or component | Role | Key Files |
|------|------|-----------|
| timebase-replay task-04 | Defines; writer and reader | `Assets/SCS/Core/Sessions/*.cs`, `tools/sessions/make_synthetic_session.py`, `tools/sessions/inspect_session.py` |
| timebase-replay task-07 | Producer (device) | `Assets/SCS/Runtime/Recording/*.cs` |
| timebase-replay task-06 | Consumer (Editor replay) | `Assets/SCS/Sensors/Replay/*.cs` |
| audio-capture task-05 | Producer (audio track) | per that plan |
| vision-face-tracking task-03 | Consumer and producer (faces track) | per that plan |
| m1-evaluation | Consumer; producer of `events.jsonl` | per that plan |

---

## Verification Approach

- task-04 EditMode round-trip tests (write → read, identical timestamps and payload bytes; truncated-file recovery)
- `tools/sessions/inspect_session.py` validates a session against this contract (schema version, monotonic times, counts)
- task-06 PlayMode test replays a synthetic session and checks against `ground_truth.json`

---

## Change Log

| Date | Change | Reason | Affected Consumers | Approved By |
|------|--------|--------|--------------------|-------------|
| 2026-12-24 | Initial draft | -- | -- | -- |

---

## Open Questions

1. Frame encoding and rate (D5): raw I420, Y8 only, or JPEG; full or reduced resolution/rate? Decide in task-04 from task-03's resolution and a measured write cost.
2. CSV for high-rate tracks or a packed binary format? Provisional: CSV for pose and indexes (readable, Python-friendly); binary only for payloads.
3. Which camera-from-head transform goes in the manifest (`GetDevicePoseFromHead` vs `GetExtrinsicImuTCameraMain`)? Decide after task-03.
4. Store the full ClockMapper fit or only summary statistics? Provisional: the fit parameters plus residual percentiles.
