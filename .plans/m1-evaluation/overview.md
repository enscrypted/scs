# Plan: M1 evaluation: metrics, performance capture and acceptance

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

**Before**: The M1 pipeline stages emit timestamped pipeline events through `IEventSink` into the session directory (built by `timebase-replay` `phase-4/task-08-pipeline-event-log`, emitted by each stage plan; ROADMAP section 3, conventions 1–2). M1's "done" is defined by measured distributions: first useful text latency, stable text latency, WER, placement outcomes, frame stability and thermals. But nothing turns those events into metrics beyond the ASR benchmark's WER and latency helpers. There is no thermal or battery sampler, and no written protocol. Any number about the M1 pipeline would be anecdotal.
**After**: Mac-side scripts join the pulled events with the canonical `labels.csv` ground truth (scripted speech plus hand-labelled short clips) and produce every M1 metric as a distribution, with constraint-2 metadata filled in from the session manifest. A device sampler records thermal status, thermal headroom, battery and frame timing as `perf` events on the same clock. A written M1 protocol, with thresholds the owner set *before* measuring, has been run, and its results are recorded in `docs/measurements/`.
**Measure**: `docs/measurements/m1-results-{date}.md` exists, with every M1 metric reported as n / median / p90 / p95 / max and full constraint-2 metadata, compared against the thresholds in `docs/measurements/m1-protocol.md`. The owner's rung-5 judgement is recorded alongside.
**Hypothesis**: Joining offline against scripted ground truth on the one capture clock (ROADMAP section 2, rule 1) gives honest, repeatable M1 numbers. Taking latency and thermal figures only from live runs with the recorder off keeps the measurement from distorting what it measures.

## Objective

Turn the pipeline event log into M1 metrics on the Mac, add device performance capture (thermal, battery, frame timing, Perfetto recipe, soak procedure), then use both to run and record the M1 acceptance protocol.

## Scope

### In Scope
- Extensions to `tools/eval/scs_eval/` (created by `asr-benchmark` `phase-1/task-01-corpus-and-metrics`):
  - an event reader
  - a loader for the canonical `labels.csv` (convention 3)
  - segment-to-label alignment
  - metrics: WER, first-useful-text latency, stable-text latency, placement outcomes per final segment, anchor jitter
  - distribution summaries in the existing `stats.py`
  - an M1 report built on `report.py`
  - a `scs_eval` command-line entry point
  - pytest tests
- Device performance sampler: thermal status and headroom, battery, Unity frame timing, all emitted as `perf` events through `IEventSink`
- Perfetto trace config and recording script (traces gitignored), plus a soak procedure document
- The M1 protocol (`docs/measurements/m1-protocol.md`), the acceptance run, and its results document

### Out of Scope
- **The event schema, writer and privacy gate.** Owned by `timebase-replay` `phase-4/task-08-pipeline-event-log` (`../timebase-replay/contracts/pipeline-events.md`). This plan only consumes the events, and adds `perf` events through `IEventSink`.
- **Instrumenting the pipeline stages.** Each stage plan emits its own events (convention 1).
- **M2 attribution metrics for several speakers** (wrong-person rate across 2–3 tracks). That is `m2-evaluation`, built on this code.
- **A live metrics dashboard on device.** Metrics are computed offline on the Mac.
- **Automated speech-onset detection as ground truth.** Onsets come from hand labels or scripted turns, per the owner's ground-truth choice of 2026-12-24.
- **NPU power comparison** (`npu-acceleration`) and **hall-noise protocols** (M3: `noisy-audio`, `demo-readiness`).

## Kill Criteria

<!-- Record a trip as "Tripped: {criterion} — {date}". -->
- **Alignment.** In a pilot session, ASR segments may fail to align to `labels.csv` intervals by capture-time overlap, because segments overlap, merge, or carry a constant offset the `app/marker` events cannot explain. If that happens for more than the share of intervals the owner sets in task-01 *before* the pilot, the metric pipeline cannot be trusted. Stop and choose a different alignment with the owner (for example forced alignment of finals to the script) before computing any M1 metric.
- **Labelled data.** Reference data (a `labels.csv` interval plus its script text) may be unobtainable for the owner-set minimum number of scripted utterances in task-03's protocol. Then M1 acceptance cannot be judged: stop and fix the data path (recorder, labelling workflow) before running more sessions.
- **Measurement overhead.** Two A/B runs on the same live scripted session (owner-set run count each): perf sampler on vs off, and full pipeline event logging on vs off. If either changes the frame-time median or tail, or ASR first-partial latency, by more than the tolerance the owner records in task-02 before the A/B, lower the sampler rates or the event volume (for example the `vision/frame` rate), or move work off the main thread, before any soak or acceptance run. (The event writer's own cost under synthetic load was measured by `timebase-replay` `phase-4/task-08-pipeline-event-log`.)

## Verification Strategy

<!-- Risk areas: privacy (transcripts in logs and reports), measurement honesty (constraint 2). -->
- **Metrics are computed correctly.** A pytest suite over synthetic event streams and synthetic `labels.csv` files with known answers (task-01): `tools/eval/.venv/bin/python -m pytest tools/eval/tests -q`, with total > 0 and failed = 0.
- **The report generator refuses incomplete metadata and never emits transcript text.** pytest (task-01). Synthetic reports go only to `artifacts/`.
- **Placement is scored per final segment with the final revision.** pytest cases where a partial starts in the panel and the final is anchored, or the reverse (task-01).
- **The thermal, battery and frame sampler works on device.** Rung-4 device run: the sampler's `perf` events appear in the pulled session's `events/`, and their values are cross-checked against `adb shell dumpsys thermalservice` and `dumpsys battery` taken at the same time (task-02). Sampler logic gets EditMode tests through `tools/unity/run-tests.sh EditMode`, with total > 0 and failed = 0.
- **Sampler overhead is within tolerance.** The two A/B runs (kill criterion 3), recorded in `docs/measurements/` (task-02).
- **M1 acceptance.**
  - The protocol is written with thresholds before any measurement, and its commit precedes the results commit.
  - Latency and thermal distributions come only from live runs with the recorder off. Recorded sessions feed only the replay metrics (WER, placement).
  - Results are computed by the task-01 scripts.
  - The owner's rung-5 judgement is recorded (task-03).
  - **Measurement-honesty risk area: the owner reviews the results file against constraint 2 before commit.**
- **Privacy.** Results files contain metrics only. A manual grep of every generated results file for transcript text runs before commit (task-01, task-03). **Risk area: real manual pass, no waiver.**
- Fresh reviewer: pending (planning PR review)

## Task Summary

| Task Path | Title | Phase | Depends On | Blocks |
|-----------|-------|-------|------------|--------|
| task-01-metrics-scripts | Metrics scripts and report generator | — | `timebase-replay` (merged, incl. `phase-4/task-08-pipeline-event-log`); `asr-benchmark` (merged to master: `tools/eval/scs_eval/`) | task-03 |
| task-02-perf-thermal-capture | Performance, thermal and battery capture | — | `foundations` (merged); `timebase-replay` (merged: `IEventSink`) | task-03 |
| task-03-m1-acceptance | M1 acceptance protocol and run | — | task-01-metrics-scripts, task-02-perf-thermal-capture; `captions-anchoring` (merged) | — |

This is a flat plan with 3 tasks. Task-01 and task-02 share no files and may run in either order. The plan is cut from `master` only after `asr-benchmark` has merged (ROADMAP section 3, parallelism), so its `scs_eval` package is visible on the plan branch.

## Branch Convention

The plan branch is `plan/m1-evaluation`, cut from `origin/master` when the plan starts (ROADMAP section 7, delivery mechanics). It holds these plan files and every merged task.

Task branches are `task/m1-evaluation/{task-path}`, cut from the plan branch tip and merged back (`--no-ff`) after review and the owner's OK.

There is one PR, plan branch → master, at completion (plan-lifecycle.md sections 6 and 8).

## Contract References

| Contract | Purpose | Status | Consumed By |
|----------|---------|--------|-------------|
| [`../timebase-replay/contracts/pipeline-events.md`](../timebase-replay/contracts/pipeline-events.md) (owned by `timebase-replay`) | JSONL event schema every pipeline stage emits | owned by `timebase-replay` (frozen in its `phase-4/task-08-pipeline-event-log`) | task-01 (reads all stages), task-02 (produces `perf` events), task-03 (runs on it) |
| [`../timebase-replay/contracts/session-format.md`](../timebase-replay/contracts/session-format.md) (owned by `timebase-replay`) | Session directory, manifest (constraint-2 metadata), canonical `labels.csv` | owned by `timebase-replay` | task-01 (manifest, labels), task-03 (recorded sessions) |

Once `timebase-replay` has merged, its code and KB docs (`docs/ai-knowledge/architecture/pipeline-event-log.md`, the session-format KB doc) are the source of truth (ROADMAP section 3). A field this plan needs that the contract lacks goes to the owner as a cross-plan change. This plan never edits those files.

## Key Files

| File/Directory | Relevance |
|----------------|-----------|
| `tools/eval/scs_eval/` | Python evaluation package from `asr-benchmark` `phase-1/task-01-corpus-and-metrics` (`normalize.py`, `wer.py`, `latency.py`, `stats.py`, `report.py`, `results_template.md`); task-01 extends it |
| `tools/eval/requirements.txt` | Shared Python dependencies (convention 5); task-01 modifies it only if a new dependency is needed |
| `SCS-Unity-Project/Assets/SCS/Core/Telemetry/` | `IEventSink` and the event types from `timebase-replay`; task-02 adds `DeviceHealth.cs` here |
| `SCS-Unity-Project/Assets/SCS/Core/Sessions/` | Session manifest from `timebase-replay` `phase-3/task-04-session-format`; supplies the constraint-2 metadata |
| `SCS-Unity-Project/Assets/SCS/Runtime/Telemetry/` | Unity-side hosting of the event writer (`timebase-replay`) and task-02's `PerfSampler` |
| `SCS-Unity-Project/Assets/SCS/Android/Telemetry/` | Thermal and battery bridge with Editor stubs (task-02) |
| `tools/eval/perfetto/` | Trace tooling (task-02) |
| `docs/measurements/` | Protocol and results files (tasks 02, 03); `README.md` created by `asr-benchmark` |
| `TECHNICAL_DESIGN.md` (Performance and acceptance) | The metric definitions M1 must report |
| `docs/ai-knowledge/development/device-debugging.md` | adb, logcat and `dumpsys` usage, and the agent rules for devices |

## Defects

| Defect Task | Title | Severity | Found During | Blocks |
|-------------|-------|----------|--------------|--------|

## Open Questions

Each has a provisional answer.
- **What counts as "first useful text"?** Provisional: an owner-set rule recorded in task-01 before any metric run, for example the first partial that contains at least one word aligned to the reference. The rule is written into every report.
- **Which session length does the M1 protocol use?** Provisional: the owner chooses it in task-03 from observed conversational use. The soak procedure (task-02) runs at least that long.
- **Where does reference data for live sessions come from?**
  - Provisional: scripted speech, so the text is known, plus hand-labelled short clips in the canonical `labels.csv` (convention 3; owner's ground-truth choice, 2026-12-24).
  - Live sessions run with the recorder off, so they get their timing reference from `app/marker` events at script markers and from the script order.
  - Labelled intervals come from recorded sessions.
- **Is anchor jitter measured in world metres or in angle as seen by the wearer?** Provisional: metres as emitted, plus angle when head pose is available in the events.

## Decisions

| Date | Decision | Reason |
|------|----------|--------|
| 2026-12-24 | Ground truth = scripted speech plus hand-labelled short clips, in the canonical `labels.csv` | Owner choice in the planning interview; ROADMAP convention 3 |
| 2026-12-24 | Metrics computed offline on the Mac from pulled JSONL, not on device | Keeps device overhead low; the Python ecosystem (jiwer, numpy) is already in `tools/eval` |
| 2026-12-24 | The event log moved to `timebase-replay` `phase-4/task-08-pipeline-event-log`; this plan only consumes it | Planning review: stage plans must be able to emit as they are built (ROADMAP convention 1) |
| 2026-12-24 | Latency and thermal distributions come only from live runs with the recorder off; recorded sessions feed only replay metrics (WER, placement) | The recorder writes frames and audio, which perturbs latency and thermals (planning review) |

## Risks

- **Numbers reported without full metadata.** The report generator refuses to write without the manifest fields, and the owner reviews before commit.
- **Transcript text leaks into a committed results file.** Reports contain metrics only, enforced by tests, plus a manual grep before commit. Pulled logs live in gitignored `artifacts/` or the dev-drive `recordings/`.
- **Thermal state depends on ambient temperature and charging.** The soak procedure is battery-only and records ambient temperature and the starting battery level.
- **`getThermalHeadroom` returns NaN or is rate limited on some devices.** The sampler records NaN as "not available" and respects the documented minimum polling interval, verified on the S25 in task-02.
- **Labelling effort limits the sample count.** Scripted sessions make most references automatic. The protocol sets a minimum sample count and reports n with every figure.
- **The recorder perturbs measurements.** Latency and thermal figures come only from recorder-off live runs (Decisions).

## Success Criteria

- [ ] Metrics scripts compute WER, first-useful-text and stable-text latency, placement outcomes per final segment, and anchor jitter as distributions, with passing pytest tests (task-01)
- [ ] The report generator fills constraint-2 metadata from the manifest, refuses incomplete reports and never emits transcript text (task-01)
- [ ] Thermal, battery and frame-timing `perf` events appear in device session logs and agree with `dumpsys` cross-checks (task-02)
- [ ] Sampler overhead A/B and event-logging overhead A/B recorded and within the owner's tolerances (task-02)
- [ ] Soak procedure and Perfetto recording documented and run once (task-02)
- [ ] M1 protocol with owner-set thresholds committed before measurement (task-03)
- [ ] M1 results recorded with distributions and metadata, latency/thermal figures from recorder-off live runs only, owner rung-5 judgement included (task-03)
- [ ] All tests pass
- [ ] Required KB / documentation updates are complete or explicitly marked not needed
- [ ] No regressions in existing functionality

## References

- **Related plans:**
  - [timebase-replay](../timebase-replay/overview.md): clock, session manifest, `labels.csv`, pipeline event log
  - [asr-benchmark](../asr-benchmark/overview.md): `tools/eval/scs_eval/`
  - [captions-anchoring](../captions-anchoring/overview.md): pipeline wiring, placement decisions
  - [foundations](../foundations/overview.md): logging facade, debug HUD, test runner
- **Design / spec docs:** [TECHNICAL_DESIGN — Performance and acceptance](../../TECHNICAL_DESIGN.md#performance-and-acceptance), [RESEARCH — hardware validation gates](../../RESEARCH.md#hardware-validation-gates), AGENTS.md constraints 2 and 3
- Concept links in the task files checked 2026-12-24
