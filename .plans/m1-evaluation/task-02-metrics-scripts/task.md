# Task: Metrics scripts and report generator

**Plan**: M1 evaluation (m1-evaluation)
**Phase**: —
**Task ID (phase-local)**: task-02
**Task Path**: task-02-metrics-scripts
**Depends On**: task-01-pipeline-event-log; `asr-benchmark` task-01 merged (creates `tools/eval/scs_eval/` with WER and text-normalization helpers)
**Issue**: none
**Milestone**: [M1 One speaker, quiet room](../../ROADMAP.md#1-product-goal-and-milestones)
**Verification rung required**: 2-equivalent (pytest suite over synthetic data, results parsed). No Unity tests involved
**Revisit before executing**: ⚠ depends on the `scs_eval` package layout and WER normalization from `asr-benchmark` task-01, and on the frozen `pipeline-events` contract from task-01.
What may change: module names, the normalization rules reused for WER, whether `asr/partial` carries per-word timestamps (affects the first-useful-text rule).

## Objective

Extend `tools/eval/scs_eval/` so pulled event logs plus reference data produce every M1 metric as a distribution: WER, first-useful-text latency, stable-text latency, placement outcomes, and caption-anchor jitter. Also add a report generator that writes `docs/measurements/m1-{date}.md` with constraint-2 metadata filled from the session manifest and refuses to write a report with fields missing.

## Why it matters

The M1 acceptance (task-04) is judged on these numbers (ROADMAP section 1). AGENTS.md constraint 2 demands distributions with full metadata, never single best-case figures. Doing the joins and statistics in tested code, instead of by hand per session, makes results repeatable and reviewable.

## Concepts you will learn

- **Word error rate (WER).** WER counts the substitutions, deletions and insertions needed to turn the recognized words into the reference, divided by the number of reference words, after both are normalized the same way (case, punctuation, numbers). Normalization choices change WER noticeably, so the rules are written down and reused exactly. Links: [Word error rate](https://en.wikipedia.org/wiki/Word_error_rate), [jiwer documentation](https://jitsi.github.io/jiwer/), [NIST speech evaluation tools (SCTK)](https://www.nist.gov/itl/iad/mig/tools).
- **Latency definitions against ground truth.** "Speech onset to first useful text" needs a reference onset (hand-labelled or the scripted turn start) and a rule for what counts as useful. "Speech onset to stable text" needs a rule for when text stops changing. Each definition is a choice; it is recorded in the report so numbers from different sessions stay comparable. Link: [TECHNICAL_DESIGN — Performance and acceptance](../../../TECHNICAL_DESIGN.md#performance-and-acceptance).
- **Distributions and tail latency.** A median says what is typical. High percentiles (p90/p95) and the maximum say how bad it gets, and in conversation the bad cases are what the wearer notices. With small samples, percentiles are unstable, so n is always reported next to them. Links: [The Tail at Scale (Dean & Barroso)](https://research.google/pubs/the-tail-at-scale/), [`numpy.percentile`](https://numpy.org/doc/stable/reference/generated/numpy.percentile.html).
- **Classification outcomes for placement.** Each spoken segment ends in one outcome: anchored to the right person, sent to the panel (abstain), anchored to the wrong person, or wearer speech placed on someone else. Counting these separately is the product rule (abstaining beats misattributing) turned into numbers: an abstain is a soft failure, a wrong placement a hard one. Link: [RESEARCH — hardware validation gates, gate 5](../../../RESEARCH.md#hardware-validation-gates).
- **Testing analysis code with synthetic data.** Build event streams whose correct metrics you know by construction. Then every formula has a test, and a later refactor cannot silently change results. Link: [pytest documentation](https://docs.pytest.org/).

## Context

- Input format: the frozen `../contracts/pipeline-events.md` (header plus events, `capture_ns`/`emit_ns` on `CLOCK_BOOTTIME`).
- Session manifest (device, Android build fingerprint, glasses firmware, SDK and Control Glasses versions, editor, model): `timebase-replay` task-04 (`Assets/SCS/Core/Sessions/`, plus its KB doc). The report generator reads the manifest JSON pulled with the recording, or a small metadata JSON the owner fills in for live sessions without a recording.
- Existing package: `tools/eval/scs_eval/` from `asr-benchmark` task-01 (WER via jiwer, normalization, latency helpers for the benchmark). Reuse it; do not fork the normalization.
- Python environment: `tools/eval/.venv` (gitignored), Python 3.13 per DEV_SETUP section 10. Dependencies already used: jiwer 4.0.0, numpy 2.5.5 (checked 2026-12-24). pytest is new if `asr-benchmark` did not add it (latest 9.2.0 on 2026-12-24). Re-check versions at execution time and record any new dependency and its license in RESEARCH.md first (constraint 4). Pin it in the package's requirements file.
- Ground truth (owner choice, 2026-12-24): scripted speech, so the reference text is known, plus hand-labelled short clips (onsets, speaker turns, wearer turns). This task defines the labelling sheet format.
- Event logs and references stay out of git (`artifacts/`, dev-drive `recordings/`). Results files in `docs/measurements/` contain metrics only, no transcript text (constraint 3).
- Execution gates: ROADMAP section 7.

## Before You Start

- [ ] Every task in `Depends On` is `complete` or `adapted` with review `passed` or `waived` on the plan branch (merged)
- [ ] This task's `status.md` is not already `in-progress` or `complete`
- [ ] Read: `../contracts/pipeline-events.md`, the `scs_eval` package README/KB doc from `asr-benchmark` task-01, `TECHNICAL_DESIGN.md` Performance and acceptance, AGENTS.md constraint 2
- [ ] Do the ⚠ revisit (package layout, normalization, per-word times), record any adaptation
- [ ] The owner sets, *before* running metrics on real data, the rule for "first useful text" and for "stable text" (written into the module docstrings and every report)

## Scope

### In
- Event-log reader (header validation, ordering by `seq`, gap/drop accounting, unknown types and keys ignored)
- Reference format: a scripted-session script file (turns with speaker labels and reference text) and a labelling sheet (CSV) for onsets, offsets, speaker and wearer turns
- Segment-to-reference alignment by time overlap on the capture clock
- Metrics: WER (per segment and pooled), first-useful-text latency, stable-text latency, placement outcomes (counts and rates), anchor jitter (displacement statistics of `caption/anchor` events while the face is static, per the reference), and stage latencies from `emit_ns - capture_ns`
- Distribution summaries: n, median, p90, p95, max (and min for latencies)
- Report generator for `docs/measurements/m1-{date}.md` with the constraint-2 metadata table, metric definitions, and per-condition breakdowns
- pytest tests with synthetic event streams

### Out
- Perf/thermal summaries beyond pass-through of `perf` events into the report (task-03 adds their summarizer if needed: see Conflict Avoidance)
- Plotting dashboards (optional plain matplotlib figures are allowed only if already a dependency; otherwise text tables only)
- Multi-speaker attribution matrices (M2)

## File Ownership

| File | Action | Notes |
|------|--------|-------|
| `tools/eval/scs_eval/events.py` | create | Reader, validation, gap accounting |
| `tools/eval/scs_eval/references.py` | create | Script and labelling-sheet formats and loaders |
| `tools/eval/scs_eval/metrics_m1.py` | create | Alignment and M1 metrics |
| `tools/eval/scs_eval/distributions.py` | create | n/median/p90/p95/max summaries (reuse benchmark helpers if equivalent: then modify instead) |
| `tools/eval/scs_eval/report_m1.py` | create | Report generator with metadata enforcement |
| `tools/eval/scs_eval/cli.py` (or the existing entry point) | modify | `m1-report` subcommand |
| `tools/eval/tests/test_events.py`, `test_metrics_m1.py`, `test_report_m1.py` | create | Synthetic-data tests |
| `tools/eval/tests/fixtures/` | create | Small synthetic event files, scripts and labelling sheets (synthetic only) |
| `tools/eval/requirements.txt` (or the package's dependency file) | modify | Add pytest if absent, pinned to the version checked at execution |
| `RESEARCH.md` (software stack table) | modify | Record any new dependency and its license before adding it |
| `docs/measurements/README.md` | create (if absent) | What lives here, the required metadata, the naming convention |
| `docs/ai-knowledge/development/evaluation-metrics.md` | create | KB doc: definitions, formats, how to run |

### Do NOT Modify

- `Assets/**` — Unity code belongs to tasks 01 and 03
- `tools/eval/perfetto/**`, `docs/measurements/soak-procedure.md` — task-03
- WER normalization rules from `asr-benchmark` (reuse; propose changes to the owner instead of editing them silently)

## Implementation Steps

### Step 1: Metric definitions first, no code
With the owner, write the exact definitions as module docstrings: WER normalization (reused), segment alignment rule (overlap on the capture clock), first-useful-text rule, stable-text rule, the four placement outcomes, and the anchor-jitter definition. Explain why each choice matters and what alternatives were rejected. For example, timing the first partial regardless of correctness rewards fast garbage, and timing only finals ignores what the wearer actually sees first.

### Step 2: Event reader
Build `events.py`: parse JSONL, validate the header (schema version, clock), sort by `seq`, compute gaps versus `log/drop` totals, and ignore unknown types and keys (contract requirement 7). Show tests with a rotated multi-file session, a truncated last line, an unknown type, and a gap with a matching drop record.

### Step 3: Reference formats
Define the scripted-session script format (turn id, speaker label incl. `wearer`, reference text) and the labelling-sheet CSV (turn id, onset/offset in session time, speaker, notes). Write the loaders and a conversion from session-relative times to the capture clock using the session header or marker events. Show example fixtures (synthetic text, e.g. public-domain sentences). Explain why the wearer is an explicit speaker label: own-voice misplacement is a top M1 risk (ROADMAP section 6).

### Step 4: Alignment and the text metrics
Align ASR segments (`asr/partial`, `asr/final`) to reference turns by capture-time overlap. Compute WER per turn and pooled (reuse `scs_eval` WER), first-useful-text latency and stable-text latency per turn. When `text` is absent (non-eval session), WER is reported as "not available" and only timing metrics are produced. Show tests where synthetic streams have known WER and known latencies.

### Step 5: Placement outcomes and anchor jitter
Join `association/decision` and `caption/shown` with the reference speaker per turn: anchored-correct, panel/abstain, wrong placement, and wearer-speech misplacement (a wearer turn shown anchored to a visible person). Report counts and rates. For jitter, select `caption/anchor` events during intervals the reference marks as "speaker static". Report displacement statistics (median and tail of the frame-to-frame distance, and the spread around the interval mean), in world metres as emitted. Show tests with constructed outcomes and constructed jitter.

### Step 6: Distributions and stage latencies
Build `distributions.py` (n, min, median, p90, p95, max; explicit "n too small" note below an owner-set n) and per-stage latency summaries from `emit_ns - capture_ns`. Explain why percentiles from small n are noisy, and why we never interpolate or round to make numbers look stable.

### Step 7: Report generator with metadata enforcement
Build `report_m1.py`. It reads the session manifest (or the owner-filled metadata JSON), and refuses to write when any constraint-2 field is missing: device, Android build fingerprint, glasses firmware, SDK version, Control Glasses version, editor version, model and runtime versions, conditions, sample count. It writes `docs/measurements/m1-{date}.md` (date from the system clock) with the metadata table, the metric definitions, the distributions per condition, drop/gap counts, and a "not measured" line for anything absent. No transcript text in the output. Show a generated report from synthetic fixtures (clearly labelled synthetic; synthetic reports are written to `artifacts/`, never to `docs/measurements/`).

### Step 8: CLI and tests green
Add the `m1-report` subcommand (`--events DIR --reference SCRIPT --labels CSV --manifest JSON --out PATH`). Run the pytest suite and show the summary (counts of tests passed/failed).

## Testing

- [ ] pytest: reader handles rotation, truncation, unknown keys/types, gaps vs drops (verification: event reader)
- [ ] pytest: WER, first-useful-text and stable-text latencies match constructed answers (verification: text metrics)
- [ ] pytest: placement outcomes and anchor jitter match constructed answers (verification: placement metrics)
- [ ] pytest: report generator refuses incomplete metadata and never emits `text` content (verification: report and privacy)
- [ ] Run: `tools/eval/.venv/bin/python -m pytest tools/eval/tests -q`; report passed/failed counts (total > 0, failed = 0)
- [ ] Test data: synthetic only in fixtures; real logs only in gitignored locations
- [ ] `pre-commit-check` passes

## Documentation / KB Updates

- [ ] `docs/ai-knowledge/development/evaluation-metrics.md` (definitions, formats, CLI, privacy rules; `last_updated` from `date`; Context keywords: WER, latency, placement outcomes, jitter, labelling sheet, m1-report)
- [ ] `docs/measurements/README.md` if absent
- [ ] RESEARCH.md stack table entry for any new dependency
- [ ] Run `check-kb-index`

## Owner Review Checklist

- [ ] The written definitions match what you consider "useful" and "stable" text
- [ ] Wearer turns are a separate category, and their misplacement is counted as a hard failure
- [ ] Every figure in a generated report has n next to it and a metadata table above it
- [ ] Synthetic outputs can never land in `docs/measurements/`
- [ ] No transcript text in generated reports

Questions you should be able to answer afterwards:
1. Why does WER depend on normalization, and where is ours defined?
2. What is the difference between first-useful-text and stable-text latency, and why report both?
3. Why is p95 with n = 12 not very informative, and how does the report signal that?
4. How does the script tell an abstain from a wrong placement?
5. What does a gap in `seq` mean for the metrics, and how is it reported?

## Completion Criteria

- [ ] `m1-report` produces a complete report from synthetic fixtures (into `artifacts/`) and refuses incomplete metadata
- [ ] All metric functions covered by pytest tests with known answers; suite passes
- [ ] Definitions recorded in code and the KB doc
- [ ] Documentation / KB updates done
- [ ] Changes committed on `task/m1-evaluation/task-02-metrics-scripts`
- [ ] `status.md` updated

## Kill Criteria

- If segment-to-reference alignment by capture-time overlap is ambiguous for more than the owner-set share of turns in a pilot session (overlapping or merged segments), stop and choose a different alignment (for example forced alignment of finals to the script) with the owner before building the rest.

## Risks, Open Questions, Decisions Needed

- **Risk**: references and capture-clock times misaligned by a constant offset (labelling done on a different timeline). Mitigation: owner-placed `app/marker` events at known script points; the script reports the inferred offset.
- **Open**: whether partials carry per-word times (contract open question 1). Provisional: use segment start plus the first-partial rule.
- **Open**: anchor-jitter units: world metres as emitted. Angular jitter as seen by the wearer may be more meaningful. Provisional: report both if head pose is available in events; otherwise metres plus a note.
- **Decision needed from owner (Step 1)**: first-useful-text and stable-text rules, minimum n for percentiles.

## Conflict Avoidance Notes

- Task-03 may add a `perf_summary.py` module to `tools/eval/scs_eval/`. It must not edit files this task creates. If it runs before this task, this task imports its summarizer into the report rather than duplicating it.
