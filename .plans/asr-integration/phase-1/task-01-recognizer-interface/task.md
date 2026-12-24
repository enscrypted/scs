# Task: Recognizer interface, capture-time anchors, audio pump and fake

**Plan**: Streaming ASR in the app on the capture timebase (asr-integration)
**Phase**: 1
**Task ID (phase-local)**: task-01
**Task Path**: phase-1/task-01-recognizer-interface
**Depends On**: None within this plan; plans `asr-benchmark` (`phase-4/task-06-engine-decision`, D6), `audio-capture` and `timebase-replay` merged
**Issue**: none
**Milestone**: [M1 One speaker, quiet room](../../../ROADMAP.md#1-product-goal-and-milestones)
**Verification rung required**: 2 (EditMode tests, results XML parsed)
**Revisit before executing**: ⚠ after `asr-benchmark` `phase-4/task-06-engine-decision` (engine/model choice, D6) and after `audio-capture` merges (actual resampler output type and VAD segment type)

What may change after D6:
- Whether `RecognizedWord` timings are filled by the chosen engine (sherpa-onnx streaming transducers expose token timestamps; Moonshine's streaming API to be checked against its API reference)
- Whether `latency.decodeMs` can be measured per chunk or only per result
- The input chunk duration the engine prefers (affects test scripts and the pump's re-chunking, not the interface)
- The names of the 16 kHz chunk type and the VAD segment type `audio-capture` actually merged (`task-03-resampler`, `task-04-levels-and-vad`); the pump adapts to them

## Objective

Define, in the engine-free `SCS.Core` assembly, everything every recognizer and every caller shares: `IStreamingRecognizer` with its input chunk, result event and `RecognizerStats` types; `CaptureTimeAnchors`, which converts an engine's stream sample offsets into capture time; `AudioToRecognizerPump`, which turns the `audio-capture` pipeline's 16 kHz chunks and VAD segments into recognizer input (setting `sequence`, `stream_first_sample` and `vad_speech`); a tiny `RecognizerRegistry` through which platform implementations register themselves; and a scripted `FakeRecognizer`. Freeze the `recognizer-events` contract so the engine bridge, the transcript model and the Editor backend (all phase 2, in parallel) build on the same pieces.

## Why it matters

Every later stage that uses speech (transcript model, association, captions, evaluation) talks to this interface, never to an engine. That keeps engine choice reversible (D6, the NPU track) and lets all logic be tested in EditMode without a phone. Carrying capture timestamps in the events is what lets M1 association match words to a face by time (ROADMAP section 2, rule 1).

## Concepts you will learn

- **Streaming vs offline ASR.** An offline recognizer sees a whole utterance and returns one answer. A streaming recognizer consumes audio in small chunks and emits *partial* hypotheses as it goes, then a *final* once it decides the utterance (segment) has ended. Captions need streaming, so text appears while the person is still talking. Links: [sherpa-onnx documentation](https://k2-fsa.github.io/sherpa/onnx/index.html), [Moonshine (project README)](https://github.com/moonshine-ai/moonshine).
- **Transducers (RNN-T) and why partials change.** Streaming Zipformer models are *transducers*: an encoder turns audio frames into features, and a small decoder plus joiner emit tokens frame by frame. Because later audio can change the most likely word sequence, earlier partial text can be revised. Links: [Graves 2012, Sequence Transduction with RNNs](https://arxiv.org/abs/1211.3711), [Zipformer paper](https://arxiv.org/abs/2310.11230).
- **Interface-first design for testability.** Logic depends on a small interface; device, Editor and fake implementations sit behind it. Tests use a deterministic fake that replays a script of results, so they are fast and repeatable. Link: [Unity Test Framework manual](https://docs.unity3d.com/Packages/com.unity.test-framework@1.4/manual/index.html).
- **Anchoring times per chunk instead of one running clock.** Counting samples from the start of a stream and dividing by 16000 assumes the audio clock runs at exactly 16 kHz forever, with no gaps. Real capture clocks drift slightly against `CLOCK_BOOTTIME`, and drops happen. Keeping each chunk's own measured first-sample time (an *anchor*) and converting offsets relative to the nearest anchor keeps word times on the shared clock for any session length. Link: [Android AudioTimestamp](https://developer.android.com/reference/android/media/AudioTimestamp).
- **Producer/consumer queues and polling.** The recognizer's worker thread produces results; Unity's main thread consumes them by calling `TryDequeue` each frame until it returns nothing. This avoids calling into managed code from foreign threads, which IL2CPP restricts. Link: [Unity scripting restrictions (IL2CPP)](https://docs.unity3d.com/6000.0/Documentation/Manual/scripting-restrictions.html).

## Context

- Contract draft: `.plans/asr-integration/contracts/recognizer-events.md` (this task freezes it after resolving its Open Questions with D6's answer).
- Sample types and the clock come from `timebase-replay` (`SCS-Unity-Project/Assets/SCS/Core/Sensors/`, `SCS-Unity-Project/Assets/SCS/Core/Time/`; contract `timebase-replay/contracts/sensor-samples.md`, including the chunk `discontinuity` flag). The 16 kHz mono chunk with its group-delay-corrected first-sample timestamp comes from `audio-capture` `task-03-resampler` (the single place the group delay is corrected), and speech regions from `task-04-levels-and-vad`. Read their merged code and KB docs before starting, and reuse their timestamp representation (`long` nanoseconds; do not define a second one).
- **Why the pump lives here.** The pump, anchors and registry are pure logic that the device bridge (task-03), the Editor backend (task-05) and the load test (task-06) all reuse. Placing them in phase 1 keeps the three phase-2 tasks independent (no shared files, no extra dependency), and `captions-anchoring` `task-05-m1-pipeline-wiring` reuses the pump unchanged.
- **Assembly direction** (ROADMAP section 2): everything here is `SCS.Core`. `SCS.Android` and `SCS.Editor` register implementations in `RecognizerRegistry`; `SCS.Runtime` (the composition root) asks the registry for one. Nothing in `SCS.Runtime` references `SCS.Editor`.
- Engine-free assembly: `SCS.Core` has `"noEngineReferences": true` (SCS-Unity-Project/AGENTS.md). Use `System` types only; no `UnityEngine`.
- C# 9 only (AGENTS.md constraint 9): no records for serialized types, no init-only setters. Use `readonly struct` for small immutable event data where it fits; avoid per-frame allocations in `TryDequeue` (constraint 10). A preallocated ring or a `Queue<T>` of structs that the consumer drains is fine.
- Privacy: no `text` in logs above debug (`foundations` `phase-2/task-04-logging-and-session-info` log facade).

## Before You Start

- [ ] Every task in `Depends On` is `complete` or `adapted` with review `passed` or `waived` on the plan branch (merged)
- [ ] This task's `status.md` is not already `in-progress` or `complete` (if it is, investigate first)
- [ ] `asr-benchmark` `phase-4/task-06-engine-decision` decision (D6) recorded in `RESEARCH.md` / the roadmap decision table; delete the non-chosen engine notes in this file (plan edit)
- [ ] `audio-capture` merged: confirm the type and timestamp of the 16 kHz chunk the resampler produces, how a discontinuity is flagged, and the VAD segment type
- [ ] Read the referenced docs and contracts:
  - `.plans/asr-integration/contracts/recognizer-events.md`
  - `docs/ai-knowledge/` KB docs written by `timebase-replay` and `audio-capture`
  - ROADMAP section 7 (learning-mode execution gates; this task follows them)

## Scope

### In
- `IStreamingRecognizer`, `RecognizerInputChunk`, `RecognizerResult`, `RecognizedWord`, `EngineInfo`, `ResultKind`, `RecognizerStats` in `SCS-Unity-Project/Assets/SCS/Core/Speech/`
- `CaptureTimeAnchors` (bounded anchor table, offset → capture ns, pruning, clamping counter)
- `AudioToRecognizerPump` (16 kHz chunks + VAD state → `RecognizerInputChunk`: copies samples into a pooled buffer, sets `vad_speech` by overlap with open/closed VAD speech regions, assigns `sequence` with a skip on discontinuity or detected sample gap, assigns `stream_first_sample` as a contiguous count of every sample it has emitted (the one input index space every recognizer reports offsets in; contract rule 2), optional re-chunking to the engine's preferred chunk duration; no allocation per chunk)
- `RecognizerRegistry` (register/create by name, e.g. `"android"`, `"editor-native"`, `"precomputed"`, `"fake"`; a handful of lines)
- `FakeRecognizer` (scripted, deterministic, honors the contract's behaviour rules, uses `CaptureTimeAnchors`, implements `GetStats`, and can be scripted to drop a queued chunk so the drop rules can be tested without a device)
- EditMode tests for all of the above and the contract rules
- Freezing the contract (Open Questions resolved, consumers listed in Reviewed by)

### Out
- Any engine code (task-03, task-05)
- Transcript stability logic (task-04)
- Thread implementation beyond what the fake needs (the fake is synchronous; threading belongs to task-03)

## File Ownership

| File | Action | Notes |
|------|--------|-------|
| `SCS-Unity-Project/Assets/SCS/Core/Speech/IStreamingRecognizer.cs` | create | Interface per contract |
| `SCS-Unity-Project/Assets/SCS/Core/Speech/RecognizerTypes.cs` | create | Chunk, result, word, engine info, kind, `RecognizerStats` |
| `SCS-Unity-Project/Assets/SCS/Core/Speech/CaptureTimeAnchors.cs` | create | Offset → capture ns per contract rule 2 |
| `SCS-Unity-Project/Assets/SCS/Core/Speech/AudioToRecognizerPump.cs` | create | Chunks + VAD → recognizer input |
| `SCS-Unity-Project/Assets/SCS/Core/Speech/RecognizerRegistry.cs` | create | Platform implementations register; composition root creates |
| `SCS-Unity-Project/Assets/SCS/Core/Speech/FakeRecognizer.cs` | create | Scripted fake |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Speech/FakeRecognizerTests.cs` | create | Contract rules |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Speech/RecognizerTypesTests.cs` | create | Type invariants |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Speech/CaptureTimeAnchorsTests.cs` | create | Nominal and non-nominal spacing, gaps, clamping, pruning, large values |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Speech/AudioToRecognizerPumpTests.cs` | create | `sequence`, `vad_speech`, discontinuity, re-chunking, no allocation |
| `.plans/asr-integration/contracts/recognizer-events.md` | modify | Resolve Open Questions, freeze |
| `.meta` files for the above | created by import | Never hand-written (constraint 6) |

No `.asmdef` changes: every file is in `SCS.Core` or in `SCS.Tests.EditMode`, which already references `SCS.Core` (`foundations` `phase-1/task-01-test-infrastructure`).

### Do NOT Modify

- `SCS-Unity-Project/Assets/SCS/Core/Speech/TranscriptModel*.cs`, `TranscriptEventEmitter.cs` — owned by phase-2/task-04-transcript-model
- `tools/models/**`, `SCS-Unity-Project/Assets/SCS/Runtime/Models/ModelProvisioner.cs`, `SCS-Unity-Project/Assets/SCS/Core/Models/**`, `RESEARCH.md`, `.gitignore` — owned by phase-1/task-02-model-provisioning (same phase)
- `SCS-Unity-Project/Assets/SCS/Core/Sensors/**`, `Core/Time/**`, `Core/Audio/**`, `Core/Telemetry/**` — earlier plans; read only (if a change is needed, escalate)

## Implementation Steps

### Step 1: Walk through the contract
Explain the contract to the owner: chunk in, result events out, capture timebase, segments and revisions, polling, anchors, pump. Show two example event sequences (happy path, dropped audio). Alternatives rejected: delta events (consumers must rebuild state, which is error-prone); callbacks per result (IL2CPP and threading constraints); timestamps in seconds as `double` (precision loss at boot-time nanosecond magnitudes; use the `timebase-replay` `long` nanoseconds); one linear stream clock (`first + sampleIndex/16000`), rejected because it drifts against `CLOCK_BOOTTIME` and breaks after a dropped chunk.

### Step 2: Types
Write `RecognizerTypes.cs`: chunk (with `StreamFirstSample`), word, result, engine info, `RecognizerStats` (queued chunks, dropped chunks, behind ns, clamped offsets, gaps; all `long`/`int` counters that never decrease except the queue depth and `BehindNs`). Show the struct layout and explain why `text` is the full hypothesis and why the stats are a struct read with `out` (no allocation, safe to read every frame). Alternative rejected: a class hierarchy for partial/final (one type plus a kind flag is simpler to log and serialize).

### Step 2b: CaptureTimeAnchors
Write the anchor table: `Add(sequence, streamFirstSample, sampleCount, firstSampleCaptureNs)` per accepted chunk, `ToCaptureNs(streamSampleOffset)` (binary search over a preallocated ring; `first + (offset - streamFirst) * 1_000_000_000 / 16000` in integer arithmetic with documented rounding), `PruneBefore(streamSampleOffset)`, and a clamp counter for offsets outside the table. Show why the result follows the measured chunk timestamps even when consecutive chunks are not exactly `n/16000` s apart. Alternative rejected: storing one start time and a drift-corrected rate (still a model of the clock; the anchors are the measurement).

### Step 3: Interface
Write `IStreamingRecognizer` (`Start`, `Accept`, `Flush`, `Reset`, `TryDequeue(out RecognizerResult)`, `GetStats(out RecognizerStats)`, `Stop`). Explain the non-blocking contract and why `TryDequeue` and `GetStats` use `out` parameters (no allocation, no nulls for structs). `AsrQueueReporter` (phase-3/task-06) and the HUD feed (phase-2/task-03) read load only through `GetStats`. Add `RecognizerRegistry` (static `Register(string name, Func<IStreamingRecognizer> factory)`, `TryCreate(string name, out IStreamingRecognizer)`; the delegate is registered once at load time, not per frame). Explain how `SCS.Android` (via `[RuntimeInitializeOnLoadMethod]`) and the Editor backend (via `[InitializeOnLoad]`) register, so the composition root never references either assembly.

### Step 3b: AudioToRecognizerPump
Write the pump: `Push(in AudioChunk chunk16k)` (the resampler's output type) and `OnVadSegment(...)`/VAD state input, `Pump(IStreamingRecognizer target)` that forwards ready chunks. It copies samples into pooled buffers, sets `vad_speech` when the chunk overlaps a speech region (open regions count), assigns `sequence` (+1 per chunk, +2 when the upstream chunk is flagged `discontinuity` or its first sample is not contiguous with the previous chunk's end beyond a documented tolerance), assigns `stream_first_sample` (the running total of samples the pump has emitted; it does **not** skip on a gap, because it indexes emitted samples, not time), and optionally re-chunks to the engine's preferred duration (each output chunk takes its first-sample time from the input chunk it starts in). Show the code and point out every place an allocation could happen.

### Step 4: FakeRecognizer
Implement the scripted fake: the script lists, for each result, the segment, kind, text, word offsets (in the engine's own segment-relative units, so the fake exercises the same rebasing on the segment base that real wrappers do; contract rule 2) and which chunk sequence triggers it. Times are derived from the chunks received through `CaptureTimeAnchors`, so tests exercise real time conversion. It implements gap handling (requirement 7), drop handling (requirement 8: a scripted "drop chunk N" counts it in `GetStats` and is handled as a gap), reset semantics (requirement 3) and `GetStats`. Show how a test script reads.

### Step 5: Tests
EditMode tests: revisions strictly increase; exactly one final per segment unless reset; reset discards the segment; a sequence gap finalizes the segment; empty partial and empty final; word bounds inside the segment span. **Drop conformance**: feed chunks 60–62, script the fake to drop 61, then emit a word at a known segment-relative offset in chunk 62; assert the segment open before the drop was finalized, `GetStats` shows one drop and one gap, and the word's capture time equals chunk 62's anchor plus the offset (it must not be shifted by the dropped chunk's 100 ms); a further word several chunks later is also unshifted. `CaptureTimeAnchors`: conversion at chunk boundaries, with chunks spaced slightly off nominal (the result must follow each chunk's own timestamp), across a gap, clamping outside the table, pruning, large boot-time values (no overflow). Pump: `sequence` increments by one, skips on a flagged discontinuity and on a detected sample gap; `stream_first_sample` is contiguous across emitted chunks (including across a gap); `vad_speech` true only for chunks overlapping a speech region; re-chunking keeps first-sample times and stream indices correct; no GC allocation per `Push`/`Pump` after warm-up (use the Test Framework's allocation constraint if 1.6.0 provides it, otherwise `GC.GetAllocatedBytesForCurrentThread` deltas). Run `tools/unity/run-tests.sh EditMode` and show the parsed counts.

### Step 6: Freeze the contract
Resolve the contract's two remaining Open Questions with D6's facts (word timings yes/no for the chosen engine; anchor-table bound from the engine's maximum utterance length), so the Open Questions section is empty (the queue-capacity rule was settled during planning: implementation-defined, documented per producer, drops counted). List consuming tasks under Reviewed by and set status `frozen` (manage-contracts freeze rules). Show the diff.

## Testing

- [ ] EditMode: `FakeRecognizerTests`, `RecognizerTypesTests`, `CaptureTimeAnchorsTests`, `AudioToRecognizerPumpTests` pass; results XML parsed (`total > 0`, `failed = 0`) → overview Verification Strategy line 1
- [ ] Existing tests still pass
- [ ] Rung 1: batchmode import/compile log clean (`error CS` absent)
- [ ] `pre-commit-check` passes
- Test data: scripted results and synthetic sample buffers only (no audio recordings)

## Documentation / KB Updates

- [ ] No standalone KB doc yet; the ASR KB doc is written in task-03 (bridge) and covers the interface. State "No KB/doc updates required" in status.md if nothing else changed
- [ ] Contract updated and frozen
- [ ] If KB files change, run `check-kb-index`

## Owner Review Checklist

- [ ] Does every time field use the shared capture-time representation from `timebase-replay`?
- [ ] Does `CaptureTimeAnchors` follow each chunk's measured timestamp rather than a running sample count?
- [ ] Does the pump make `sequence` jump only when audio is actually missing, while `stream_first_sample` stays contiguous?
- [ ] After a chunk is dropped inside the recognizer, do later word times stay unshifted (drop conformance test)?
- [ ] Is `Accept` truly non-blocking in the interface's documentation?
- [ ] Does the fake honour every behaviour rule in the contract?
- [ ] No `UnityEngine` reference in `SCS.Core`; no allocation in `TryDequeue`

Questions you should be able to answer:
1. Why does a streaming recognizer revise its partial text, and why must consumers not assume each partial extends the previous one?
2. How is a word's capture time computed from the engine's output (anchors), and where is the resampler delay accounted for (and why only there)?
3. Why does SCS poll for results instead of receiving callbacks?
4. What happens to a segment when audio is dropped, and which component notices first? Why does the pump, not the Java worker, own the input sample index?
5. Why does `SCS.Runtime` ask a registry for a recognizer instead of referencing the Android or Editor implementation?

## Completion Criteria

- [ ] Interface, types, anchors, pump, registry and fake exist in `SCS.Core` and compile in batchmode
- [ ] EditMode tests cover contract requirements 2–8, 10 and 11, the drop conformance case and the pump rules, and pass (counts reported)
- [ ] Contract `recognizer-events` frozen, with consumers listed
- [ ] Documentation / KB updates done or explicitly not needed
- [ ] Changes committed on `task/asr-integration/phase-1/task-01-recognizer-interface` (owner OK before commit)
- [ ] `status.md` updated

### Kill Criteria
- None specific to this block; it is pure design. If D6 picks an engine whose output cannot be mapped to capture time at all (no stream-relative timing of any kind), stop and escalate: association depends on it.

## Risks, Open Questions, Decisions Needed

- Risk: over-designing for engines not chosen. Mitigation: keep only what the contract needs; optional fields stay optional.
- Open: per-word confidence. Provisional: optional, never synthesized.
- Decision needed first: D6 (engine/model), from `asr-benchmark` `phase-4/task-06-engine-decision`.

## Conflict Avoidance Notes

- task-02 runs in the same phase and touches only `tools/models/`, `SCS-Unity-Project/Assets/SCS/Runtime/Models/`, `SCS-Unity-Project/Assets/SCS/Core/Models/`, `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Models/`, `RESEARCH.md`, `DEV_SETUP.md` and `.gitignore`; no overlap.
