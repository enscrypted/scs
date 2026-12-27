# Task: Full-load device test

**Plan**: Streaming ASR in the app on the capture timebase (asr-integration)
**Phase**: 3
**Task ID (phase-local)**: task-06
**Task Path**: phase-3/task-06-device-load-test
**Depends On**: phase-2/task-03-native-engine-bridge, phase-2/task-04-transcript-model
**Issue**: none
**Milestone**: [M1 One speaker, quiet room](../../../ROADMAP.md#1-product-goal-and-milestones)
**Verification rung required**: 4 (device runs with logs), with an owner rung-5 check that the glasses view stayed fluid
**Revisit before executing**: ⚠ after `asr-benchmark` `phase-4/task-06-engine-decision` (D6 and its benchmark numbers to compare against), and check whether `m1-evaluation` `task-01-metrics-scripts` and `task-02-perf-thermal-capture` have merged to `master` (and `master` into this plan branch); if not, use the minimal analysis and sampling described below. The pipeline event log itself (`timebase-replay` `phase-4/task-08-pipeline-event-log`) is always available

What may change:
- If `m1-evaluation` `task-02-perf-thermal-capture` is merged, use its `perf/*` sampler instead of this task's minimal sampler; if `task-01-metrics-scripts` is merged, use its latency computations instead of the minimal ones in `analyze_load.py` (never duplicate them)
- If `vision-face-tracking` has merged, include face landmarking in the load. If not, run the Eye camera capture alone as the vision load and record that the vision model was absent.

## Objective

Measure the chosen ASR configuration on the S25 under the full load M1 will impose: XREAL session and stereo render, Eye camera capture, audio capture and resampling, and ASR, all together over the owner-set session length. Record first-partial and final latency distributions, RTF, input-queue behaviour, frame timing and thermal status in `docs/measurements/asr-load-{date}.md`. Compare against the benchmark's standalone numbers and evaluate the plan's kill criteria.

## Why it matters

The benchmark measured the engine alone; captions only work if ASR keeps up while the glasses render and the camera streams. TECHNICAL_DESIGN requires repeating measurements "with full camera + audio + ASR + tracking + stereo render load", and the research flags sustained throttling on the S25 (about 52.6% 3DMark stability, third-party review, RESEARCH.md). This block tells us early whether M1 is feasible on the CPU or needs a smaller model or the NPU track.

## Concepts you will learn

- **Real-time factor vs latency.** RTF is processing time divided by audio duration; RTF below 1 means "can keep up on average" but says nothing about how long a word waits before it appears. Caption latency is measured from when speech was captured to when text appeared (first partial, final), as distributions with median and tail. Link: [sherpa-onnx documentation](https://k2-fsa.github.io/sherpa/onnx/index.html).
- **Thermal status and headroom.** Android reports a thermal status (none → shutdown) and, on API 30+, a forecast headroom; sustained load raises both and the system throttles CPU/GPU. Logging them over a session shows whether performance degrades with heat. Link: [PowerManager.getThermalHeadroom](https://developer.android.com/reference/android/os/PowerManager#getThermalHeadroom(int)).
- **Frame timing.** Unity's FrameTimingManager reports CPU and GPU frame times on device; dropped or long frames in the glasses are what the wearer feels. Link: [Unity FrameTimingManager](https://docs.unity3d.com/6000.0/Documentation/Manual/frame-timing-manager.html).
- **System tracing.** Perfetto records per-thread CPU scheduling, frequencies and thermal events, which shows whether the ASR worker competes with Unity's render thread. Link: [Perfetto docs](https://perfetto.dev/docs/).
- **Measurement hygiene.** One device and one configuration per run; battery power only (a charging hub confounds thermals, per the research digest); record every metadata field from AGENTS.md constraint 2; report distributions and sample counts; never extrapolate.

## Context

- Latency definitions follow `asr-benchmark` `phase-1/task-01-corpus-and-metrics` (and its `tools/eval/scs_eval/` code) so standalone and in-app numbers are comparable: first-partial latency = first non-empty partial emit time − speech onset (capture time); final latency = final emit time − segment end (or the reference utterance end).
- **Speech-onset reference in live runs** (ROADMAP conventions 13–14): load runs are pipeline-mode runs, so the recorder is off and there is no `labels.csv` for them. The onset reference is the pipeline's own `audio/vad_start` event (`audio-capture` `task-04-levels-and-vad`). Its onset bias (VAD start minus labelled onset) is measured separately by replaying **labelled recorded sessions** (`audio-capture` `task-05-audio-recording-and-av-sync` recordings with canonical `labels.csv`, convention 3) through the same resampler and VAD in the Editor; if `m1-evaluation` `task-01-metrics-scripts` has merged, use its VAD-bias computation instead. Every reported latency states which reference it uses and the bias distribution (median, tail, n), never a bias-corrected number without the bias shown.
- Events: every run writes the pipeline event log under the session directory (`scs/{session_id}/events/`, ROADMAP convention 2). `asr/partial` and `asr/final` come from task-04's `TranscriptEventEmitter`; queue depth, drops and decode lag come from the recognizer's `GetStats` (contract `RecognizerStats`) through this block's `AsrQueueReporter` as `asr/queue` events (keys `depth`, `dropped`, `behind_ns`, as the pipeline-events contract defines them); frame timing and thermals come from the minimal sampler below (or `perf/*` events if `m1-evaluation` `task-02-perf-thermal-capture` is merged).
- **Getting the load test onto the device** (ROADMAP convention 7): no extra scene. The load test runs inside the generated Bootstrap scene in an `asr-load` build variant (development build plus the define `SCS_ASR_LOAD_TEST`, added to `ScsBuild` the same way task-03 added `asr-harness`). `AsrLoadDriver` installs itself through a `[RuntimeInitializeOnLoadMethod]` compiled only under that define, so it is the audio source's only consumer in that build (convention 13) and never ships in a normal build.
- Audio into the recognizer goes through task-01's `AudioToRecognizerPump`, the same path the app uses.
- Thermal sampling via `PowerManager` (JNI) and `adb shell dumpsys thermalservice` / `dumpsys battery` (read-only adb is fine per constraint 12). Perfetto traces are gitignored (`*.perfetto-trace`).
- Owner sets, *before measuring*, (a) the session length for the soak run and (b) the M1 latency threshold used by the plan's kill criterion 2, from observed conversational use (TECHNICAL_DESIGN "Performance and acceptance"). Both are written at the top of the measurement file before the first run.
- Privacy: sessions use the owner and consenting participants reading scripts; recognized text stays in local, gitignored logs; the committed measurement file contains numbers and metadata only, never transcripts.

## Before You Start

- [ ] Every task in `Depends On` is `complete` or `adapted` with review `passed` or `waived` on the plan branch (merged)
- [ ] This task's `status.md` is not already `in-progress` or `complete`
- [ ] Owner has set the session length and the M1 latency threshold; recorded in the measurement file header
- [ ] Device state recorded: `ro.build.fingerprint`, glasses firmware, Control Glasses and SDK versions, Unity version, engine/model (manifest SHA), battery level at start, ambient conditions
- [ ] Read `asr-benchmark` results and the metric definitions; ROADMAP section 7

## Scope

### In
- An `asr-load` build variant whose `AsrLoadDriver` (installed only under `SCS_ASR_LOAD_TEST`) runs, in the generated Bootstrap scene, XREAL session + Eye capture + audio → resampler → VAD → pump → recognizer → transcript model → `TranscriptEventEmitter` + `AsrQueueReporter` (+ face landmarking if `vision-face-tracking` has merged), with the debug HUD
- `AsrQueueReporter` (always on, engine-free): reads `GetStats` on a timer and emits `asr/queue` events with the contract's keys `depth`, `dropped`, `behind_ns`, through an injected `IEventSink`. `dropped` is a **delta**: the contract defines it as drops since the previous sample, while `RecognizerStats.dropped_chunks` is cumulative, so the reporter emits `dropped_chunks - previous dropped_chunks` (the first sample reports the cumulative value since start)
- Minimal sampler if `m1-evaluation` `task-02-perf-thermal-capture` is not merged: frame-timing and thermal status/headroom samples emitted as the contract's existing `perf/frames` and `perf/thermal` events through `IEventSink`, off the hot path, pulled with the session (ask first)
- VAD onset-bias measurement on labelled recorded sessions in replay (see Context), unless `m1-evaluation` `task-01-metrics-scripts` provides it
- Runs: (1) baseline ASR-only (glasses session idle scene) for comparison with the benchmark; (2) full load; (3) full-load soak over the owner-set session length; each repeated per the sample-count rule set in the measurement file
- If kill criterion 1 or 2 trips: one run with the next smaller model/thread configuration from D6's candidates
- Analysis script (`tools/asr/analyze_load.py`, run with `tools/eval/.venv/bin/python`) reading the live event log (onsets from `audio/vad_start`) and, for the bias measurement, the replayed labelled sessions' events plus their `labels.csv`, producing distributions (median, p90, p95, max, n) and a plot-free text summary; reuses `scs_eval` and, if merged, `m1-evaluation` `task-01-metrics-scripts`
- `docs/measurements/asr-load-{YYYY-MM-DD}.md` (date from `date`)

### Out
- Optimization work beyond swapping to the next smaller configuration (that becomes a follow-up decision)
- NPU (`npu-acceleration` track)
- End-to-end caption latency including rendering and association (`m1-evaluation` `task-03-m1-acceptance`)

## File Ownership

| File | Action | Notes |
|------|--------|-------|
| `SCS-Unity-Project/Assets/SCS/Editor/Build/ScsBuild.cs` | modify | Add the `asr-load` build variant (development build + `SCS_ASR_LOAD_TEST`); the only phase-3 owner of this file |
| `tools/unity/build.sh` | modify (only if the variant needs it) | Pass the `asr-load` variant through |
| `SCS-Unity-Project/Assets/SCS/Runtime/Speech/AsrLoadDriver.cs` | create | Composes the load pipeline (gets the recognizer from `RecognizerRegistry`, wires pump, transcript model, emitter and `AsrQueueReporter`); static `[RuntimeInitializeOnLoadMethod]` installer compiled only under `SCS_ASR_LOAD_TEST` (convention 7) |
| `SCS-Unity-Project/Assets/SCS/Core/Speech/AsrQueueReporter.cs` | create | Always on: reads `IStreamingRecognizer.GetStats` on a timer and emits `asr/queue` (keys `depth`, `dropped`, `behind_ns`, as defined in the `timebase-replay` pipeline-events contract) through an injected `IEventSink`; engine-free; the permanent wiring in the app is the composition root's (`captions-anchoring` `task-05-m1-pipeline-wiring`) |
| `SCS-Unity-Project/Assets/SCS/Runtime/SCS.Runtime.asmdef` | modify (only if a needed reference is missing) | Record which in status.md |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Speech/AsrQueueReporterTests.cs` | create | `MemoryEventSink`: keys `depth`, `dropped`, `behind_ns`; `dropped` is the delta of cumulative `dropped_chunks` between samples (e.g. cumulative 0, 2, 2, 5 → 0, 2, 0, 3); sampling interval; no allocation per sample |
| `SCS-Unity-Project/Assets/SCS/Runtime/Speech/AsrLoadSampler.cs` | create (only if `m1-evaluation` `task-02-perf-thermal-capture` not merged) | Minimal sampler emitting through `IEventSink`, dev builds only |
| `SCS-Unity-Project/Assets/SCS/Editor/Asr/VadBiasMeasurement.cs` | create (only if `m1-evaluation` `task-01-metrics-scripts` has not merged a VAD-bias computation) | `-executeMethod` entry point: replays each labelled recorded session's audio through the `audio-capture` resampler and VAD (replay audio source, `SCS.Replay`) and writes the `audio/vad_start` events it produces into a JSONL file under `artifacts/`; the Python script compares them with `labels.csv` |
| `SCS-Unity-Project/Assets/SCS/Editor/SCS.Editor.asmdef` | modify (only if `SCS.Replay` is not referenced yet) | For `VadBiasMeasurement`; the only phase-3 owner of this file |
| `tools/asr/analyze_load.py` | create | Distributions from the live event log (onsets from `audio/vad_start`) and the VAD-bias comparison against `labels.csv`. Standalone script that imports `scs_eval` (from `tools/eval/`) for session reading, `labels.csv` (`scs_eval.sessions.labels`) and track registration (`scs_eval.sessions.tracks`); no private copies. |
| `tools/asr/README.md` | modify | Load-test usage |
| `tools/eval/requirements.txt` | modify (only if a new package is needed) | Version looked up at execution; license recorded first |
| `docs/measurements/asr-load-{YYYY-MM-DD}.md` | create | Results with constraint-2 metadata |
| `RESEARCH.md` | modify | Evidence row linking the measurement file |
| `docs/ai-knowledge/development/asr-bridge.md` | modify | Tuning observations; the `asr/queue` event type |

### Do NOT Modify

- Bridge, transcript model, emitter and Editor backend code from phase 2, and task-01's pump/anchors (read only; fixes go through `add-defect`)
- `m1-evaluation` files if merged (use them; do not fork them)
- The generated Bootstrap scene and `BootstrapSceneBuilder` (foundations; convention 7); this block adds no scene

## Implementation Steps

### Step 1: Protocol first
Write the measurement file's header before any run: purpose, owner-set session length and threshold, metadata fields, conditions (quiet room, distance, speakers reading which scripts), number of runs per condition, what counts as a valid run, the definitions of each metric (copied by reference from `asr-benchmark` `phase-1/task-01-corpus-and-metrics`), and the onset reference (`audio/vad_start`, with the VAD bias measured on labelled recorded sessions; conventions 13–14). Explain why fixing the protocol first prevents cherry-picking.

### Step 2: Load-test variant
Add the `asr-load` variant to `ScsBuild` and write `AsrLoadDriver` with its `SCS_ASR_LOAD_TEST`-gated installer (Eye capture on, audio → resampler → VAD → pump → recognizer → transcript model → emitter + `AsrQueueReporter`, HUD). Explain why no extra scene is needed (the generated Bootstrap scene plus a gated installer; ROADMAP convention 7) and why the driver must be the audio source's only consumer (convention 13). Show that a normal development build contains neither the driver nor the harness. Build and deploy (ask before install).

### Step 3: Logging
ASR events already flow into the event log (task-04's emitter). Add `AsrQueueReporter` (always on, reads `GetStats`, emits `asr/queue` with `depth`, `dropped`, `behind_ns`; show it with its EditMode test against `MemoryEventSink` and a `FakeRecognizer` scripted to drop a chunk). For frame timing and thermals, use `m1-evaluation` `task-02-perf-thermal-capture` if merged; else implement `AsrLoadSampler` (dev builds only, emits through `IEventSink`; no transcripts in any committed artifact). Samples are taken off the hot path (accumulate in preallocated buffers, emit on a timer). Show an example of the records.

**Split point** (ROADMAP convention 16): after Step 3 the `asr-load` build runs on the device with `asr/queue` and frame/thermal events in the session's event log. The owner may stop here, commit on the task branch and do the measurement runs (Steps 4–5) in a new session.

### Step 4: Runs
Run baseline, full load and soak per protocol on battery power, Perfetto trace for one full-load run. Owner wears the glasses for the full-load runs and notes fluidity (rung 5, qualitative, recorded as an observation).

### Step 5: Analysis and write-up
Measure the VAD onset bias first: replay the labelled recorded sessions through the resampler and VAD in the Editor (or use `m1-evaluation`'s computation if merged) and record the bias distribution. Pull the session directories (ask first), run `analyze_load.py`, write distributions into the measurement file with all metadata and the bias next to every `vad_start`-referenced latency, compare to the benchmark numbers (same metric definitions), and evaluate the plan's kill criteria explicitly (tripped or not, with the numbers). If tripped, run the next smaller configuration and record it, then stop for an owner decision.

## Testing

- [ ] Rung 4: device runs complete with logs pulled; logcat free of errors; queue drop counts reported
- [ ] EditMode `AsrQueueReporterTests` pass (XML parsed)
- [ ] Analysis script has a small self-test on a synthetic event log and `labels.csv` (`--selftest`), run with `tools/eval/.venv/bin/python` before analysing real data; reported as `selftest: N passed`, not as a Unity rung (ROADMAP convention 15)
- [ ] A normal development build contains no `AsrLoadDriver` installer (define absent; compile check)
- [ ] Measurement file has every constraint-2 field; numbers are distributions with sample counts
- [ ] `pre-commit-check` passes (no logs, traces or transcripts staged)
- Test data: scripted sessions with the owner/consenting participants

## Documentation / KB Updates

- [ ] `docs/measurements/asr-load-{date}.md`
- [ ] `RESEARCH.md` evidence row summarizing the result with a link to the measurement file (constraint 2 wording)
- [ ] `asr-bridge.md` KB doc: add tuning observations (thread count, chunk size) if changed
- [ ] `check-kb-index` if KB changed

## Owner Review Checklist

- [ ] Protocol, threshold and session length were fixed before measuring
- [ ] Every number has device/firmware/SDK/model/conditions/sample count, median and tail
- [ ] Comparison with the benchmark uses identical metric definitions; every live latency names its onset reference and shows the VAD bias
- [ ] Kill criteria evaluated explicitly, with the decision recorded

Questions you should be able to answer:
1. Why can RTF be well below 1 while captions still feel late?
2. What changed between standalone benchmark and full load, and where did the CPU time go (Perfetto)?
3. Did latency or RTF drift as the phone heated up over the soak run?
4. Based on these numbers, is CPU ASR viable for M1, and what is the next lever if not?

## Completion Criteria

- [ ] Measurement file committed with baseline, full-load and soak distributions and full metadata
- [ ] Kill criteria 1 and 2 evaluated and recorded in the measurement file and status.md; if one tripped, the owner decides, and a cancellation records `Tripped: …` on the plan branch through `transition-plan` (lifecycle section 3)
- [ ] RESEARCH.md evidence row added
- [ ] Changes committed on `task/asr-integration/phase-3/task-06-device-load-test` (owner OK before commit)
- [ ] `status.md` updated

### Kill Criteria
- Plan kill criteria 1 and 2 (falls behind real time under full load; latency above the owner-set threshold), each for the chosen and the next smaller configuration → stop and decide with the owner (NPU track, D6 revisit, lighter load).

## Risks, Open Questions, Decisions Needed

- Risk: run-to-run variance from temperature and battery state → start each run from a recorded thermal status and battery level; report them per run.
- Risk: Samsung battery management throttles or kills the app → "Never sleeping apps" setting per device-debugging doc (owner changes settings, not the agent).
- Resolved: speech-onset reference in live runs is `audio/vad_start` with the VAD bias measured on labelled recorded sessions in replay (canonical `labels.csv`, the schema `asr-benchmark` `phase-1/task-01-corpus-and-metrics` uses); ROADMAP conventions 13–14.
- Decision needed first: owner-set threshold and session length.
