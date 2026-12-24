# Task: Corpus definition and the `scs_eval` metrics package

**Plan**: Streaming offline ASR benchmark on the S25 CPU (asr-benchmark)
**Phase**: 1
**Task ID (phase-local)**: task-01
**Task Path**: phase-1/task-01-corpus-and-metrics
**Depends On**: None (within the plan); `foundations` merged
**Issue**: none
**Milestone**: [M1 One speaker, quiet room](../../../ROADMAP.md#1-product-goal-and-milestones)
**Verification rung required**: 2-equivalent (pytest unit tests pass on the Mac; no Unity involved)
**Revisit before executing**: ⚠ whether the `audio-capture` task-05 recorder has merged (decides if the glasses subset is recorded now or added later)

What may change: if the recorder is not available, the glasses scripted subset is specified but recorded later; the WER threshold is still set now.

## Objective

Create the shared Python evaluation package `tools/eval/scs_eval/` (text normalization, WER, latency metrics, distribution reporting, a results template with constraint-2 metadata) and define the benchmark corpus (manifest format, original scripts, onset labelling format, noise mixing).

## Why it matters

M1 is "anchored + measured". Every later accuracy and latency claim (this plan, `asr-integration`, `m1-evaluation`) is computed by this package, so the definitions must be exact, tested and written down before any engine is measured. Defining the WER kill threshold now, before seeing results, keeps the decision honest.

## Concepts you will learn

- **Word error rate (WER)**: the minimum number of word substitutions, deletions and insertions needed to turn the recognized text into the reference, divided by the number of reference words (an edit distance over words). It depends heavily on text normalization (case, punctuation, numbers spoken as words), so the normalization rules are part of the metric and must be fixed and versioned.
  - https://en.wikipedia.org/wiki/Word_error_rate
  - https://github.com/jitsi/jiwer
- **Streaming latency metrics**: a streaming recognizer emits *partial* hypotheses that change, then a *final* result. "First-partial latency" is how long after speech starts the first useful text appears; "finalization latency" is how long after speech ends the text becomes final. RTF (real-time factor = processing time / audio duration) is throughput only: an engine can have RTF 0.05 and still show text late if it waits for long chunks or for endpointing.
  - https://k2-fsa.github.io/sherpa/ncnn/endpoint.html
- **Distributions, not single numbers**: report median and tail (p90, p95, max) with the sample count, because captioning feels bad when the *slow* cases are slow. Percentile definitions differ (interpolation methods); pick one and state it.
  - https://numpy.org/doc/stable/reference/generated/numpy.percentile.html
- **Corpora and licenses**: LibriSpeech (read audiobooks, CC BY 4.0) gives clean, labelled English; MUSAN (CC BY 4.0) gives noise and babble to mix at a chosen signal-to-noise ratio (SNR). Neither looks like glasses-captured conversation, which is why the corpus also has scripted speech recorded through the glasses.
  - https://www.openslr.org/12
  - https://www.openslr.org/17
- **Unit testing numeric code with pytest**: test metrics against small hand-computed cases (including empty references and identical strings), so a definition error shows up as a failing test rather than a wrong conclusion.
  - https://docs.pytest.org/

## Context

- `tools/eval/` exists with a gitignored `.venv` (DEV_SETUP section 10). Never install globally; use `tools/eval/.venv/bin/pip`.
- Owner decisions (2026-12-24): ground truth from **scripted speech** plus **hand-labelled short clips**; test speakers are consenting friends/family or the owner; recordings stay outside git (`<DevDrive>/recordings/`).
- Glasses audio facts (RESEARCH.md): USB audio input, 2 ch, 48 kHz; channels identical for speech. Benchmark input is 16 kHz mono WAV produced offline (overview Open Questions).
- Constraint 2 metadata: device model, Android build fingerprint, glasses firmware, XREAL SDK and Control Glasses versions (if glasses used for recording), editor (n/a here), engine + version, model + version/hash, threads, conditions, sample count, median + tail.
- `m1-evaluation` task-02 will extend this package (placement metrics); keep modules small and named by metric.

## Before You Start

- [ ] Every task in `Depends On` is `complete` or `adapted` with review `passed` or `waived` on the plan branch (merged)
- [ ] This task's `status.md` is not already `in-progress` or `complete` (if it is, investigate first)
- [ ] Read ROADMAP section 7 (learning-mode gates) — they apply to every step below
- [ ] Read TECHNICAL_DESIGN "Performance and acceptance" and AGENTS.md constraints 2 and 3
- [ ] Check whether `audio-capture` task-05 has merged (⚠ above)
- [ ] Look up current versions of jiwer, numpy, soundfile, pytest (PyPI JSON) before pinning; jiwer 4.0.0 / numpy 2.5.5 / soundfile 0.14.0 were current on 2026-12-24

## Scope

**In**: metrics package and tests; normalization rules; corpus manifest format and example; 3–5 original conversational scripts; onset label format and a small helper to validate labels; offline preparation script (resample to 16 kHz mono, MUSAN mixing at listed SNRs); results template; owner-set WER threshold recorded.

**Out**: any Android code (task-02); placement/attribution metrics (`m1-evaluation`); downloading datasets into git; a GUI labelling tool (labels are edited as text).

## File Ownership

| File | Action | Notes |
|------|--------|-------|
| `tools/eval/requirements.txt` | create | Pinned versions looked up at execution |
| `tools/eval/scs_eval/__init__.py` | create | Package version string |
| `tools/eval/scs_eval/normalize.py` | create | Versioned normalization rules |
| `tools/eval/scs_eval/wer.py` | create | WER via jiwer with the normalizer |
| `tools/eval/scs_eval/latency.py` | create | First-partial, finalization, word emission delay, RTF |
| `tools/eval/scs_eval/stats.py` | create | Distribution summary (n, median, p90, p95, max) |
| `tools/eval/scs_eval/report.py` | create | Renders a results Markdown file from JSONL + metadata |
| `tools/eval/scs_eval/results_template.md` | create | Constraint-2 metadata block + tables |
| `tools/eval/tests/test_*.py` | create | pytest tests |
| `tools/asr-bench/README.md` | create | Corpus, licenses, attribution, how to prepare |
| `tools/asr-bench/corpus/manifest.example.json` | create | Format example only (no real paths) |
| `tools/asr-bench/scripts/*.txt` | create | Original scripts (written for this project) |
| `tools/asr-bench/prepare_corpus.py` | create | Resample/mix into the device-ready layout |
| `tools/asr-bench/onsets.example.csv` | create | Onset label format |
| `.gitignore` | modify | Ignore `tools/asr-bench/corpus/*` except the example, and `tools/asr-bench/models/*` except `fetch-*.sh` and `*.sha256` (engine artifacts and weights for phase 2), so phase-2 tasks need no root `.gitignore` edits |
| `docs/measurements/README.md` | create | What a result file must contain (if absent) |

### Do NOT Modify

- `tools/asr-bench/android/**`, `tools/asr-bench/run-bench.sh` — owned by phase-1/task-02-bench-app-skeleton
- `SCS-Unity-Project/**` — not touched by this plan

## Implementation Steps

### Step 1: Metric definitions on paper
Write the definitions into `tools/asr-bench/README.md` before code: WER (with normalization version), first-partial latency = time of the first partial event whose normalized text is non-empty after the utterance's labelled onset, minus the onset (in audio time); finalization latency = time of the final event minus the labelled utterance end; word emission delay = emission time minus word end, only when the engine reports word times; RTF = wall processing time / audio duration; memory = peak PSS during the run. Explain each in plain words and why RTF alone misleads. Alternatives rejected: measuring latency against "end of file" (hides streaming behavior); averaging (hides tails).

### Step 2: Normalizer and WER
Implement `normalize.py` (lowercase, strip punctuation, collapse whitespace, a small explicit number/contraction table, version constant) and `wer.py` using jiwer 4.0.0 on normalized text, returning substitutions/deletions/insertions too. Show the tests first (identical, empty hypothesis, empty reference handling, punctuation-only differences). Explain why normalization is part of the metric. Alternative rejected: Whisper-style English normalizer as a dependency (heavier, less transparent for learning; can be compared later).

### Step 3: Latency and distribution code
`latency.py` consumes the JSONL event schema that task-02 writes (define the schema here as a docstring + example: `{utt_id, kind: partial|final, text, t_audio_s, t_wall_ns}`), joined with onset labels. `stats.py` returns n, median, p90, p95, max using one stated percentile method. Tests with hand-built event streams. Explain audio time vs wall time and why both are recorded.

### Step 4: Corpus format, scripts and onset labels
Write `manifest.example.json` (utterance id, subset `librispeech|glasses-scripted|mixed`, relative audio path under a corpus root, reference text, speaker pseudonym, recording session id, license/attribution, SNR if mixed). Write 3–5 original short conversational scripts (turn-taking, numbers, names, fillers) — original text, no copyrighted material. Define `onsets.example.csv` (utt_id, onset_s, end_s, labeller, notes) and a validator. Explain why pseudonyms and no audio in git (constraint 3).

### Step 5: Preparation script
`prepare_corpus.py`: select a LibriSpeech test-clean subset by a fixed seed and list, convert glasses recordings to 16 kHz mono (document the resampler and that channels are identical, so averaging is safe), mix MUSAN noise/babble at listed SNRs (state the SNR definition), write the device-ready layout plus manifest. Paths come from arguments (corpus root on `<DevDrive>`), never hard-coded. Explain SNR mixing math.

### Step 6: Results template and threshold
`results_template.md` with all constraint-2 fields and per-subset tables; `report.py` fills it. Ask the owner to set the **WER threshold for the glasses scripted subset** (kill criterion) and record it, with the date, in `tools/asr-bench/README.md` and in this task's `status.md` Artifacts (task-06 copies it into the overview Decisions table). Do not suggest a number.

## Testing

- [ ] `tools/eval/.venv/bin/python -m pytest tools/eval/tests` passes; report counts (maps to Verification Strategy line 1)
- [ ] `prepare_corpus.py --selftest` (synthetic tones/noise generated in a temp dir) produces the expected layout and SNR within numeric tolerance
- [ ] Manifest example and onset example validate with the validator
- [ ] `git status` shows no audio or dataset files; `pre-commit-check` passes

Test data: synthetic signals generated in tests; no recordings needed.

## Documentation / KB Updates

- [ ] `tools/asr-bench/README.md` (definitions, corpus, licenses, attribution lines for LibriSpeech and MUSAN)
- [ ] `docs/measurements/README.md` if absent (what every result file contains)
- [ ] Add LibriSpeech/MUSAN usage to RESEARCH.md evaluation-data row if anything differs from what it records
- [ ] If KB files change, run `check-kb-index`

## Owner Review Checklist

- [ ] The metric definitions in the README match your idea of "useful text appeared" and "text became final"
- [ ] Normalization rules are short and visible; tests cover the edge cases
- [ ] Scripts are original and sound like conversation
- [ ] No absolute paths, names or audio in the diff
- [ ] Questions you should be able to answer: Why can a low-RTF engine still feel slow? What does the WER denominator count? Why report p95 and n, not just the mean? Why is the threshold set before measuring?

## Completion Criteria

- [ ] `scs_eval` modules and tests exist and pass
- [ ] Corpus format, scripts, onset format and preparation script exist and self-test
- [ ] WER threshold for the glasses subset recorded by the owner
- [ ] Documentation / KB updates done or explicitly not needed
- [ ] Changes committed on `task/asr-benchmark/phase-1/task-01-corpus-and-metrics`
- [ ] `status.md` updated

## Kill Criteria

None at block level (the plan's WER kill criterion uses the threshold recorded here).

## Risks, Open Questions, Decisions Needed

- Owner decision needed: the WER threshold (Step 6).
- Risk: hand-labelled onsets vary by labeller — record the labeller and label a small subset twice to see the spread (report it, no invented tolerance).
- Open: LibriSpeech alignment files from third parties have unclear licenses — provisional: do not use them; hand-label a short subset.
