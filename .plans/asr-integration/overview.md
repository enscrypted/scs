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

> **⚠ Engine-dependent plan.** The engine and model are chosen in `asr-benchmark` `phase-4/task-06-engine-decision` (decision D6). Every block below is written engine-agnostic, with the two candidates (sherpa-onnx streaming Zipformer, Moonshine streaming) as concrete branches where they differ. Re-read each block marked ⚠ after D6 and delete the branch that was not chosen before executing it (a plan edit, not a defect).

## Outcome

**Before**: Speech recognition exists only in the standalone benchmark app (`asr-benchmark`). The SCS app captures timestamped 16 kHz audio (`audio-capture`) but turns none of it into text, and nothing maps recognized words back onto the capture clock that video and pose use.
**After**: The SCS app runs the chosen streaming offline recognizer on the phone, on its own worker thread. Partial and final text reaches Unity through one engine-agnostic interface. Every segment (and word, where the engine provides timings) carries a capture-time span on the shared `CLOCK_BOOTTIME` timebase. The same logic runs in the Editor against replayed sessions. Latency and thermals under full load (glasses session, Eye camera, stereo render, audio, ASR) are measured on the device.
**Measure**: Device logs and the debug HUD show live text on the glasses. EditMode and PlayMode results XML show the transcript-model and replay tests passing. `docs/measurements/asr-load-{date}.md` records first-partial and final latency distributions, RTF, frame timing and thermal status under full load.
**Hypothesis**: Running decode behind a narrow, timestamped interface with polling (not native callbacks) keeps Unity's frame loop safe. Carrying capture timestamps through resampling and chunking is what later lets association match words to faces by time.

## Objective

Integrate the benchmark-selected streaming ASR engine into the SCS app behind `IStreamingRecognizer`. Provision its model offline, map its output onto the capture timebase, make it testable in the Editor, and measure it under the full M1 load on the S25.

## Scope

### In Scope
- `IStreamingRecognizer`, its result events and `RecognizerStats`, `CaptureTimeAnchors` (engine offsets → capture time per chunk), `AudioToRecognizerPump` (16 kHz chunks + VAD → recognizer input, `sequence`, `stream_first_sample`, `vad_speech`), `RecognizerRegistry` and a scripted `FakeRecognizer` in `SCS.Core`, plus the cross-plan contract `contracts/recognizer-events.md`
- Model and native-artifact provisioning through the shared tool of ROADMAP convention 6 (`tools/models/fetch-models.sh`, `models.manifest.json`, generic `ModelProvisioner`): pinned downloads with SHA-256 checks, license files beside each artifact, licenses recorded in `RESEARCH.md` before anything is added, and a first-run copy from StreamingAssets to `persistentDataPath`
- The Android wrapper (`ScsAsr.androidlib`, or loose Java beside a local release AAR) running the chosen engine on a worker thread, and its C# bridge with an Editor stub, registered in `RecognizerRegistry`
- The transcript model: partial → stable prefix → final, word and segment times on capture time (resampler delay corrected once upstream, verified here), and `asr/partial` / `asr/final` pipeline events through `IEventSink`
- An Editor ASR backend for replay tests (decision D9), registered through `RecognizerRegistry`, or the precomputed fallback (the session's optional `asr_events` track)
- A full-load device test with latency, RTF, frame-timing and thermal distributions

### Out of Scope
- Choosing the engine or model: decided in `asr-benchmark` `phase-4/task-06-engine-decision` (D6)
- VAD design: `audio-capture` `task-04-levels-and-vad` (D7). This plan consumes the VAD's output; if D7 moves to Silero via the engine, that change is recorded there.
- Resampler group-delay correction: done once in `audio-capture` `task-03-resampler`; this plan only verifies it
- Caption rendering and layout: `captions-anchoring`
- Speaker association: `captions-anchoring` `task-04-association-v1`
- NPU acceleration: the `npu-acceleration` track after M1
- Translation and non-English models: after the demo (ROADMAP section 1)
- The pipeline event log (`timebase-replay` `phase-4/task-08-pipeline-event-log`, merged before this plan; this plan only emits into it) and the metrics scripts and perf sampler (`m1-evaluation` `task-01-metrics-scripts`, `task-02-perf-thermal-capture`; task-06 uses them if merged, otherwise minimal analysis and sampling)

## Kill Criteria

<!-- Record a trip as "Tripped: {criterion} — {date}". -->
- Under full load (task-06), the recognizer falls behind real time (the input queue grows without bound, i.e. sustained RTF ≥ 1 including queueing) for both the chosen configuration and the next smaller model or thread setting. Stop and revisit with the owner: NPU track, a different engine from D6, or a lighter vision/render load.
- Under full load, first-partial or final latency exceeds the owner-set M1 threshold, which is recorded in task-06 *before* measuring, at the median for the chosen and the next smaller configuration. Stop and decide with the owner whether to change the model, the engine or the M1 target.
- The engine cannot coexist in one APK with the XREAL SDK: unresolvable native-library conflicts (`libc++_shared.so`, ONNX Runtime versions) after trying single-copy packaging, verified on the built APK, including an owner-approved custom launcher Gradle template if library-module rules do not apply (task-03, ROADMAP convention 11). Fall back to the other D6 candidate or isolate the engine in a separate process, as an owner decision.

## Verification Strategy

- Interface, anchors, pump, registry, fake and contract compile and behave as specified → EditMode tests (task-01: contract rules 2–8, 10–11, anchors with off-nominal chunk spacing and gaps, the drop conformance case (a recognizer-dropped chunk must not shift later word times), pump `sequence`/`stream_first_sample`/`vad_speech`, `GetStats`, no allocation), results XML parsed with `total > 0`, `failed = 0`
- Models and native artifacts are pinned, verified, license-recorded first and provisioned offline → `fetch-models.sh` checksum run and a negative test with a corrupted file; `git check-ignore -v` on binaries and their `.meta`; RESEARCH.md rows present before fetching (task-02); device log showing the copy and the version check on first run and skipped on second run (rung 4)
- Live recognition works on the device without blocking Unity → device run of the `asr-harness` build variant with live text in the debug HUD via the pump, logcat showing worker-thread decode and a non-growing queue, a forced-drop check with unshifted later word times, one `libc++_shared.so` in the APK (`unzip -l`) with the packaging mechanism named; a normal development build contains no harness (task-03, rung 4); both reviews (native interop and threading are risk areas)
- Partial/final handling never rewrites stable text, times are verified end to end with the group delay applied exactly once, and `asr/*` events match the pipeline-events contract → EditMode tests with scripted `FakeRecognizer` sequences, synthetic delay cases and a fake `IEventSink` (task-04)
- Replay works in the Editor → PlayMode replay test on a licensed or synthetic session (through the pump and `RecognizerRegistry`) asserting a final segment overlapping a `labels.csv` speaking interval; fallback path round-trips `asr_events.jsonl` (task-05, rung 3)
- Behaviour under full M1 load is known → `asr-load` build variant; `docs/measurements/asr-load-{date}.md` with constraint-2 metadata and distributions, live latency referenced to `audio/vad_start` with the VAD onset bias measured on labelled recorded sessions in replay (ROADMAP conventions 13–14), `asr/queue` events from `GetStats`; owner confirms the glasses view stayed fluid (task-06, rungs 4–5). Python analysis self-tests are reported separately from the Unity ladder (convention 15)
- Licensing → every D6 artifact's license (model, engine library, desktop library) recorded in `RESEARCH.md` by task-02 before anything is fetched or added (ROADMAP convention 9); tasks 03 and 05 confirm the row matches what they add; reviewed by the cross-agent reviewer
- Reviewed by fresh-context reviewer agents (Claude) and a cross-agent reviewer (Codex) on 2026-12-24 during the planning PR: 3 rounds; rounds 1–2 findings fixed and re-reviewed; round-3 findings fixed in a final pass that was not re-reviewed (3-round cap reached; see the planning PR summary)

## Phases

| Phase | Name | Tasks | Dependencies | Description |
|-------|------|-------|--------------|-------------|
| 1 | Interface and models | task-01, task-02 | `asr-benchmark`, `audio-capture`, `timebase-replay` merged | Engine-agnostic interface, anchors, pump, registry and fake; offline model and artifact provisioning with licenses recorded first |
| 2 | Engine, transcript, Editor backend | task-03, task-04, task-05 | Phase 1 | Native bridge on device; transcript model on capture time with `asr/*` events; Editor replay backend |
| 3 | Load test | task-06 | task-03, task-04 | Full-load measurement on the S25 |

## Task Summary

| Task Path | Title | Phase | Depends On | Blocks |
|-----------|-------|-------|------------|--------|
| phase-1/task-01-recognizer-interface | Recognizer interface, capture-time anchors, audio pump and fake | 1 | — (plan deps: `asr-benchmark`, `audio-capture`, `timebase-replay`) | phase-2/task-03-native-engine-bridge, phase-2/task-04-transcript-model, phase-2/task-05-editor-asr-backend |
| phase-1/task-02-model-provisioning | Offline model and native-artifact provisioning | 1 | — (plan dep: `asr-benchmark` `phase-4/task-06-engine-decision`) | phase-2/task-03-native-engine-bridge, phase-2/task-05-editor-asr-backend |
| phase-2/task-03-native-engine-bridge | Native engine bridge on a worker thread | 2 | phase-1/task-01-recognizer-interface, phase-1/task-02-model-provisioning | phase-3/task-06-device-load-test |
| phase-2/task-04-transcript-model | Transcript model on the capture timebase | 2 | phase-1/task-01-recognizer-interface | phase-3/task-06-device-load-test |
| phase-2/task-05-editor-asr-backend | Editor ASR backend for replay tests | 2 | phase-1/task-01-recognizer-interface, phase-1/task-02-model-provisioning | — |
| phase-3/task-06-device-load-test | Full-load device test | 3 | phase-2/task-03-native-engine-bridge, phase-2/task-04-transcript-model | — |

## Branch Convention

Plan branch: `plan/asr-integration`, cut from `origin/master` when this plan starts (ROADMAP section 7, delivery mechanics). It holds these plan files and every merged task. Task branches: `task/asr-integration/{task-path}`, cut from the plan branch tip and merged back (`--no-ff`) after review, with the owner's OK. One PR, plan branch → master, at completion (plan-lifecycle.md sections 6 and 8).

## Contract References

| Contract | Purpose | Status | Consumed By |
|----------|---------|--------|-------------|
| `contracts/recognizer-events.md` | Shape and behaviour of recognizer input chunks and result events on the capture timebase; per-chunk capture-time anchors; JSON shape of the `asr_events` track | draft | phase-1/task-01 (defines), phase-2/task-03 (produces), phase-2/task-04 (reads), phase-2/task-05 (produces), `captions-anchoring` `task-04-association-v1` (reads via the transcript model) |
| `timebase-replay/contracts/pipeline-events.md` (external) | `asr/partial`, `asr/final` (this plan emits their contract-defined `revision` key) and `asr/queue` event records | owned by `timebase-replay` | phase-2/task-04 (emits `asr/partial`, `asr/final`), phase-3/task-06 (emits `asr/queue`; its minimal sampler, if used, emits `perf/frames` and `perf/thermal`) |
| `timebase-replay/contracts/session-format.md` (external) | Optional `asr_events` track, `labels.csv` | owned by `timebase-replay` | phase-2/task-05 (writes/reads `asr_events`), phase-2/task-05 and phase-3/task-06 (read `labels.csv`) |

## Key Files

| File/Directory | Relevance |
|----------------|-----------|
| `SCS-Unity-Project/Assets/SCS/Core/Speech/` | Interface, types, anchors, pump, registry, fake (task-01); transcript model and event emitter (task-04) |
| `SCS-Unity-Project/Assets/Plugins/Android/ScsAsr.androidlib/` (or `Assets/Plugins/Android/ScsAsr/`) | Engine wrapper (task-03; location decided by its packaging spike) |
| `SCS-Unity-Project/Assets/SCS/Android/Speech/` | C# bridge + Editor stub + registry registration (task-03) |
| `SCS-Unity-Project/Assets/SCS/Runtime/Speech/` | Dev harness `SpeechHudFeed` (task-03, `asr-harness` variant only); load-test driver and minimal sampler (task-06, `asr-load` variant only) |
| `SCS-Unity-Project/Assets/SCS/Editor/Build/ScsBuild.cs` (from `foundations`) | Build variants `asr-harness` (task-03) and `asr-load` (task-06) that set a define for their dev tool's installer (ROADMAP convention 7) |
| `SCS-Unity-Project/Assets/SCS/Runtime/Models/ModelProvisioner.cs` | Generic first-run model copy (task-02; shared with vision) |
| `SCS-Unity-Project/Assets/SCS/Editor/Asr/` | Editor-only native backend (task-05; binaries gitignored) and the VAD-bias replay entry point (task-06) |
| `SCS-Unity-Project/Assets/SCS/Sensors/Replay/PrecomputedRecognizer.cs` | Fallback replay of the `asr_events` track (task-05) |
| `tools/models/` | Shared fetch tool: `fetch-models.sh`, `models.manifest.json` (models, release AAR, desktop library) |
| `tools/asr/` | `transcribe_session.py` (task-05), `analyze_load.py` (task-06) |
| `SCS-Unity-Project/Assets/SCS/Core/Sensors/`, `Core/Time/` (from `timebase-replay`) | Sample types, clock, `AudioChunk` with `discontinuity` |
| `SCS-Unity-Project/Assets/SCS/Core/Telemetry/` (from `timebase-replay`) | `IEventSink` and the event-log writer |
| `SCS-Unity-Project/Assets/SCS/Core/Audio/` (from `audio-capture`) | Resampler (group delay corrected there) and VAD consumed here |
| `HudLines` registry in `SCS.Core` (from `foundations` `phase-2/task-04-logging-and-session-info`) | Live text display on the glasses |
| `RESEARCH.md` | License records for the engine, runtime, model and desktop library (task-02) |
| `docs/measurements/` | Load-test results (task-06) |

## Defects

| Defect Task | Title | Severity | Found During | Blocks |
|-------------|-------|----------|--------------|--------|

## Open Questions

- Which engine and model? — provisional: whichever `asr-benchmark` `phase-4/task-06-engine-decision` picks. Both branches are written into the tasks.
- Does the chosen engine expose per-word timestamps in streaming mode? — provisional: sherpa-onnx streaming transducer results carry token timestamps. Moonshine's streaming API is to be checked at task-01 against its API reference. The interface makes word timings optional and always provides a segment span.
- Can the engine's native libraries share one `libc++_shared.so` and one ONNX Runtime with XREAL's AARs? — provisional: yes with Gradle `jniLibs` packaging rules; whether rules in a library module apply to the app merge is unverified (ROADMAP convention 11), so task-03 checks the built APK; an app-level custom launcher template is an owner-approved `ProjectSettings` change (kill criterion 3 otherwise).
- How does a local release AAR (sherpa-onnx is not on a Maven repository) enter the build? — provisional: AAR in a gitignored `Assets/Plugins/Android/ThirdParty/` folder (part of `unityLibrary`) with the wrapper as loose Java beside it; an `.androidlib` depending on a local AAR only if the Unity build accepts it (task-03 spike). Moonshine is a normal Maven dependency.
- Does a macOS arm64 build of the engine load in the Unity Editor (IL2CPP is not involved in the Editor; Mono P/Invoke)? — provisional: the first candidates for the C API library are the v2.0.4 release assets `sherpa-onnx-v2.0.4-osx-arm64-shared-lib.tar.bz2` / `sherpa-onnx-v2.0.4-osx-arm64-shared.tar.bz2` (GitHub releases API, checked 2026-12-24), then the `osx-arm64` NuGet runtime (2.0.4); the release asset `sherpa-onnx-native-lib-osx-aarch64-2.0.4.jar` is the Java/JNI natives bundle and whether it exports the C API is unverified (task-02 checks the exported symbols and records which artifact provides it). Moonshine publishes a macOS library (README, checked 2026-12-24). Fallback: precomputed transcripts (task-05).
- Is the owner-set M1 latency threshold known before task-06? — provisional: the owner sets it at the start of task-06 from observed conversational use (TECHNICAL_DESIGN "Performance and acceptance"). It is recorded in the measurement file before any run.

## Decisions

| Date | Decision | Reason |
|------|----------|--------|
| 2026-12-24 | Results reach C# by polling a queue each frame, not by native or `AndroidJavaProxy` callbacks per result | IL2CPP cannot marshal closure-capturing callbacks; polling keeps all Unity work on the main thread and allocation-free in `Update` (AGENTS.md constraint 10) |
| 2026-12-24 | Word timings optional in the interface; segment capture-time span mandatory | The candidates differ in timing support; association needs at least segment spans |
| 2026-12-24 | Capture times via per-chunk anchors (`CaptureTimeAnchors`), not one linear stream sample clock | A running `first + n/16000` drifts against `CLOCK_BOOTTIME` and breaks after drops (planning review round 1) |
| 2026-12-24 | Pump, anchors and registry in task-01 (phase 1) | Device bridge, Editor backend and load test all reuse them; keeps phase-2 tasks independent |
| 2026-12-24 | `asr/*` pipeline events emitted by the transcript model's emitter (task-04), not the bridge | Only the transcript model knows the stable prefix; device and Editor producers then emit identically |
| 2026-12-24 | All D6 artifact licenses recorded in `RESEARCH.md` by task-02, before any fetch or dependency | ROADMAP convention 9; keeps `RESEARCH.md` single-owner within phases 1–2 |
| 2026-12-24 | The pump (C#) assigns `stream_first_sample`; every recognizer reports offsets in that input index space, rebasing engine-relative offsets on the segment base; a dropped chunk is handled as a gap | A Java-side sample counter diverges from C#'s anchors after one drop and shifts every later word (planning review round 2) |
| 2026-12-24 | `RecognizerStats` via `GetStats` instead of a `QueuedChunks` property | `AsrQueueReporter` and the HUD need drops and decode lag, not only queue depth (planning review round 2) |
| 2026-12-24 | `revision` is the recognizer's per-segment revision, adopted unchanged by the transcript model and carried on `asr/*`, `association/decision` and `caption/shown` | One join key for placement scoring (planning review round 2; recognizer-events contract rule 11) |
| 2026-12-24 | Dev harness and load test are installed by `[RuntimeInitializeOnLoadMethod]` drivers compiled only in their own build variants (`asr-harness`, `asr-load`); no extra scenes | ROADMAP convention 7 (generated Bootstrap scene, owned installers) and convention 13 (single consumer of the audio source) |
| 2026-12-24 | Live latency in the load test is referenced to `audio/vad_start`, with the VAD onset bias measured on labelled recorded sessions in replay | Pipeline-mode runs have no recording or labels (ROADMAP conventions 13–14) |
| 2026-12-24 | Planning review round 3: after an endpoint reset the segment base comes from the engine's processed position (an endpoint can fall mid-chunk), checked by a mid-chunk-endpoint conformance case | Round-3 reviewer: a base taken from the next fed chunk could shift later words by up to a chunk |
| 2026-12-24 | Planning review round 3: `asr/queue.dropped` is the delta of the cumulative `RecognizerStats.dropped_chunks`; the Editor desktop library's importer settings are forced by an `AssetPostprocessor` (its `.meta` is gitignored) and its absence from the APK is checked with `unzip -l`; C-API candidates start with the `osx-arm64-shared(-lib)` release assets | Round-3 reviewer notes |
| 2026-12-24 | The permanent call sites of `ModelProvisioner` (wait for completion before the recognizer starts) and `AsrQueueReporter` are the composition root, `captions-anchoring` `task-05-m1-pipeline-wiring`; this plan's dev drivers only exercise them in dev builds | Planning review round 3 central decision 6 |

## Risks

- Native-library conflicts between the engine AAR and XREAL's AARs (`libc++_shared.so`, duplicate ONNX Runtime) — single-copy packaging check in task-03; kill criterion 3
- Decode contending with render and vision for CPU, so latency grows under load — measured in task-06; thread-count and model-size levers; NPU track
- JNI overhead or allocations per audio chunk — batch chunks, reuse direct `ByteBuffer`/arrays, measured with the Unity Profiler in task-03
- Silent clock errors (resampler delay, chunk offsets) misplace words in time — explicit delay accounting and synthetic-offset tests in task-04
- Model and runtime license terms — recorded before adding, by task-02 (Apache-2.0 for sherpa-onnx and the LibriSpeech Zipformer models; MIT for Moonshine English models, per RESEARCH.md; re-verify at execution)
- Main-thread pumping means a long frame delays audio into the recognizer — the audio source's Java ring (audio-capture) is sized for the worst observed hitch; queue depth visible in the HUD and `asr/queue` events
- APK size grows by the model — record the size delta in task-02/03; model files are never committed

## Success Criteria

- [ ] `IStreamingRecognizer` (with `GetStats`), result events, `CaptureTimeAnchors`, `AudioToRecognizerPump`, `RecognizerRegistry` and `FakeRecognizer` exist in `SCS.Core` with passing EditMode tests, including the drop conformance case; contract `recognizer-events` frozen (no open questions) before task-03/04/05 build on it
- [ ] Models (and any release AAR / desktop library) download with checksum verification through the shared tool, stay gitignored with their `.meta`, and models are copied to `persistentDataPath` on first run with a version check; licenses recorded in `RESEARCH.md` before fetching
- [ ] Live text from the chosen engine appears in the glasses debug HUD with decode on a worker thread, a bounded queue and exactly one `libc++_shared.so` in the APK
- [ ] The transcript model never rewrites stable text, capture times are verified end to end with the resampler group delay applied exactly once (upstream), and `asr/partial` / `asr/final` events are emitted through `IEventSink`, proven by EditMode tests
- [ ] A PlayMode replay test produces text with plausible capture times in the Editor (real Editor backend or the precomputed fallback, D9 recorded)
- [ ] Full-load latency, RTF, frame-timing and thermal distributions recorded in `docs/measurements/` with constraint-2 metadata; kill criteria evaluated
- [ ] All tests pass
- [ ] Required KB / documentation updates are complete or explicitly marked not needed (KB doc for the ASR bridge and transcript timing)
- [ ] No regressions in existing functionality (foundations, timebase-replay, audio-capture tests still pass)

## References

- **Related plans**: [`asr-benchmark`](../asr-benchmark/overview.md) (D6), [`audio-capture`](../audio-capture/overview.md) (chunks, timestamps, resampler, VAD), [`timebase-replay`](../timebase-replay/overview.md) (clock, sample types, replay, event log, session format and labels), [`vision-face-tracking`](../vision-face-tracking/overview.md) (shares the model fetch tool), [`captions-anchoring`](../captions-anchoring/overview.md) (consumer), [`m1-evaluation`](../m1-evaluation/overview.md) (metrics, perf sampler)
- **Design / spec docs**: [TECHNICAL_DESIGN — Audio and speech](../../TECHNICAL_DESIGN.md#audio-and-speech), [RESEARCH — Software stack options](../../RESEARCH.md#software-stack-options-december-2026), [SCS-Unity-Project/AGENTS.md](../../SCS-Unity-Project/AGENTS.md)
- Concept links in each task were checked on 2026-12-24.
