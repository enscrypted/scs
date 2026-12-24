# Task: Recognizer interface, result events and fake

**Plan**: Streaming ASR in the app on the capture timebase (asr-integration)
**Phase**: 1
**Task ID (phase-local)**: task-01
**Task Path**: phase-1/task-01-recognizer-interface
**Depends On**: None within this plan; plans `asr-benchmark` (task-06, D6) and `audio-capture` merged
**Issue**: none
**Milestone**: [M1 One speaker, quiet room](../../../ROADMAP.md#1-product-goal-and-milestones)
**Verification rung required**: 2 (EditMode tests, results XML parsed)
**Revisit before executing**: ⚠ after `asr-benchmark` task-06 (engine/model choice, D6)

What may change after D6:
- Whether `RecognizedWord` timings are filled by the chosen engine (sherpa-onnx streaming transducers expose token timestamps; Moonshine's streaming API to be checked against its API reference)
- Whether `latency.decodeMs` can be measured per chunk or only per result
- The input chunk duration the engine prefers (affects test scripts, not the interface)

## Objective

Define `IStreamingRecognizer`, its input chunk and result event types, and a scripted `FakeRecognizer` in the engine-free `SCS.Core` assembly. Freeze the `recognizer-events` contract so the engine bridge, the transcript model and the Editor backend can all build on it.

## Why it matters

Every later stage that uses speech (transcript model, association, captions, evaluation) talks to this interface, never to an engine. That keeps engine choice reversible (D6, the NPU track) and lets all logic be tested in EditMode without a phone. Carrying capture timestamps in the events is what lets M1 association match words to a face by time (ROADMAP section 2, rule 1).

## Concepts you will learn

- **Streaming vs offline ASR.** An offline recognizer sees a whole utterance and returns one answer. A streaming recognizer consumes audio in small chunks and emits *partial* hypotheses as it goes, then a *final* once it decides the utterance (segment) has ended. Captions need streaming, so text appears while the person is still talking. Links: [sherpa-onnx documentation](https://k2-fsa.github.io/sherpa/onnx/index.html), [Moonshine (project README)](https://github.com/moonshine-ai/moonshine).
- **Transducers (RNN-T) and why partials change.** Streaming Zipformer models are *transducers*: an encoder turns audio frames into features, and a small decoder plus joiner emit tokens frame by frame. Because later audio can change the most likely word sequence, earlier partial text can be revised. Links: [Graves 2012, Sequence Transduction with RNNs](https://arxiv.org/abs/1211.3711), [Zipformer paper](https://arxiv.org/abs/2310.11230).
- **Interface-first design for testability.** Logic depends on a small interface; device, Editor and fake implementations sit behind it. Tests use a deterministic fake that replays a script of results, so they are fast and repeatable. Link: [Unity Test Framework manual](https://docs.unity3d.com/Packages/com.unity.test-framework@1.4/manual/index.html).
- **Producer/consumer queues and polling.** The recognizer's worker thread produces results; Unity's main thread consumes them by calling `TryDequeue` each frame until it returns nothing. This avoids calling into managed code from foreign threads, which IL2CPP restricts. Link: [Unity scripting restrictions (IL2CPP)](https://docs.unity3d.com/6000.0/Documentation/Manual/scripting-restrictions.html).

## Context

- Contract draft: `.plans/asr-integration/contracts/recognizer-events.md` (this task freezes it after resolving its Open Questions with D6's answer).
- Sample types and the clock come from `timebase-replay` (`Assets/SCS/Core/Sensors/`, `Assets/SCS/Core/Time/`); the 16 kHz chunk with its group-delay-corrected first-sample timestamp comes from `audio-capture` tasks 02–04. Read their merged code and KB docs before starting, and reuse their timestamp type (do not define a second one).
- Engine-free assembly: `SCS.Core` has `"noEngineReferences": true` (SCS-Unity-Project/AGENTS.md). Use `System` types only; no `UnityEngine`.
- C# 9 only (AGENTS.md constraint 9): no records for serialized types, no init-only setters. Use `readonly struct` for small immutable event data where it fits; avoid per-frame allocations in `TryDequeue` (constraint 10). A preallocated ring or a `Queue<T>` of structs that the consumer drains is fine.
- Privacy: no `text` in logs above debug (foundations task-04 log facade).

## Before You Start

- [ ] Every task in `Depends On` is `complete` or `adapted` with review `passed` or `waived` on the plan branch (merged)
- [ ] This task's `status.md` is not already `in-progress` or `complete` (if it is, investigate first)
- [ ] `asr-benchmark` task-06 decision (D6) recorded in `RESEARCH.md` / the roadmap decision table; delete the non-chosen engine notes in this file (plan edit)
- [ ] `audio-capture` merged: confirm the type and timestamp of the 16 kHz chunk it produces
- [ ] Read the referenced docs and contracts:
  - `.plans/asr-integration/contracts/recognizer-events.md`
  - `docs/ai-knowledge/` KB docs written by `timebase-replay` and `audio-capture`
  - ROADMAP section 7 (learning-mode execution gates; this task follows them)

## Scope

### In
- `IStreamingRecognizer`, `RecognizerInputChunk`, `RecognizerResult`, `RecognizedWord`, `EngineInfo`, `ResultKind` in `Assets/SCS/Core/Speech/`
- `FakeRecognizer` (scripted, deterministic, honors the contract's behaviour rules)
- EditMode tests for the fake and the contract rules
- Freezing the contract (Open Questions resolved, consumers listed in Reviewed by)

### Out
- Any engine code (task-03, task-05)
- Transcript stability logic (task-04)
- Thread implementation beyond what the fake needs (the fake is synchronous; threading belongs to task-03)

## File Ownership

| File | Action | Notes |
|------|--------|-------|
| `SCS-Unity-Project/Assets/SCS/Core/Speech/IStreamingRecognizer.cs` | create | Interface per contract |
| `SCS-Unity-Project/Assets/SCS/Core/Speech/RecognizerTypes.cs` | create | Chunk, result, word, engine info, kind |
| `SCS-Unity-Project/Assets/SCS/Core/Speech/FakeRecognizer.cs` | create | Scripted fake |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Speech/FakeRecognizerTests.cs` | create | Contract rules |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Speech/RecognizerTypesTests.cs` | create | Time conversion helpers |
| `.plans/asr-integration/contracts/recognizer-events.md` | modify | Resolve Open Questions, freeze |
| `.meta` files for the above | created by import | Never hand-written (constraint 6) |

### Do NOT Modify

- `Assets/SCS/Core/Speech/TranscriptModel*.cs` — owned by phase-2/task-04-transcript-model
- `tools/models/**`, `Assets/SCS/Runtime/Speech/ModelProvisioner.cs` — owned by phase-1/task-02-model-provisioning (same phase)
- `Assets/SCS/Core/Sensors/**`, `Assets/SCS/Core/Time/**`, `Assets/SCS/Core/Audio/**` — earlier plans; read only (if a change is needed, escalate)

## Implementation Steps

### Step 1: Walk through the contract
Explain the contract to the owner: chunk in, result events out, capture timebase, segments and revisions, polling. Show two example event sequences (happy path, dropped audio). Alternatives rejected: delta events (consumers must rebuild state, which is error-prone); callbacks per result (IL2CPP and threading constraints); timestamps in seconds as `double` (precision loss at boot-time nanosecond magnitudes; use the `timebase-replay` timestamp type).

### Step 2: Types
Write `RecognizerTypes.cs`: chunk, word, result, engine info, plus a helper that converts a sample index within a chunk to capture nanoseconds (`first + index * 1_000_000_000 / 16000`, integer arithmetic, documented rounding). Show the struct layout and explain why `text` is the full hypothesis. Alternative rejected: a class hierarchy for partial/final (one type plus a kind flag is simpler to log and serialize).

### Step 3: Interface
Write `IStreamingRecognizer` (`Start`, `Accept`, `Flush`, `Reset`, `TryDequeue(out RecognizerResult)`, `Stop`, `QueuedChunks`). Explain the non-blocking contract and why `TryDequeue` uses an `out` parameter (no allocation, no nulls for structs).

### Step 4: FakeRecognizer
Implement the scripted fake: the script lists, for each result, the segment, kind, text and which chunk sequence triggers it. Times are derived from the chunks received, so tests exercise real time conversion. It implements gap handling (requirement 7) and reset semantics (requirement 3). Show how a test script reads.

### Step 5: Tests
EditMode tests: revisions strictly increase; exactly one final per segment unless reset; reset discards the segment; a sequence gap finalizes the segment; empty partial and empty final; word bounds inside the segment span; sample-index to nanosecond conversion at chunk boundaries and for large timestamps (no overflow). Run `tools/unity/run-tests.sh EditMode` and show the parsed counts.

### Step 6: Freeze the contract
Resolve the contract's Open Questions with D6's facts (word timings yes/no for the chosen engine; queue capacity rule deferred to task-03 with a recorded provisional value). List consuming tasks under Reviewed by and set status `frozen` (manage-contracts freeze rules). Show the diff.

## Testing

- [ ] EditMode: `FakeRecognizerTests`, `RecognizerTypesTests` pass; results XML parsed (`total > 0`, `failed = 0`) → overview Verification Strategy line 1
- [ ] Existing tests still pass
- [ ] Rung 1: batchmode import/compile log clean (`error CS` absent)
- [ ] `pre-commit-check` passes
- Test data: scripted results only (no audio, no recordings)

## Documentation / KB Updates

- [ ] No standalone KB doc yet; the ASR KB doc is written in task-03 (bridge) and covers the interface. State "No KB/doc updates required" in status.md if nothing else changed
- [ ] Contract updated and frozen
- [ ] If KB files change, run `check-kb-index`

## Owner Review Checklist

- [ ] Does every time field use the shared capture-time type from `timebase-replay`?
- [ ] Is `Accept` truly non-blocking in the interface's documentation?
- [ ] Does the fake honour every behaviour rule in the contract?
- [ ] No `UnityEngine` reference in `SCS.Core`; no allocation in `TryDequeue`

Questions you should be able to answer:
1. Why does a streaming recognizer revise its partial text, and why must consumers not assume each partial extends the previous one?
2. How is a word's capture time computed from the engine's output, and where would a resampler delay be accounted for?
3. Why does SCS poll for results instead of receiving callbacks?
4. What happens to a segment when audio is dropped?

## Completion Criteria

- [ ] Interface, types and fake exist in `SCS.Core` and compile in batchmode
- [ ] EditMode tests cover contract requirements 3–7 and 10 and pass (counts reported)
- [ ] Contract `recognizer-events` frozen, with consumers listed
- [ ] Documentation / KB updates done or explicitly not needed
- [ ] Changes committed on `task/asr-integration/phase-1/task-01-recognizer-interface` (owner OK before commit)
- [ ] `status.md` updated

### Kill Criteria
- None specific to this block; it is pure design. If D6 picks an engine whose output cannot be mapped to capture time at all (no stream-relative timing of any kind), stop and escalate: association depends on it.

## Risks, Open Questions, Decisions Needed

- Risk: over-designing for engines not chosen. Mitigation: keep only what the contract needs; optional fields stay optional.
- Open: per-word confidence. Provisional: optional, never synthesized.
- Decision needed first: D6 (engine/model), from `asr-benchmark` task-06.

## Conflict Avoidance Notes

- task-02 runs in the same phase and touches only `tools/models/`, `Assets/SCS/Runtime/Speech/ModelProvisioner.cs` and `.gitignore`; no overlap.
