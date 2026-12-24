# Task: Transcript model on the capture timebase

**Plan**: Streaming ASR in the app on the capture timebase (asr-integration)
**Phase**: 2
**Task ID (phase-local)**: task-04
**Task Path**: phase-2/task-04-transcript-model
**Depends On**: phase-1/task-01-recognizer-interface
**Issue**: none
**Milestone**: [M1 One speaker, quiet room](../../../ROADMAP.md#1-product-goal-and-milestones)
**Verification rung required**: 2 (EditMode tests, results XML parsed)
**Revisit before executing**: ⚠ after `asr-benchmark` `phase-4/task-06-engine-decision` (D6: how the chosen engine revises partials and whether it gives word timings) and after `audio-capture` `task-03-resampler` merges (the resampler's actual group delay; it is corrected there, once)

What may change:
- Stability heuristics: transducer partials (sherpa-onnx) tend to grow at the end with occasional revisions of recent words; Moonshine streaming may revise differently. Tune the "stable after N unchanged revisions / T of audio" rule from the benchmark's partial logs.
- `audio-capture` `task-03-resampler` corrects chunk timestamps for the resampler's group delay (ROADMAP section 4: the single place of correction). This task **verifies** that, and never applies the correction a second time.

## Objective

Build the engine-free transcript model in `SCS.Core` that turns raw `RecognizerResult` events into what captions need. Each segment holds a **stable prefix** (never rewritten), an **unstable tail** (may still change) and a final text, with word and segment times on the capture timebase as the producer delivered them (producers convert with task-01's `CaptureTimeAnchors`; this model never converts). Verify, with tests, that every latency term (resampler group delay, chunk offsets, engine emit time) is accounted for exactly once upstream. Emit `asr/partial` and `asr/final` pipeline events through `IEventSink` (`timebase-replay` `phase-4/task-08-pipeline-event-log`), including the stable-prefix word count only this model knows.

## Why it matters

Captions must "render partial text promptly and revise it without jumping the entire caption" (TECHNICAL_DESIGN, Caption presentation). Association must know *when* words were spoken, in capture time, to compare them with visual speech activity on the same clock. A misplaced delay here becomes misattributed words later, and timebase is a risk area.

## Concepts you will learn

- **Partial hypothesis stability.** A streaming recognizer's latest guess can change as more audio arrives, mostly at the end. A common approach is to treat the longest common prefix of recent partials as stable and render it as committed, and to style the changing tail differently. Links: [sherpa-onnx documentation](https://k2-fsa.github.io/sherpa/onnx/index.html), [Graves 2012 (transducers)](https://arxiv.org/abs/1211.3711).
- **Endpointing.** Deciding that an utterance has ended (enough trailing silence, or a maximum length) closes a segment and produces the final. Endpoint settings trade caption latency against splitting sentences. Link: [sherpa-onnx real-time recognition with endpoint detection](https://k2-fsa.github.io/sherpa/onnx/python/real-time-speech-recongition-from-a-microphone.html).
- **Latency accounting and group delay.** A linear-phase FIR filter delays every frequency by the same amount: its *group delay*, (taps − 1) / 2 samples. When audio is resampled, words come out later than they were spoken by that delay, plus chunking and decode time. Each delay must be subtracted once to recover capture time. Link: [J.O. Smith, Group Delay](https://ccrma.stanford.edu/~jos/filters/Group_Delay.html).
- **Instrumenting a stage with structured events.** Each stage reports what it did as small timestamped records (an *event log*), separate from human-readable logs. The evaluation scripts compute latency and accuracy from these records, so the stage only has to state facts (capture time, emit time, counts), never compute metrics. Link: [JSON Lines](https://jsonlines.org/).
- **Separating clock time from processing time.** `segmentStart/End` say when the words were *spoken* (capture time); `emittedCaptureNs` says when the result *appeared*. The difference is the latency evaluation measures. Mixing them up would hide latency or misplace words.

## Context

- Contract: `.plans/asr-integration/contracts/recognizer-events.md` (frozen in task-01). Consume only its types.
- `audio-capture` `task-03-resampler` documents its group delay and corrects it (the single place); `task-02-audio-source-bridge` documents chunk first-sample timestamps. Read their KB doc and code first, and name the single place of correction in this task's KB doc.
- **Revision** (recognizer-events contract rule 11): the transcript segment's `Revision` is the `revision` of the last `RecognizerResult` ingested for it, adopted unchanged (the model never renumbers). `captions-anchoring` `task-03-caption-and-panel-rendering` and `task-04-association-v1` read `TranscriptSegment.Revision` and put the same number on `caption/shown` and `association/decision`, so `m1-evaluation` can join a decision to the exact text version it concerned. This block also adds `revision` to the `asr/partial` and `asr/final` data (an additive key under the pipeline-events contract's additive rule).
- Pipeline events: contract `timebase-replay/contracts/pipeline-events.md` defines `asr/partial` (`capture_ns` = first audio sample of the segment; data `words`, `text_len`, `text`, `stable_prefix_words`) and `asr/final` (data `words`, `text_len`, `text`, `end_ns`); this block adds `revision` to both (additive). The event-log writer, not the emitter, drops `text` unless the file header allows it (that contract's rule 3), so the emitter always passes it. `emit_ns` is the result's `emitted_capture_ns` (when the engine produced the text). The sink interface `IEventSink` lives in `SCS.Core` (`timebase-replay` `phase-4/task-08-pipeline-event-log`, merged before this plan).
- Consumers: `captions-anchoring` `task-03-caption-and-panel-rendering` (renders stable vs tail) and `task-04-association-v1` (association by time); `m1-evaluation` `task-01-metrics-scripts` (reads the `asr/*` events). Their needs: per-segment stable text, tail text, final flag, word times when available, segment span, emit time.
- `SCS.Core` is engine-free, C# 9, allocation-conscious (the model updates every frame results arrive; avoid LINQ and per-update string churn where practical, e.g. keep word lists and only build display strings when the text changed).

## Before You Start

- [ ] Every task in `Depends On` is `complete` or `adapted` with review `passed` or `waived` on the plan branch (merged)
- [ ] This task's `status.md` is not already `in-progress` or `complete`
- [ ] Read the benchmark's partial-result logs (`asr-benchmark` `phase-2/task-03-sherpa-onnx-zipformer` / `phase-2/task-04-moonshine-streaming` outputs, text only) to see how the chosen engine revises
- [ ] Confirm from `audio-capture` where group delay is corrected
- [ ] Read ROADMAP section 7

## Scope

### In
- `TranscriptModel` (ingests results, keeps segments), `TranscriptSegment` (id, stable words, tail words, final flag, spans, emit times, `Revision` = the recognizer revision of the last ingested result), stability policy object with tunable parameters
- `TranscriptEventEmitter`: after each ingest, emits one `asr/partial` or `asr/final` event through `IEventSink` per the pipeline-events contract, with `revision` set to the segment's `Revision` (allocation-conscious: reuses the data payload)
- Word-time handling when the engine provides words; segment-span-only fallback (distribute nothing; association uses spans)
- Change notifications for consumers that are cheap to poll (version counters per segment)
- EditMode tests with `FakeRecognizer` scripts

### Out
- Rendering (`captions-anchoring` `task-03-caption-and-panel-rendering`)
- Punctuation/casing restoration (not planned for M1; record in Open Questions if the chosen model lacks it)
- Speaker assignment (`captions-anchoring` `task-04-association-v1`)

## File Ownership

| File | Action | Notes |
|------|--------|-------|
| `SCS-Unity-Project/Assets/SCS/Core/Speech/TranscriptModel.cs` | create | Ingest and segment management |
| `SCS-Unity-Project/Assets/SCS/Core/Speech/TranscriptSegment.cs` | create | Segment state |
| `SCS-Unity-Project/Assets/SCS/Core/Speech/StabilityPolicy.cs` | create | Tunable stability rule |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Speech/TranscriptModelTests.cs` | create | Scripted scenarios |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Speech/TranscriptTimingTests.cs` | create | Capture-time verification, single delay accounting |
| `SCS-Unity-Project/Assets/SCS/Core/Speech/TranscriptEventEmitter.cs` | create | `asr/partial` and `asr/final` through `IEventSink` |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Speech/TranscriptEventEmitterTests.cs` | create | `MemoryEventSink`: event types, keys, `capture_ns`/`emit_ns`, stable-prefix count, `revision` |
| `docs/ai-knowledge/development/transcript-timing.md` | create | KB doc: where each delay is corrected, stability parameters and their provenance (separate from task-03's `asr-bridge.md`, which links to it) |

No `.asmdef` changes: all files are in `SCS.Core` and `SCS.Tests.EditMode`. The end-to-end timing test uses the `audio-capture` resampler (also `SCS.Core`) and `MemoryEventSink` (`SCS.Core`, `timebase-replay`).

### Do NOT Modify

- `SCS-Unity-Project/Assets/SCS/Android/Speech/**`, the engine wrapper (`Assets/Plugins/Android/ScsAsr*/**`), `SCS-Unity-Project/Assets/SCS/Runtime/Speech/SpeechHudFeed.cs`, `docs/ai-knowledge/development/asr-bridge.md` — owned by phase-2/task-03-native-engine-bridge
- Editor backend files (`SCS-Unity-Project/Assets/SCS/Editor/Asr/**`, `SCS-Unity-Project/Assets/SCS/Sensors/Replay/PrecomputedRecognizer.cs`, `SCS-Unity-Project/Assets/SCS/Tests/PlayMode/Speech/**`, `tools/asr/**`) — owned by phase-2/task-05-editor-asr-backend
- Everything task-01 created in `SCS-Unity-Project/Assets/SCS/Core/Speech/` — frozen (contract change protocol only)
- `SCS-Unity-Project/Assets/SCS/Core/Audio/**`, `Core/Telemetry/**` — earlier plans (read only)

## Implementation Steps

### Step 1: What captions need
Show two scripted partial sequences (one growing, one revising a recent word) and what the wearer should see at each step. Explain the stable prefix / tail idea. Alternatives rejected: rendering each partial verbatim (text jumps); waiting for finals only (too slow for conversation); character-level diffing (unstable with subword tokens; word-level is simpler to read).

### Step 2: Segment state
Write `TranscriptSegment`: words (text + optional times), `StableWordCount`, final flag, spans, first-partial and final emit times, `Revision` (the last ingested result's `revision`, never renumbered; contract rule 11). Explain invariants: the stable count never decreases; stable words never change; the final replaces the tail and may only *append* to the stable prefix, never edit it. If an engine's final contradicts the stable prefix, keep the prefix, log the conflict at debug level and count it (a metric for tuning).

### Step 3: Stability policy
Write `StabilityPolicy`: a word becomes stable when it has been unchanged across K consecutive revisions **or** is older than D of audio behind the segment end. K and D are tunable, with defaults taken from the benchmark logs (not invented: record where they came from). Show tests at the boundaries.

### Step 4: Time verification
Take word and segment times from the contract fields only (the producer already converted them with `CaptureTimeAnchors`). Verify, end to end with a synthetic 48 kHz chunk stream whose first-sample timestamps are known, pushed through the real `audio-capture` resampler, task-01's pump and anchors and a `FakeRecognizer`: a word at a known stream offset maps to the expected capture time, and the group delay is subtracted exactly once (one test fails if it is applied twice, another if not at all). This model applies no correction itself. Compute and store per-segment latency terms: first-partial delay (`firstPartialEmit − segmentStart`) and final delay (`finalEmit − segmentEnd`), for later evaluation.

### Step 5: Model and notifications
Write `TranscriptModel`: ingest via `Ingest(in RecognizerResult)`, keep a bounded history of segments (older finals released), expose per-segment version counters so renderers rebuild strings only when something changed. Show how a consumer polls it each frame without allocation.

### Step 5b: Event emitter
Write `TranscriptEventEmitter`: subscribes to the model's per-segment changes and emits `asr/partial` (with `stable_prefix_words`) or `asr/final` (with `end_ns`) through `IEventSink`, `segment_id` and `revision` set, `capture_ns` = segment start, `emit_ns` = the result's `emitted_capture_ns`, `text` always passed (the writer gates it). Show the event for one partial and one final, and explain why emission sits here rather than in the bridge (only the model knows the stable prefix, and both producers, device and Editor, then emit identically).

### Step 6: Tests
Scenarios: growing partials; revision of the last word; revision attempt inside the stable prefix (prefix kept, conflict counted); empty partials; empty final (segment dropped); reset mid-segment; long utterance hitting the engine's max-length endpoint; many segments (history bound); word times absent (span-only). Emitter (`MemoryEventSink` from `timebase-replay` `phase-4/task-08-pipeline-event-log`): one event per ingest with the right stage/type, keys exactly as the pipeline-events contract lists plus `revision`, `capture_ns`/`emit_ns` from the result, `stable_prefix_words` matching the model, `revision` equal to the ingested result's revision (and equal to `TranscriptSegment.Revision`). Run `tools/unity/run-tests.sh EditMode` and report counts.

## Testing

- [ ] EditMode `TranscriptModelTests`, `TranscriptTimingTests` and `TranscriptEventEmitterTests` pass; XML parsed → overview Verification Strategy line 4
- [ ] Existing tests still pass
- [ ] `pre-commit-check` passes
- Test data: scripted `FakeRecognizer` sequences, including sequences shaped like the benchmark's real partial logs (text written by hand, not bystander transcripts)

## Documentation / KB Updates

- [ ] `docs/ai-knowledge/development/transcript-timing.md` written (where each delay is corrected, stability parameters and their provenance); `check-kb-index`
- [ ] TECHNICAL_DESIGN unchanged unless the stability approach contradicts it (then update the Caption presentation paragraph)

## Owner Review Checklist

- [ ] Stable text can never be rewritten, including by a final
- [ ] Group delay corrected in exactly one place (`audio-capture` `task-03-resampler`), named in the KB doc, and verified (not re-applied) here
- [ ] `asr/*` events carry exactly the contract's keys plus the additive `revision`; text gating is left to the writer
- [ ] `TranscriptSegment.Revision` is the recognizer's revision, never renumbered
- [ ] Stability parameters come from observed engine behaviour, with their source recorded
- [ ] No `UnityEngine` reference; no per-frame string building when nothing changed

Questions you should be able to answer:
1. What is the difference between `segmentEndCaptureNs` and `emittedCaptureNs`, and which latency does each give you?
2. What is group delay, and why does it matter when matching words to mouth movement?
3. Why is the stable prefix allowed to grow but never shrink?
4. How would you tune K and D, and what trade-off does each make?
5. Why must the association decision and the shown caption carry the same `revision` as the transcript segment?

## Completion Criteria

- [ ] Transcript model in `SCS.Core` with the stable-prefix invariant enforced and tested
- [ ] Capture-time mapping verified end to end with synthetic offsets; delay correction single-sourced upstream and not re-applied
- [ ] `asr/partial` and `asr/final` events emitted through `IEventSink` and tested
- [ ] Per-segment latency terms stored for evaluation
- [ ] Documentation / KB updates done
- [ ] Changes committed on `task/asr-integration/phase-2/task-04-transcript-model` (owner OK before commit); both reviews (timebase is a risk area)
- [ ] `status.md` updated

### Kill Criteria
- If the chosen engine's partials revise so often that no K/D setting yields a stable prefix earlier than its final (checked on benchmark logs), stop. Captions would only ever show finals; revisit endpoint settings or D6 with the owner.

## Risks, Open Questions, Decisions Needed

- Risk: subword tokens split words differently between partials → stabilize at word level after detokenization.
- Open: punctuation and casing. Provisional: render as the engine outputs; restoration is a later idea, not M1.
- Resolved: per-segment latency terms are exposed on the segment and reach the event log through this task's emitter (`capture_ns`, `emit_ns`, `end_ns`); `m1-evaluation` `task-01-metrics-scripts` computes the distributions.
- Decision needed first: D6; `audio-capture` group-delay convention.

## Conflict Avoidance Notes

- task-03 and task-05 run in the same phase. This task touches only `SCS-Unity-Project/Assets/SCS/Core/Speech/Transcript*.cs` (including `TranscriptEventEmitter.cs`), `StabilityPolicy.cs` and its own test files. Its KB doc is its own file (`transcript-timing.md`), never `asr-bridge.md` (owned by task-03).
