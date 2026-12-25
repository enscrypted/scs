# Session Format Contract

**Status**: draft
**Created**: 2026-12-24
**Frozen**: N/A
**Last Updated**: 2026-12-24
**Source of Truth**: this file until `timebase-replay` merges; then `SCS-Unity-Project/Assets/SCS/Core/Sessions/` and `docs/ai-knowledge/architecture/session-format.md`
**Plan**: Timebase and sensor interfaces with record and replay (timebase-replay)
**Consumed By**: phase-3/task-04-session-format (defines; writer, reader, `SessionContext`, label format), phase-4/task-06-replay-sources (reads), phase-4/task-07-session-recorder (writes tracks), phase-4/task-08-pipeline-event-log (writes `events/`); later plans: `audio-capture` `task-05-audio-recording-and-av-sync` (writes the audio track), `vision-face-tracking` `task-03-session-face-annotation` (reads frames, adds the `faces` track), `asr-integration` `phase-2/task-05-editor-asr-backend` (adds the optional `asr_events` track), `asr-benchmark` `phase-1/task-01-corpus-and-metrics` and `m1-evaluation` `task-01-metrics-scripts` (read `labels.csv` and `events/`), `captions-anchoring` `task-04-association-v1` (reads `labels.csv` in replay tests), `vision-face-tracking` `task-05-visual-speech-activity` (reads `labels.csv`, calls the mapping), `captions-anchoring` `task-05-m1-pipeline-wiring` (replay runner writes `events/replay-NNN/`), `tools/sessions/*` (Mac)
**Reviewed by**: —

---

## Overview

Defines the on-disk layout of a session: one directory per session with a manifest, one file (or file group) per track, the pipeline event log, and optional owner-made labels. It is the boundary between the device (recorder, event log), the Editor replay sources, and the Mac-side tools. Sessions are never committed (AGENTS.md constraints 3 and 11).

**One session directory (ROADMAP convention 2).** `SessionContext` (in `SCS.Core`, created by task-04) gives every app run a `session_id` and a directory `Application.persistentDataPath/scs/{session_id}/`. In development builds the pipeline event log writes into its `events/` subdirectory (release builds compile the event log out: `pipeline-events` requirement 10, roadmap D18). Starting a recording begins a **new** session (new id, new directory), so one session directory holds at most one recording plus the events written while it ran; the event log follows the switch. A recorded session therefore already contains its events. In M1 the app runs in record mode *or* pipeline mode, never both (ROADMAP convention 13; `sensor-samples` requirement 8; enforced by `SourceModeGate`, `phase-4/task-07-session-recorder`), so a recorded session's `events/` holds the `app`, `log` and `perf` events written while recording; pipeline-stage events for a recording are produced later by replaying it.

**Replay runs write into the recorded session.** A replay of a recorded session (Editor replay runner from `captions-anchoring` `task-05-m1-pipeline-wiring`, or replay tests) calls `SessionContext.BeginReplay(sessionDirectory, manifest)` (`phase-4/task-06-replay-sources`), passing the recorded session's directory explicitly because pulled sessions live at arbitrary paths outside `persistentDataPath` and the manifest carries no path. It does not create a new session directory: it copies `consent` (including `eval_session`) from the replayed manifest and directs the event log to a new subdirectory `events/replay-NNN/` inside the recorded session (NNN = next free index, starting at `000`), so labels, faces, ASR events and replay events share one directory. The replay events' header carries `session_kind: "replay"` and `replay_of: <session_id>` (`pipeline-events` contract). The recording-time files `events/events-NNN.jsonl` are never overwritten.

**Where sessions live.** On the phone: the app-specific directory above. On Android, Unity's `persistentDataPath` is expected to be external app-specific storage (`/storage/emulated/0/Android/data/<package>/files`), not internal private storage: the app needs no storage permission, the files are removed on uninstall, and they can be read with `adb pull` (and by other privileged tools on the phone). The real path is recorded by `timebase-replay` `phase-2/task-03-clock-domain-probe`; docs describe it as "app-specific" (external) storage, never as private storage. On the Mac, the canonical location is the dev drive's `recordings/` folder outside the repository (DEV_SETUP section 3). The repo-root `/recordings/` is gitignored only as a safety net, not a target; `tools/sessions/pull-session.sh` refuses destinations inside the repository.

**JSON conventions (ROADMAP convention 4).** `snake_case` keys; nanosecond times are JSON integers (values stay below 2^53).

---

## Type Definitions

```typescript
/** scs/{session_id}/manifest.json (UTF-8 JSON, written at start, rewritten on close) */
interface SessionManifest {
  schema_version: number;          // starts at 1; bump on any incompatible change to the manifest structure (Change Log)
  session_id: string;              // directory name, e.g. "s-20270110-143002-7f3a" (device wall clock + random suffix; informational, unique per device)
  created_utc: string;             // ISO 8601, from the device wall clock (informational only, never used for ordering)
  closed_cleanly: boolean;         // false if the app died before close
  kind: "device" | "synthetic";
  recording: boolean;              // true when the recorder wrote sensor tracks in this session
  consent: {
    confirmed: boolean;            // recorder UI consent step completed (device recordings)
    participant_count: number;     // people in view who agreed; never names
    notes: string;                 // free text without personal data
    eval_session: boolean;         // owner marked this a consenting evaluation session (recorder consent step); together with
                                   // `confirmed` and a dev build it allows transcript text in events (pipeline-events text gate);
                                   // copied into replay runs by SessionContext.BeginReplay(sessionDirectory, manifest)
  };
  versions: {
    device_model: string;          // ro.product.model
    build_fingerprint: string;     // ro.build.fingerprint
    android_release: string;
    glasses_firmware: string;      // "unknown" unless readable or entered by the owner
    xreal_sdk: string;             // e.g. "3.1.9"
    control_glasses: string;       // versionName from PackageManager, or "unknown"
    unity: string;                 // Application.unityVersion
    app_version: string;           // Application.version + git short hash if embedded
  };
  conditions: string;              // room, lighting, distance, noise; free text
  clock: {
    timebase: "CLOCK_BOOTTIME";
    start_ns: number;              // first sample or event time in the session
    end_ns: number;
    frame_clock_mapping?: { offset_ns: number; drift_ppm: number; residual_p50_ns: number; residual_p95_ns: number; offset_uncertainty_ns: number }; // ClockMapper (task-03); the absolute offset is a bound, see offset_uncertainty_ns
  };
  camera?: {
    width: number; height: number;
    focal_length_px: [number, number]; principal_point_px: [number, number]; // GetCameraIntrinsic
    camera_from_head?: number[];   // 4x4 column-major (GetDevicePoseFromHead or GetExtrinsicImuTCameraMain; task-03 decides which)
  };
  tracks: TrackInfo[];
}

interface TrackInfo {
  name: string;                    // core: "pose" | "frames" | "audio" | "events"; optional: "labels" | "faces" | "asr_events"; others may be added
  path: string;                    // relative to the session directory (file or directory)
  format: string;                  // versioned format id, e.g. "pose-csv-v1"
  sample_count: number;            // rows/samples/events written (0 for owner-made tracks if not counted)
  dropped_count: number;           // samples the writer could not write
  producer: string;                // "recorder", "event-log", "tools/sessions/session_tracks.py", ...
}
```

### Core tracks

```text
pose.csv                         format "pose-csv-v1"   (recorder; task-07)
  time_ns,time_quality,px,py,pz,qx,qy,qz,qw,tracking

frames/index.csv + frames/NNNNNNNN.{y8|i420|jpg}   format "frames-{encoding}-v1"   (recorder; encoding decided under D5 in task-04)
  sequence,capture_time_ns,source_timestamp,time_quality,format,width,height,file

audio/pcm.f32 + audio/index.csv  format "audio-pcm-f32le-v1"   (recorder adapter from audio-capture task-05-audio-recording-and-av-sync; writer API in phase-3/task-04-session-format)
  pcm.f32: interleaved little-endian float32, exactly as delivered (48 kHz stereo on the glasses)
  index.csv: sequence,first_sample_time_ns,time_quality,sample_rate_hz,channels,frame_count,byte_offset,discontinuity

events/events-NNN.jsonl          format "pipeline-events-jsonl-v1"   (event log; task-08)
  rotated JSON Lines files; schema in contracts/pipeline-events.md
events/replay-NNN/events-NNN.jsonl   same format; one subdirectory per replay run (SessionContext.BeginReplay, task-06)
```

`discontinuity` is `0` or `1` and mirrors `AudioChunk.discontinuity` (`sensor-samples` contract), so replay reproduces it.

### Optional tracks (added after recording, usually on the Mac)

| Track `name` | Path | Format id | Schema owner | Produced by |
|---|---|---|---|---|
| `labels` | `labels.csv` | `labels-csv-v1` | this contract (below) | the owner, by hand (scripted sessions and short clips) |
| `faces` | `faces.jsonl` | `faces-jsonl-v1` | `vision-face-tracking` `contracts/face-observations.md` | `vision-face-tracking` `task-03-session-face-annotation` |
| `asr_events` | `asr_events.jsonl` | `asr-events-jsonl-v1` | `asr-integration` `contracts/recognizer-events.md` | `asr-integration` `phase-2/task-05-editor-asr-backend` (fallback path) |

Tools that add a track register it in `manifest.json` with `tools/sessions/session_tracks.py add <session-dir> <name> <path> <format>` (CLI) or, from Python tools, `scs_eval.sessions.tracks` (the same logic) (created by task-04), never by hand-editing the manifest.

### Canonical label format (`labels.csv`, ROADMAP convention 3)

Ground truth for every M1 metric derives from one speaking-interval schema. The first line declares the version and time base; the second is the CSV header; then one row per speaking interval.

```text
#labels-v1 time_base=capture
speaker,start_ns,end_ns,script_ref,text,speaker_static,notes
```

| Column | Required | Meaning |
|---|---|---|
| `speaker` | yes | `p1`, `p2`, … for visible people (labels local to the session, never identities); `wearer` for the person wearing the glasses; `offscreen` for a speaker outside the camera view |
| `start_ns`, `end_ns` | yes | integer nanoseconds, `end_ns > start_ns`. `time_base=capture`: the session's capture timebase (`CLOCK_BOOTTIME`, same as every track). `time_base=file_start`: nanoseconds from the start of an audio file (benchmark corpus files outside sessions) |
| `script_ref` | no | pointer into a script, e.g. `script-03:7` |
| `text` | no | what was said in the interval (scripted sessions with consenting speakers only; never committed) |
| `speaker_static` | no | `1` if the speaker stayed still during the interval, `0` if not, empty if unknown (used for caption-jitter analysis) |
| `notes` | no | free text, no personal data |

Rules: intervals of different speakers may overlap (overlapping speech is real); intervals of one speaker do not overlap. Derived views, computed by consumers rather than stored separately: utterance onsets for ASR latency (`start_ns` of each interval), the VAD reference (union of all intervals, optionally excluding `wearer`), per-person speaking/silent windows for visual activity (`pN` rows), and placement scoring (which `pN`, `wearer` or `offscreen` was speaking during a caption segment). **Mapping `pN` to face tracks (M1 rule).** Labels name people (`p1`), the pipeline names face tracks (`track_id`); the rule that joins them is defined here and **implemented once** in `phase-3/task-04-session-format`, so every consumer calls the same code: `scs_eval.sessions.labels.map_speakers_to_tracks(...)` (Python) and `LabelsFile.MapSpeakersToTracks(...)` (C#, `SCS.Core`). For each labelled interval of `pN`, the matching track is the face track that was in the `confirmed` state for the greatest share of that interval (from the session's `faces` track replayed through the tracker, or from `vision/track` events). If no track was confirmed during the interval, or the two best tracks are within the overlap margin of each other, the interval is **`unmapped`**: it is excluded from placement scoring and counted separately as `unmapped`, never guessed. The margin is a named constant (`SPEAKER_TRACK_OVERLAP_MARGIN` in Python, `LabelsFile.SpeakerTrackOverlapMargin` in C#, both the same value); the owner sets its default in task-04 before first use and it is recorded in `docs/ai-knowledge/architecture/session-format.md`. M1 sessions have one visible speaker, so `p1` normally maps to the single confirmed track; M2 revisits the rule for several people. Consumers (call the shared function, never reimplement it): `vision-face-tracking` `task-05-visual-speech-activity`, `captions-anchoring` `task-04-association-v1`, `m1-evaluation` `task-01-metrics-scripts`. task-04 tests both implementations on the same synthetic cases (one track; no track; two equally overlapping tracks).

---

## Behavioral Requirements

1. **Append-only tracks.** Track files are written sequentially by a background writer thread; the main thread only enqueues. A crash leaves readable prefixes; the reader tolerates a truncated last row and reports `closed_cleanly: false`.
2. **Timestamps are canonical.** Every time column is `CLOCK_BOOTTIME` nanoseconds as produced by the sources (`sensor-samples` contract), written as integers; the writer never re-stamps.
3. **Payload fidelity.** PCM is stored exactly as delivered (no resampling, no gain). Frames are stored in the encoding recorded in the track's `format`; lossy encodings are allowed only if D5 chooses them, and the format id says so.
4. **No personal data in metadata.** Manifest fields hold no names, emails or identifiers of participants; label `speaker` values are local labels.
5. **Versioned and extensible.** Readers check `schema_version`. A reader **skips** tracks whose `name` it does not know (logging the skip), so plans can add tracks without breaking older readers. A reader that knows a track's `name` but not its `format` id, or finds a known format malformed, **fails loudly**. Adding a track is additive; changing a core track's format means a new format id.
6. **Size caps.** The recorder enforces a configurable maximum duration and size and stops cleanly when reached or when free storage drops below a threshold (task-07). The event log enforces its own per-session budget (task-08).
7. **Synthetic sessions** use `kind: "synthetic"`, include `ground_truth.json` describing what was generated (onsets, trajectories, frame content) and a matching `labels.csv`, so tests can assert against both.

---

## Examples

### Happy Path (manifest excerpt)

```json
{
  "schema_version": 1,
  "session_id": "s-20270110-143002-7f3a",
  "closed_cleanly": true,
  "kind": "device",
  "recording": true,
  "consent": { "confirmed": true, "participant_count": 1, "notes": "scripted reading, quiet room", "eval_session": true },
  "clock": { "timebase": "CLOCK_BOOTTIME", "start_ns": 0, "end_ns": 0 },
  "tracks": [
    { "name": "pose", "path": "pose.csv", "format": "pose-csv-v1", "sample_count": 0, "dropped_count": 0, "producer": "recorder" },
    { "name": "frames", "path": "frames/index.csv", "format": "frames-y8-raw-v1", "sample_count": 0, "dropped_count": 0, "producer": "recorder" },
    { "name": "events", "path": "events/", "format": "pipeline-events-jsonl-v1", "sample_count": 0, "dropped_count": 0, "producer": "event-log" },
    { "name": "labels", "path": "labels.csv", "format": "labels-csv-v1", "sample_count": 0, "dropped_count": 0, "producer": "tools/sessions/session_tracks.py" }
  ]
}
```

Counts and times are zero placeholders: no session has been recorded yet.

### Example `labels.csv` (format only, invented content)

```text
#labels-v1 time_base=capture
speaker,start_ns,end_ns,script_ref,text,speaker_static,notes
p1,0,0,script-01:1,,1,
wearer,0,0,,,,wearer asks a question
```

Times are zero placeholders.

### Edge Case: app killed mid-recording

```json
{ "schema_version": 1, "session_id": "s-20270110-150511-02bc", "closed_cleanly": false, "tracks": [] }
```

The manifest's final rewrite never happened; the reader rebuilds `tracks` from the files present, uses complete rows only, and flags the session.

---

## Producer and Consumers

| Task or component | Role | Key Files |
|------|------|-----------|
| timebase-replay phase-3/task-04-session-format | Defines; writer, reader, `SessionContext`, track helper, label reader | `Assets/SCS/Core/Sessions/*.cs` (incl. `LabelsFile`), `tools/eval/scs_eval/sessions/*.py` (labels, tracks, reader, synthetic), thin wrappers `tools/sessions/{make_synthetic_session,inspect_session,session_tracks}.py` |
| timebase-replay phase-4/task-07-session-recorder | Producer (sensor tracks) | `Assets/SCS/Runtime/Recording/*.cs`, `Assets/SCS/Core/Recording/*.cs` |
| timebase-replay phase-4/task-08-pipeline-event-log | Producer (`events/`) | `Assets/SCS/Core/Telemetry/*.cs`, `Assets/SCS/Runtime/Telemetry/EventLogHost.cs` |
| timebase-replay phase-4/task-06-replay-sources | Consumer (Editor replay); `SessionContext.BeginReplay` (replay events into `events/replay-NNN/`) | `Assets/SCS/Sensors/Replay/*.cs`, `Assets/SCS/Core/Sessions/SessionContext.cs` (modify: `BeginReplay`) |
| audio-capture task-05-audio-recording-and-av-sync | Producer (audio track, via the task-04 writer) | per that plan |
| vision-face-tracking task-03-session-face-annotation | Consumer (frames) and producer (`faces`) | per that plan |
| asr-integration phase-2/task-05-editor-asr-backend | Producer (`asr_events`, fallback) | per that plan |
| The owner | Producer (`labels`) | `labels.csv` per session |
| asr-benchmark phase-1/task-01-corpus-and-metrics, m1-evaluation task-01-metrics-scripts, captions-anchoring task-04-association-v1, vision-face-tracking task-05-visual-speech-activity | Consumers (`labels`, `events/`, the shared `pN` mapping) | per those plans |
| captions-anchoring task-05-m1-pipeline-wiring | Producer (`events/replay-NNN/` via the Editor replay runner) | per that plan |

All `Assets/` paths are relative to `SCS-Unity-Project/`.

---

## Verification Approach

- task-04 EditMode round-trip tests (write → read, identical timestamps, payload bytes and discontinuity flags; truncated-file recovery; unknown-track skip; known-track bad-format failure; `labels.csv` parse with both time bases)
- `tools/sessions/inspect_session.py` validates a session against this contract (schema version, monotonic times, counts, label rules)
- task-06 PlayMode test replays a synthetic session and checks against `ground_truth.json`

---

## Change Log

| Date | Change | Reason | Affected Consumers | Approved By |
|------|--------|--------|--------------------|-------------|
| 2026-12-24 | Initial draft | -- | -- | -- |
| 2026-12-24 | Planning review: `snake_case` keys; session directory `scs/{session_id}/` with `events/` (replacing the `events.jsonl` slot); recording begins a new session; audio index `discontinuity` column; track-extension rule; optional tracks `labels`, `faces`, `asr_events` and the `session_tracks.py` helper; canonical `labels.csv` schema; canonical Mac location | ROADMAP section 3 conventions 2–4; review round 1 findings | all consumers | planning review |
| 2026-12-24 | Final planning pass: `consent.eval_session`; replay runs write `events/replay-NNN/` inside the recorded session via `SessionContext.BeginReplay`; `pN` mapping implemented once (Python + C#) with a named margin constant; outcome name `unmapped`; `SourceModeGate` reference | Review round 3 findings | m1-evaluation task-01-metrics-scripts, captions-anchoring task-04/05, vision-face-tracking task-05 | planning review |
| 2026-12-24 | Planning review round 2: storage described as app-specific (external) storage; M1 `pN`→track mapping rule; record-or-pipeline mode note; `offset_uncertainty_ns` in the clock mapping | Review round 2 findings; ROADMAP convention 13 | m1-evaluation task-01-metrics-scripts, captions-anchoring task-04-association-v1, replay | planning review |
| 2026-12-24 | Round-4 review: `BeginReplay` takes the session directory explicitly (pulled sessions at arbitrary paths); `events/` exists only in development builds (D18) | Codex and Claude round-4 findings | replay runner, m1-evaluation | owner (planning) |

---

## Open Questions

1. Frame encoding and rate (D5): raw I420, Y8 only, or JPEG; full or reduced resolution/rate? Decide in task-04 from task-03's resolution and a measured write cost.
2. CSV for high-rate tracks or a packed binary format? Provisional: CSV for pose and indexes (readable, Python-friendly); binary only for payloads.
3. Which camera-from-head transform goes in the manifest (`GetDevicePoseFromHead` vs `GetExtrinsicImuTCameraMain`)? Decide after task-03.
4. Store the full ClockMapper fit or only summary statistics? Provisional: the fit parameters plus residual percentiles.
