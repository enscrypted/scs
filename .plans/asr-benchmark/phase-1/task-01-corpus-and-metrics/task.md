# Task: Corpus definition and the `scs_eval` metrics package

**Plan**: Streaming offline ASR benchmark on the S25 CPU (asr-benchmark)
**Phase**: 1
**Task ID (phase-local)**: task-01
**Task Path**: phase-1/task-01-corpus-and-metrics
**Depends On**: None (within the plan); `foundations` and `timebase-replay` merged to `master` (the `labels.csv` schema and `tools/eval/requirements.txt`)
**Issue**: none
**Milestone**: [M1 One speaker, quiet room](../../../ROADMAP.md#1-product-goal-and-milestones)
**Verification rung required**: none on the Unity ladder (ROADMAP convention 15): Mac-side Python only, reported as `pytest: N passed, M failed` from the venv
**Revisit before executing**: ⚠ whether the `audio-capture` `task-05-audio-recording-and-av-sync` recorder has merged to `master` (decides if the glasses subset is recorded now or added later)

What may change: if the recorder is not available, the glasses scripted subset is specified but recorded later; the WER threshold is still set now.

## Objective

Extend the project's single Python package `tools/eval/scs_eval/` (created and installed editable by `timebase-replay` `phase-2/task-03-clock-domain-probe`; its `scs_eval.sessions.labels` reader comes from `phase-3/task-04-session-format`) with text normalization, a hand-built WER (word-level edit distance, no new dependency), latency metrics, distribution reporting and a results template with constraint-2 metadata, and define the benchmark corpus (manifest format, original scripts, speech-interval labels in the canonical `labels.csv` format, noise mixing).

## Why it matters

M1 is "anchored + measured". Every later accuracy and latency claim (this plan, `asr-integration`, `m1-evaluation`) is computed by this package, so the definitions must be exact, tested and written down before any engine is measured. Defining the WER kill threshold now, before seeing results, keeps the decision honest.

## Concepts you will learn

- **Word error rate (WER)**: the minimum number of word substitutions, deletions and insertions needed to turn the recognized text into the reference, divided by the number of reference words (an edit distance over words, computed with the Levenshtein dynamic-programming table). It depends heavily on text normalization (case, punctuation, numbers spoken as words), so the normalization rules are part of the metric and must be fixed and versioned. This block implements it by hand (a learning goal); jiwer is the well-known reference implementation, read for comparison but not added as a dependency.
  - https://en.wikipedia.org/wiki/Word_error_rate
  - https://en.wikipedia.org/wiki/Levenshtein_distance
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

- `tools/eval/` exists with a gitignored `.venv` (DEV_SETUP section 10); `scs_eval` is installed editable into it by `timebase-replay` `phase-2/task-03-clock-domain-probe` (ROADMAP convention 5). Never install globally; every command uses `tools/eval/.venv/bin/python`.
- Owner decisions (2026-12-24): ground truth from **scripted speech** plus **hand-labelled short clips**; test speakers are consenting friends/family or the owner; recordings stay outside git (`<DevDrive>/recordings/`).
- Glasses audio facts (RESEARCH.md): USB audio input, 2 ch, 48 kHz; channels identical for speech. Benchmark input is 16 kHz mono WAV produced offline (overview Open Questions).
- Constraint 2 metadata: device model, Android build fingerprint, glasses firmware, XREAL SDK and Control Glasses versions (if glasses used for recording), editor (n/a here), engine + version, model + version/hash, threads, conditions, sample count, median + tail.
- `m1-evaluation` `task-01-metrics-scripts` will extend this package (placement metrics, an `m1-report` subcommand); keep modules small and named by metric, and keep the module names in the overview's Key Files exact, because that plan references them.
- `tools/eval/requirements.txt` is owned by `timebase-replay` (created in `phase-2/task-03-clock-domain-probe`, ROADMAP convention 5). This task adds **no new Python package**: it needs only numpy, soundfile and pytest, which `timebase-replay` installs and records in `RESEARCH.md`. WER is implemented by hand rather than adding jiwer, so this block never edits `requirements.txt` or `RESEARCH.md` (`RESEARCH.md` is owned in this phase by phase-1/task-02-bench-app-skeleton; ROADMAP conventions 9 and 10).
- Labels (ROADMAP convention 3): ground truth uses the canonical speaking-interval schema `labels.csv` defined in `timebase-replay/contracts/session-format.md` (`speaker`, `start_ns`, `end_ns`, optional `script_ref`/`text`, optional `speaker_static`, `notes`). Benchmark corpus files use nanoseconds from file start, declared in the file header; recorded sessions use capture-timebase nanoseconds. This plan defines no label format of its own: an utterance's onset is `start_ns` and its end is `end_ns` of its interval(s).
- JSON files use `snake_case` keys and integer nanoseconds (ROADMAP convention 4).

## Before You Start

- [ ] Every task in `Depends On` is `complete` or `adapted` with review `passed` or `waived` on the plan branch (merged)
- [ ] This task's `status.md` is not already `in-progress` or `complete` (if it is, investigate first)
- [ ] Read ROADMAP section 7 (learning-mode gates) — they apply to every step below
- [ ] Read TECHNICAL_DESIGN "Performance and acceptance" and AGENTS.md constraints 2 and 3
- [ ] Check whether `audio-capture` `task-05-audio-recording-and-av-sync` has merged to `master` (⚠ above)
- [ ] Read the `labels.csv` section of `timebase-replay/contracts/session-format.md` (or its KB doc once merged)
- [ ] Check that numpy, soundfile and pytest are listed in `tools/eval/requirements.txt`, recorded in `RESEARCH.md` and importable from `tools/eval/.venv/bin/python` together with `scs_eval`. If one is missing, stop and ask: it must be recorded before it is added (ROADMAP convention 9), and this task does not own those files

## Scope

**In**: metrics package and tests; normalization rules; a hand-built WER; a small CLI entry point; corpus manifest format and example; 3–5 original conversational scripts; use of the existing `scs_eval.sessions.labels` reader for the canonical `labels.csv` (a `labels-check` CLI subcommand) and a corpus labels example; offline preparation script (resample to 16 kHz mono, cut recorded sessions into utterance files with their labels re-based to file start, MUSAN mixing at listed SNRs); results template; owner-set WER threshold recorded and committed before any engine is measured.

**Out**: any Android code (task-02); placement/attribution metrics (`m1-evaluation`); downloading datasets into git; a GUI labelling tool (labels are edited as text).

## File Ownership

| File | Action | Notes |
|------|--------|-------|
| `tools/eval/scs_eval/__init__.py` | modify | Created by `timebase-replay` `phase-2/task-03-clock-domain-probe`; add the package version string if absent |
| `tools/eval/scs_eval/normalize.py` | create | Versioned normalization rules |
| `tools/eval/scs_eval/wer.py` | create | Hand-built word-level edit distance with substitution/deletion/insertion counts, on normalized text |
| `tools/eval/scs_eval/latency.py` | create | First-partial, finalization, word emission delay, RTF |
| `tools/eval/scs_eval/stats.py` | create | Distribution summary (n, median, p90, p95, max) |
| `tools/eval/scs_eval/report.py` | create | Renders a results Markdown file from JSONL + metadata |
| `tools/eval/scs_eval/corpus.py` | create | Corpus manifest schema and validator (required keys, `subset` values, relative paths only, referenced `labels` file exists and passes the shared labels reader) |
| `tools/eval/scs_eval/__main__.py` | create | CLI: `python -m scs_eval report …`, `python -m scs_eval wer …`, `python -m scs_eval labels-check …`, `python -m scs_eval manifest-check …` (later plans add subcommands) |
| `tools/eval/scs_eval/results_template.md` | create | Constraint-2 metadata block + tables |
| `tools/eval/tests/test_*.py` | create | pytest tests |
| `tools/asr-bench/README.md` | create | Corpus, licenses, attribution, how to prepare |
| `tools/asr-bench/corpus/manifest.example.json` | create | Format example only (no real paths) |
| `tools/asr-bench/scripts/*.txt` | create | Original scripts (written for this project) |
| `tools/asr-bench/prepare_corpus.py` | create | Resample/mix into the device-ready layout |
| `tools/asr-bench/corpus/labels.example.csv` | create | Example of the canonical `labels.csv` for a corpus file (header declares nanoseconds from file start) |
| `.gitignore` | modify | Ignore `tools/asr-bench/corpus/*` except the two examples, and `tools/asr-bench/models/*` except `*.manifest.json` (engine artifacts and weights for phase 2), so phase-2 tasks need no root `.gitignore` edits |

### Do NOT Modify

- `tools/asr-bench/android/**`, `tools/asr-bench/run-bench.sh`, `tools/asr-bench/fetch-bench-models.sh` — owned by phase-1/task-02-bench-app-skeleton
- `tools/eval/requirements.txt` — owned by `timebase-replay`; this task adds no package (Context)
- `RESEARCH.md` — owned in this phase by phase-1/task-02-bench-app-skeleton (license records); LibriSpeech and MUSAN are already recorded there (CC BY 4.0); if anything differs, note it in `tools/asr-bench/README.md` and this task's `status.md`, and phase-4/task-06-engine-decision reconciles RESEARCH.md
- `SCS-Unity-Project/**` — not touched by this plan
- `docs/measurements/README.md` — created by `foundations` `phase-2/task-03-first-device-run` (constraint-2 metadata template); result files follow it

## Implementation Steps

### Step 1: Metric definitions on paper
Write the definitions into `tools/asr-bench/README.md` before code: WER (with normalization version), first-partial latency (real-time runs only) = wall time (`t_wall_ns`) of the first partial event whose normalized text is non-empty after the utterance's labelled onset, minus the wall time at which the feeder played that onset (`utt_start` wall time + `start_ns`); finalization latency = wall time of the final event minus the wall time at which the labelled utterance end was played. Wall time is used because engine processing delay exists only there; the audio position fed at emission (`t_audio_ns`) is kept as a diagnostic (how much audio the engine had seen). Max-speed runs give RTF only, never latency; word emission delay = emission time minus word end, only when the engine reports word times; RTF = wall processing time / audio duration; memory = peak PSS during the run. Explain each in plain words and why RTF alone misleads. Alternatives rejected: measuring latency against "end of file" (hides streaming behavior); averaging (hides tails).

### Step 2: Normalizer and WER
Implement `normalize.py` (lowercase, strip punctuation, collapse whitespace, a small explicit number/contraction table, version constant) and `wer.py`: a word-level Levenshtein table with a backtrace that returns substitutions, deletions and insertions. Show the tests first (identical, empty hypothesis, empty reference handling, punctuation-only differences, a hand-worked example whose S/D/I counts are computed on paper in the review). Explain the dynamic-programming table and why normalization is part of the metric. Alternatives rejected: jiwer as a dependency (one more package to record and ship in the venv; the owner wants to understand the metric, and the algorithm is a few dozen lines); a Whisper-style English normalizer (heavier, less transparent; can be compared later).

### Step 3: Latency and distribution code
`latency.py` consumes the JSONL event schema that task-02 writes (define the schema here as a docstring + example, snake_case with integer nanoseconds: an `utt_start` record `{kind: "utt_start", utt_id, t_wall_ns}` written when the feeder starts playing an utterance in real-time mode, and events `{utt_id, kind: partial|final, text, t_audio_ns, t_wall_ns}`), joined with the utterance's `labels.csv` interval(s) (`start_ns` = onset, `end_ns` = end; nanoseconds from file start). Latencies are computed on wall time as defined in Step 1; `t_audio_ns` is reported as a diagnostic column. `stats.py` returns n, median, p90, p95, max using one stated percentile method. Tests with hand-built event streams, including an engine that emits late (wall time well after the audio position) to show why audio time alone would hide the delay. Explain audio time vs wall time and why both are recorded.

### Step 4: Corpus format, scripts and labels
Write `manifest.example.json` (snake_case: `utt_id`, `subset` `librispeech|glasses-scripted|mixed`, relative audio path under a corpus root, relative `labels` path, reference text, speaker pseudonym, recording session id, license/attribution, SNR if mixed). Write 3–5 original short conversational scripts (turn-taking, numbers, names, fillers) — original text, no copyrighted material. Write `labels.example.csv` in the canonical schema (header declaring nanoseconds from file start; `script_ref` points at the script line; labeller recorded in `notes`). Reuse `scs_eval.sessions.labels` for reading and validating; do not implement another reader (ROADMAP convention 3); the `labels-check` subcommand only calls it. Hand-labelled clips only need the intervals the owner labels; LibriSpeech utterances without hand labels get no onset and are excluded from first-partial latency (they still count for WER and finalization relative to file end, reported as a separate, clearly labelled metric). Explain why pseudonyms and no audio in git (constraint 3).

### Step 5: Preparation script
`prepare_corpus.py`: select a LibriSpeech test-clean subset by a fixed seed and list, cut recorded glasses sessions into one WAV per scripted utterance using the session's `labels.csv` (capture-timebase nanoseconds), re-basing each interval to nanoseconds from the new file's start (offset = the file's first sample capture time), convert to 16 kHz mono (document the resampler and that channels are identical, so averaging is safe), mix MUSAN noise/babble at listed SNRs (state the SNR definition), write the device-ready layout plus manifest. Paths come from arguments (corpus root on `<DevDrive>`), never hard-coded. Explain SNR mixing math.

### Step 6: Results template and threshold
`results_template.md` with all constraint-2 fields and per-subset tables; `report.py` fills it. Ask the owner to set the **WER threshold for the glasses scripted subset** (kill criterion) and record it, with the date, in `tools/asr-bench/README.md` and in this task's `status.md` Artifacts (task-06 copies it into the overview Decisions table). It must be committed before any engine run in phase 2 (tasks 03/04 check this). Do not suggest a number.

## Testing

- [ ] `tools/eval/.venv/bin/python -m pytest tools/eval/tests` passes; report `pytest: N passed, M failed` (maps to Verification Strategy line 1; ROADMAP convention 15: no Unity rung is claimed)
- [ ] `prepare_corpus.py --selftest` (synthetic tones/noise generated in a temp dir) produces the expected layout and SNR within numeric tolerance
- [ ] `manifest.example.json` validates with `tools/eval/.venv/bin/python -m scs_eval manifest-check tools/asr-bench/corpus/manifest.example.json`, and `labels.example.csv` with `… -m scs_eval labels-check`; `tools/eval/tests/test_corpus.py` covers a valid manifest and three invalid ones (missing key, absolute path, unknown `subset`)
- [ ] Label re-basing test: a synthetic session `labels.csv` cut into utterance files yields intervals that start at the expected nanosecond offsets
- [ ] `git status` shows no audio or dataset files; `pre-commit-check` passes

Test data: synthetic signals generated in tests; no recordings needed.

## Documentation / KB Updates

- [ ] `tools/asr-bench/README.md` (definitions, corpus, licenses, attribution lines for LibriSpeech and MUSAN)
- [ ] `docs/measurements/README.md` if absent (what every result file contains)
- [ ] RESEARCH.md and `tools/eval/requirements.txt` are not edited here (owned by task-02 in this phase and by `timebase-replay`); any dataset-license difference is noted for task-06
- [ ] If KB files change, run `check-kb-index`

## Owner Review Checklist

- [ ] The metric definitions in the README match your idea of "useful text appeared" and "text became final"
- [ ] Normalization rules are short and visible; tests cover the edge cases
- [ ] Scripts are original and sound like conversation
- [ ] No absolute paths, names or audio in the diff
- [ ] You can fill in a small WER table by hand and get the same S/D/I counts as `wer.py`
- [ ] Questions you should be able to answer: Why can a low-RTF engine still feel slow? Why is latency measured on wall time and not on the audio position? What does the WER denominator count? Why report p95 and n, not just the mean? Why is the threshold set before measuring?

## Completion Criteria

- [ ] `scs_eval` modules and tests exist and pass
- [ ] Corpus format, scripts, labels reader/example and preparation script exist and self-test
- [ ] WER threshold for the glasses subset recorded by the owner and committed
- [ ] Documentation / KB updates done or explicitly not needed
- [ ] Changes committed on `task/asr-benchmark/phase-1/task-01-corpus-and-metrics`
- [ ] `status.md` updated

## Kill Criteria

None at block level (the plan's WER kill criterion uses the threshold recorded here).

## Risks, Open Questions, Decisions Needed

- Owner decision needed: the WER threshold (Step 6).
- Risk: hand-labelled interval boundaries vary by labeller — record the labeller in `notes` and label a small subset twice to see the spread (report it, no invented tolerance).
- Open: LibriSpeech alignment files from third parties have unclear licenses — provisional: do not use them; hand-label a short subset.
