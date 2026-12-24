# Pipeline Events Contract

**Status**: draft
**Created**: 2026-12-24
**Frozen**: N/A
**Last Updated**: 2026-12-24
**Source of Truth**: this file until `m1-evaluation` task-01 merges; then `Assets/SCS/Core/Telemetry/` plus its KB doc
**Plan**: M1 evaluation (m1-evaluation)
**Consumed By**: task-01-pipeline-event-log (produces writer and types), task-03-perf-thermal-capture (produces perf events), task-02-metrics-scripts (reads), stage emitters in `audio-capture`, `asr-integration`, `vision-face-tracking`, `captions-anchoring` (produce)
**Reviewed by**: —

---

## Overview

Defines the JSON Lines records that every SCS pipeline stage emits while running, and that the Mac-side metrics scripts read. One record is one event at one stage, stamped on the capture timebase (`CLOCK_BOOTTIME` nanoseconds, ROADMAP section 2 rule 1). The contract describes the wire format only, not how stages compute their values.

---

## Type Definitions

TypeScript is the canonical notation (harness convention); the producer is C# in `SCS.Core`, the consumer Python.

```typescript
/** First line of every event file. */
interface EventFileHeader {
  kind: "header";
  schema_version: number;      // starts at 1; bump on any breaking change (Change Log)
  session_id: string;          // same id as the recorded session manifest when a recording runs, else a fresh UUID
  build_type: "dev" | "release";
  eval_session: boolean;       // true only when the owner started an eval session with consenting speakers
  text_allowed: boolean;       // derived: build_type == "dev" && eval_session && consent_recorded
  clock: "CLOCK_BOOTTIME";     // timebase of every *_ns field
  file_index: number;          // rotation index, 0-based
  started_ns: number;          // clock value when the file was opened
}

/** Every other line. */
interface PipelineEvent {
  kind: "event";
  seq: number;                 // per-session monotonic sequence number, no gaps unless dropped (see "drop")
  stage: Stage;
  type: string;                // stage-specific event name, see table below
  capture_ns: number;          // capture time of the data the event is about (e.g. first audio sample of a segment, frame timestamp)
  emit_ns: number;             // clock value when the event was emitted (emit_ns - capture_ns = stage latency)
  segment_id?: number;         // ASR segment the event concerns
  track_id?: number;           // face track the event concerns
  data?: Record<string, number | string | boolean | null>;  // flat payload, keys per type; no nested objects
}

type Stage =
  | "audio"        // capture, resampler, VAD
  | "asr"          // recognizer partial/final
  | "vision"       // frames, faces, tracks, visual activity
  | "association"  // placement decisions
  | "caption"      // render/anchor updates
  | "perf"         // thermal, battery, frame timing (task-03)
  | "app"          // lifecycle, session markers
  | "log";         // writer self-reports (drops, rotation)
```

### Event types (initial set; stage plans may add types, never rename)

| stage | type | capture_ns refers to | data keys |
|---|---|---|---|
| app | `session_start` / `session_end` | clock at the event | `reason` |
| app | `marker` | clock at the event | `label` (owner-entered protocol marker, e.g. "turn 3") |
| audio | `vad_start` / `vad_end` | first/last sample of the speech region | `level_dbfs` |
| audio | `chunk_gap` | expected time of the missing samples | `missing_samples` |
| asr | `partial` | first audio sample of the segment | `words` (count), `text_len`, `text` (only if `text_allowed`), `stable_prefix_words` |
| asr | `final` | first audio sample of the segment | `words`, `text_len`, `text` (only if `text_allowed`), `end_ns` (last sample) |
| vision | `frame` | frame timestamp mapped to the capture clock | `faces` (count), `processing_ns` |
| vision | `track` | frame timestamp | `state` (tentative/confirmed/lost), `cx`, `cy`, `size` (normalized image units) |
| vision | `activity` | frame timestamp | `score`, `confidence` |
| association | `decision` | first audio sample of the segment | `placement` (`anchored` / `panel` / `none`), `confidence`, `reason` (`no_face`, `face_inactive`, `own_voice_suspected`, `low_confidence`, `ok`) |
| caption | `anchor` | frame timestamp used for the anchor | `x`, `y`, `z` (world metres), `visible` |
| caption | `shown` | first audio sample of the segment | `placement`, `words` |
| perf | `thermal` | clock at sampling | `status` (0–6 per `PowerManager.THERMAL_STATUS_*`), `headroom` (float or null), `forecast_s` |
| perf | `battery` | clock at sampling | `level_pct`, `current_ua` (null if unavailable), `temp_dc`, `plugged` |
| perf | `frames` | clock at window end | `n`, `cpu_ms_median`, `gpu_ms_median`, `frame_ms_p95`, `window_s` |
| log | `drop` | clock at the drop | `dropped` (count since last report), `reason` (`queue_full`, `file_cap`) |
| log | `rotate` | clock at rotation | `file_index` |

---

## Behavioral Requirements

1. Every `*_ns` value comes from the SCS monotonic clock (`timebase-replay` task-01). Vendor timestamps are converted before emission; raw vendor values may appear only as extra `data` keys suffixed `_raw`.
2. `capture_ns` is the time of the underlying data, not the time of processing. A latency is always `emit_ns - capture_ns`, or the difference of two events' `emit_ns` values.
3. Text fields (`text`) are written only when the file header says `text_allowed: true`. Otherwise the key is absent (not empty), and `text_len` / `words` carry the size. The writer enforces this, not the emitters.
4. Emission never blocks the caller. The enqueue path on the main thread does not allocate. If the queue is full, the event is dropped and counted, and a `log/drop` event reports the count when space frees.
5. Files are UTF-8 JSON Lines, one object per line, `\n` terminated. The file is rotated at the owner-set size cap. The total per-session budget is bounded and the oldest file is deleted first, with a `log/rotate` event and a logcat warning.
6. `seq` increases by one per accepted event within a session across rotations, so drops show up as gaps plus `log/drop` records.
7. Unknown `type` values and unknown `data` keys must be ignored by consumers (forward compatibility). Removing or renaming a key is a breaking change and bumps `schema_version`.
8. Files live in app-specific storage (`Application.persistentDataPath/events/{session_id}/`) and are pulled by `tools/eval/pull-events.sh` into a gitignored directory. Event files are never committed.

---

## Examples

### Happy Path (dev eval session, text allowed)

```json
{"kind":"header","schema_version":1,"session_id":"7f1c2a8e-5d0b-4c39-9a52-1f0f3b9e2d11","build_type":"dev","eval_session":true,"text_allowed":true,"clock":"CLOCK_BOOTTIME","file_index":0,"started_ns":512000000000}
{"kind":"event","seq":41,"stage":"asr","type":"partial","capture_ns":512340000000,"emit_ns":512910000000,"segment_id":3,"data":{"words":2,"text_len":9,"text":"the quick","stable_prefix_words":0}}
{"kind":"event","seq":42,"stage":"association","type":"decision","capture_ns":512340000000,"emit_ns":512930000000,"segment_id":3,"track_id":1,"data":{"placement":"anchored","confidence":0.82,"reason":"ok"}}
```

(The numbers above are illustrative placeholders for format, not measurements.)

### Edge Case: release build, text withheld, drops reported

```json
{"kind":"header","schema_version":1,"session_id":"0b6f9d3c-2e7a-4f18-8c45-6a1d2e3f4b5c","build_type":"release","eval_session":false,"text_allowed":false,"clock":"CLOCK_BOOTTIME","file_index":2,"started_ns":900000000000}
{"kind":"event","seq":1203,"stage":"asr","type":"final","capture_ns":900100000000,"emit_ns":901400000000,"segment_id":88,"data":{"words":6,"text_len":31,"end_ns":901050000000}}
{"kind":"event","seq":1210,"stage":"log","type":"drop","capture_ns":901500000000,"emit_ns":901500000000,"data":{"dropped":6,"reason":"queue_full"}}
```

---

## Producer and Consumers

| Task or component | Role | Key Files |
|------|------|-----------|
| m1-evaluation task-01 | Producer (types, privacy gate, writer, app/log events) | `Assets/SCS/Core/Telemetry/*`, `Assets/SCS/Runtime/Telemetry/EventLogHost.cs` |
| m1-evaluation task-03 | Producer (perf events) | `Assets/SCS/Runtime/Telemetry/PerfSampler.cs`, `Assets/SCS/Android/Telemetry/*` |
| audio-capture, asr-integration, vision-face-tracking, captions-anchoring | Producers (stage events) | emitters at their stage boundaries |
| m1-evaluation task-02 | Consumer | `tools/eval/scs_eval/events.py`, `metrics_m1.py` |

---

## Verification Approach

- EditMode tests serialize every event type and parse it back with a strict reader (task-01).
- The privacy-gate tests confirm `text` is absent for each header combination except `text_allowed: true` (task-01).
- The pytest suite parses synthetic files containing unknown types and keys, rotation, and gaps (task-02).
- Review checklist: every new type added by a stage plan appears in the table above with its `capture_ns` meaning.

---

## Change Log

| Date | Change | Reason | Affected Consumers | Approved By |
|------|--------|--------|--------------------|-------------|
| 2026-12-24 | Initial draft | -- | -- | -- |

---

## Open Questions

1. Does `asr/partial` carry word-level timestamps (one `capture_ns` per word) or only segment start? Depends on the engine chosen in `asr-benchmark` task-06 and on `asr-integration` task-04's transcript model. Provisional: segment start only, with optional `first_word_ns` when the engine provides word times.
2. Should `vision/frame` be emitted for every frame or sampled? Volume depends on the frame rate actually processed (`vision-face-tracking` task-02). Provisional: every processed frame; the owner may decide to sample after the task-01 volume measurement.
3. Is `current_ua` from `BatteryManager.BATTERY_PROPERTY_CURRENT_NOW` meaningful on the S25? Unverified until task-03; null when unavailable.
4. Per-session size cap and rotation size: owner-set in task-01 after measuring events per second in a replay.
