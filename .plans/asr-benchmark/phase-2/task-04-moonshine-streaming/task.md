# Task: Moonshine streaming on the S25 CPU

**Plan**: Streaming offline ASR benchmark on the S25 CPU (asr-benchmark)
**Phase**: 2
**Task ID (phase-local)**: task-04
**Task Path**: phase-2/task-04-moonshine-streaming
**Depends On**: phase-1/task-01-corpus-and-metrics, phase-1/task-02-bench-app-skeleton
**Issue**: none
**Milestone**: [M1 One speaker, quiet room](../../../ROADMAP.md#1-product-goal-and-milestones)
**Verification rung required**: rung-4-equivalent evidence for the standalone bench app (ROADMAP convention 15): the engine runs the corpus on the S25; results pulled, summarized and recorded per constraint 2. No Unity rung is claimed
**Revisit before executing**: ⚠ glasses scripted subset availability (task-01 / `audio-capture` `task-05-audio-recording-and-av-sync`); ⚠ current Moonshine release, Android API and model licenses (0.1.6 as of 2026-12-24)

What may change: as in task-03, the glasses subset may be a follow-up run; the Android API surface may differ from the 0.1.x quickstart.

## Objective

Add a Moonshine adapter (flavor `moonshine`) to the bench app, run the English streaming models (Tiny, Small, Medium) over the corpus in real-time and max-speed modes with the same metrics as task-03, and record the results. Optionally (stretch) add a Vosk baseline adapter.

## Why it matters

Moonshine is a different model family (encoder–decoder designed for low-latency on-device English) with permissive English models; comparing it with a transducer on the same phone, corpus and metrics is the second half of decision D6.

## Concepts you will learn

- **Encoder–decoder ASR vs transducers**: an encoder–decoder (Whisper-like) model encodes a span of audio, then an autoregressive decoder generates text token by token; streaming variants re-encode or cache as audio grows. Transducers emit per frame. The trade-offs show up as different partial-text behavior and compute patterns, which is why both are measured.
  - https://arxiv.org/abs/2410.15608
  - https://github.com/moonshine-ai/moonshine
- **ONNX Runtime on the CPU**: Moonshine runs its models through ONNX Runtime (CPU only by design per RESEARCH.md); thread count and the number of decode steps drive cost.
  - https://onnxruntime.ai/docs/
- **Reading a leaderboard number correctly**: vendor-stated WERs on the Open ASR Leaderboard (Tiny 12.00, Small 7.84, Medium 6.65 — third-party) come from curated English test sets, not glasses-captured conversation; they set expectations, not results.
  - https://huggingface.co/spaces/hf-audio/open_asr_leaderboard

## Context

- Version (2026-12-24): Moonshine 0.1.6 (GitHub release 2026-11-06); Android artifact `ai.moonshine:moonshine-voice` 0.1.6 on Maven Central; quickstart: https://moonshine-voice.readthedocs.io/en/latest/quickstart/ . Code and English/streaming models MIT; legacy non-English models are non-commercial → **excluded** (AGENTS.md constraint 4).
- Same benchmark limits as task-03 (pre-recorded input, no Unity, no render load).
- Moonshine has a built-in VAD in some APIs; record whether it is used, because VAD affects finalization latency (D7 is decided elsewhere).
- Optional Vosk baseline: Apache-2.0; older accuracy (research digest: 9.85 WER for `small-en` on LibriSpeech test-clean, third-party). Latest GitHub release tag seen 2026-12-24: v0.3.50 (2024); RESEARCH.md lists Maven 0.3.75 — re-check before use. Stretch only.
- Desktop availability for D9: Moonshine lists macOS among supported platforms (quickstart); record what the macOS route is (Python, C API, prebuilt library).

## Before You Start

- [ ] Every task in `Depends On` is `complete` or `adapted` with review `passed` or `waived` on the plan branch (merged)
- [ ] This task's `status.md` is not already `in-progress` or `complete` (if it is, investigate first)
- [ ] Read ROADMAP section 7; licensing of models is a risk area
- [ ] Re-check Moonshine version, Maven coordinates and model licenses against the RESEARCH.md rows written by phase-1/task-02-bench-app-skeleton; anything unrecorded → mark this task `blocked` and ask the owner (the owner records it on the plan branch first, or picks a recorded artifact)
- [ ] The owner-set WER threshold is committed in `tools/asr-bench/README.md` (task-01); never run an engine before it exists

## Scope

**In**: an engine manifest for model files (if not bundled in the AAR) with checksums, read by `tools/asr-bench/fetch-bench-models.sh`, Maven dependency in the moonshine flavor, adapter, config matrix (Tiny/Small/Medium × 2 thread counts), runs in both modes over all subsets, result file, licenses recorded. Stretch: Vosk adapter in its own flavor, only with the owner's go-ahead.

**Out**: non-English models; Unity integration; NPU.

## File Ownership

| File | Action | Notes |
|------|--------|-------|
| `tools/asr-bench/models/moonshine.manifest.json` | create | Model entries (`name`, `version`, `url`, `sha256`, `license`, `dest`) for `fetch-bench-models.sh`; skip if models ship inside the Maven artifact (say so) |
| `tools/asr-bench/android/app/moonshine.gradle.kts` | modify | Maven dependency for the `moonshine` flavor |
| `tools/asr-bench/android/app/src/moonshine/java/.../MoonshineEngine.kt` | create | Adapter |
| `tools/asr-bench/configs/moonshine-*.json` | create | Matrix entries |
| `docs/measurements/asr-bench-moonshine-{YYYY-MM-DD}.md` | create | Results |

### Do NOT Modify

- `tools/asr-bench/android/app/sherpa.gradle.kts`, `app/src/sherpa/**`, `tools/asr-bench/models/sherpa.manifest.json`, `tools/asr-bench/configs/sherpa-*.json` — owned by phase-2/task-03-sherpa-onnx-zipformer (same phase)
- `tools/asr-bench/run-bench.sh`, `tools/asr-bench/fetch-bench-models.sh` — owned by phase-1/task-02-bench-app-skeleton
- `tools/asr-bench/android/app/build.gradle.kts` and shared app sources — owned by task-02. A Vosk flavor would need a `build.gradle.kts` change: do it only after task-03 has merged, or as a separate follow-up, never in parallel with task-03
- `RESEARCH.md` — license rows were written by phase-1/task-02-bench-app-skeleton; phase-4/task-06-engine-decision records the decision (keeps the two phase-2 tasks from editing the same file). The optional Vosk baseline (Step 6) also needs a RESEARCH.md row before it is fetched: if task-02 did not record it, the owner records it on the plan branch first

## Implementation Steps

### Step 1: Licenses and artifacts
Compare the release notes and model licenses with the RESEARCH.md rows from task-02 with the owner; confirm which models are streaming English and MIT. Write `moonshine.manifest.json` if model files are fetched separately and fetch with `tools/asr-bench/fetch-bench-models.sh moonshine`. Explain why the non-English models are excluded.

### Step 2: The adapter
Add the Maven dependency to the moonshine flavor; implement `MoonshineEngine` using the streaming/transcriber API: feed audio, read growing text as partials, map line/segment completion to finals. Show how partial text evolves differently from the transducer (rewrites vs appends) and how the adapter records that faithfully (no smoothing in the benchmark). Alternative rejected: the Python package on the Mac as the benchmark (not the target device).

### Step 3: Smoke run and native libraries
One model, a few utterances; list `lib/arm64-v8a/` in the APK (ORT copy, `libc++_shared.so`) and the APK size delta, for `asr-integration`.

### Step 4: Matrix runs
Agree the matrix with the owner; cool-down protocol between runs; real-time and max-speed runs for Tiny/Small/Medium × thread counts over all subsets.

### Step 5: Summarize and record
Result file (via `tools/eval/.venv/bin/python -m scs_eval report`) with constraint-2 metadata, per-subset WER and latency distributions (real-time runs, wall time as defined in task-01), RTF, PSS, APK size, behavior notes (text rewrites, punctuation/casing, hallucination on silence). Leaderboard figures only as labelled context.

### Step 6 (stretch, owner go-ahead): Vosk baseline
Only if the owner wants a baseline and task-03 has merged: Vosk flavor and adapter, one English model, same runs, separate result file.

## Testing

- [ ] Kotlin unit test for adapter config parsing and event mapping (fake transcript updates → partial/final events)
- [ ] Device runs for every matrix entry (rung-4-equivalent for the bench app); JSONL parses; report generated
- [ ] `git status` clean of models and raw results; `pre-commit-check` passes

## Documentation / KB Updates

- [ ] Result file(s) in `docs/measurements/`
- [ ] RESEARCH.md not edited here (rows from task-02; decision in task-06); note any license detail found in the artifacts in `status.md` for task-06
- [ ] KB doc deferred to task-06

## Owner Review Checklist

- [ ] Only MIT English models used; licenses recorded before use
- [ ] Partial-text behavior described honestly (rewrites counted, not hidden)
- [ ] Result file complete per constraint 2
- [ ] Questions you should be able to answer: How does an encoder–decoder model produce partial text, and why might it rewrite earlier words? Why can a smaller model win on latency but lose on WER? How do your numbers compare with the leaderboard, and why might they differ?

## Completion Criteria

- [ ] moonshine flavor builds; all matrix runs done on the S25
- [ ] `docs/measurements/asr-bench-moonshine-{date}.md` written
- [ ] Only artifacts recorded in RESEARCH.md were fetched and used
- [ ] Documentation / KB updates done or explicitly not needed
- [ ] Changes committed on `task/asr-benchmark/phase-2/task-04-moonshine-streaming`
- [ ] `status.md` updated

## Kill Criteria

- Every Moonshine configuration has max-speed RTF ≥ 1.0 on the S25 → record it, stop the matrix, report.

## Risks, Open Questions, Decisions Needed

- Risk: the 0.1.x Android API changes between releases — pin the version used and record it.
- Open: do the Maven artifacts bundle model weights? — provisional: check the artifact contents; if bundled, record the APK size effect and the model license from the artifact.
- Decision needed: whether to run the optional Vosk baseline (Step 6).
