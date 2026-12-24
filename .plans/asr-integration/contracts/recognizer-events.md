# Recognizer Events Contract

**Status**: draft
**Created**: 2026-12-24
**Frozen**: N/A
**Last Updated**: 2026-12-24
**Source of Truth**: this file until `asr-integration` merges; then `Assets/SCS/Core/Speech/` and its KB doc
**Plan**: Streaming ASR in the app on the capture timebase (asr-integration)
**Consumed By**: phase-2/task-03-native-engine-bridge (produces), phase-2/task-05-editor-asr-backend (produces), phase-2/task-04-transcript-model (reads), `captions-anchoring` task-04 association (reads), `m1-evaluation` task-01 pipeline event log (reads)
**Reviewed by**: —

---

## Overview

This contract defines what any streaming recognizer (device engine bridge, Editor backend, precomputed replay, `FakeRecognizer`) promises to the rest of SCS. It covers the audio it accepts, the result events it emits, and how both are placed on the shared capture timebase (`CLOCK_BOOTTIME` nanoseconds, ROADMAP section 2). It does not describe engine internals.

---

## Type Definitions

TypeScript is the harness's canonical contract notation; the C# implementation in `SCS.Core` (C# 9, engine-free) mirrors it with `readonly struct`s and plain classes, with no records in serialized types.

```typescript
/** Input: one chunk of mono 16 kHz audio. Producer: audio pipeline (audio-capture). Consumer: recognizer. */
interface RecognizerInputChunk {
  samples: Float32Array;          // mono, 16 kHz, range [-1, 1]; recognizer copies, never keeps the caller's buffer
  sampleRateHz: 16000;            // fixed for M1; anything else is rejected
  firstSampleCaptureNs: bigint;   // capture time of samples[0] on CLOCK_BOOTTIME, already corrected for
                                  // resampler group delay by the audio pipeline (audio-capture task-03/04)
  sequence: number;               // monotonically increasing per stream; a gap means dropped audio
  vadSpeech?: boolean;            // optional VAD flag for the chunk (audio-capture task-04); engines may ignore it
}

/** Optional per-word timing. */
interface RecognizedWord {
  text: string;
  startCaptureNs: bigint;         // on CLOCK_BOOTTIME
  endCaptureNs: bigint;           // >= startCaptureNs
  confidence?: number;            // 0..1 if the engine provides one; absent otherwise (never invented)
}

type ResultKind = "partial" | "final";

/** Output: one result event. Producer: recognizer. Consumers: transcript model, association, event log. */
interface RecognizerResult {
  kind: ResultKind;
  segmentId: number;              // stable across all partials and the final of one utterance; increases per new segment
  revision: number;               // 0,1,2,... per segment; increases with every event of that segment
  text: string;                   // full current hypothesis for the segment (not a delta); may be "" for a partial
  words?: RecognizedWord[];       // present only if the engine provides timings
  segmentStartCaptureNs: bigint;  // capture time of the first audio attributed to this segment
  segmentEndCaptureNs: bigint;    // capture time of the last audio consumed for this result
  emittedCaptureNs: bigint;       // clock reading when the engine produced the result (for latency accounting)
  engine: EngineInfo;             // which engine/model produced it
  latency?: {                     // engine-side bookkeeping, for measurement only
    decodeMs?: number;            // measured time spent decoding the triggering chunk(s)
    queuedChunks?: number;        // input queue depth when the result was produced
  };
}

interface EngineInfo {
  engine: string;                 // e.g. "sherpa-onnx" | "moonshine" | "fake" | "precomputed"
  engineVersion: string;          // e.g. "2.0.4"
  model: string;                  // model identifier from the model manifest (task-02)
  modelSha256: string;            // matches the manifest
}

/** Recognizer surface (C# interface IStreamingRecognizer mirrors this). */
interface StreamingRecognizer {
  start(): void;                                  // loads the model if needed; idempotent
  accept(chunk: RecognizerInputChunk): void;      // non-blocking; enqueues
  flush(): void;                                  // finish the current segment: emits its final
  reset(): void;                                  // drop state and queued audio; next result starts a new segment
  tryDequeue(): RecognizerResult | null;          // called on the main thread each frame until null
  stop(): void;                                   // releases native resources
  readonly queuedChunks: number;                  // current input queue depth (for load monitoring)
}
```

---

## Behavioral Requirements

1. **Threading.** `accept`, `flush` and `reset` may be called from the main thread and must return without decoding. Decode runs on a worker thread owned by the recognizer. `tryDequeue` is called only on the main thread. No callback into managed code from native or Java threads (IL2CPP cannot marshal closure-capturing callbacks; AGENTS.md constraint 10).
2. **Timebase.** Every `*CaptureNs` value is on `CLOCK_BOOTTIME` nanoseconds. Results are derived from `firstSampleCaptureNs + sampleIndex * 1e9 / 16000` of the audio the engine consumed. Engines report times in their own units (frames, seconds from stream start); the bridge converts them, never the consumer.
3. **Segments.** A segment's events are `partial*` followed by exactly one `final`, unless `reset()` discards it, in which case no final is emitted and the next event carries a new `segmentId`. `revision` strictly increases within a segment.
4. **Full hypothesis, not deltas.** `text` is the complete current hypothesis for the segment. Consumers compute stability themselves (task-04); they may not assume a partial's text is a prefix of the next.
5. **Empty partials.** A partial with `text == ""` is allowed (the engine detected speech start). A final with `text == ""` is allowed and means "nothing recognized"; consumers drop it.
6. **Words.** If `words` is present, the words are in order, non-overlapping, and lie within `[segmentStartCaptureNs, segmentEndCaptureNs]`. Joining their `text` with single spaces matches `text` after whitespace normalization.
7. **Gaps.** If `sequence` jumps (dropped audio), the recognizer finalizes the current segment (`flush` semantics) before accepting the new chunk, and logs the gap at warning level (no transcript text).
8. **Backpressure.** The input queue is bounded. When full, the oldest chunk is dropped, and the drop is counted and logged at warning level. Load tests (task-06) treat any drop or unbounded growth as "falls behind real time".
9. **Privacy.** Implementations never log `text` above debug level, and never in non-development builds (`foundations` task-04 log levels).
10. **Fake.** `FakeRecognizer` replays a scripted list of `RecognizerResult`s, with times derived from the chunks it receives, so tests are deterministic.

---

## Examples

### Happy path (segment with a revision, then final)

```json
[
  {"kind":"partial","segmentId":7,"revision":0,"text":"","segmentStartCaptureNs":"1000000000000","segmentEndCaptureNs":"1000320000000","emittedCaptureNs":"1000410000000","engine":{"engine":"fake","engineVersion":"0","model":"script","modelSha256":"-"}},
  {"kind":"partial","segmentId":7,"revision":1,"text":"hello word","segmentStartCaptureNs":"1000000000000","segmentEndCaptureNs":"1000960000000","emittedCaptureNs":"1001050000000","engine":{"engine":"fake","engineVersion":"0","model":"script","modelSha256":"-"}},
  {"kind":"final","segmentId":7,"revision":2,"text":"hello world","words":[{"text":"hello","startCaptureNs":"1000100000000","endCaptureNs":"1000400000000"},{"text":"world","startCaptureNs":"1000450000000","endCaptureNs":"1000900000000"}],"segmentStartCaptureNs":"1000000000000","segmentEndCaptureNs":"1001280000000","emittedCaptureNs":"1001350000000","engine":{"engine":"fake","engineVersion":"0","model":"script","modelSha256":"-"}}
]
```

(Times are illustrative values for a test script, not measurements.)

### Edge case: dropped audio mid-segment

```json
{"kind":"final","segmentId":8,"revision":3,"text":"the quick","segmentStartCaptureNs":"1002000000000","segmentEndCaptureNs":"1002640000000","emittedCaptureNs":"1002700000000","engine":{"engine":"fake","engineVersion":"0","model":"script","modelSha256":"-"}}
```

A chunk with `sequence` jumping from 41 to 44 arrives: segment 8 is finalized with what was decoded, and the next result starts segment 9.

---

## Producer and Consumers

| Task or component | Role | Key Files |
|------|------|-----------|
| phase-1/task-01-recognizer-interface | Defines types, `FakeRecognizer` | `Assets/SCS/Core/Speech/IStreamingRecognizer.cs`, `RecognizerResult.cs`, `FakeRecognizer.cs` |
| phase-2/task-03-native-engine-bridge | Producer (device) | `Assets/SCS/Android/Speech/`, `Assets/Plugins/Android/ScsAsr.androidlib/` |
| phase-2/task-05-editor-asr-backend | Producer (Editor / precomputed) | Editor backend files (task-05) |
| phase-2/task-04-transcript-model | Consumer | `Assets/SCS/Core/Speech/TranscriptModel.cs` |
| `captions-anchoring` task-04 | Consumer (association) | `Assets/SCS/Core/Association/` |
| `m1-evaluation` task-01 | Consumer (event log) | `Assets/SCS/Core/Telemetry/` |

---

## Verification Approach

- EditMode tests in task-01 check the fake against requirements 3–7 and 10
- EditMode tests in task-04 consume scripted sequences, including the edge cases above
- Device bridge (task-03) and Editor backend (task-05) each run a conformance test that feeds a known chunk stream and checks requirements 1–3, 6 and 8 on the produced events
- Review checklist: every `*CaptureNs` is on `CLOCK_BOOTTIME`; no `text` logged above debug

---

## Change Log

| Date | Change | Reason | Affected Consumers | Approved By |
|------|--------|--------|--------------------|-------------|
| 2026-12-24 | Initial draft | -- | -- | -- |

---

## Open Questions

1. Does the chosen engine (D6) give word timings in streaming mode? If not, `words` stays absent and association uses segment spans only. Resolve at task-01 after D6.
2. Should `confidence` be exposed per word at all, given engines differ? Provisional: optional, never synthesized.
3. Bounded queue capacity: fixed count, or derived from a maximum buffered duration? Provisional: a maximum buffered duration set in task-03 and recorded here.
