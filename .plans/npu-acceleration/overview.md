# Plan: NPU acceleration for streaming ASR (on-device QNN)

**Status**: not-started
**Type**: technical
**Created**: 2026-12-24
**Target Date**: none
**Issue**: none
**Base branch**: master
**Plan branch**: plan/npu-acceleration
**Unattended**: not checked
**Roadmap**: [ROADMAP](../ROADMAP.md) — track N (after M1, parallel to M2, off the critical path)
**Detail level**: outline — no task files yet; detail with create-plan when the dependencies below have finished (see ROADMAP section 9).

## Outcome

**Before**: Streaming ASR runs on the S25's CPU, chosen and measured by `asr-benchmark` and `asr-integration`. Whether the Snapdragon 8 Elite's NPU (the Hexagon HTP) would lower power or heat for the same captions is unknown. Nothing in the repo uses it, and the owner has not yet learned how NPU inference works.
**After**: The chosen ASR model's heavy part runs on the HTP through ONNX Runtime's QNN execution provider, compiled on the phone and cached. It sits in a streaming decode loop we wrote, and it is measured against the CPU baseline under the same protocol. Decision D14 (keep the CPU or adopt QNN) rests on those measurements, the Qualcomm runtime license and the APK size.
**Measure**: Per configuration (CPU baseline vs QNN), on the asr-benchmark corpus and sustained-run protocol:
- WER
- first-partial and finalization latency (asr-benchmark definitions)
- RTF
- thermal status and headroom over the owner-set session length
- a battery-drain or current proxy
- first-compile vs cached-load time
- APK size delta

All recorded per AGENTS.md constraint 2 in `docs/measurements/npu-*.md`.
**Hypothesis**: Moving the encoder of a quantized streaming model to the HTP lowers CPU load and heat during long sessions without hurting WER or latency beyond an owner-set tolerance. Whether it actually does is exactly what this plan measures.

## Objective

Teach and measure on-chip AI acceleration end to end: quantization, fixed shapes, the QNN execution provider, compiling on the device with a context cache, and an own streaming decode loop around the NPU-hosted encoder. Then decide D14 from evidence.

## Scope

### In Scope
- NPU concepts:
  - what the HTP accelerates and what falls back to the CPU
  - quantization (QDQ INT8 and INT16) and calibration data
  - why the NPU needs fixed input shapes
  - EP context binaries and caches
- ONNX Runtime with Qualcomm's QNN execution provider, compiled on the phone:
  - Maven `com.qualcomm.qti:onnxruntime-android-qnn` 2.9.0 and `com.qualcomm.qti:qnn-runtime` 2.53.0, both the latest on 2026-12-24 (re-check at detail time). The ORT version is pinned to the one that AAR bundles or is validated with (DEV_SETUP: validated with ORT 1.30.0), not the newest standalone ORT
  - `ep.context_enable` cache keyed on model hash, `qnn-runtime` version and `Build.FINGERPRINT`, recompiling on mismatch or load failure
- Quantizing the model chosen in `asr-benchmark` `phase-4/task-06-engine-decision` (D6). Calibration and WER checks run Mac-side first, through ONNX Runtime's quantization tools.
- An own streaming decode loop:
  - The encoder runs on QNN with a fixed chunk shape; decoder and joiner (or their equivalent) stay on the CPU.
  - Greedy search, with streaming state handled ourselves.
  - This is needed because sherpa-onnx has no QNN execution provider, and the only QNN models in its `asr-models` release (checked 2026-12-24) are SenseVoice 5-second builds, which are non-streaming and multilingual. That check covers one release only; it does not show that no English streaming QNN model exists anywhere. Detailing this plan starts with a fresh model survey (sherpa-onnx releases, Qualcomm AI Hub model listings, Hugging Face), and if a usable, compatibly licensed English streaming QNN model exists, task-04 reuses it instead of writing a loop.
- Running everything in the standalone benchmark app built by `asr-benchmark` (`tools/asr-bench/android/`) as a new `qnn` flavor, so the NPU is measured without the Unity app first.
- The power, thermal and latency comparison against the CPU baseline from `asr-benchmark` `phase-3/task-05-sustained-thermal-runs` and `asr-integration` `phase-3/task-06-device-load-test`, plus decision D14.

### Out of Scope
- **Integrating the QNN path into the Unity app.** If D14 says adopt, a follow-up block is added when this plan is detailed or completed. That block puts a new `IStreamingRecognizer` implementation behind `RecognizerRegistry`, following the `asr-integration` patterns. Integration should come only after the decision.
- **Qualcomm's ahead-of-time toolchain (QAIRT/QNN SDK) on a Mac.** It is not supported on a macOS host (RESEARCH.md, Mac-host limits). On-device compilation is the path. An x86_64 Ubuntu machine is used only if precompiled context binaries prove necessary, and that would be an owner decision.
- **Cloud compilation (Qualcomm AI Hub).** Not the preferred path. Model files only, never user media (DEV_SETUP).
- **LiteRT NPU for vision (Face Landmarker).** Only if `m1-evaluation` shows vision dominates load. Recorded as an open question.
- **Translation and other models.** Deferred (ROADMAP "Later").

## Kill Criteria (provisional)

- After quantization and fixed-shape export, the EP's node-placement log shows that most of the encoder's compute stays on the CPU, so the HTP cannot host the model. In that case stop and record "QNN not viable for this model" for D14.
- Under the same protocol, the QNN configuration does not improve thermal headroom or the battery-drain proxy over the CPU baseline. This is a relative comparison over the owner-set session length, so D14 keeps the CPU.
- The quantized model's WER on the asr-benchmark corpus exceeds the CPU baseline by more than an owner-set tolerance recorded before measuring. Calibration may be retried once, then stop.

## Verification Strategy (provisional)

- **QNN execution works on the S25.** The benchmark app's `qnn` flavor logs which nodes ran on the HTP vs the CPU for a small reference model and for the chosen encoder. This is a device run, giving rung-4-equivalent evidence for the standalone app (convention 15).
- **The cache behaves as specified.**
  - The first run compiles and later runs load the cache, with timings recorded.
  - A forced key mismatch, such as a changed model hash, triggers a recompile.
  - Device logs plus a short scripted check.
- **Quantization preserves accuracy.** Mac-side WER on the corpus for float vs quantized models, run on the CPU and computed with `scs_eval` (pytest for the tooling, reported separately). Then the same check on the device.
- **The streaming loop matches the reference.** Token or text agreement with the CPU reference decoder on the corpus, with any disagreement rate reported. This is a device run.
- **The comparison is honest.** The sustained protocol is identical to asr-benchmark task-05, with metadata per constraint 2 and distributions (median plus tail), never single numbers.
- **D14 is decided.** The decision is recorded in this overview's Decisions, RESEARCH.md and the ROADMAP D14 row, including the license reading and the APK-size delta.

## Outline blocks

| Proposed task path | Title | Scope | Depends on | Likely to change because… |
|---|---|---|---|---|
| `task-01-qnn-hello-world` | QNN execution provider on the S25 | First read the Qualcomm runtime license terms (`qnn-runtime` and the ORT QNN AAR) in full and record them in RESEARCH.md (convention 9), before the AAR is added; the D14 decision itself stays in task-05. Then add a `qnn` flavor to the benchmark app with ORT (at the version the QNN AAR is validated with) and the QNN execution provider. Run a small, licensed reference ONNX model on the HTP. The block ends when the owner can see which nodes ran on the NPU and which fell back to the CPU, and compare HTP and CPU timings. Concepts: the HTP, execution providers, node placement and fallback, the ORT session options for QNN. | `asr-benchmark` `phase-1/task-02-bench-app-skeleton` merged | The ORT/QNN AAR versions or the Android 17 behaviour may differ from what is documented |
| `task-02-quantize-asr-model` | Quantize the chosen model with fixed shapes | Mac-side export of the D6 model's encoder with a fixed streaming chunk shape. QDQ INT8 (and INT16 where needed) quantization using calibration audio from licensed or consenting data. The block ends with WER for float vs quantized models on the CPU, using `scs_eval`. Concepts: quantization, calibration, QDQ graphs, static shapes vs streaming state. | D6 decided (`asr-benchmark` `phase-4/task-06-engine-decision`); the `scs_eval` package | The chosen engine family (transducer vs encoder-decoder) changes what can be exported and quantized |
| `task-03-context-cache-and-packaging` | On-device compile, cache and APK impact | Turn on `ep.context_enable`. Key the cache on model hash, `qnn-runtime` version and `Build.FINGERPRINT`, and recompile on mismatch or load failure. The block ends with first-compile vs cached-load measurements, the measured APK size delta (DEV_SETUP cites about 123 MB of v79 runtime libraries, a vendor figure not measured here) and a packaging check of the built APK: exactly one `libc++_shared.so` (convention 11) and no duplicate `libonnxruntime.so` between the ORT QNN AAR and the sherpa-onnx AAR (whichever ships its own ORT). Concepts: EP context binaries, compile caches, native library packaging. | task-01 | Qualcomm may ship smaller runtimes; it is unknown whether `libQnnHtpPrepare.so` can be dropped after compilation |
| `task-04-qnn-streaming-decode-loop` | Our own streaming decoder around the NPU encoder | The encoder runs on QNN per fixed chunk; the decoder, joiner and search run on the CPU, with streaming state carried between chunks. Output events use the asr-benchmark JSONL schema, so its metrics apply unchanged. The block ends with agreement against the CPU reference, plus RTF and latency on the corpus. Concepts: streaming transducer or encoder-decoder inference loops, chunk state, greedy search. | task-02, task-03 | The model architecture chosen in D6 decides how much of the loop must be rewritten |
| `task-05-power-thermal-comparison-and-d14` | Sustained comparison and decision D14 | Run CPU vs QNN under the asr-benchmark sustained protocol and the m1-evaluation sampler conventions: thermal status and headroom, a battery-drain or current proxy (Perfetto battery counters where available), RTF and latency drift. Record the Qualcomm runtime license reading (revocable; biometric and education restrictions per RESEARCH.md and the research digest, to re-read in full) and decide D14. The block ends with a measured report plus the decision. Concepts: energy measurement limits on phones, thermal headroom, honest comparison. | task-04; `m1-evaluation` `task-02-perf-thermal-capture` conventions | M1/M2 thermal results may show ASR is not the main heat source |

## Concepts the owner will learn

- **Execution providers and the QNN EP.** How ORT hands subgraphs to the NPU. https://onnxruntime.ai/docs/execution-providers/QNN-ExecutionProvider.html
- **Quantization: QDQ, calibration, INT8/INT16.** https://onnxruntime.ai/docs/performance/model-optimizations/quantization.html
- **EP context binaries (compile once, load fast).** https://onnxruntime.ai/docs/execution-providers/EP-Context-Design.html
- **The Hexagon HTP backend.** What it runs and its constraints. https://docs.qualcomm.com/bundle/publicresource/topics/80-63442-50/htp_backend.html
- **Thermal headroom on Android.** https://developer.android.com/games/optimize/adpf/thermal
- **Battery counters in traces.** https://perfetto.dev/docs/data-sources/battery-counters

## Key decisions

- **D14 NPU adoption** (ROADMAP): keep the CPU, or adopt QNN for ASR (and possibly vision). Decided in task-05 from measurements, the license and APK size.
- **D-npu-acceleration-1: where the decode loop lives.** Options are Kotlin/Java in the benchmark app, or C++ via the NDK (justified only if JNI overhead is measured to matter; AGENTS.md "native code only when justified"). Decided in task-04 with timings.
- **D-npu-acceleration-2: quantization precision.** INT8 everywhere vs mixed INT8/INT16. Decided in task-02 from WER deltas.

## Dependencies

- **M1 complete:**
  - `asr-benchmark` merged: the bench app, corpus, metrics and D6.
  - `asr-integration` merged: the `IStreamingRecognizer` contract and the load-test baseline from `phase-3/task-06-device-load-test`.
  - `m1-evaluation` `task-02-perf-thermal-capture`: the sampler conventions.
- **The `scs_eval` package and venv:** created by `timebase-replay` `phase-2/task-03-clock-domain-probe`, extended by `asr-benchmark` `phase-1/task-01-corpus-and-metrics`.
- **License rows in RESEARCH.md** for the ORT QNN AAR, `qnn-runtime` and the reference model, recorded in task-01 before any are added (convention 9).

## Contracts

Consumes the benchmark JSONL schema of `asr-benchmark` (`tools/asr-bench/`) and, for any later app integration, `asr-integration/contracts/recognizer-events.md`. It produces none.

## Key Files (expected)

| File/Directory | Relevance |
|---|---|
| `tools/asr-bench/android/` (new `qnn` flavor, engine adapter) | Where QNN runs first |
| `tools/asr-bench/models/qnn.manifest.json` | Model and runtime artifacts, with checksums and licenses |
| `tools/eval/scs_eval/` (quantization and WER helpers) | Mac-side quantization checks |
| `docs/measurements/npu-*.md` | Results per constraint 2 |
| `docs/ai-knowledge/integrations/npu-qnn.md` | KB doc |

## Open Questions

- Should vision (MediaPipe Face Landmarker, a TFLite model) move to the NPU through LiteRT (https://ai.google.dev/edge/litert/android/npu/qualcomm)? Provisional: only if `m1-evaluation` shows vision dominates load, and then as an added block.
- Is the HTP shared or contended when the XREAL SDK or display pipeline also uses DSP resources? Provisional: unknown; observe in task-05 with the glasses attached.
- Can precompiled context binaries avoid shipping `libQnnHtpPrepare.so`? Provisional: investigate in task-03; an ahead-of-time compile needs a non-Mac host (owner decision).

## Risks

- **No English streaming QNN model was found in the checked release, so the decode loop may be ours.** Mitigation: repeat the model survey when detailing; the CPU reference decoder from `asr-benchmark` serves as the oracle, and agreement is checked per chunk.
- **The Qualcomm runtime license is reportedly revocable and restricts biometric and education uses (RESEARCH.md: reportedly, not independently verified).** Mitigation: task-01 reads it in full and records it before adding anything, and state in D14 whether face-based attribution touches the "biometric" wording. RESEARCH.md says the terms were "reportedly" confirmed and the research digest says verified; re-read them. Not legal advice.
- **APK size and packaging conflicts.** Mitigation: measure in task-03; keep exactly one `libc++_shared.so`.
- **Android 17 and preview SDK instability.** Mitigation: benchmark outside Unity first; record versions per constraint 2.

## Success Criteria

- [ ] QNN execution with a node-placement log on the S25 for the reference model and the chosen encoder
- [ ] Cache behaviour (compile, load, recompile on mismatch) measured and documented
- [ ] Float vs quantized WER reported, with the owner-set tolerance recorded beforehand
- [ ] Own streaming decode loop agrees with the CPU reference within a reported rate
- [ ] CPU vs QNN sustained comparison recorded per constraint 2, as distributions
- [ ] D14 decided and recorded, including the license reading and APK delta
- [ ] KB doc written; RESEARCH.md license rows added before each dependency

## References

- **Related plans**: `asr-benchmark`, `asr-integration`, `m1-evaluation`; ROADMAP D6 and D14
- **Docs**: DEV_SETUP "Optional local NPU compile path"; RESEARCH.md "Software stack options" (Acceleration) and "Mac-host limits"
- **Versions (checked 2026-12-24)**:
  - Maven `com.qualcomm.qti:onnxruntime-android-qnn` 2.9.0 and `com.qualcomm.qti:qnn-runtime` 2.53.0 (https://central.sonatype.com/artifact/com.qualcomm.qti/qnn-runtime)
  - `com.microsoft.onnxruntime:onnxruntime-android` 1.32.0 is the newest standalone ORT, listed for reference only; the plan pins the ORT version the QNN AAR is validated with (DEV_SETUP: 1.30.0)
  - LiteRT 2.5.0 (Google Maven)
- **Model availability (checked 2026-12-24, one release only)**: sherpa-onnx `asr-models` release QNN assets are SenseVoice 5-second builds only (https://github.com/k2-fsa/sherpa-onnx/releases); re-survey when detailing
- **Links**: checked 2026-12-24
