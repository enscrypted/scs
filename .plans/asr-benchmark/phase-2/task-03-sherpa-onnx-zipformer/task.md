# Task: sherpa-onnx streaming Zipformer on the S25 CPU

**Plan**: Streaming offline ASR benchmark on the S25 CPU (asr-benchmark)
**Phase**: 2
**Task ID (phase-local)**: task-03
**Task Path**: phase-2/task-03-sherpa-onnx-zipformer
**Depends On**: phase-1/task-01-corpus-and-metrics, phase-1/task-02-bench-app-skeleton
**Issue**: none
**Milestone**: [M1 One speaker, quiet room](../../../ROADMAP.md#1-product-goal-and-milestones)
**Verification rung required**: rung-4-equivalent evidence for the standalone bench app (ROADMAP convention 15): the engine runs the corpus on the S25; results pulled, summarized and recorded per constraint 2. No Unity rung is claimed
**Revisit before executing**: ⚠ glasses scripted subset availability (task-01 / `audio-capture` `task-05-audio-recording-and-av-sync`); ⚠ current sherpa-onnx release and English streaming model list (re-check; 2.0.4 and the model names below are as of 2026-12-24; anything not recorded in RESEARCH.md by task-02 blocks this task)

What may change: if the glasses subset is missing, run LibriSpeech + MUSAN mixes now and re-run the glasses subset when it exists (same configurations, recorded as a follow-up result file).

## Objective

Add a sherpa-onnx adapter (flavor `sherpa`) to the bench app, run English streaming Zipformer transducer models in a small set of configurations (model, INT8 vs FP32, threads, chunking/endpointing) over the corpus in real-time and max-speed modes, and record the results.

## Why it matters

sherpa-onnx is the most complete offline streaming toolkit in the candidate list (Apache-2.0, prebuilt Android AAR, streaming Zipformer, VAD, denoisers) and the only third-party S25-class CPU figure is for it. Measuring it on the owner's phone and microphone is the first half of decision D6.

## Concepts you will learn

- **Transducer (RNN-T) models**: an encoder turns audio frames into features, a prediction network models the text so far, and a joiner combines them to emit tokens (or "blank") frame by frame — which is what makes them naturally streaming. Zipformer is an efficient encoder architecture used by the k2/icefall project.
  - https://arxiv.org/abs/1211.3711
  - https://arxiv.org/abs/2310.11230
  - https://k2-fsa.github.io/sherpa/onnx/pretrained_models/online-transducer/zipformer-transducer-models.html
- **Chunked streaming and endpointing**: streaming encoders process audio in chunks with limited look-ahead; larger chunks usually improve accuracy and add latency. Endpointing rules (trailing silence after speech, maximum utterance length) decide when a result becomes final.
  - https://k2-fsa.github.io/sherpa/ncnn/endpoint.html
- **Greedy vs beam search decoding**: greedy picks the best token each step (fast); modified beam search keeps several hypotheses (slower, sometimes more accurate). Measure both if the engine exposes them.
- **INT8 quantization**: storing weights (and sometimes activations) as 8-bit integers shrinks the model and often speeds CPU inference, sometimes at an accuracy cost; it must be measured, not assumed.
  - https://onnxruntime.ai/docs/performance/model-optimizations/quantization.html
- **Using a native library from Kotlin**: the AAR packages JNI `.so` files (including an ONNX Runtime and `libc++_shared.so`) plus a Kotlin/Java API; models are files loaded from storage.
  - https://k2-fsa.github.io/sherpa/onnx/android/index.html

## Context

- Version (2026-12-24): sherpa-onnx v2.0.4 (2026-12-09). Distribution: GitHub release assets (`sherpa-onnx-2.0.4.aar`, also `sherpa-onnx-static-link-onnxruntime-2.0.4.aar`), not Maven Central. License Apache-2.0. Re-check the latest release at execution; use a release, not `nightly`.
- English streaming Zipformer models listed on the model page (2026-12-24): `sherpa-onnx-streaming-zipformer-en-2023-06-26`, `sherpa-onnx-streaming-zipformer-en-2023-02-21`, a 20M English model (`sherpa-onnx-streaming-zipformer-en-20M-…`; exact name from the page). **Exclude** `…-en-2023-06-21` (training data with unverified GigaSpeech terms, research digest) and any "kroko" model (license "other"). phase-1/task-02-bench-app-skeleton recorded the AAR and each candidate model (license, training-data note, check date) in `RESEARCH.md` before this phase (AGENTS.md constraint 4, ROADMAP convention 9). Use only recorded artifacts. If the release or model list changed and a needed artifact is not recorded, mark this task `blocked` and ask the owner: the owner either records it in RESEARCH.md on the plan branch first (a plan edit, possible because learning mode never runs task-03 and task-04 at the same time) or picks a recorded artifact.
- Third-party reference only, **not measured here, and unverified** (the paper could not be fetched during planning; the figure is as cited in RESEARCH.md): arXiv 2612.14803 reports RTF 0.0258 for a 24M English streaming model on a Galaxy S25 Ultra CPU (sherpa-onnx v2.0.2, ORT 1.28.2, INT8, 0.96 s chunks, 2–4 threads). Use it to sanity-check order of magnitude only.
- Silero VAD v6.3 is available inside sherpa-onnx; this task may record how endpointing behaves with and without VAD, but the VAD decision is D7 (`audio-capture` `task-04-levels-and-vad`).
- Benchmark limits to state in every result file: pre-recorded input, no Unity, no camera/render load, phone state per summary record.
- Desktop availability matters for D9: note that the v2.0.4 release ships `sherpa-onnx-native-lib-osx-aarch64-2.0.4.jar` (macOS arm64 natives for the Java API); record whether a C API/shared library for macOS is also available.

## Before You Start

- [ ] Every task in `Depends On` is `complete` or `adapted` with review `passed` or `waived` on the plan branch (merged)
- [ ] This task's `status.md` is not already `in-progress` or `complete` (if it is, investigate first)
- [ ] Read ROADMAP section 7 (learning-mode gates); licensing of models is a risk area (both reviewers + re-review)
- [ ] Re-check the sherpa-onnx release and model list against the RESEARCH.md rows written by task-02; anything unrecorded → `blocked`, ask the owner (Context)
- [ ] The owner-set WER threshold is committed in `tools/asr-bench/README.md` (task-01); never run an engine before it exists

## Scope

**In**: an engine manifest with checksums for `fetch-bench-models.sh`, sherpa flavor and adapter, configuration matrix (kept small: e.g. 2–3 models × INT8/FP32 × 2 thread counts × default endpointing, plus one chunk-size variation if the model supports it), runs in both modes over all corpus subsets, summarized result file, licenses recorded.

**Out**: Unity integration; NPU; custom model training or export; tuning beyond the listed matrix (note ideas for later).

## File Ownership

| File | Action | Notes |
|------|--------|-------|
| `tools/asr-bench/models/sherpa.manifest.json` | create | AAR and model entries (`name`, `version`, `url`, `sha256`, `license`, `dest`) read by `tools/asr-bench/fetch-bench-models.sh`; artifacts land in gitignored locations |
| `tools/asr-bench/android/app/sherpa.gradle.kts` | modify | Dependency on the local AAR for the `sherpa` flavor |
| `tools/asr-bench/android/app/src/sherpa/java/.../SherpaEngine.kt` | create | Adapter implementing `AsrEngine` |
| `tools/asr-bench/configs/sherpa-*.json` | create | Configuration matrix entries |
| `docs/measurements/asr-bench-sherpa-{YYYY-MM-DD}.md` | create | Results (date from `date`) |

### Do NOT Modify

- `tools/asr-bench/android/app/moonshine.gradle.kts`, `app/src/moonshine/**`, `tools/asr-bench/models/moonshine.manifest.json`, `tools/asr-bench/configs/moonshine-*.json` — owned by phase-2/task-04-moonshine-streaming (same phase)
- `tools/asr-bench/android/app/build.gradle.kts`, shared app sources, `tools/asr-bench/run-bench.sh`, `tools/asr-bench/fetch-bench-models.sh` — owned by phase-1/task-02-bench-app-skeleton (fix there via a defect if needed)
- `RESEARCH.md` — license rows were written by phase-1/task-02-bench-app-skeleton; phase-4/task-06-engine-decision records the decision (keeps the two phase-2 tasks from editing the same file)

## Implementation Steps

### Step 1: Licenses checked, artifacts fetched
With the owner, compare the release notes and each model card with the RESEARCH.md rows from task-02 (stop if anything is unrecorded, see Context). Write `sherpa.manifest.json` with URL and SHA-256 per artifact and fetch with `tools/asr-bench/fetch-bench-models.sh sherpa` (no artifacts in git; checksum verification fails loudly). Explain why licensing comes before code here.

### Step 2: The adapter
Wire the AAR into the `sherpa` flavor; implement `SherpaEngine` mapping `acceptPcm16` to the online recognizer's stream (float samples at 16 kHz), `poll` to decode-while-ready plus partial text, endpoint detection to `final` events; expose config keys (model dir, num threads, decoding method, endpoint rules). Show and explain the transducer streaming loop. Alternative rejected: calling the C API directly via JNI (more code, no gain for a benchmark).

### Step 3: Smoke run
One model, one config, a few utterances on the S25 in real-time mode; check events look sane (partials grow, finals appear at utterance ends) and that the APK's merged native libs include exactly what you expect (list `lib/arm64-v8a/` — note ORT and `libc++_shared.so` for `asr-integration`). Record APK size delta.

### Step 4: Configuration matrix
Write the config files; agree with the owner on the matrix size before running. Cool-down protocol between runs (task-02 README stub: thermal status NONE and a recorded idle period). Run real-time (latency) and max-speed (RTF) for each config over all subsets with `run-bench.sh --flavor sherpa --models-dir … --config …`.

### Step 5: Summarize and record
Pull results, run `tools/eval/.venv/bin/python -m scs_eval report` (latency distributions from real-time runs, on wall time as defined in task-01; RTF from max-speed runs), write `docs/measurements/asr-bench-sherpa-{date}.md` with constraint-2 metadata, per-subset WER and latency distributions (n, median, p90, p95, max), RTF, peak PSS, APK size, notes on failure modes (hallucinated words, long silences, numbers). Compare against the owner's WER threshold. Mention the third-party figure only as context, labelled.

## Testing

- [ ] Kotlin unit test for the adapter's config parsing and sample conversion (PCM16 → float scaling)
- [ ] Device runs complete for every matrix entry (rung-4-equivalent for the bench app); JSONL parses; report generated
- [ ] `git status` clean of AARs, models, corpus, raw results; `pre-commit-check` passes

Test data: task-01 corpus (licensed + consenting scripted recordings), outside git.

## Documentation / KB Updates

- [ ] Result file in `docs/measurements/`
- [ ] RESEARCH.md not edited here (rows from task-02; decision in task-06); note any license detail the model cards added in `status.md` for task-06
- [ ] KB doc deferred to task-06 (state in status)

## Owner Review Checklist

- [ ] Every model used has a recorded, acceptable license; excluded models are not present
- [ ] Result file has all constraint-2 fields and states the benchmark limits
- [ ] No number in the result file lacks n and tail
- [ ] Questions you should be able to answer: How does a transducer emit text while audio is still arriving? What do chunk size and endpoint rules trade off? Did INT8 change WER or latency on *your* data? Which native libraries does the AAR add, and why does that matter for Unity later?

## Completion Criteria

- [ ] sherpa flavor builds; all matrix runs done on the S25
- [ ] `docs/measurements/asr-bench-sherpa-{date}.md` written with constraint-2 metadata
- [ ] Only artifacts recorded in RESEARCH.md (by task-02) were fetched and used
- [ ] Documentation / KB updates done or explicitly not needed
- [ ] Changes committed on `task/asr-benchmark/phase-2/task-03-sherpa-onnx-zipformer`
- [ ] `status.md` updated

## Kill Criteria

- Every sherpa configuration has max-speed RTF ≥ 1.0 on the S25 → record it, stop the matrix, report (feeds the plan-level kill criterion).

## Risks, Open Questions, Decisions Needed

- Risk: the static-link vs shared ONNX Runtime AAR variants behave differently in size and conflicts — measure the default AAR; note the static variant as an option for `asr-integration`.
- Open: beam search exposed in the Kotlin API for online models? — provisional: run greedy for all configs and modified beam search for the best model only, if available.
- Decision needed from the owner: the configuration matrix size (Step 4).
