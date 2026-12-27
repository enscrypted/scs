# Plan: Streaming offline ASR benchmark on the S25 CPU

**Status**: not-started
**Type**: technical
**Created**: 2026-12-24
**Target Date**: none
**Issue**: none
**Base branch**: master
**Plan branch**: plan/asr-benchmark
**Unattended**: not checked
**Roadmap**: [ROADMAP](../ROADMAP.md) — milestone M1 (decision D6, feeds D7 and D9)

## Outcome

**Before**: Nobody knows which offline streaming speech recognizer can caption conversation on the Galaxy S25 CPU, how accurate it is on speech captured by the XREAL glasses, how quickly it shows useful text, or whether it stays cool over a session. The only performance figure is third-party (a Galaxy S25 Ultra, a different phone and workload).
**After**: The owner has measured distributions (WER, first-partial latency, finalization latency, RTF, memory, thermal behavior over a sustained run) for at least two engines (sherpa-onnx streaming Zipformer and Moonshine streaming) on the owner's S25, on a corpus that includes scripted speech recorded through the glasses, and a recorded engine/model decision (D6) with its license and integration route.
**Measure**: `docs/measurements/asr-bench-*.md` result files with full constraint-2 metadata, and the decision record in this overview's Decisions table and in `RESEARCH.md`.
**Hypothesis**: Measuring the candidates on the target phone with the target microphone, in a harness that isolates the engine from Unity, gives a choice that `asr-integration` can build on without re-litigating it, and exposes early whether CPU-only ASR is viable for M1.

## Objective

Build a reusable ASR evaluation toolkit (Python metrics + a standalone Android benchmark app), measure the candidate engines on the S25 CPU, and choose the engine and model for M1.

## Scope

### In Scope
- `tools/eval/scs_eval/` Python package (created and installed editable by `timebase-replay`; extended here): text normalization, a hand-built WER (no new dependency), wall-time latency metrics, distribution reports, results template (shared later with `m1-evaluation`)
- Corpus definition: LibriSpeech test-clean subset, original conversational scripts read by consenting speakers through the glasses, hand-labelled speaking intervals for short clips in the canonical `labels.csv` format (ROADMAP convention 3; nanoseconds from file start for corpus files), MUSAN noise mixing at controlled SNRs
- License records in `RESEARCH.md` (dev-only) for the bench app's build tooling and every engine artifact and model, written by phase-1/task-02-bench-app-skeleton before anything is added or fetched (AGENTS.md constraint 4, ROADMAP conventions 9 and 10); this plan adds no Python package
- A standalone Kotlin Android benchmark app in `tools/asr-bench/android/` with an engine adapter interface, real-time and max-speed feeding, event timestamps, thermal and memory sampling, JSONL output
- Adapters for sherpa-onnx 2.0.4 (streaming Zipformer, English) and Moonshine 0.1.6 (streaming, English Tiny/Small/Medium); Vosk as an optional baseline
- Sustained thermal runs for the top configurations
- Decision D6 with license records, integration route and Editor/desktop availability (input to D9)

### Out of Scope
- Integration into Unity — `asr-integration` (it also owns the in-app full-pipeline load test, `phase-3/task-06-device-load-test`)
- Pipeline events through `IEventSink` — not applicable: the bench app runs outside Unity and writes its own JSONL (ROADMAP convention 1 applies to app stages)
- NPU/QNN acceleration — NPU track N (`npu-acceleration`), only after a CPU baseline exists
- whisper.cpp — not natively streaming; its Unity wrapper is stale (RESEARCH.md stack table)
- Platform recognizers (Android `SpeechRecognizer`, ML Kit GenAI) — may use remote servers or proprietary terms; violate constraint 1
- NVIDIA Open Model License models (Nemotron streaming, Parakeet-unified) — termination and guardrail terms; avoid bundling (RESEARCH.md)
- Speaker diarization and VAD decisions — VAD is D7 (`audio-capture` `task-04-levels-and-vad`, revisited after this plan)
- Noisy-hall conditions beyond controlled SNR mixing — M3 `noisy-audio`

## Kill Criteria

- **No candidate keeps up with real time on the CPU**: every configuration's sustained RTF is ≥ 1.0 on the S25 (task-03/04/05) → pause the plan, try the smallest models and fewer threads once; if still ≥ 1.0, bring the NPU track forward and revisit M1 scope with the owner.
- **Accuracy unusable on glasses speech**: every candidate's WER on the scripted glasses subset exceeds the owner-set threshold recorded in task-01 **before** any engine is measured → stop and decide with the owner (capture-path investigation in `audio-capture`, larger models, or a different engine family).
- **Thermal wall**: every top configuration reaches `THERMAL_STATUS_SEVERE` (or worse) within the owner-set session length in task-05 → no CPU engine is viable for continuous captioning as configured; decide with the owner before `asr-integration`.

## Verification Strategy

- Metrics compute what they claim (WER, latencies, distributions) → pytest unit tests with hand-computed fixtures in `tools/eval/tests/`, run with `tools/eval/.venv/bin/python -m pytest` and reported as `pytest: N passed` (task-01; ROADMAP convention 15: Mac-side Python claims no Unity rung)
- Benchmark harness timestamps and feeding are correct → null/echo adapter run on the S25: `check_results.py` (standard library only) reports wall vs audio duration in real-time mode, monotonic events and `utt_start` records (task-02; rung-4-equivalent evidence for the standalone bench app, convention 15)
- Each engine runs the full corpus on the S25 → result files with per-utterance JSONL pulled and summarized; latency on wall time from real-time runs, RTF from max-speed runs; constraint-2 metadata complete (task-03, task-04; rung-4-equivalent for the bench app)
- Sustained behavior measured → thermal status/headroom time series and RTF/latency drift for each top configuration over the owner-set session length, on battery (task-05; rung-4-equivalent for the bench app)
- Licenses before dependencies → RESEARCH.md rows for every artifact and model exist before phase 2 fetches anything (task-02 Step 0; reviewer check; `fetch-bench-models.sh` refuses unrecorded entries); licensing is an AGENTS.md risk area: both reviewers plus re-review
- Decision traceable → task-06's `compare.py` regenerates the report table from the result data, with pytest on fixture files (task-06; `pytest: N passed`, no Unity rung); the report cites only numbers present in the result files; RESEARCH.md rows checked against what was actually used
- WER threshold set before measuring → committed in `tools/asr-bench/README.md` by task-01; tasks 03/04 check it exists before any engine run
- No model weights, AARs, corpus audio or recordings committed → `pre-commit-check` and `git status` review in every task; gitignore entries added in task-01/02
- Reviewed by fresh-context reviewer agents (Claude) and a cross-agent reviewer (Codex) on 2026-12-24 during the planning PR: 3 rounds; rounds 1–2 findings fixed and re-reviewed; round-3 findings fixed in a final pass that was not re-reviewed (3-round cap reached; see the planning PR summary)

## Phases

| Phase | Name | Tasks | Dependencies | Description |
|-------|------|-------|--------------|-------------|
| 1 | Toolkit | task-01, task-02 | `foundations` and `timebase-replay` merged | Metrics package and corpus; license records; standalone benchmark app with a null adapter |
| 2 | Engines | task-03, task-04 | Phase 1 | sherpa-onnx and Moonshine adapters measured on the corpus |
| 3 | Sustained | task-05 | Phase 2 | Long runs of the top configurations |
| 4 | Decision | task-06 | Phase 3 | Comparison script, D6 report and records |

## Task Summary

| Task Path | Title | Phase | Depends On | Blocks |
|-----------|-------|-------|------------|--------|
| phase-1/task-01-corpus-and-metrics | Corpus definition and the `scs_eval` metrics package | 1 | — | phase-2/task-03-sherpa-onnx-zipformer, phase-2/task-04-moonshine-streaming |
| phase-1/task-02-bench-app-skeleton | License records and standalone Android benchmark app with a null adapter | 1 | — | phase-2/task-03-sherpa-onnx-zipformer, phase-2/task-04-moonshine-streaming |
| phase-2/task-03-sherpa-onnx-zipformer | sherpa-onnx streaming Zipformer on the S25 CPU | 2 | phase-1/task-01-corpus-and-metrics, phase-1/task-02-bench-app-skeleton | phase-3/task-05-sustained-thermal-runs |
| phase-2/task-04-moonshine-streaming | Moonshine streaming on the S25 CPU | 2 | phase-1/task-01-corpus-and-metrics, phase-1/task-02-bench-app-skeleton | phase-3/task-05-sustained-thermal-runs |
| phase-3/task-05-sustained-thermal-runs | Sustained thermal runs of the top configurations | 3 | phase-2/task-03-sherpa-onnx-zipformer, phase-2/task-04-moonshine-streaming | phase-4/task-06-engine-decision |
| phase-4/task-06-engine-decision | Engine and model decision (D6) | 4 | phase-3/task-05-sustained-thermal-runs | — |

## Branch Convention

Plan branch: `plan/asr-benchmark`, cut from `origin/master` when the plan starts (roadmap section 7: plan files reach `master` through the planning PR first); holds these plan files and every merged task. Task branches: `task/asr-benchmark/{task-path}`, cut from the plan branch tip and merged back (`--no-ff`) after review and the owner's OK. One PR, plan branch → `master`, at completion (plan-lifecycle.md sections 6 and 8).

## Key Files

| File/Directory | Relevance |
|----------------|-----------|
| `tools/eval/scs_eval/__init__.py` | Package created and installed editable (`tools/eval/pyproject.toml`) by `timebase-replay` `phase-2/task-03-clock-domain-probe`; task-01 extends the package |
| `tools/eval/scs_eval/normalize.py` | Versioned text normalization for WER (task-01) |
| `tools/eval/scs_eval/wer.py` | Hand-built word-level edit distance with substitution/deletion/insertion counts (task-01) |
| `tools/eval/scs_eval/latency.py` | First-partial and finalization latency on wall time (real-time runs), word emission delay, RTF (task-01) |
| `tools/eval/scs_eval/stats.py` | Distribution summary: n, median, p90, p95, max, one stated percentile method (task-01) |
| `tools/eval/scs_eval/drift.py` | Windowed medians/p95 of RTF and latency, thermal status timeline (task-05) |
| `tools/eval/scs_eval/sessions/labels.py` | The only Python `labels.csv` reader (from `timebase-replay` `phase-3/task-04-session-format`); reused here, not duplicated |
| `tools/eval/scs_eval/report.py`, `results_template.md` | Results Markdown with constraint-2 metadata (task-01) |
| `tools/eval/scs_eval/corpus.py` | Corpus manifest schema and validator (task-01) |
| `tools/eval/scs_eval/__main__.py` | CLI: `python -m scs_eval report|wer|labels-check|manifest-check` (task-01); `m1-evaluation` `task-01-metrics-scripts` adds subcommands and placement modules |
| `tools/eval/tests/` | pytest tests for the package |
| `tools/eval/requirements.txt` | Owned by `timebase-replay`; not modified by this plan (numpy, soundfile and pytest come from there; WER needs no new package) |
| `tools/asr-bench/corpus/manifest.example.json`, `labels.example.csv` | Corpus manifest and label examples; real manifests, labels and audio live outside git |
| `tools/asr-bench/scripts/` | Original conversational scripts read by consenting speakers |
| `tools/asr-bench/prepare_corpus.py` | Resample, cut sessions into utterance files with re-based labels, mix noise |
| `tools/asr-bench/android/` | Standalone Kotlin benchmark app (Gradle) |
| `tools/asr-bench/run-bench.sh` | Push corpus/models/config, start a run, pull results (`--models-dir`, `--config`) |
| `tools/asr-bench/check_results.py` | Standard-library validator for pulled bench JSONL (task-02) |
| `tools/asr-bench/configs/` | Per-engine configuration matrix files: `sherpa-*.json` (task-03), `moonshine-*.json` (task-04) |
| `tools/asr-bench/sustained-protocol.md` | Sustained-run checklist, conditions and cool-down rule (task-05) |
| `tools/asr-bench/fetch-bench-models.sh`, `tools/asr-bench/models/{engine}.manifest.json` | Bench-only artifact fetch (URL, SHA-256, license; artifacts gitignored); the app's `tools/models/fetch-models.sh` is separate (ROADMAP convention 6) |
| `tools/asr-bench/compare.py` | Regenerates the D6 comparison table from result data (task-06) |
| `docs/measurements/asr-bench-*.md`, `asr-decision-*.md` | Result and decision records (constraint 2) |
| `docs/ai-knowledge/integrations/asr-engine.md` | KB doc written by task-06 |
| `RESEARCH.md` | License rows, dev-only (task-02, before anything is added or fetched), decision snapshot (task-06) |

## Defects

| Defect Task | Title | Severity | Found During | Blocks |
|-------------|-------|----------|--------------|--------|

## Open Questions

- Will the `audio-capture` recorder (`task-05-audio-recording-and-av-sync`) be merged to `master` when this plan starts? — provisional: if not, start with LibriSpeech (plus MUSAN mixes) and add the glasses subset when the recorder lands (⚠ markers in task-01/03/04); the bench app does not grow its own recorder, to keep one capture path. The WER kill criterion is evaluated only on the glasses subset.
- Which speech-onset reference for latency on LibriSpeech, which has no onset labels? — provisional: hand-label speaking intervals in the canonical `labels.csv` for a short-clip subset (owner's choice); unlabelled utterances are excluded from first-partial latency; full-utterance timing (file start/end) is only a clearly labelled secondary metric.
- Should benchmark audio be fed at 16 kHz mono (resampled offline) or 48 kHz? — provisional: 16 kHz mono WAV, produced offline on the Mac with a documented resampler; this isolates engine behavior from the in-app resampler (`audio-capture` `task-03-resampler`).
- Run with the glasses attached and rendering during task-05? — provisional: yes if a rendering app can run alongside without breaking the benchmark app's foreground state; otherwise record "glasses not attached" as a condition and leave the combined load to `asr-integration` `phase-3/task-06-device-load-test`.

## Decisions

| Date | Decision | Reason |
|------|----------|--------|
| 2026-12-24 | Benchmark outside Unity first, in a standalone Android app | Isolates engine behavior, iterates faster than IL2CPP builds; the in-app load test belongs to `asr-integration` `phase-3/task-06-device-load-test` |
| 2026-12-24 | CPU only | AGENTS.md / TECHNICAL_DESIGN: CPU baseline before any NPU work |
| 2026-12-24 | WER implemented by hand; no jiwer dependency | Learning goal (the owner wants ASR internals); avoids a new package and a same-phase `RESEARCH.md`/`requirements.txt` edit by task-01 (review round 2, convention 10) |
| 2026-12-24 | Latency measured on wall time in real-time runs; audio position kept as a diagnostic | Engine processing delay appears only in wall time (review round 2) |
| 2026-12-24 | task-02 checks its device runs with a standard-library `check_results.py`, not `scs_eval` | Keeps the two phase-1 tasks independent (review round 2) |
| 2026-12-24 | task-02 records every phase-2 artifact's license in RESEARCH.md before phase 2 | AGENTS.md constraint 4 (record before adding) without two same-phase tasks editing RESEARCH.md (review round 1) |
| 2026-12-24 | Keep task-06 as its own block with a tested `compare.py` (pytest evidence, convention 15) | A decision-only block had no valid rung; folding it into task-05 would mix long device runs with analysis in one sitting (review round 1) |

## Risks

- Model licenses differ per model card (some English Zipformer variants trained on data with unverified terms) — task-03 re-verifies each model card; excluded variants listed in task-03
- Two engines bundle their own ONNX Runtime / `libc++_shared.so` — in the bench app each engine runs in a separate build flavor; the shipping conflict is recorded for `asr-integration`
- Phone thermal state carries over between runs — cool-down protocol (thermal status back to NONE and a recorded idle period) before each measured run
- Real-time feeding in the bench app differs from live capture (no capture jitter) — stated as a limit in every result file; live capture is covered by `asr-integration` `phase-3/task-06-device-load-test`
- Wireless adb drops during long runs — results are written on the device and pulled afterwards; runs do not depend on the adb link

## Success Criteria

- [ ] `scs_eval` computes WER, first-partial latency, finalization latency, RTF and distributions, with passing pytest tests
- [ ] Benchmark app runs the corpus on the S25 with the null adapter and produces valid JSONL
- [ ] sherpa-onnx and Moonshine result files exist for the full corpus with constraint-2 metadata
- [ ] Sustained-run results exist for the top configurations over the owner-set session length
- [ ] D6 recorded with license, integration route and desktop availability; RESEARCH.md and the KB updated
- [ ] No weights, AARs, corpus audio or recordings committed
- [ ] All tests pass
- [ ] Required KB / documentation updates are complete or explicitly marked not needed
- [ ] No regressions in existing functionality

## References

- **Related plans**: [`foundations`](../foundations/overview.md) (device scripts), [`timebase-replay`](../timebase-replay/overview.md) (`labels.csv` schema in `contracts/session-format.md`, `tools/eval/requirements.txt`), [`audio-capture`](../audio-capture/overview.md) (`task-05-audio-recording-and-av-sync` recorder for glasses recordings), [`asr-integration`](../asr-integration/overview.md) (consumes D6), [`m1-evaluation`](../m1-evaluation/overview.md) (extends `scs_eval`)
- **Design / spec docs**: [TECHNICAL_DESIGN — Audio and speech](../../TECHNICAL_DESIGN.md#audio-and-speech), [RESEARCH — Software stack options](../../RESEARCH.md#software-stack-options-december-2026), [DEV_SETUP — Python environment](../../DEV_SETUP.md#10-python-environment-for-evaluation-tools)
- Versions checked 2026-12-24: sherpa-onnx 2.0.4 (GitHub release assets include `sherpa-onnx-2.0.4.aar` and `sherpa-onnx-native-lib-osx-aarch64-2.0.4.jar`), Moonshine `ai.moonshine:moonshine-voice` 0.1.6 (Maven Central), Silero VAD v6.3, numpy 2.5.5, soundfile 0.14.0 (jiwer 4.0.0 read as a reference implementation only, not a dependency)
- Links checked 2026-12-24
