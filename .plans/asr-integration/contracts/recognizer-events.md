# Recognizer Events Contract

**Status**: draft
**Created**: 2026-12-24
**Frozen**: N/A
**Last Updated**: 2026-12-24
**Source of Truth**: this file until `asr-integration` merges; then `SCS-Unity-Project/Assets/SCS/Core/Speech/` and its KB docs (`asr-bridge.md`, `transcript-timing.md`)
**Plan**: Streaming ASR in the app on the capture timebase (asr-integration)
**Consumed By**: phase-1/task-01-recognizer-interface (defines types, `CaptureTimeAnchors`, `AudioToRecognizerPump`, `FakeRecognizer`), phase-2/task-03-native-engine-bridge (produces, device), phase-2/task-05-editor-asr-backend (produces, Editor / precomputed), phase-2/task-04-transcript-model (reads; emits `asr/partial|final` pipeline events), `captions-anchoring` `task-04-association-v1` (reads, through the transcript model), `m1-evaluation` `task-01-metrics-scripts` (reads the `asr/*` pipeline events, not this contract directly)
**Reviewed by**: —

---

## Overview

This contract defines what any streaming recognizer (device engine bridge, Editor backend, precomputed replay, `FakeRecognizer`) promises to the rest of SCS. It covers the audio it accepts, the result events it emits, and how both are placed on the shared capture timebase (`CLOCK_BOOTTIME` nanoseconds, ROADMAP section 2). It does not describe engine internals.

---

## Type Definitions

TypeScript is the harness's canonical contract notation. Key names are the JSON shape (ROADMAP section 3, convention 4: `snake_case`, nanosecond times as JSON integers, which stay below 2^53), used verbatim by the precomputed `asr_events.jsonl` session track (phase-2/task-05) and by debug logs. The C# implementation in `SCS.Core` (C# 9, engine-free) mirrors it with PascalCase members (`FirstSampleCaptureNs` as `long`), `readonly struct`s and plain classes, and no records in serialized types.

```typescript
/** Input: one chunk of mono 16 kHz audio. Producer: AudioToRecognizerPump (task-01), fed by the
 *  audio-capture resampler and VAD. Consumer: recognizer. */
interface RecognizerInputChunk {
  samples: Float32Array;            // mono, 16 kHz, range [-1, 1]; recognizer copies, never keeps the caller's buffer
  sample_rate_hz: 16000;            // fixed for M1; anything else is rejected
  first_sample_capture_ns: number;  // capture time of samples[0] on CLOCK_BOOTTIME, already corrected for
                                    // resampler group delay by audio-capture task-03-resampler (the single
                                    // place of correction; nobody downstream applies it again)
  sequence: number;                 // assigned by the pump: +1 per chunk; the pump skips a number when the upstream
                                    // chunk is flagged as a discontinuity or a sample gap is detected, so a
                                    // recognizer sees a sequence jump exactly when audio is missing
  vad_speech: boolean;              // true if the chunk overlaps a VAD speech region (audio-capture
                                    // task-04-levels-and-vad); engines may ignore it
}

/** Optional per-word timing. */
interface RecognizedWord {
  text: string;
  start_capture_ns: number;         // on CLOCK_BOOTTIME
  end_capture_ns: number;           // >= start_capture_ns
  confidence?: number;              // 0..1 if the engine provides one; absent otherwise (never invented)
}

type ResultKind = "partial" | "final";

/** Output: one result event. Producer: recognizer. Consumers: transcript model (task-04), which feeds
 *  association and the pipeline event log. */
interface RecognizerResult {
  kind: ResultKind;
  segment_id: number;               // stable across all partials and the final of one utterance; increases per new segment
  revision: number;                 // 0,1,2,... per segment; increases with every event of that segment
  text: string;                     // full current hypothesis for the segment (not a delta); may be "" for a partial
  words?: RecognizedWord[];         // present only if the engine provides timings
  segment_start_capture_ns: number; // capture time of the first audio attributed to this segment
  segment_end_capture_ns: number;   // capture time of the last audio consumed for this result
  emitted_capture_ns: number;       // CLOCK_BOOTTIME reading when the engine produced the result (latency accounting)
  engine: EngineInfo;               // which engine/model produced it
  latency?: {                       // engine-side bookkeeping, for measurement only
    decode_ms?: number;             // measured time spent decoding the triggering chunk(s)
    queued_chunks?: number;         // input queue depth when the result was produced
  };
}

interface EngineInfo {
  engine: string;                   // e.g. "sherpa-onnx" | "moonshine" | "fake" | "precomputed"
  engine_version: string;           // e.g. "2.0.4"
  model: string;                    // model id from tools/models/models.manifest.json (task-02)
  model_sha256: string;             // matches the manifest
}

/** Converts engine stream sample offsets to capture time (task-01, used by every producer).
 *  One anchor per accepted chunk; bounded; pruned behind the oldest open segment. */
interface CaptureTimeAnchor {
  sequence: number;
  stream_first_sample: number;      // index of the chunk's first sample in the recognizer's input stream
  sample_count: number;
  first_sample_capture_ns: number;
}

/** Recognizer surface (C# interface IStreamingRecognizer mirrors this). */
interface StreamingRecognizer {
  start(): void;                                  // loads the model if needed; idempotent
  accept(chunk: RecognizerInputChunk): void;      // non-blocking; enqueues
  flush(): void;                                  // finish the current segment: emits its final
  reset(): void;                                  // drop state and queued audio; next result starts a new segment
  tryDequeue(): RecognizerResult | null;          // called on the main thread each frame until null (C#: bool TryDequeue(out RecognizerResult))
  stop(): void;                                   // releases native resources
  readonly queued_chunks: number;                 // current input queue depth (for load monitoring)
}
```

---

## Behavioral Requirements

1. **Threading.** `accept`, `flush` and `reset` may be called from the main thread and must return without decoding. Decode runs on a worker thread owned by the recognizer. `tryDequeue` is called only on the main thread. No callback into managed code from native or Java threads (IL2CPP cannot marshal closure-capturing callbacks; AGENTS.md constraint 10).
2. **Timebase.** Every `*_capture_ns` value is on `CLOCK_BOOTTIME` nanoseconds. Engines report times in their own units (stream sample or frame offsets, seconds from stream start). The producer converts them with `CaptureTimeAnchors` (task-01): it finds the anchor (accepted chunk) that contains the stream sample offset and returns `first_sample_capture_ns + (offset - stream_first_sample) * 1e9 / 16000` (integer arithmetic). There is no single linear stream clock: each chunk carries its own measured capture time, so the mapping follows the audio timestamps (which are fitted against `AudioTimestamp` upstream) and never drifts against `CLOCK_BOOTTIME` over a long session. After a gap (rule 7) the open segment is finalized first, so no segment ever spans a gap. An offset that falls between chunks or outside the anchor table is clamped to the nearest anchored sample and counted (debug log), never extrapolated. Consumers never convert.
3. **Segments.** A segment's events are `partial*` followed by exactly one `final`, unless `reset()` discards it, in which case no final is emitted and the next event carries a new `segment_id`. `revision` strictly increases within a segment.
4. **Full hypothesis, not deltas.** `text` is the complete current hypothesis for the segment. Consumers compute stability themselves (task-04); they may not assume a partial's text is a prefix of the next.
5. **Empty partials.** A partial with `text == ""` is allowed (the engine detected speech start). A final with `text == ""` is allowed and means "nothing recognized"; consumers drop it.
6. **Words.** If `words` is present, the words are in order, non-overlapping, and lie within `[segment_start_capture_ns, segment_end_capture_ns]`. Joining their `text` with single spaces matches `text` after whitespace normalization.
7. **Gaps.** If `sequence` jumps (dropped audio, discontinuity), the recognizer finalizes the current segment (`flush` semantics) before accepting the new chunk, and logs the gap at warning level (no transcript text). The pump (task-01) is what makes `sequence` jump; it never skips a number otherwise.
8. **Backpressure.** The input queue is bounded. When full, the oldest chunk is dropped, and the drop is counted and logged at warning level. Load tests (task-06) treat any drop or unbounded growth as "falls behind real time".
9. **Privacy.** Implementations never log `text` above debug level, and never in non-development builds (`foundations` `phase-2/task-04-logging-and-session-info` log levels). Text reaches the pipeline event log only through the transcript model's emitter (task-04); the event-log writer decides whether `text` is written (`timebase-replay/contracts/pipeline-events.md`, behavioural rule 3).
10. **Fake.** `FakeRecognizer` replays a scripted list of `RecognizerResult`s, with times derived from the chunks it receives, so tests are deterministic.

---

## Examples

### Happy path (segment with a revision, then final)

```json
[
  {"kind":"partial","segment_id":7,"revision":0,"text":"","segment_start_capture_ns":1000000000000,"segment_end_capture_ns":1000320000000,"emitted_capture_ns":1000410000000,"engine":{"engine":"fake","engine_version":"0","model":"script","model_sha256":"-"}},
  {"kind":"partial","segment_id":7,"revision":1,"text":"hello word","segment_start_capture_ns":1000000000000,"segment_end_capture_ns":1000960000000,"emitted_capture_ns":1001050000000,"engine":{"engine":"fake","engine_version":"0","model":"script","model_sha256":"-"}},
  {"kind":"final","segment_id":7,"revision":2,"text":"hello world","words":[{"text":"hello","start_capture_ns":1000100000000,"end_capture_ns":1000400000000},{"text":"world","start_capture_ns":1000450000000,"end_capture_ns":1000900000000}],"segment_start_capture_ns":1000000000000,"segment_end_capture_ns":1001280000000,"emitted_capture_ns":1001350000000,"engine":{"engine":"fake","engine_version":"0","model":"script","model_sha256":"-"}}
]
```

(Times are illustrative values for a test script, not measurements.)

### Edge case: dropped audio mid-segment

```json
{"kind":"final","segment_id":8,"revision":3,"text":"the quick","segment_start_capture_ns":1002000000000,"segment_end_capture_ns":1002640000000,"emitted_capture_ns":1002700000000,"engine":{"engine":"fake","engine_version":"0","model":"script","model_sha256":"-"}}
```

The upstream audio chunk after `sequence` 41 is flagged as a discontinuity, so the pump assigns 43 instead of 42: segment 8 is finalized with what was decoded, and the next result starts segment 9. The anchors for chunks up to 41 stay valid for segment 8; segment 9 uses anchors from 43 on.

---

## Producer and Consumers

| Task or component | Role | Key Files |
|------|------|-----------|
| phase-1/task-01-recognizer-interface | Defines types, `CaptureTimeAnchors`, `AudioToRecognizerPump`, `RecognizerRegistry`, `FakeRecognizer` | `SCS-Unity-Project/Assets/SCS/Core/Speech/IStreamingRecognizer.cs`, `RecognizerTypes.cs`, `CaptureTimeAnchors.cs`, `AudioToRecognizerPump.cs`, `RecognizerRegistry.cs`, `FakeRecognizer.cs` |
| phase-2/task-03-native-engine-bridge | Producer (device) | `SCS-Unity-Project/Assets/SCS/Android/Speech/`, the engine wrapper (`ScsAsr.androidlib/` or loose Java sources, decided in that task) |
| phase-2/task-05-editor-asr-backend | Producer (Editor native or precomputed) | `SCS-Unity-Project/Assets/SCS/Editor/Asr/EditorNativeRecognizer.cs` or `SCS-Unity-Project/Assets/SCS/Sensors/Replay/PrecomputedRecognizer.cs`; `tools/asr/transcribe_session.py` |
| phase-2/task-04-transcript-model | Consumer; emits `asr/partial` and `asr/final` pipeline events | `SCS-Unity-Project/Assets/SCS/Core/Speech/TranscriptModel.cs`, `TranscriptEventEmitter.cs` |
| `captions-anchoring` `task-04-association-v1` | Consumer (through the transcript model) | `SCS-Unity-Project/Assets/SCS/Core/Association/` |
| `m1-evaluation` `task-01-metrics-scripts` | Consumer of the `asr/*` pipeline events | `tools/eval/scs_eval/` |

---

## Verification Approach

- EditMode tests in task-01 check the fake against requirements 3–7 and 10, `CaptureTimeAnchors` against requirement 2 (including non-nominal chunk spacing and a gap), and the pump's `sequence`/`vad_speech` rules
- EditMode tests in task-04 consume scripted sequences, including the edge cases above
- Device bridge (task-03) and Editor backend (task-05) each run a conformance test that feeds a known chunk stream and checks requirements 1–3, 6 and 8 on the produced events
- The precomputed track (`asr_events.jsonl`, format `asr-events-jsonl-v1`) round-trips through a Python writer and the C# reader with identical values (task-05)
- Review checklist: every `*_capture_ns` is on `CLOCK_BOOTTIME`; no `text` logged above debug

---

## Change Log

| Date | Change | Reason | Affected Consumers | Approved By |
|------|--------|--------|--------------------|-------------|
| 2026-12-24 | Initial draft | -- | -- | -- |
| 2026-12-24 | Review round 1: snake_case JSON keys and integer ns (ROADMAP convention 4); per-chunk `CaptureTimeAnchors` instead of one linear stream clock; pump owns `sequence` and `vad_speech`; `vad_speech` no longer optional; precomputed track format named | Planning review (fresh reviewer and cross-agent) | all | -- |

---

## Open Questions

1. Does the chosen engine (D6) give word timings in streaming mode? If not, `words` stays absent and association uses segment spans only. Resolve at task-01 after D6.
2. Should `confidence` be exposed per word at all, given engines differ? Provisional: optional, never synthesized.
3. Bounded queue capacity: fixed count, or derived from a maximum buffered duration? Provisional: a maximum buffered duration set in task-03 and recorded here.
4. Anchor-table bound: how much history to keep? Provisional: anchors back to the start of the oldest open segment plus a margin equal to the longest endpoint window; resolved in task-01 with the engine's maximum utterance length from D6.
