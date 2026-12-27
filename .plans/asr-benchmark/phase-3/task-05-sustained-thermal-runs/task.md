# Task: Sustained thermal runs of the top configurations

**Plan**: Streaming offline ASR benchmark on the S25 CPU (asr-benchmark)
**Phase**: 3
**Task ID (phase-local)**: task-05
**Task Path**: phase-3/task-05-sustained-thermal-runs
**Depends On**: phase-2/task-03-sherpa-onnx-zipformer, phase-2/task-04-moonshine-streaming
**Issue**: none
**Milestone**: [M1 One speaker, quiet room](../../../ROADMAP.md#1-product-goal-and-milestones)
**Verification rung required**: rung-4-equivalent evidence for the standalone bench app (ROADMAP convention 15): sustained runs on the S25 on battery; time series pulled and summarized; `drift.py` tests reported as `pytest: N passed`. No Unity rung is claimed
**Revisit before executing**: ⚠ which configurations are "top" depends on task-03/04 results; ⚠ whether glasses-attached runs are feasible (overview Open Questions)

What may change: the number of configurations (2–3) and the session length (set by the owner); whether the glasses are attached.

## Objective

Run the 2–3 best configurations from task-03/04 continuously for an owner-set session length on battery, feeding looped corpus audio in real-time mode, and record thermal status/headroom, RTF drift, latency drift and memory over time.

## Why it matters

Short benchmarks run on a cool phone. Captioning runs for a whole conversation while the phone also drives the glasses. RESEARCH.md cites third-party sustained-performance drops for the S25 (3DMark stability about 52.6%, a review figure) — the only way to know what happens to *this* workload is to run it for a realistic session. A recognizer that gets slower as the phone warms will show captions later and later.

## Concepts you will learn

- **Thermal throttling and Android thermal status**: when the SoC heats up, the system lowers CPU/GPU clocks to protect the device; Android reports this as a thermal status (NONE, LIGHT, MODERATE, SEVERE, CRITICAL, EMERGENCY, SHUTDOWN) and offers a headroom forecast (`getThermalHeadroom`) that approaches 1.0 near throttling.
  - https://developer.android.com/games/optimize/adpf/thermal
  - https://developer.android.com/reference/android/os/PowerManager
- **Drift in a time series**: compare windows (e.g. per-minute medians) of RTF and latency across the run instead of one overall average; a rising trend is the signal.
- **System traces (optional)**: Perfetto records CPU frequency, scheduling and thermal events system-wide; useful to explain *why* drift happens.
  - https://perfetto.dev/docs/

## Context

- Use the bench app's real-time mode with corpus audio looped (the run never idles) and the sampler from task-02; set the sampling interval before running.
- Conditions to hold and record: on battery (no charger: it heats the phone and confounds thermals), screen on with the bench app in the foreground, ambient room temperature (if a thermometer is available; otherwise "not measured"), phone case on/off, starting thermal status NONE after a recorded cool-down, Wi-Fi on (wireless adb) and adb disconnected or idle during the run.
- Glasses: attached and showing something only if it does not break the bench app's foreground state (XREAL apps need the foreground on Samsung with Multi Resume off); otherwise record "glasses not attached" — the combined load is `asr-integration` `phase-3/task-06-device-load-test`.
- The session length is the owner's choice, recorded in the result file **before** running (no suggested value here).

## Before You Start

- [ ] Every task in `Depends On` is `complete` or `adapted` with review `passed` or `waived` on the plan branch (merged)
- [ ] This task's `status.md` is not already `in-progress` or `complete` (if it is, investigate first)
- [ ] Read ROADMAP section 7 (learning-mode gates)
- [ ] Owner picks the configurations (from task-03/04 result files) and the session length; record both
- [ ] Phone charged enough for the planned runs; charger disconnected for each run

## Scope

**In**: a loop mode in the bench app if task-02 lacks one (small change), a run protocol, 2–3 sustained runs (one per configuration), optional Perfetto trace for one run, a drift summary script, a result file.

**Out**: thermal mitigation strategies (adaptive model switching etc.: later plans); in-app load (`asr-integration` `phase-3/task-06-device-load-test`); battery-drain-per-hour figures beyond what the runs directly show (report the battery % change with duration, no extrapolation).

## File Ownership

| File | Action | Notes |
|------|--------|-------|
| `tools/asr-bench/android/app/src/main/java/.../Feeder.kt` | modify | Loop mode (only if absent) |
| `tools/asr-bench/sustained-protocol.md` | create | Pre-run checklist, conditions to record, cool-down |
| `tools/eval/scs_eval/drift.py` | create | Windowed medians of RTF/latency, thermal status timeline |
| `tools/eval/tests/test_drift.py` | create | Unit tests with synthetic series |
| `tools/asr-bench/perfetto/asr-sustained.pbtxt` | create | Optional trace config (CPU freq, sched, thermal) |
| `docs/measurements/asr-bench-sustained-{YYYY-MM-DD}.md` | create | Results |

### Do NOT Modify

- `tools/asr-bench/android/app/src/sherpa/**`, `app/src/moonshine/**` — engine adapters (fix via a defect if needed)
- `RESEARCH.md` — decision rows written by phase-4/task-06-engine-decision

## Implementation Steps

### Step 1: Protocol first
Write `sustained-protocol.md` with the owner: configurations, session length, sampling interval, conditions to record, cool-down rule, what counts as a failed run (app killed, adb-independent result file missing). Explain why the charger is excluded.

### Step 2: Loop mode and drift script
Add loop mode if missing (restart the corpus list, keep utterance ids unique per loop). Write `drift.py` (per-window medians and p95 of RTF and first-partial/finalization latency; time to first LIGHT/MODERATE/SEVERE status; headroom curve) with tests on synthetic data. Explain windowing choices.

### Step 3: Runs
Execute one run per configuration following the protocol; optionally capture a Perfetto trace for one run (traces are gitignored; ask before starting trace recording on the device).

### Step 4: Summarize
Result file: protocol and constraint-2 metadata, per-configuration thermal timeline, drift tables (windowed medians/p95 with n), battery % start/end with duration, any kill events. Compare windows within a run; do not extrapolate beyond the run length.

## Testing

- [ ] `tools/eval/.venv/bin/python -m pytest tools/eval/tests/test_drift.py` passes; report `pytest: N passed, M failed`
- [ ] Each device run produced a complete JSONL time series (rung-4-equivalent for the bench app)
- [ ] `pre-commit-check` passes; no traces or raw results committed

## Documentation / KB Updates

- [ ] `sustained-protocol.md` and the result file
- [ ] No KB change (task-06 writes the engine KB doc)

## Owner Review Checklist

- [ ] Conditions recorded match the protocol; the charger was disconnected
- [ ] Drift is shown as windowed distributions, not one average
- [ ] No extrapolated numbers (e.g. "hours of battery")
- [ ] Questions you should be able to answer: What does thermal status SEVERE mean for the CPU clocks? Why does a warm phone change ASR latency? How would you tell throttling from a memory leak in these series?

## Completion Criteria

- [ ] Sustained runs done for every chosen configuration over the owner-set length (or a recorded early stop)
- [ ] `docs/measurements/asr-bench-sustained-{date}.md` written with constraint-2 metadata
- [ ] Documentation / KB updates done or explicitly not needed
- [ ] Changes committed on `task/asr-benchmark/phase-3/task-05-sustained-thermal-runs`
- [ ] `status.md` updated

## Kill Criteria

- Every chosen configuration reaches `THERMAL_STATUS_SEVERE` or worse within the owner-set session length → plan-level kill criterion; stop and decide with the owner.
- Sustained real-time feeding falls behind (windowed RTF ≥ 1.0) for every configuration → plan-level kill criterion.

## Risks, Open Questions, Decisions Needed

- Risk: Samsung battery management kills the app mid-run — keep it foreground with the screen on; record any kill.
- Open: does wireless adb activity add heat? — provisional: keep adb idle during runs; note it as a condition.
- Decision needed: configurations and session length (Step 1).
