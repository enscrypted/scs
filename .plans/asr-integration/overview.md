# Plan: Streaming ASR in the app on the capture timebase

**Status**: not-started
**Type**: technical
**Created**: 2026-12-24
**Target Date**: none
**Issue**: none
**Base branch**: master
**Plan branch**: plan/asr-integration
**Unattended**: not checked
**Roadmap**: [ROADMAP](../ROADMAP.md) — milestone M1 (one speaker, quiet room)

> **⚠ Engine-dependent plan.** The engine and model are chosen in `asr-benchmark` task-06 (decision D6). Every block below is written engine-agnostic, with the two candidates (sherpa-onnx streaming Zipformer, Moonshine streaming) as concrete branches where they differ. Re-read each block marked ⚠ after D6 and delete the branch that was not chosen before executing it (a plan edit, not a defect).

## Outcome

**Before**: Speech recognition exists only in the standalone benchmark app (`asr-benchmark`). The SCS app captures timestamped 16 kHz audio (`audio-capture`) but turns none of it into text, and nothing maps recognized words back onto the capture clock that video and pose use.
**After**: The SCS app runs the chosen streaming offline recognizer on the phone, on its own worker thread. Partial and final text reaches Unity through one engine-agnostic interface. Every segment (and word, where the engine provides timings) carries a capture-time span on the shared `CLOCK_BOOTTIME` timebase. The same logic runs in the Editor against replayed sessions. Latency and thermals under full load (glasses session, Eye camera, stereo render, audio, ASR) are measured on the device.
**Measure**: Device logs and the debug HUD show live text on the glasses. EditMode and PlayMode results XML show the transcript-model and replay tests passing. `docs/measurements/asr-load-{date}.md` records first-partial and final latency distributions, RTF, frame timing and thermal status under full load.
**Hypothesis**: Running decode behind a narrow, timestamped interface with polling (not native callbacks) keeps Unity's frame loop safe. Carrying capture timestamps through resampling and chunking is what later lets association match words to faces by time.

## Objective

Integrate the benchmark-selected streaming ASR engine into the SCS app behind `IStreamingRecognizer`. Provision its model offline, map its output onto the capture timebase, make it testable in the Editor, and measure it under the full M1 load on the S25.

## Scope

### In Scope
- `IStreamingRecognizer`, its result events and a scripted `FakeRecognizer` in `SCS.Core`, plus the cross-plan contract `contracts/recognizer-events.md`
- Model provisioning: pinned downloads with SHA-256 checks, license files beside the models, and a first-run copy from StreamingAssets to `persistentDataPath`
- The Android library `ScsAsr.androidlib` wrapping the chosen engine AAR on a worker thread, and its C# bridge with an Editor stub
- The transcript model: partial → stable prefix → final, word and segment times on capture time including resampler delay
- An Editor ASR backend for replay tests (decision D9) or the precomputed-transcript fallback
- A full-load device test with latency, RTF, frame-timing and thermal distributions

### Out of Scope
- Choosing the engine or model: decided in `asr-benchmark` task-06 (D6)
- VAD design: `audio-capture` task-04 (D7). This plan consumes the VAD's output; if D7 moves to Silero via the engine, that change is recorded there.
- Caption rendering and layout: `captions-anchoring`
- Speaker association: `captions-anchoring` task-04
- NPU acceleration: the `npu-acceleration` track after M1
- Translation and non-English models: after the demo (ROADMAP section 1)
- The pipeline event log and the metrics scripts: `m1-evaluation`. Task-06 uses them if merged, otherwise minimal logging.

## Kill Criteria

<!-- Record a trip as "Tripped: {criterion} — {date}". -->
- Under full load (task-06), the recognizer falls behind real time (the input queue grows without bound, i.e. sustained RTF ≥ 1 including queueing) for both the chosen configuration and the next smaller model or thread setting. Stop and revisit with the owner: NPU track, a different engine from D6, or a lighter vision/render load.
- Under full load, first-partial or final latency exceeds the owner-set M1 threshold, which is recorded in task-06 *before* measuring, at the median for the chosen and the next smaller configuration. Stop and decide with the owner whether to change the model, the engine or the M1 target.
- The engine cannot coexist in one APK with the XREAL SDK: unresolvable native-library conflicts (`libc++_shared.so`, ONNX Runtime versions) after trying single-copy packaging (task-03). Fall back to the other D6 candidate or isolate the engine in a separate process, as an owner decision.

## Verification Strategy

- Interface, fake and contract compile and behave as specified → EditMode tests (task-01), results XML parsed with `total > 0`, `failed = 0`
- Models are pinned, verified and provisioned offline → `fetch-models.sh` checksum run and a negative test with a corrupted file (task-02); device log showing the copy and the version check on first run and skipped on second run (rung 4)
- Live recognition works on the device without blocking Unity → device run with live text in the debug HUD, logcat showing worker-thread decode and a non-growing queue, one `libc++_shared.so` in the APK (`unzip -l`) (task-03, rung 4); both reviews (native interop and threading are risk areas)
- Partial/final handling never rewrites stable text and maps times correctly → EditMode tests with scripted `FakeRecognizer` sequences and synthetic delay cases (task-04)
- Replay works in the Editor → PlayMode replay test on a licensed or synthetic session asserting text with plausible capture times (task-05, rung 3)
- Behaviour under full M1 load is known → `docs/measurements/asr-load-{date}.md` with constraint-2 metadata and distributions; owner confirms the glasses view stayed fluid (task-06, rungs 4–5)
- Licensing → each model's and library's license recorded in `RESEARCH.md` before it is added (tasks 02, 03, 05), reviewed by the cross-agent reviewer
- Fresh reviewer: pending (planning PR review)

## Phases

| Phase | Name | Tasks | Dependencies | Description |
|-------|------|-------|--------------|-------------|
| 1 | Interface and models | task-01, task-02 | `asr-benchmark`, `audio-capture` merged | Engine-agnostic interface and fake; offline model provisioning |
| 2 | Engine, transcript, Editor backend | task-03, task-04, task-05 | Phase 1 | Native bridge on device; transcript model on capture time; Editor replay backend |
| 3 | Load test | task-06 | task-03, task-04 | Full-load measurement on the S25 |

## Task Summary

| Task Path | Title | Phase | Depends On | Blocks |
|-----------|-------|-------|------------|--------|
| phase-1/task-01-recognizer-interface | Recognizer interface, result events and fake | 1 | — (plan deps: `asr-benchmark`, `audio-capture`) | — |
| phase-1/task-02-model-provisioning | Offline model provisioning | 1 | — (plan deps: `asr-benchmark` task-06) | — |
| phase-2/task-03-native-engine-bridge | Native engine bridge on a worker thread | 2 | phase-1/task-01-recognizer-interface, phase-1/task-02-model-provisioning | — |
| phase-2/task-04-transcript-model | Transcript model on the capture timebase | 2 | phase-1/task-01-recognizer-interface | — |
| phase-2/task-05-editor-asr-backend | Editor ASR backend for replay tests | 2 | phase-1/task-01-recognizer-interface, phase-1/task-02-model-provisioning | — |
| phase-3/task-06-device-load-test | Full-load device test | 3 | phase-2/task-03-native-engine-bridge, phase-2/task-04-transcript-model | — |

## Branch Convention

Plan branch: `plan/asr-integration`, cut from `origin/master` when this plan starts (ROADMAP section 7, delivery mechanics). It holds these plan files and every merged task. Task branches: `task/asr-integration/{task-path}`, cut from the plan branch tip and merged back (`--no-ff`) after review, with the owner's OK. One PR, plan branch → master, at completion (plan-lifecycle.md sections 6 and 8).

## Contract References

| Contract | Purpose | Status | Consumed By |
|----------|---------|--------|-------------|
| `contracts/recognizer-events.md` | Shape and behaviour of recognizer input chunks and result events on the capture timebase | draft | phase-2/task-03 (produces), phase-2/task-04 (reads), phase-2/task-05 (produces), `captions-anchoring` task-04 (reads), `m1-evaluation` task-01 (reads) |

## Key Files

| File/Directory | Relevance |
|----------------|-----------|
| `Assets/SCS/Core/Speech/` | Interface, events, fake, transcript model (created here) |
| `Assets/Plugins/Android/ScsAsr.androidlib/` | Engine wrapper Android library (created here) |
| `Assets/SCS/Android/Speech/` | C# bridge + Editor stub (created here) |
| `Assets/SCS/Editor/Asr/` or `Assets/Plugins/Editor/AsrNative/` | Editor-only native backend (task-05; binaries gitignored) |
| `tools/models/` | `fetch-models.sh`, model manifest with URLs and SHA-256 |
| `tools/asr/` | Fallback `transcribe_session.py` (task-05) |
| `Assets/SCS/Core/Sensors/` (from `timebase-replay`) | Sample types and `AudioChunk` timestamps consumed here |
| `Assets/SCS/Core/Audio/` (from `audio-capture`) | Resampler (group delay) and VAD consumed here |
| `Assets/SCS/Runtime/` debug HUD (from `foundations` task-04) | Live text display on the glasses |
| `RESEARCH.md` | License records for the engine, runtime and model |
| `docs/measurements/` | Load-test results (task-06) |

## Defects

| Defect Task | Title | Severity | Found During | Blocks |
|-------------|-------|----------|--------------|--------|

## Open Questions

- Which engine and model? — provisional: whichever `asr-benchmark` task-06 picks. Both branches are written into the tasks.
- Does the chosen engine expose per-word timestamps in streaming mode? — provisional: sherpa-onnx streaming transducer results carry token timestamps. Moonshine's streaming API is to be checked at task-01 against its API reference. The interface makes word timings optional and always provides a segment span.
- Can the engine's native libraries share one `libc++_shared.so` and one ONNX Runtime with XREAL's AARs? — provisional: yes with Gradle `jniLibs` packaging rules; verified in task-03 (kill criterion 3 otherwise).
- Does a macOS arm64 build of the engine load in the Unity Editor (IL2CPP is not involved in the Editor; Mono P/Invoke)? — provisional: sherpa-onnx publishes an `osx-arm64` NuGet runtime (2.0.4, checked 2026-12-24); Moonshine publishes a macOS library (README, checked 2026-12-24). Fallback: precomputed transcripts (task-05).
- Is the owner-set M1 latency threshold known before task-06? — provisional: the owner sets it at the start of task-06 from observed conversational use (TECHNICAL_DESIGN "Performance and acceptance"). It is recorded in the measurement file before any run.

## Decisions

| Date | Decision | Reason |
|------|----------|--------|
| 2026-12-24 | Results reach C# by polling a queue each frame, not by native or `AndroidJavaProxy` callbacks per result | IL2CPP cannot marshal closure-capturing callbacks; polling keeps all Unity work on the main thread and allocation-free in `Update` (AGENTS.md constraint 10) |
| 2026-12-24 | Word timings optional in the interface; segment capture-time span mandatory | The candidates differ in timing support; association needs at least segment spans |

## Risks

- Native-library conflicts between the engine AAR and XREAL's AARs (`libc++_shared.so`, duplicate ONNX Runtime) — single-copy packaging check in task-03; kill criterion 3
- Decode contending with render and vision for CPU, so latency grows under load — measured in task-06; thread-count and model-size levers; NPU track
- JNI overhead or allocations per audio chunk — batch chunks, reuse direct `ByteBuffer`/arrays, measured with the Unity Profiler in task-03
- Silent clock errors (resampler delay, chunk offsets) misplace words in time — explicit delay accounting and synthetic-offset tests in task-04
- Model and runtime license terms — recorded before adding (Apache-2.0 for sherpa-onnx and the LibriSpeech Zipformer models; MIT for Moonshine English models, per RESEARCH.md; re-verify at execution)
- APK size grows by the model — record the size delta in task-02/03; model files are never committed

## Success Criteria

- [ ] `IStreamingRecognizer`, result events and `FakeRecognizer` exist in `SCS.Core` with passing EditMode tests; contract `recognizer-events` frozen before task-03/04/05 build on it
- [ ] Models download with checksum verification and are copied to `persistentDataPath` on first run with a version check; licenses recorded in `RESEARCH.md`
- [ ] Live text from the chosen engine appears in the glasses debug HUD with decode on a worker thread, a bounded queue and exactly one `libc++_shared.so` in the APK
- [ ] The transcript model never rewrites stable text, and its capture-time mapping includes resampler group delay and chunk offsets, proven by EditMode tests
- [ ] A PlayMode replay test produces text with plausible capture times in the Editor (real Editor backend or the precomputed fallback, D9 recorded)
- [ ] Full-load latency, RTF, frame-timing and thermal distributions recorded in `docs/measurements/` with constraint-2 metadata; kill criteria evaluated
- [ ] All tests pass
- [ ] Required KB / documentation updates are complete or explicitly marked not needed (KB doc for the ASR bridge and transcript timing)
- [ ] No regressions in existing functionality (foundations, timebase-replay, audio-capture tests still pass)

## References

- **Related plans**: [`asr-benchmark`](../asr-benchmark/overview.md) (D6), [`audio-capture`](../audio-capture/overview.md) (chunks, timestamps, resampler, VAD), [`timebase-replay`](../timebase-replay/overview.md) (clock, sample types, replay), [`captions-anchoring`](../captions-anchoring/overview.md) (consumer), [`m1-evaluation`](../m1-evaluation/overview.md) (event log, metrics)
- **Design / spec docs**: [TECHNICAL_DESIGN — Audio and speech](../../TECHNICAL_DESIGN.md#audio-and-speech), [RESEARCH — Software stack options](../../RESEARCH.md#software-stack-options-december-2026), [SCS-Unity-Project/AGENTS.md](../../SCS-Unity-Project/AGENTS.md)
- Concept links in each task were checked on 2026-12-24.
