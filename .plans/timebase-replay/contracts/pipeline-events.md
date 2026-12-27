# Pipeline Events Contract

**Status**: draft
**Created**: 2026-12-24
**Frozen**: N/A
**Last Updated**: 2026-12-24
**Source of Truth**: this file until `timebase-replay` merges; then `SCS-Unity-Project/Assets/SCS/Core/Telemetry/` plus `docs/ai-knowledge/architecture/pipeline-event-log.md`
**Plan**: Timebase and sensor interfaces with record and replay (timebase-replay) — moved here from `m1-evaluation` in the planning review (ROADMAP section 3, convention 1)
**Consumed By**: producers — `timebase-replay` `phase-4/task-08-pipeline-event-log` (types, writer, privacy gate, `app`/`log` events); `audio-capture` `task-02-audio-source-bridge` (`audio/chunk_gap`), `task-04-levels-and-vad` (`audio/vad_*`); `asr-integration` `phase-2/task-04-transcript-model` (`asr/partial`, `asr/final` via `TranscriptEventEmitter`), `phase-3/task-06-device-load-test` (`asr/queue`); `vision-face-tracking` `task-02-face-landmarker-bridge` (`vision/frame`), `task-04-face-tracker` (`vision/track`), `task-05-visual-speech-activity` (`vision/activity`); `captions-anchoring` `task-02-face-to-world-anchoring` (`caption/anchor`), `task-03-caption-and-panel-rendering` (`caption/shown`), `task-04-association-v1` (`association/decision`), `task-05-m1-pipeline-wiring` (wiring only, no new types); `m1-evaluation` `task-02-perf-thermal-capture` (`perf/*`, `PerfSampler`); `asr-integration` `phase-3/task-06-device-load-test` (`perf/thermal`, `perf/frames` from `AsrLoadSampler` during the load test). Consumer — `m1-evaluation` `task-01-metrics-scripts`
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
  session_id: string;          // SessionContext id of the session directory this file lives in (session-format contract)
  build_type: "dev" | "release";   // "dev" = development player build or the Unity Editor (Editor replay runs)
  eval_session: boolean;       // true only when the owner started an eval session with consenting speakers
  text_allowed: boolean;       // derived: build_type == "dev" && eval_session && consent confirmed (all from SessionContext)
  clock: "CLOCK_BOOTTIME";     // timebase of every *_ns field
  file_index: number;          // rotation index, 0-based
  started_ns: number;          // clock value when the file was opened
  session_kind: "live" | "replay" | "synthetic";  // SessionContext.SessionKind; "replay" set by SessionContext.BeginReplay
  replay_of?: string;          // replay only: session_id of the recorded session being replayed (the file lives in its events/replay-NNN/)
}
// Model metadata is NOT in the header: the header is written at session start, before models are provisioned.
// It arrives as an `app/models` event (table below) when SessionContext.SetModels is called.

/** Every other line. */
interface PipelineEvent {
  kind: "event";
  seq: number;                 // per-session sequence number assigned at the emit attempt (before enqueue), so a dropped event leaves a gap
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
  | "perf"         // thermal, battery, frame timing (m1-evaluation task-02-perf-thermal-capture)
  | "app"          // lifecycle, session markers
  | "log";         // writer self-reports (drops, rotation)
```

### Event types (initial set; stage plans may add types and enum values, never rename or remove)

| stage | type | capture_ns refers to | data keys |
|---|---|---|---|
| app | `session_start` / `session_end` | clock at the event | `reason` |
| app | `marker` | clock at the event | `label` (owner-entered protocol marker, e.g. "turn 3") |
| app | `models` | clock at the event | `models`: array of `{id, version, sha256}` (from `SessionContext.SetModels`, called by the composition root `captions-anchoring` `task-05-m1-pipeline-wiring` after `ModelProvisioner` finishes, or by `M1ReplayRunner`); re-emitted if the set changes. The source of the "model" metadata reports need (AGENTS.md constraint 2): a measurement session (live or replay) without an `app/models` event is rejected by `m1-evaluation` `task-01-metrics-scripts` |
| audio | `vad_start` / `vad_end` | first/last sample of the speech region | `level_dbfs` |
| audio | `chunk_gap` | expected time of the missing samples | `missing_samples` |
| asr | `partial` | first audio sample of the segment | `words` (count), `text_len`, `text` (only if `text_allowed`), `stable_prefix_words`, `revision` (transcript segment revision) |
| asr | `final` | first audio sample of the segment | `words`, `text_len`, `text` (only if `text_allowed`), `end_ns` (last sample), `revision` |
| asr | `queue` | clock at sampling | `depth` (chunks waiting), `dropped` (since last sample), `behind_ns` (audio time not yet decoded) |
| vision | `frame` | frame timestamp mapped to the capture clock | `faces` (count), `processing_ns` |
| vision | `track` | frame timestamp | `state` (tentative/confirmed/coasting/lost), `cx`, `cy`, `size` (normalized image units) |
| vision | `activity` | frame timestamp | `score`, `confidence` |
| association | `decision` | first audio sample of the segment | `placement` (`anchored` / `panel` / `hidden` / `none`; `hidden` = confident wearer speech, not shown), `confidence`, `reason` (`no_face`, `face_inactive`, `own_voice_suspected` (doubtful wearer speech, shown in the panel labelled as possibly the wearer), `wearer` (confident wearer speech, placement `hidden`), `multiple_faces`, `low_confidence`, `ok`), `final` (bool: true when the decision concerns the segment's final text), `revision` (int: the transcript segment revision this decision was made for, from the `asr-integration` transcript model), `decision_seq` (int: starts at 0 for each `segment_id` + `revision` and increments each time association re-emits a decision for that same revision) |
| caption | `anchor` | frame timestamp used for the anchor | `x`, `y`, `z` (metres in XR tracking space, before the XR Origin transform), `visible` |
| caption | `shown` | first audio sample of the segment | `placement`, `words`, `final` (bool), `revision` and `decision_seq` (ints: copied from the `association/decision` this caption renders) |
| perf | `thermal` | clock at sampling | `status` (0–6 per `PowerManager.THERMAL_STATUS_*`), `headroom` (float or null), `forecast_s`, `source` (`perf_sampler` or `asr_load_sampler`) |
| perf | `battery` | clock at sampling | `level_pct`, `current_ua` (null if unavailable), `temp_dc`, `plugged` |
| perf | `frames` | clock at window end | `n`, `cpu_ms_median`, `gpu_ms_median` (null when unavailable), `frame_ms_p95`, `window_s`, `source` |
| log | `drop` | clock at the drop | `dropped` (count since last report), `reason` (`queue_full`, `file_cap`) |
| log | `rotate` | clock at rotation | `file_index` |

---

## Behavioral Requirements

1. Every `*_ns` value comes from the SCS monotonic clock (`timebase-replay` `phase-1/task-01-monotonic-clock`). Vendor timestamps are converted before emission; raw vendor values may appear only as extra `data` keys suffixed `_raw`.
2. `capture_ns` is the time of the underlying data, not the time of processing. A latency is always `emit_ns - capture_ns`, or the difference of two events' `emit_ns` values.
3. Text fields (`text`) are written only when the file header says `text_allowed: true`. Otherwise the key is absent (not empty), and `text_len` / `words` carry the size. The writer enforces this, not the emitters.
4. Emission never blocks the caller. The enqueue path on the main thread does not allocate. `seq` is taken (atomic increment) at the emit attempt, before the enqueue; if the queue is full, that event is dropped and counted, and a `log/drop` event reports the count when space frees.
5. Files are UTF-8 JSON Lines, one object per line, `\n` terminated. The file is rotated at the owner-set size cap. The total per-session budget is bounded and the oldest file is deleted first, with a `log/rotate` event and a logcat warning.
6. `seq` increases by one per emit attempt within a session, across rotations, so every dropped event leaves exactly one gap, and the number of missing `seq` values equals the sum of `log/drop` `dropped` counts (tests check this). With several emitting threads, lines may be written slightly out of `seq` order; consumers sort by `seq` before gap accounting.
7. **Additive evolution.** New event `type`s, new `data` keys and new enum values (for example a new `reason`) are additive: producers may add them (with a row in the table above and a Change Log entry), and consumers must ignore or bucket unknown values instead of failing. Removing or renaming a type, key or enum value is a breaking change and bumps `schema_version`.
8. **Location.** Files live in `SessionContext.EventsDirectory`: normally the current session's `Application.persistentDataPath/scs/{session_id}/events/events-NNN.jsonl` (session-format contract, ROADMAP convention 2); during a replay run (`SessionContext.BeginReplay`, `phase-4/task-06-replay-sources`) the recorded session's `events/replay-NNN/events-NNN.jsonl`, with `session_kind: "replay"` and `replay_of` in the header, so replay events sit beside that session's labels and tracks. The replay run inherits the recorded session's consent and `eval_session`, so the text gate (requirement on `text_allowed`) is unchanged: labelled consenting replays in the Editor carry text, others do not. When `SessionContext` begins a new session or a replay (for example a recording starts), the writer closes its files with `app/session_end` and opens new ones in the new session directory with a new header; `seq` restarts at 0 per session. Files are pulled with `tools/sessions/pull-session.sh` (from `timebase-replay` `phase-4/task-07-session-recorder`; `--events-only` pulls just `events/`) into a gitignored directory or the dev drive's `recordings/`. Event files are never committed.
9. **Revisions and placement scoring.** `revision` has one meaning on both `association/decision` and `caption/shown`: the transcript segment revision from the `asr-integration` transcript model (it changes when the segment's text changes). Association may re-emit a decision for the same revision (for example a face becomes visible); each re-emit increments `decision_seq`. A `caption/shown` event copies the `revision` and `decision_seq` of the decision it renders, so the two join exactly. Consumers score placement per `segment_id` on the decision with `final: true`, the highest `revision`, and within it the last `decision_seq`; earlier ones may be analysed as switches.
10. **Release builds.** The event log exists only in development builds (owner decision 2026-12-24): release builds compile the writer and its host out and route every emit to `NullEventSink`, so a release build writes no event files at all. Dev builds (including the Unity Editor and the dev build used for the live demo) have it on by default. `build_type` therefore is `"dev"` in every file that exists; the `"release"` value stays reserved in the schema.

---

## Examples

### Happy Path (dev eval session, text allowed)

```json
{"kind":"header","schema_version":1,"session_id":"s-20270110-143002-7f3a","build_type":"dev","eval_session":true,"text_allowed":true,"clock":"CLOCK_BOOTTIME","file_index":0,"started_ns":512000000000}
{"kind":"event","seq":41,"stage":"asr","type":"partial","capture_ns":512340000000,"emit_ns":512910000000,"segment_id":3,"data":{"words":2,"text_len":9,"text":"the quick","stable_prefix_words":0}}
{"kind":"event","seq":42,"stage":"association","type":"decision","capture_ns":512340000000,"emit_ns":512930000000,"segment_id":3,"track_id":1,"data":{"placement":"anchored","confidence":0.82,"reason":"ok","final":false,"revision":0,"decision_seq":0}}
```

(The numbers above are illustrative placeholders for format, not measurements.)

### Edge Case: dev build, text withheld (no consent), drops reported

```json
{"kind":"header","schema_version":1,"session_id":"s-20270110-150511-02bc","build_type":"dev","eval_session":false,"text_allowed":false,"clock":"CLOCK_BOOTTIME","file_index":2,"started_ns":900000000000}
{"kind":"event","seq":1203,"stage":"asr","type":"final","capture_ns":900100000000,"emit_ns":901400000000,"segment_id":88,"data":{"words":6,"text_len":31,"end_ns":901050000000}}
{"kind":"event","seq":1210,"stage":"log","type":"drop","capture_ns":901500000000,"emit_ns":901500000000,"data":{"dropped":6,"reason":"queue_full"}}
```

---

## Producer and Consumers

| Task or component | Role | Key Files |
|------|------|-----------|
| timebase-replay phase-4/task-08-pipeline-event-log | Producer (types, `IEventSink`, privacy gate, writer, `app`/`log` events) | `Assets/SCS/Core/Telemetry/*`, `Assets/SCS/Runtime/Telemetry/EventLogHost.cs` |
| audio-capture task-02-audio-source-bridge, task-04-levels-and-vad | Producers (`audio/*`) | per that plan |
| asr-integration phase-2/task-04-transcript-model | Producer (`asr/partial`, `asr/final`) | `Assets/SCS/Core/Speech/TranscriptEventEmitter.cs` |
| asr-integration phase-3/task-06-device-load-test | Producer (`asr/queue`) | per that plan |
| vision-face-tracking task-02-face-landmarker-bridge, task-04-face-tracker, task-05-visual-speech-activity | Producers (`vision/*`) | per that plan |
| captions-anchoring task-02-face-to-world-anchoring, task-03-caption-and-panel-rendering, task-04-association-v1 | Producers (`caption/anchor`, `caption/shown`, `association/decision`) | per that plan (engine-free emitters on an injected `IEventSink`) |
| captions-anchoring task-05-m1-pipeline-wiring | Wiring only (installs the session sink into the components) | per that plan |
| m1-evaluation task-02-perf-thermal-capture | Producer (`perf/*`) | `Assets/SCS/Runtime/Telemetry/PerfSampler.cs`, `Assets/SCS/Android/Telemetry/*` |
| asr-integration phase-3/task-06-device-load-test | Producer (`perf/thermal`, `perf/frames` with `source: asr_load_sampler`) | per that plan (`AsrLoadSampler`) |
| m1-evaluation task-01-metrics-scripts | Consumer | `tools/eval/scs_eval/` (per that plan) |

All `Assets/` paths are relative to `SCS-Unity-Project/`. Every producer emits through `IEventSink` (`EventSinks.Current`, or an injected sink in engine-free code) from the block that builds its stage. Tests use `MemoryEventSink` (`Assets/SCS/Core/Telemetry/MemoryEventSink.cs`, from task-08), which records events in memory for assertions.

---

## Verification Approach

- EditMode tests serialize every event type and parse it back with a strict reader (`timebase-replay` `phase-4/task-08-pipeline-event-log`).
- The privacy-gate tests confirm `text` is absent for each header combination except `text_allowed: true` (`timebase-replay` `phase-4/task-08-pipeline-event-log`).
- Drop accounting tests: with a forced-full queue, the number of missing `seq` values equals the reported `log/drop` total (`timebase-replay` `phase-4/task-08-pipeline-event-log`).
- Each stage plan's emitting block has an EditMode test asserting the events it emits (type, `capture_ns` meaning, keys) against a recording test sink.
- The pytest suite parses synthetic files containing unknown types, keys and enum values, rotation, session switches and gaps (`m1-evaluation` `task-01-metrics-scripts`).
- Review checklist: every new type or enum value added by a stage plan appears in the table above with its `capture_ns` meaning.

---

## Change Log

| Date | Change | Reason | Affected Consumers | Approved By |
|------|--------|--------|--------------------|-------------|
| 2026-12-24 | Initial draft | -- | -- | -- |
| 2026-12-24 | Planning review: moved to `timebase-replay` (task-08 builds the writer in M0); producers named per stage block; `final` and `revision` on `association/decision` and `caption/shown`; `multiple_faces` reason; additive rule covers enum values; files live in the session directory's `events/` and follow session switches | ROADMAP section 3 conventions 1–2; review round 1 findings | all producers and the consumer | planning review |
| 2026-12-24 | Final planning pass: header gains `session_kind`, `replay_of`, `models`; replay runs write to `events/replay-NNN/` in the recorded session (session-format contract); `caption/anchor` coordinates are tracking space | Review round 3 findings | m1-evaluation task-01-metrics-scripts, captions-anchoring task-02/task-05 | planning review |
| 2026-12-24 | Planning review round 2: `seq` assigned at the emit attempt so gaps equal drops; one meaning for `revision` plus `decision_seq`; `coasting` track state; `AsrLoadSampler` as a `perf/*` producer with a `source` key; release builds off by default; pulls via `pull-session.sh --events-only` | Review round 2 findings | all producers and the consumer | planning review |
| 2026-12-24 | Owner decisions: `association/decision` placement gains `hidden` with reason `wearer` (confident wearer speech hidden; doubtful wearer speech stays `panel` with `own_voice_suspected`); requirement 10 changed: event log compiled out of release builds (dev builds only), release example replaced | Owner: design for self-speaker recognition and hiding without dropping real speech; release APK carries no event log | `captions-anchoring` `task-04-association-v1` (emits `hidden`), `m1-evaluation` `task-01-metrics-scripts` (scores `wearer_hidden` / `real_speech_hidden`), `phase-4/task-08-pipeline-event-log` (dev-only host) | owner |
| 2026-12-24 | Round-4 review: `models` moved from the header to a new `app/models` event emitted on `SessionContext.SetModels` (the header is written before provisioning); reports reject measurement sessions without it | Codex round-4 finding | m1-evaluation task-01, captions-anchoring task-05 | owner (planning) |

---

## Open Questions

Before freezing, `timebase-replay` `phase-4/task-08-pipeline-event-log` resolves question 4 and moves questions 1–3 (each only adds optional keys or is a producer-side choice) into a "Deferred additive decisions" note owned by the named producing blocks, so the Open Questions list is empty at freeze (lifecycle section 4).

1. Does `asr/partial` carry word-level timestamps (one `capture_ns` per word) or only segment start? Depends on the engine chosen in `asr-benchmark` `phase-4/task-06-engine-decision` and on `asr-integration` `phase-2/task-04-transcript-model`; any added key is additive, so this does not block the freeze. Provisional: segment start only, with optional `first_word_ns` when the engine provides word times.
2. Should `vision/frame` be emitted for every frame or sampled? Volume depends on the frame rate actually processed (`vision-face-tracking` `task-02-face-landmarker-bridge`). Provisional: every processed frame; that block may decide to sample (a producer-side choice, not a schema change).
3. Is `current_ua` from `BatteryManager.BATTERY_PROPERTY_CURRENT_NOW` meaningful on the S25? Unverified until `m1-evaluation` `task-02-perf-thermal-capture`; null when unavailable (additive; not blocking the freeze).
4. Per-session budget and rotation size: owner-set in `timebase-replay` `phase-4/task-08-pipeline-event-log` after measuring the writer on device.
