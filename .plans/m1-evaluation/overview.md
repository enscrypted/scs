# Plan: M1 evaluation: event log, metrics, performance capture and acceptance

**Status**: not-started
**Type**: technical
**Created**: 2026-12-24
**Target Date**: none
**Issue**: none
**Base branch**: master
**Plan branch**: plan/m1-evaluation
**Unattended**: not checked
**Roadmap**: [ROADMAP](../ROADMAP.md) — milestone M1 (section 1), plan 8 (section 3)

<!-- Status: not-started | in-progress | complete | cancelled.
     execute-task flips not-started -> in-progress (Status line only); the
     completion step sets complete. Per-task status lives only in each task's
     status.md — the tables below deliberately have no status column. -->

## Outcome

**Before**: Nothing in SCS records what the pipeline did or when. M1's "done" is defined by measured distributions (first useful text latency, stable text latency, WER, placement outcomes, frame stability, thermals), but there is no event log, no metrics code past the ASR benchmark's WER helpers, no thermal or battery sampler, and no written protocol. Any number about the M1 pipeline would be anecdotal.
**After**: Every pipeline stage emits timestamped events on the capture timebase into a bounded on-device JSONL log. Mac-side scripts join those events with reference data (scripted transcripts, hand-labelled onsets and speaker labels) and produce the M1 metrics as distributions, with constraint-2 metadata filled in from the session manifest. A device sampler records thermal status, thermal headroom, battery and frame timing as events too. A written M1 protocol, with thresholds the owner sets *before* measuring, has been run, and its results are recorded in `docs/measurements/`.
**Measure**: `docs/measurements/m1-results-{date}.md` exists, with every M1 metric reported as n / median / p90 / p95 / max and full constraint-2 metadata, compared against the thresholds in `docs/measurements/m1-protocol.md`. The owner's rung-5 judgement is recorded alongside.
**Hypothesis**: Stamping every stage on the one capture clock (ROADMAP section 2, rule 1) and joining offline against scripted ground truth gives honest, repeatable M1 numbers without slowing the pipeline down noticeably. The plan checks that with an A/B run (kill criterion 1).

## Objective

Build the measurement chain for M1, from the on-device event log through Mac-side metrics and device performance capture, then use it to run and record the M1 acceptance protocol.

## Scope

### In Scope
- Pipeline event schema and a background JSONL writer in `SCS.Core` (`Assets/SCS/Core/Telemetry/`), with a draft contract (`contracts/pipeline-events.md`)
- Privacy-gated transcript text: present only in dev-build eval sessions with consenting speakers; otherwise lengths only
- Pull script for event logs (`tools/eval/pull-events.sh`)
- Extensions to `tools/eval/scs_eval/` (created by `asr-benchmark` task-01): joining events with references, WER, latency, placement outcomes, anchor jitter, distributions, report generator, pytest tests
- Device performance sampler: thermal status and headroom, battery, Unity frame timing, all emitted as pipeline events
- Perfetto trace config and recording script (traces gitignored), plus a soak procedure doc
- The M1 protocol (`docs/measurements/m1-protocol.md`), the acceptance run, and its results document

### Out of Scope
- M2 attribution metrics for several speakers (wrong-person rate across 2–3 tracks): that is `m2-evaluation`, built on this schema
- A live metrics dashboard on device: metrics are computed offline on the Mac
- Automated speech-onset detection as ground truth: onsets are hand-labelled or come from scripted turns (owner's ground-truth choice, 2026-12-24)
- NPU power comparison: that is `npu-acceleration`
- Hall-noise protocols: they belong to M3 (`noisy-audio`, `demo-readiness`)
- Instrumenting each pipeline stage: each stage's own plan emits its events (`audio-capture`, `asr-integration`, `vision-face-tracking`, `captions-anchoring`). This plan supplies the schema, the writer, and the sampler's events

## Kill Criteria

<!-- Record a trip as "Tripped: {criterion} — {date}". -->
- If an A/B run (event logging on vs off, same replayed or live scripted session, at least the owner-set number of runs each) shows that logging changes frame-time median or tail, or ASR first-partial latency, by more than the tolerance the owner records in task-01 *before* the A/B, the logging design is wrong: reduce event volume or batching and re-test before any metric is trusted.
- If reference data (scripted transcript plus labelled onset and speaker) cannot be produced for at least the owner-set minimum number of scripted utterances in task-04's protocol, M1 acceptance cannot be judged: stop and fix the data path (recorder, labelling workflow) before running sessions.
- If the thermal/battery sampler itself measurably raises thermal headroom consumption or frame time in an A/B (same tolerance as above), drop its sampling rate or move it off the main thread before soak runs.

## Verification Strategy

<!-- Risk areas: privacy (transcripts in logs), measurement honesty (constraint 2). -->
- Event schema and writer are correct and bounded → EditMode tests in `Assets/SCS/Tests/EditMode/Telemetry/` (task-01), run with `tools/unity/run-tests.sh EditMode`, results XML parsed (total > 0, failed = 0)
- Writer never stalls the main thread → EditMode load test (enqueue cost measured with a test clock, back-pressure drops counted) plus a device run with the event log at the load that M1 wiring produces (task-01, rung 4)
- Transcript text appears only when allowed → EditMode tests of the privacy gate for each build/consent combination, plus a manual grep of a pulled release-config event log for text fields (task-01). **Risk area: real manual pass, no waiver**
- Metrics are computed correctly → pytest suite over synthetic event streams with known answers (task-02); the report generator refuses to write a results file with missing constraint-2 metadata
- Thermal/battery/frame sampler works on device → rung-4 device run: sampler events in the pulled log, values cross-checked against `adb shell dumpsys thermalservice` / `dumpsys battery` taken at the same time (task-03)
- Logging and sampling overhead are within tolerance → A/B runs (kill criteria 1 and 3), recorded in `docs/measurements/` (tasks 01 and 03)
- M1 acceptance → protocol written with thresholds before any measurement; recorded and live sessions run; results computed by the task-02 scripts; owner's rung-5 judgement recorded (task-04). **Measurement-honesty risk area: the owner reviews the results file against constraint 2 before commit**
- Fresh reviewer: pending (planning PR review)

## Task Summary

| Task Path | Title | Phase | Depends On | Blocks |
|-----------|-------|-------|------------|--------|
| task-01-pipeline-event-log | Pipeline event log (schema, JSONL writer, privacy gate) | — | timebase-replay (merged) | task-02, task-03, task-04 |
| task-02-metrics-scripts | Metrics scripts and report generator | — | task-01-pipeline-event-log; asr-benchmark task-01 (merged) | task-04 |
| task-03-perf-thermal-capture | Performance, thermal and battery capture | — | task-01-pipeline-event-log; foundations (merged) | task-04 |
| task-04-m1-acceptance | M1 acceptance protocol and run | — | task-01-pipeline-event-log, task-02-metrics-scripts, task-03-perf-thermal-capture; captions-anchoring (merged) | — |

Flat plan (4 tasks). Task-02 and task-03 share no files and may run in either order once task-01 is merged.

## Branch Convention

Plan branch: `plan/m1-evaluation`, cut from `origin/master` when the plan starts (ROADMAP section 7, delivery mechanics); it holds these plan files and every merged task. Task branches: `task/m1-evaluation/{task-path}`, cut from the plan branch tip and merged back (`--no-ff`) after review and the owner's OK. One PR, plan branch → master, at completion (plan-lifecycle.md sections 6 and 8).

## Contract References

| Contract | Purpose | Status | Consumed By |
|----------|---------|--------|-------------|
| `contracts/pipeline-events.md` | JSONL event schema every pipeline stage emits and the metrics scripts read | draft | task-01 (produces writer), task-02 (reads), task-03 (produces perf events); pipeline stages in `audio-capture`, `asr-integration`, `vision-face-tracking`, `captions-anchoring` (produce) |

The contract is frozen at the end of task-01 (all open questions resolved). Stage plans that merged earlier get their emitters adapted in this plan's task-01 or in `captions-anchoring` task-05 (pipeline wiring), whichever runs later. See Open Questions.

## Key Files

| File/Directory | Relevance |
|----------------|-----------|
| `Assets/SCS/Core/Telemetry/` | Event types, privacy gate, writer (created by task-01) |
| `Assets/SCS/Core/Time/` | Monotonic clock and `ITimeSource` from `timebase-replay` task-01; every event timestamp comes from here |
| `Assets/SCS/Core/Sessions/` | Session manifest from `timebase-replay` task-04; supplies the constraint-2 metadata |
| `Assets/SCS/Runtime/Telemetry/` | Unity-side hosting of the writer, the perf sampler MonoBehaviour (tasks 01, 03) |
| `Assets/SCS/Android/Telemetry/` | Thermal/battery bridge with an Editor stub (task-03) |
| `tools/eval/scs_eval/` | Python evaluation package from `asr-benchmark` task-01; extended by task-02 |
| `tools/eval/pull-events.sh`, `tools/eval/perfetto/` | Device pull and trace tooling (tasks 01, 03) |
| `docs/measurements/` | Protocol and results files (tasks 01, 03, 04) |
| `TECHNICAL_DESIGN.md` (Performance and acceptance) | The metric definitions M1 must report |
| `docs/ai-knowledge/development/device-debugging.md` | adb, logcat, `dumpsys` usage and agent rules for devices |

## Defects

| Defect Task | Title | Severity | Found During | Blocks |
|-------------|-------|----------|--------------|--------|

## Open Questions

- Do earlier stage plans emit events in this schema, or in their own debug logs? — provisional: stage plans that merge before task-01 log to logcat only. Task-01 adds emitters at the existing stage boundaries it can reach without changing stage logic. `captions-anchoring` task-05 wires the rest. Task-01 records the emitter list in the contract.
- What counts as "first useful text"? — provisional: owner-set rule recorded in task-02 before any metric run, e.g. the first partial that contains at least one word aligned to the reference. The rule is written into every report.
- How large is the on-device log budget? — provisional: the owner sets the per-session size cap in task-01 once events per second have been measured in a replay. The writer rotates and counts drops rather than blocking.
- Which session length does the M1 protocol use? — provisional: the owner chooses it in task-04 from observed conversational use. The soak procedure (task-03) runs at least that long.
- Where does the reference data for live sessions come from? — provisional: scripted speech, so the text is known, plus hand-labelled onsets and speaker turns for short clips (owner's ground-truth choice, 2026-12-24). A labelling sheet format is defined in task-02.

## Decisions

| Date | Decision | Reason |
|------|----------|--------|
| 2026-12-24 | Ground truth = scripted speech plus hand-labelled short clips | Owner choice in planning interview |
| 2026-12-24 | Metrics computed offline on the Mac from pulled JSONL, not on device | Keeps device overhead low; Python ecosystem (jiwer, numpy) already in `tools/eval` |
| 2026-12-24 | Transcript text in events only for dev-build eval sessions with consenting speakers | AGENTS.md constraint 3 (privacy) |

## Risks

- Event logging perturbs what it measures (observer effect) — A/B kill criterion; batching on a background thread; no allocation on the main-thread enqueue path
- Transcript text leaks into a committed file or a non-eval log — privacy gate with tests; results files carry metrics only; pulled logs live in gitignored `artifacts/` or the dev-drive `recordings/`
- Numbers reported without full metadata — the report generator refuses to write without manifest fields; owner review before commit
- Thermal state depends on ambient temperature and charging — soak procedure is battery-only and records ambient temperature and starting battery level
- `getThermalHeadroom` returns NaN or is rate limited on some devices — the sampler records NaN as "not available" and respects the documented minimum polling interval (verify on the S25 in task-03)
- Labelling effort limits sample count — scripted sessions make most references automatic; the protocol sets a minimum sample count and reports n with every figure

## Success Criteria

- [ ] Pipeline events are written on device as bounded, rotated JSONL with capture-time and emit-time stamps on the capture clock (task-01)
- [ ] Privacy gate verified: no transcript text outside dev-build consenting eval sessions (task-01, manual pass)
- [ ] Logging overhead A/B recorded and within the owner's tolerance (task-01)
- [ ] Metrics scripts compute WER, first-useful-text and stable-text latency, placement outcomes, anchor jitter as distributions, with passing pytest tests (task-02)
- [ ] Report generator fills constraint-2 metadata from the manifest and refuses incomplete reports (task-02)
- [ ] Thermal, battery and frame-timing events appear in device logs and agree with `dumpsys` cross-checks (task-03)
- [ ] Soak procedure and Perfetto recording documented and run once (task-03)
- [ ] M1 protocol with owner-set thresholds committed before measurement (task-04)
- [ ] M1 results recorded with distributions and metadata, owner rung-5 judgement included (task-04)
- [ ] All tests pass
- [ ] Required KB / documentation updates are complete or explicitly marked not needed
- [ ] No regressions in existing functionality

## References

- **Related plans**: [timebase-replay](../timebase-replay/overview.md) (clock, session manifest), [asr-benchmark](../asr-benchmark/overview.md) (`tools/eval/scs_eval/`), [captions-anchoring](../captions-anchoring/overview.md) (pipeline wiring, placement decisions), [foundations](../foundations/overview.md) (logging facade, test runner)
- **Design / spec docs**: [TECHNICAL_DESIGN — Performance and acceptance](../../TECHNICAL_DESIGN.md#performance-and-acceptance), [RESEARCH — hardware validation gates](../../RESEARCH.md#hardware-validation-gates), AGENTS.md constraints 2 and 3
- Concept links in the task files checked 2026-12-24
