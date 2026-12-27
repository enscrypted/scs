# Task: Metrics scripts and report generator

**Plan**: M1 evaluation (m1-evaluation)
**Phase**: —
**Task ID (phase-local)**: task-01
**Task Path**: task-01-metrics-scripts
**Depends On**:
- `timebase-replay` plan merged to master. That brings the frozen `pipeline-events` contract and writer from `phase-4/task-08-pipeline-event-log`, plus the session manifest and canonical `labels.csv` from `phase-3/task-04-session-format`.
- `asr-benchmark` plan merged to master. Its `phase-1/task-01-corpus-and-metrics` creates `tools/eval/scs_eval/`.

**Issue**: none
**Milestone**: [M1 One speaker, quiet room](../../ROADMAP.md#1-product-goal-and-milestones)
**Verification rung required**: none on the Unity ladder (Mac-side Python only). Verification is Python: `pytest: N passed, M failed` with N > 0 and M = 0, reported separately (ROADMAP convention 15)
**Revisit before executing**: ⚠ This task depends on three results:
- the `scs_eval` module layout and WER normalization that `asr-benchmark` `phase-1/task-01-corpus-and-metrics` actually shipped;
- the frozen `pipeline-events` contract (`timebase-replay` `phase-4/task-08-pipeline-event-log`);
- the `labels.csv` and manifest formats (`timebase-replay` `phase-3/task-04-session-format`).

What may change:
- module names and function signatures reused from `stats.py`, `latency.py` and `report.py`;
- the normalization rules reused for WER;
- whether `asr/partial` carries per-word timestamps, which affects the first-useful-text rule;
- the exact `final`, `revision` and `decision_seq` keys on `association/decision` and `caption/shown`;
- the exact wording of the `p1`-to-track mapping rule in the `session-format` contract.

## Objective

Extend `tools/eval/scs_eval/` so that pulled session event logs plus the canonical `labels.csv` produce every M1 metric as a distribution:
- WER (labelled replay only);
- reference-checked first-useful-text and stable-text latency from consented live eval sessions on the device (partials and finals matched to the scripted `script_ref` lines; onset from `audio/vad_start` plus the measured VAD bias); latency computed from replays is reported only as a host (Editor/Mac) diagnostic, never as a device result, and is excluded from pass/fail;
- the VAD onset bias (`audio/vad_start` vs labelled `start_ns`, on recorded sessions run in replay) and the live proxy "first-partial latency from `audio/vad_start` (+ measured VAD bias)" in pipeline-mode sessions, with no usefulness check (ROADMAP conventions 13–14);
- placement outcomes per final segment, in seven categories (including `wearer_hidden` and `real_speech_hidden`);
- caption-anchor jitter.

Add an M1 report generator, built on the existing `report.py`, that writes `m1-results-{date}.md` with constraint-2 metadata filled from the session manifest, the events header and the `app/models` event (model metadata). It also records `build_type` and whether script debugging was on (development builds are the only ones with an event log, D18, so every measured run is a development build; the report says so). It refuses to write a report with any metadata field missing. Also extend the existing `scs_eval/__main__.py` (created by `asr-benchmark` `phase-1/task-01-corpus-and-metrics`) with an `m1-report` subcommand.

## Why it matters

The M1 acceptance (task-03) is judged on these numbers (ROADMAP section 1). AGENTS.md constraint 2 demands distributions with full metadata, never single best-case figures. Doing the joins and statistics in tested code, instead of by hand for each session, makes results repeatable and reviewable.

## Concepts you will learn

- **Word error rate (WER).**
  - WER counts the substitutions, deletions and insertions needed to turn the recognized words into the reference, divided by the number of reference words. Both sides are normalized the same way first (case, punctuation, numbers).
  - Normalization choices change WER noticeably, so the rules are written down once (in `scs_eval/normalize.py`, from `asr-benchmark`) and reused exactly.
  - Links: [Word error rate](https://en.wikipedia.org/wiki/Word_error_rate), [NIST speech evaluation tools (SCTK)](https://www.nist.gov/itl/iad/mig/tools). WER here is the hand-built `scs_eval.wer` (word-level edit distance with backtrace) from `asr-benchmark`; no jiwer is used anywhere (ROADMAP section 4).
- **Latency definitions against ground truth.**
  - "Speech onset to first useful text" needs two things: a reference onset (the `start_ns` of a `labels.csv` interval) and a rule for what counts as useful.
  - "Speech onset to stable text" needs a rule for when text stops changing.
  - Each definition is a choice. It is recorded in the report, so numbers from different sessions stay comparable.
  - Link: [TECHNICAL_DESIGN — Performance and acceptance](../../../TECHNICAL_DESIGN.md#performance-and-acceptance).
- **Distributions and tail latency.**
  - A median says what is typical. High percentiles (p90/p95) and the maximum say how bad it gets, and in conversation the bad cases are what the wearer notices.
  - With small samples, percentiles are unstable, so n is always reported next to them.
  - Links: [The Tail at Scale (Dean & Barroso)](https://research.google/pubs/the-tail-at-scale/), [`numpy.percentile`](https://numpy.org/doc/stable/reference/generated/numpy.percentile.html).
- **Classification outcomes for placement.**
  - Each spoken segment's *final* placement is one of seven outcomes (the same categories as `captions-anchoring` `task-04-association-v1`):
    - **correct anchor**: anchored to the track the label maps to;
    - **wrong anchor**: anchored, but the label maps to another track or to no visible speaker;
    - **wearer anchored**: a `wearer` interval shown anchored to a visible person (a severe class, reported separately);
    - **correct abstain**: sent to the panel when the label is `wearer` or `offscreen`;
    - **missed anchor**: sent to the panel although the label maps to a visible, speaking track;
    - **wearer_hidden**: a `wearer` interval hidden (placement `hidden`, reason `wearer`): the self-speaker design target working (owner decision D17, 2026-12-24);
    - **real_speech_hidden**: any non-`wearer` interval hidden: a real speaker's words dropped, the headline error of the hiding policy.
  - Partials may move between the panel and an anchor before the final, so scoring uses the decision with `final: true` and the highest `revision` (the transcript segment revision) for each segment, with the latest `decision_seq` breaking ties.
  - Counting the outcomes separately turns the product rule (abstaining beats misattributing) into numbers: a missed anchor is a soft failure, a wrong anchor or wearer anchor a hard one, and `real_speech_hidden` the hardest, because the words never reach the wearer at all. Merging "correct abstain" with "missed anchor" would hide the soft failures.
- **Measuring a proxy's bias.**
  - A live session with the recorder off has no labels, so the only onset available is the pipeline's own VAD start. That is a proxy: it fires some time after (or occasionally before) the true speech onset. Live runs also carry no reference text, so their latency is reported only as the named proxy "first-partial latency from `audio/vad_start` (+ measured VAD bias)", with no usefulness check; reference-checked "first useful text" comes only from labelled replay.
  - Measuring the proxy against ground truth (labelled `start_ns` on recorded sessions replayed through the same VAD) gives a bias *distribution*. Reporting live latency together with that distribution is honest; silently adding a median correction is not.
  - Link: [Voice activity detection](https://en.wikipedia.org/wiki/Voice_activity_detection).
  - Link: [RESEARCH — hardware validation gates, gate 5](../../../RESEARCH.md#hardware-validation-gates).
- **Testing analysis code with synthetic data.**
  - Build event streams and label files whose correct metrics you know by construction.
  - Then every formula has a test, and a later refactor cannot silently change results.
  - Link: [pytest documentation](https://docs.pytest.org/).

## Context

- **Input events.** The frozen [`pipeline-events` contract](../../timebase-replay/contracts/pipeline-events.md), owned by `timebase-replay`: a header plus events, with `capture_ns`/`emit_ns` on `CLOCK_BOOTTIME`, `snake_case` keys and nanoseconds as JSON integers (ROADMAP convention 4).
  - Events live in the session directory's `events/` folder (convention 2).
  - They are pulled with the session tooling from `timebase-replay` (`phase-4/task-07-session-recorder`, `phase-4/task-08-pipeline-event-log`; see its KB doc `docs/ai-knowledge/architecture/pipeline-event-log.md`).
  - Once `timebase-replay` has merged, its code and KB doc are the source of truth.
- **Session manifest and ground truth.** The [`session-format` contract](../../timebase-replay/contracts/session-format.md) defines both.
  - The manifest provides device, Android build fingerprint, glasses firmware, SDK and Control Glasses versions and editor. Model metadata (id, version, SHA-256 per model) comes from the `app/models` event, emitted when `SessionContext.SetModels(...)` is called by the `captions-anchoring` `task-05-m1-pipeline-wiring` composition root (or by `M1ReplayRunner` in replay); the header is written at session start, before provisioning, so it carries no models; a measurement session without an `app/models` event is rejected. `build_type` and the script-debugging state come from the header and the build info (`BuildInfoAsset`) and are required metadata fields; the session kind comes from the header's `session_kind` (`live` | `replay` | `synthetic`) and `replay_of`, cross-checked with the manifest's `kind` (pipeline-events and session-format contracts).
  - Ground truth is the canonical `labels.csv` speaking-interval schema (ROADMAP convention 3): `speaker` (`p1`, `p2`, …, `wearer`, `offscreen`), `start_ns`, `end_ns`, optional `script_ref`/`text`, optional `speaker_static`, and `notes`.
  - This task reads `labels.csv`; it does **not** define another label format.
  - Reference text comes from the label's `text`, or from `script_ref` pointing at the script files from `asr-benchmark` (`tools/asr-bench/scripts/*.txt`) or task-03's protocol scripts.
- **Existing package.** `tools/eval/scs_eval/` from `asr-benchmark` `phase-1/task-01-corpus-and-metrics`. Reuse every part of it rather than forking any:

  | Module | Provides |
  |---|---|
  | `normalize.py` | Versioned normalization rules |
  | `wer.py` | Hand-built WER (word-level edit distance with S/D/I counts); no jiwer |
  | `latency.py` | Benchmark latency helpers |
  | `stats.py` | n/median/p90/p95/max with one stated percentile method |
  | `report.py` + `results_template.md` | Renders a results Markdown file with the constraint-2 metadata block |

  plus `__main__.py`, the command-line entry point (`report`, `wer`, `labels-check` subcommands) created by `asr-benchmark`. This task extends it with `m1-report`; it never recreates or replaces it.
- **Python environment.** `tools/eval/.venv` (gitignored), Python 3.13 per DEV_SETUP section 10, with `scs_eval` installed editable and dependencies in `tools/eval/requirements.txt` (ROADMAP convention 5); every command uses `tools/eval/.venv/bin/python`.
  - numpy, soundfile and pytest were added, with RESEARCH.md rows (dev-only), by `timebase-replay` (`phase-2/task-03-clock-domain-probe`, `phase-3/task-04-session-format`); WER needs no package (hand-built in `asr-benchmark`).
  - No new dependency is expected. In this plan `RESEARCH.md` is owned by task-03 (ROADMAP convention 10), so if one becomes necessary, set this task `blocked`; the owner records its license on the plan branch first (convention 9, constraint 4), then this task adds it to `requirements.txt`.
- **Record mode vs pipeline mode (ROADMAP convention 13).** Recorded sessions (record mode) are replayed through the pipeline by `captions-anchoring` `task-05-m1-pipeline-wiring`'s `M1ReplayRunner` (events in the session's `events/replay-NNN/`, header `session_kind: replay`, `replay_of`) to produce events for WER, reference-checked latencies, placement, jitter and the VAD onset bias. Live sessions (pipeline mode, recorder off; header `session_kind: live`) produce events for the live latency proxy and thermals. The scripts read the kind from the events header (`session_kind`, `replay_of`), cross-check it with the manifest's `kind`, and refuse to mix kinds within one metric.
- **M1 `p1`-to-track mapping** (per the `session-format` contract): implemented once in `timebase-replay` `phase-3/task-04-session-format` as `scs_eval.sessions.labels.map_speakers_to_tracks(...)`; this task calls it and never re-implements it. A `p1` interval maps to the confirmed `vision/track` with the greatest capture-time overlap, using the contract's named margin constant; intervals with no confirmed track or within the margin (ambiguous) are `unmapped`, excluded from placement scoring and counted as `unmapped` in the report.
- **Markers.** `app/marker` events come from the dev marker input delivered by `timebase-replay` `phase-4/task-08-pipeline-event-log`.
- **Privacy.** Event logs and labels stay out of git (`artifacts/`, dev-drive `recordings/`). Results files in `docs/measurements/` contain metrics only, never transcript text (constraint 3). Synthetic reports go to `artifacts/`, never to `docs/measurements/`.
- **Execution gates.** ROADMAP section 7.

## Before You Start

- [ ] `timebase-replay` and `asr-benchmark` are merged to master, and master is merged into `plan/m1-evaluation` (ROADMAP section 3, parallelism)
- [ ] This task's `status.md` is not already `in-progress` or `complete`
- [ ] Read:
  - the `pipeline-events` contract or its KB doc;
  - the `session-format` contract (`labels.csv`, manifest);
  - the `scs_eval` KB doc or README from `asr-benchmark`;
  - `TECHNICAL_DESIGN.md`, Performance and acceptance;
  - AGENTS.md constraint 2.
- [ ] Do the ⚠ revisit (package layout, normalization, per-word times, `final`/`revision` keys) and record any adaptation
- [ ] *Before* running metrics on real data, the owner sets:
  - the rule for "first useful text";
  - the rule for "stable text";
  - the minimum n below which percentiles are flagged;
  - the alignment-failure share for plan kill criterion 1;
  - the minimum number of labelled utterances for a VAD onset bias to be reported.

  All five are written into the module docstrings, every report, and this task's `status.md` Artifacts.

## Scope

### In
- **Event reader:** header validation, ordering by `seq`, gap/drop accounting against `log/drop`, and ignoring unknown types and keys.
- **`script_ref` resolution** for labels read with the existing `scs_eval.sessions.labels` (no second loader), plus M1-specific checks (every scripted line has a label).
- **Segment-to-label alignment** by time overlap on the capture clock, with an inferred-offset check against `app/marker` events, and the M1 `p1`-to-track mapping rule.
- **Metrics:**
  - WER, per segment and pooled;
  - reference-checked first-useful-text and stable-text latency from consented live eval sessions (script_ref matching), with replay latency kept as a labelled host diagnostic;
  - VAD onset bias on recorded sessions (replay) and the live proxy "first-partial latency from `audio/vad_start` (+ measured VAD bias)" on pipeline-mode sessions;
  - placement outcomes (seven categories, with `real_speech_hidden` as a headline line next to WER) from each segment's `association/decision` and `caption/shown` event with `final: true`, highest `revision`, latest `decision_seq` (counts and rates);
  - anchor jitter: displacement statistics of `caption/anchor` events during label intervals with `speaker_static = true`;
  - stage latencies from `emit_ns - capture_ns`.
- **Distribution summaries** in the existing `stats.py`: n, min, median, p90, p95, max, and a "small n" flag.
- **`report_m1.py`:** uses `report.py`'s metadata rendering and enforcement to write `m1-results-{date}.md`, with metric definitions and per-condition breakdowns.
- **`m1-report` subcommand** added to the existing `scs_eval/__main__.py`.
- **pytest tests** with synthetic event streams and synthetic `labels.csv` files.

### Out
- The event schema and writer: `timebase-replay` owns them.
- `perf` event summaries beyond passing them through into the report. Task-02 may add `perf_summary.py`; see Conflict Avoidance.
- Plotting dashboards. Text tables only, unless matplotlib is already a dependency.
- Attribution matrices for several speakers (M2).
- Defining a new label format or a second labels loader.

## File Ownership

| File | Action | Notes |
|------|--------|-------|
| `tools/eval/scs_eval/events.py` | create | Reader, validation, gap accounting |
| `tools/eval/scs_eval/script_refs.py` | create | Resolves `script_ref` values in `labels.csv` to script text; labels are read with the existing `scs_eval.sessions.labels` (from `timebase-replay` `phase-3/task-04-session-format`), never re-implemented |
| `tools/eval/scs_eval/metrics_m1.py` | create | Alignment and the M1 metrics |
| `tools/eval/scs_eval/stats.py` | modify | Add min, the small-n flag and anything else M1 needs. No second distribution module |
| `tools/eval/scs_eval/report.py` | modify | Expose its metadata rendering and the required-field check as reusable functions, if they are not already, without changing benchmark output |
| `tools/eval/scs_eval/report_m1.py` | create | M1 report built on `report.py`; default output name `m1-results-{date}.md` |
| `tools/eval/scs_eval/results_template_m1.md` | create | M1 sections appended after the shared constraint-2 metadata block |
| `tools/eval/scs_eval/__main__.py` | modify | Created by `asr-benchmark` `phase-1/task-01-corpus-and-metrics`; add the `m1-report` subcommand |
| `tools/eval/tests/test_events.py`, `test_script_refs.py`, `test_metrics_m1.py`, `test_report_m1.py` | create | Synthetic-data tests |
| `tools/eval/tests/fixtures/m1/` | create | Small synthetic event files and `labels.csv` files (synthetic only) |
| `tools/eval/requirements.txt` | modify (only if needed) | This plan's only owner of the file. Add a new dependency, pinned to the version checked at execution, only after the owner has recorded its license in RESEARCH.md on the plan branch |
| `docs/ai-knowledge/development/evaluation-metrics.md` | create | KB doc: definitions, inputs, CLI, privacy rules. Only this task edits it; task-02 and task-03 link to it |

All paths are repo-relative. This task touches no Unity files.

### Do NOT Modify

- `SCS-Unity-Project/**`: Unity code belongs to task-02 and the stage plans
- `tools/eval/scs_eval/normalize.py`, `wer.py`, `latency.py`: reuse these. Propose any change to the owner as a cross-plan change; never edit silently
- `tools/eval/scs_eval/perf_summary.py`, `tools/eval/perfetto/**`, `docs/measurements/soak-procedure.md`: task-02
- `.plans/timebase-replay/contracts/*`: owned by `timebase-replay`
- `docs/measurements/README.md`: created by `asr-benchmark`; task-03 owns any update in this plan
- `RESEARCH.md`: owned by task-03 in this plan (ROADMAP convention 10); a needed dependency row is recorded by the owner on the plan branch (Context)
- `docs/ai-knowledge/development/perf-capture.md`, `docs/ai-knowledge/development/m1-acceptance-workflow.md`: task-02, task-03

## Implementation Steps

### Step 1: Metric definitions first, no code
With the owner, write the exact definitions as module docstrings:
- WER normalization (reused);
- the segment alignment rule (overlap on the capture clock);
- the first-useful-text rule;
- the stable-text rule;
- the seven placement outcomes (`real_speech_hidden` reported as a headline error), scored on `final: true`, highest `revision`, latest `decision_seq`;
- the M1 `p1`-to-track mapping (the shared `map_speakers_to_tracks` function) and the `unmapped` count;
- the VAD onset bias definition (labelled `start_ns` to the first overlapping `audio/vad_start`, from replayed recorded sessions) and the live proxy definition (`audio/vad_start` to the first non-empty partial of the segment it opens; no usefulness check, because live runs carry no reference text);
- the anchor-jitter definition.

Explain why each choice matters, and the alternatives rejected:
- timing the first partial regardless of correctness rewards fast garbage;
- timing only finals ignores what the wearer actually sees first;
- scoring the first placement decision would punish a correct late move from the panel to an anchor;
- folding a median VAD bias into live latency as a single corrected number would hide the bias's own spread.

### Step 2: Event reader
Build `events.py`:
- parse JSONL;
- validate the header (schema version, clock, `build_type`) and read `session_kind` and `replay_of`; read model metadata from the `app/models` event and reject a measurement session that lacks it;
- sort by `seq`;
- compute gaps against the `log/drop` totals;
- ignore unknown types and keys (contract behavioural requirements).

Show tests for:
- a rotated multi-file session in `events/`;
- a truncated last line;
- an unknown type;
- a gap with a matching drop record.

### Step 3: Using the canonical `labels.csv`
Read labels with `scs_eval.sessions.labels` (from `timebase-replay` `phase-3/task-04-session-format`, which already validates columns, speaker values `p1`…/`wearer`/`offscreen`, `start_ns < end_ns` and corpus-relative time). This task adds only `script_refs.py`, which resolves `script_ref` to script text, and the M1-specific checks (for example that every scripted line has a label).

Show example fixtures with synthetic text (public-domain sentences). Explain two points:
- `wearer` is an explicit speaker, because own-voice misplacement is a top M1 risk (ROADMAP section 6);
- the format is shared with `vision-face-tracking`, `captions-anchoring` and `asr-benchmark`, so one file serves every metric (convention 3).

### Step 4: Alignment and the text metrics
- Align ASR segments (`asr/partial`, `asr/final`) to `labels.csv` intervals by capture-time overlap.
- Use `app/marker` events to detect a constant offset, and report the inferred offset.
- Compute, reusing the `scs_eval` WER and `latency.py` helpers where they fit:
  - WER per interval and pooled;
  - first-useful-text and stable-text latency per interval, labelled "host (Editor/Mac) latency, diagnostic" for replay sessions and kept out of pass/fail (the device figures come from Step 4b's live eval sessions).
- When `text` is absent (a non-eval session), report WER as "not available" and produce only timing metrics.
- Show tests where synthetic streams have known WER and known latencies.
- Check plan kill criterion 1 on the owner's pilot session before going further.

### Step 4b: VAD onset bias and live latency
- **VAD onset bias** (recorded sessions replayed through the pipeline): for each labelled interval, the difference between the labelled `start_ns` and the first overlapping `audio/vad_start`; intervals with no overlapping VAD start are counted as "VAD missed". Report the distribution (n, median, p90, p95, max) and the miss count; below the owner-set minimum n, report "not measured".
- **Live proxy** (pipeline-mode sessions, `session_kind: live`): from each `audio/vad_start` to the first non-empty `asr/partial` of the segment it opens, reported under the name "first-partial latency from `audio/vad_start` (+ measured VAD bias)", never as "first useful text" (ordinary live runs carry no reference text, and the privacy gate strips text outside consenting eval sessions). Each table carries the VAD onset bias distribution beside it, with a one-line explanation that true onset-to-first-partial latency is this figure plus the bias.
- **Live reference-checked latency** (consented live eval sessions of scripted speech, `eval_session` on so text is allowed): match each segment's partials and finals to the script's `script_ref` lines (normalised text, the same normalisation as WER); first-useful-text latency = from `audio/vad_start` (+ bias) to the first partial with at least one correct word under the recorded usefulness rule; stable-text latency = to the final. These are the device figures for M1 pass/fail. pytest covers a constructed live stream with script lines, including a partial that matches the wrong script line.
- The report generator refuses to write the live proxy without a VAD bias from the same device and build metadata (or an explicit "VAD bias not measured" line chosen by the owner). The VAD bias may come from task-01's replay computation or from `audio-capture` `task-04-levels-and-vad`'s `docs/measurements/vad-onset-bias-{date}.md`; the report names which.
- Show tests: constructed recorded sessions with a known bias; constructed live streams with known VAD-to-text delays; a mismatch in device metadata is refused.

### Step 5: Placement outcomes and anchor jitter
**Placement.**
- For each segment, select the `association/decision` (and matching `caption/shown`) event with `final: true` and the highest `revision`; the latest `decision_seq` breaks ties (pipeline-events contract).
- Map the overlapping label interval to a track with the shared `map_speakers_to_tracks` function (M1 rule from the session-format contract); `unmapped` intervals are excluded from the outcome rates and counted.
- Classify each segment into one of seven outcomes: correct anchor, wrong anchor, wearer anchored, correct abstain, missed anchor, `wearer_hidden`, `real_speech_hidden` (Concepts). A `hidden` decision has no `caption/shown` event; score it from `association/decision` alone. These match `captions-anchoring` `task-04-association-v1`'s `PlacementOutcome` categories.
- Report counts and rates, with wearer anchored and `real_speech_hidden` also reported on their own headline lines, and the share of `wearer` intervals hidden (`wearer_hidden` / all `wearer` intervals).
- Unknown `reason` values (for example `multiple_faces`) are passed through and counted, never rejected.

**Jitter.**
- Select `caption/anchor` events during label intervals with `speaker_static = true`.
- Report displacement statistics in metres in XR tracking space, as emitted (pipeline-events contract `caption/anchor` row): the median and tail of the frame-to-frame distance, and the spread around the interval mean.
- Also report angles if head pose is present.

Show tests for:
- each of the seven outcomes constructed (including a hidden `wearer` interval and a hidden non-wearer interval with no `caption/shown`), including a partial that starts in the panel and a final that is anchored, a revision tie broken by `decision_seq`, and `unmapped` intervals (no confirmed track; two tracks within the margin) produced by the shared function;
- constructed jitter.

### Step 6: Distributions and stage latencies
- Extend `stats.py` with min and an explicit small-n flag below the owner-set n. Keep its stated percentile method, and do not create a second module.
- Add per-stage latency summaries from `emit_ns - capture_ns`.

Explain why percentiles from a small n are noisy, and why we never interpolate or round to make numbers look stable.

### Step 7: Report generator with metadata enforcement
1. If needed, refactor `report.py` minimally so that its constraint-2 metadata rendering and required-field check are reusable functions. Benchmark output must stay byte-identical, so add a test that renders an `asr-benchmark` fixture before and after.
2. Build `report_m1.py` on top of it. It reads the session manifest (or, for live sessions, an owner-filled metadata JSON with the same fields) plus the `app/models` event for model metadata, and requires `build_type` and the script-debugging state.
3. It refuses to write when any constraint-2 field is missing: device, Android build fingerprint, glasses firmware, SDK version, Control Glasses version, editor version, model and runtime versions, conditions, sample count.
4. The default output name is `m1-results-{date}.md`, with the date from the system clock.
5. The report contains:
   - the metadata table;
   - the metric definitions;
   - the distributions per condition;
   - drop and gap counts;
   - the inferred marker offset;
   - a "not measured" line for anything absent.
6. The output never contains transcript text.

Show a generated report from synthetic fixtures, clearly labelled synthetic and written to `artifacts/`.

### Step 8: CLI and tests green
Extend the existing `__main__.py` (from `asr-benchmark`; keep its `report`, `wer` and `labels-check` subcommands unchanged) with the `m1-report` subcommand:

`--events DIR --labels CSV --manifest JSON --out PATH`

`--out` defaults to `artifacts/m1-results-{date}.md`. Writing into `docs/measurements/` must be requested explicitly, and that path is refused for any input whose events header has `session_kind: synthetic` (or whose manifest `kind` is synthetic).

Run the pytest suite and show the summary (`pytest: N passed, M failed`). This is Python verification, not a Unity rung (ROADMAP convention 15).

## Testing

- [ ] pytest: the reader handles rotation, truncation, unknown keys/types, and gaps vs drops (verification: metrics correct)
- [ ] pytest: the `labels.csv` loader validates the schema and resolves `script_ref`; malformed rows are rejected with a clear message
- [ ] pytest: WER, reference-checked first-useful-text and stable-text latencies match constructed answers on labelled replay streams; live streams yield only the named proxy
- [ ] pytest: the seven placement outcomes are scored on `final: true` / highest `revision` / latest `decision_seq`; partial-to-final moves, `unmapped` intervals (from the shared mapping function) and unknown reasons are handled; anchor jitter matches constructed answers (verification: placement per final segment)
- [ ] pytest: the VAD onset bias matches constructed recorded sessions; the live proxy from `audio/vad_start` matches constructed streams; the live proxy is refused without a VAD bias (verification: live latency reference)
- [ ] pytest: the existing `report`, `wer` and `labels-check` subcommands still work after adding `m1-report`
- [ ] pytest: the report generator refuses incomplete metadata, never emits `text` content, and refuses synthetic input for `docs/measurements/` (verification: report and privacy)
- [ ] pytest: `asr-benchmark` report output is unchanged after any `report.py` refactor
- [ ] Run `tools/eval/.venv/bin/python -m pytest tools/eval/tests -q` and report `pytest: N passed, M failed` (N > 0, M = 0); no Unity rung is claimed
- [ ] Test data is synthetic only in fixtures; real logs and labels stay in gitignored locations
- [ ] `pre-commit-check` passes

## Documentation / KB Updates

- [ ] `docs/ai-knowledge/development/evaluation-metrics.md`:
  - contents: definitions, `labels.csv` usage, CLI, privacy rules;
  - `last_updated` taken from `date`;
  - Context keywords: WER, latency, placement outcomes, final revision, jitter, labels.csv, m1-report.
- [ ] No RESEARCH.md edit in this task (task-03 owns it in this plan); any new dependency is recorded by the owner on the plan branch before it is added
- [ ] Run `check-kb-index`

## Owner Review Checklist

- [ ] The written definitions match what you consider "useful" and "stable" text
- [ ] Wearer intervals are a separate category; anchoring them is a hard failure, and hiding anyone else's speech (`real_speech_hidden`) is reported as a headline error
- [ ] Placement uses the same seven categories as `captions-anchoring` `task-04-association-v1`, scored on the final revision, not the first decision
- [ ] Live latency is never shown without the VAD onset bias beside it
- [ ] Every figure in a generated report has n next to it and a metadata table above it
- [ ] Synthetic outputs can never land in `docs/measurements/`
- [ ] No transcript text in generated reports
- [ ] No second label format or second statistics module was introduced

Questions you should be able to answer afterwards:
1. Why does WER depend on normalization, and where is ours defined?
2. What is the difference between first-useful-text and stable-text latency, and why report both?
3. Why is p95 with n = 12 not very informative, and how does the report signal that?
4. How does the script tell a correct abstain from a missed anchor, and why does it use the final revision?
5. What does a gap in `seq` mean for the metrics, and how is it reported?
6. Why is live latency measured from `audio/vad_start`, and what does the VAD onset bias add to it?

## Completion Criteria

- [ ] `m1-report` produces a complete report from synthetic fixtures (into `artifacts/`) and refuses incomplete metadata
- [ ] All metric functions are covered by pytest tests with known answers, and the suite passes
- [ ] Definitions and the owner-set rules are recorded in code, the KB doc and `status.md` Artifacts
- [ ] Documentation / KB updates done
- [ ] Changes committed on `task/m1-evaluation/task-01-metrics-scripts`
- [ ] `status.md` updated

## Kill Criteria

- Plan kill criterion 1: segment-to-label alignment by capture-time overlap may fail for more than the owner-set share of intervals in a pilot session (overlapping or merged segments, or an unexplained offset). Then stop and choose a different alignment with the owner (for example forced alignment of finals to the script) before building the rest.

## Risks, Open Questions, Decisions Needed

- **Risk:** labels and capture-clock times are misaligned by a constant offset (labelling done on a different timeline). Mitigation: owner-placed `app/marker` events at known script points; the script reports the inferred offset.
- **Risk:** a `report.py` refactor changes benchmark output. Mitigation: the byte-identical test in Step 7.
- **Open:** do partials carry per-word times (`pipeline-events` contract)? Provisional: use the segment start plus the first-partial rule.
- **Risk:** too few labelled utterances to measure the VAD bias well. Mitigation: the owner-set minimum n; below it the report says "not measured" instead of showing live latency as onset latency.
- **Open:** anchor-jitter units. Provisional: metres in XR tracking space as emitted, plus angles when head pose is in the events.
- **Decision needed from the owner (Before You Start / Step 1):** the first-useful-text and stable-text rules, the minimum n for percentiles, the alignment-failure share, and the minimum labelled-utterance count for the VAD bias.

## Conflict Avoidance Notes

- Task-02 may add `tools/eval/scs_eval/perf_summary.py` with its own test, and must not edit files this task owns. If task-02 runs first, this task imports its summarizer into the report rather than duplicating it.
- No file in this table is owned by task-02 or task-03 (ROADMAP convention 10, strict). Task-03 links to `evaluation-metrics.md` from its own KB doc and never edits it; `RESEARCH.md` belongs to task-03.
