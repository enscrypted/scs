# Task: Performance, thermal and battery capture

**Plan**: M1 evaluation (m1-evaluation)
**Phase**: —
**Task ID (phase-local)**: task-03
**Task Path**: task-03-perf-thermal-capture
**Depends On**: task-01-pipeline-event-log; `foundations` plan merged (Android bridge pattern, build and deploy scripts, debug HUD)
**Issue**: none
**Milestone**: [M1 One speaker, quiet room](../../ROADMAP.md#1-product-goal-and-milestones)
**Verification rung required**: 4 (device build installs, runs, sampler events pulled and cross-checked)
**Revisit before executing**: ⚠ depends on what `asr-benchmark` task-05 (sustained thermal runs) and `asr-integration` task-06 (device load test) already built for thermal sampling.
What may change: reuse their sampler code instead of writing a new one, or promote theirs into this shared component; the sampling interval actually allowed for `getThermalHeadroom` on the S25.

## Objective

Record the phone's thermal state, thermal headroom, battery and Unity frame timing as pipeline events during any SCS session. Add a Perfetto system-trace recipe and a written soak procedure, so thermal and battery behaviour over a realistic session can be measured honestly.

## Why it matters

M1's "done" includes thermals over the protocol's session length (ROADMAP section 1). Sustained phone throttling is a known risk: a third-party review reports about 52.6% 3DMark stability on the S25 (RESEARCH.md, partial: review), not measured here. Throttling also changes latency, so thermal state has to sit on the same timeline as every other event to explain the tails.

## Concepts you will learn

- **Thermal status and headroom.** Android reports a coarse thermal status from NONE through SHUTDOWN (`PowerManager.getCurrentThermalStatus`, API 29). `getThermalHeadroom(forecastSeconds)` (API 30) predicts how close the device is to severe throttling as a float, where 1.0 means the severe threshold. Polling headroom more often than the documented minimum interval returns NaN. Status changes can also be listened to. Links: [Android thermal API (ADPF)](https://developer.android.com/games/optimize/adpf/thermal), [`PowerManager` reference](https://developer.android.com/reference/android/os/PowerManager), [AOSP thermal mitigation](https://source.android.com/docs/core/power/thermal-mitigation).
- **Battery measurement limits.** `BatteryManager` gives the battery level, and on some devices instantaneous current (`BATTERY_PROPERTY_CURRENT_NOW`, microamperes, sign convention device dependent). The sticky `ACTION_BATTERY_CHANGED` intent gives temperature and plug state. These are coarse, device-specific and affected by charging, so soak runs are battery-only and report drain over time, not per-feature power. Links: [`BatteryManager` reference](https://developer.android.com/reference/android/os/BatteryManager), [Monitor the battery level and charging state](https://developer.android.com/training/monitoring-device-state/battery-monitoring).
- **Frame timing.** Unity's `FrameTimingManager` reports per-frame CPU and GPU times after the fact (with a few frames of delay). Aggregated into windows, these show whether the render loop keeps up with the display while ASR and vision run. Links: [Unity Manual: Frame Timing Manager](https://docs.unity3d.com/6000.0/Documentation/Manual/frame-timing-manager.html), [`FrameTimingManager` API](https://docs.unity3d.com/6000.0/Documentation/ScriptReference/FrameTimingManager.html).
- **System tracing with Perfetto.** Perfetto records kernel scheduling, CPU frequency, thermal zones and app trace sections into one trace, which the Perfetto UI opens locally in the browser. It answers "why was this frame late" questions that app-level events cannot, for example a big core throttled or a thread preempted. Links: [Perfetto docs](https://perfetto.dev/docs/), [Recording system traces on Android](https://perfetto.dev/docs/quickstart/android-tracing).
- **Cross-checking instruments.** Comparing a reading from the app against an independent source, such as `adb shell dumpsys thermalservice` or `dumpsys battery` taken at the same time, catches unit errors and stale values before they reach a results file. Link: [`dumpsys`](https://developer.android.com/tools/dumpsys).

## Context

- Events go through `IEventSink` from task-01 (`stage: "perf"`, types `thermal`, `battery`, `frames` in `../contracts/pipeline-events.md`). If a field must change, use the contract change protocol (`manage-contracts`).
- Native bridge pattern: C# interface + Editor stub + Android implementation, `AndroidJavaObject`/`AndroidJavaClass` in `using`, called on the main thread at a low rate (SCS-Unity-Project/AGENTS.md). No new `.androidlib` is needed: `PowerManager` and `BatteryManager` are reachable through `AndroidJavaObject` from the activity context. Reflection/JNI targets may need `link.xml`/`[Preserve]` (constraint 10).
- Constraint 10: no allocations, LINQ or closures in `Update`-family methods. Sampling runs on a timer at a low rate, and JNI objects are cached.
- Devices (constraint 12): reading `dumpsys thermalservice` and `dumpsys battery` is fine (read-only). Installing builds, recording Perfetto traces, and pulling files need the owner's OK. Traces are gitignored (`*.perfetto-trace`, `*.pftrace`, `artifacts/`).
- Soak runs: battery-only (a charging hub confounds thermals), screen on (Multi Resume off: the app must stay in the foreground, `Screen.sleepTimeout = NeverSleep`), glasses attached, ambient temperature noted (device-debugging.md, DEV_SETUP).
- Measurements per constraint 2 into `docs/measurements/{topic}-{date}.md`.
- Execution gates: ROADMAP section 7.

## Before You Start

- [ ] Every task in `Depends On` is `complete` or `adapted` with review `passed` or `waived` on the plan branch (merged)
- [ ] This task's `status.md` is not already `in-progress` or `complete`
- [ ] Read: task-01's KB doc (`docs/ai-knowledge/architecture/pipeline-event-log.md`), `docs/ai-knowledge/development/device-debugging.md` (logs and diagnostics, Profiler), DEV_SETUP sections 9 and 11
- [ ] Do the ⚠ revisit: check for sampler code from `asr-benchmark` task-05 or `asr-integration` task-06 and decide with the owner whether to reuse or replace it; record it in Adaptations
- [ ] Owner sets the sampler intervals (thermal, battery, frame window) and the overhead tolerance for the A/B (plan kill criterion 3) before measuring

## Scope

### In
- `IDeviceThermals`/`IDeviceBattery` interfaces (Core or Android assembly per the bridge pattern) with Android implementations and Editor stubs
- `PerfSampler` MonoBehaviour: timed sampling, `FrameTimingManager` windows, emission as `perf` events
- Optional on-glasses HUD line (thermal status, headroom) using the `foundations` debug HUD
- `tools/eval/perfetto/scs-trace.pbtxt` trace config and `record-trace.sh`
- `docs/measurements/soak-procedure.md`
- One device run with `dumpsys` cross-checks, one Perfetto trace recorded, one A/B overhead check
- Optional `tools/eval/scs_eval/perf_summary.py` summarizing `perf` events into distributions

### Out
- Using ADPF performance hints or Adaptive Performance to *control* the workload (a later optimization, outside M1 scope)
- Per-component power attribution (not measurable reliably with these APIs)
- External USB power meters (mentioned in the research digest; optional, not planned)

## File Ownership

| File | Action | Notes |
|------|--------|-------|
| `SCS-Unity-Project/Assets/SCS/Android/Telemetry/AndroidDeviceThermals.cs` | create | `PowerManager` via `AndroidJavaObject`; Editor stub returns "not available" |
| `SCS-Unity-Project/Assets/SCS/Android/Telemetry/AndroidDeviceBattery.cs` | create | `BatteryManager` and sticky intent; Editor stub |
| `SCS-Unity-Project/Assets/SCS/Core/Telemetry/DeviceHealth.cs` | create | Plain structs and interfaces (`IDeviceThermals`, `IDeviceBattery`), engine-free |
| `SCS-Unity-Project/Assets/SCS/Runtime/Telemetry/PerfSampler.cs` | create | Timed sampling, frame-timing windows, emission |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Telemetry/PerfSamplerTests.cs` | create | Windowing math, NaN/unavailable handling, emission with fakes |
| `SCS-Unity-Project/Assets/link.xml` (or the existing link file) | modify (if needed) | Preserve JNI targets |
| `tools/eval/perfetto/scs-trace.pbtxt` | create | Scheduling, CPU frequency, thermal, app sections |
| `tools/eval/perfetto/record-trace.sh` | create | Wraps on-device `perfetto` / `record_android_trace`; output to `artifacts/` |
| `tools/eval/scs_eval/perf_summary.py` + `tools/eval/tests/test_perf_summary.py` | create (optional) | Distributions of perf events |
| `docs/measurements/soak-procedure.md` | create | Procedure and required metadata |
| `docs/measurements/perf-sampler-check-{date}.md` | create | Cross-check and A/B results |
| `docs/ai-knowledge/development/device-debugging.md` | modify | Add the sampler, trace recipe and soak procedure pointers |

### Do NOT Modify

- `Assets/SCS/Core/Telemetry/PipelineEvent.cs`, `EventLogWriter.cs`, `EventPrivacyGate.cs`, `EventJson.cs`, `IEventSink.cs`, `Assets/SCS/Runtime/Telemetry/EventLogHost.cs`: task-01. Use its registration hook. Contract changes go through `manage-contracts`.
- `tools/eval/scs_eval/events.py`, `metrics_m1.py`, `report_m1.py`, `references.py`, `distributions.py`: task-02
- `ProjectSettings/*`, scenes, prefabs (constraint 7)

## Implementation Steps

### Step 1: What to measure and why
Explain thermal status vs headroom, the battery APIs and their limits, and frame timing. Show the contract's `perf` event fields. Agree the intervals with the owner, respecting the documented minimum interval for headroom polling. Alternatives rejected for now: Adaptive Performance package (Samsung provider deprecated per the research digest, and the Android provider has no level control); periodic `dumpsys` from the Mac (needs adb throughout and is not on the app's timeline, so it is used only as a cross-check).

### Step 2: Engine-free interfaces and fakes
Write `DeviceHealth.cs` with readings as plain structs (status int, headroom float or "unavailable", forecast seconds; level, current or "unavailable", temperature, plugged) and interfaces. Show fakes used by tests.

### Step 3: Android implementations and Editor stubs
Get `PowerManager` and `BatteryManager` from the current activity's context once, cache the Java objects, and dispose them in `OnDestroy`. Read `getCurrentThermalStatus()`, `getThermalHeadroom(forecast)` (treat NaN as unavailable), the battery property for current (null if unsupported), and the sticky intent extras for temperature and plug state. Wrap everything in `#if UNITY_ANDROID && !UNITY_EDITOR`, and Editor stubs return "unavailable". Show the code and explain JNI object lifetime and why these calls stay on the main thread at a low rate. **Risk area: native interop. Both reviews apply.**

### Step 4: PerfSampler and frame-timing windows
A MonoBehaviour samples thermals and battery on their intervals using unscaled time, calls `FrameTimingManager.CaptureFrameTimings()` every frame, and aggregates CPU/GPU frame times into windows using preallocated arrays (no allocation per frame). At each window end it emits `perf/frames` with n, medians and the p95 frame time. Show the windowing math with EditMode tests over synthetic frame-time sequences, including frames where timings are unavailable. Note: `FrameTimingManager` needs the Frame Timing Stats player setting. Check whether it is enabled; turning it on is a `ProjectSettings` change, which goes through `ProjectSettingsSetup` and is called out in the report (AGENTS.md "Things to Avoid" 3), with the owner's OK.

### Step 5: Device run and cross-check (rung 4)
Build a dev APK and run a short session. While it runs, take `adb shell dumpsys thermalservice` and `adb shell dumpsys battery` readings (read-only) at noted times. Pull the event log (task-01 script, owner OK) and compare: status values, battery level and temperature. Record the comparison in `docs/measurements/perf-sampler-check-{date}.md` with constraint-2 metadata. Agents read text output only.

### Step 6: Perfetto recipe
Write `scs-trace.pbtxt` (scheduling, CPU frequency, thermal zones if exposed, `atrace` app category for the SCS process) and `record-trace.sh` (duration argument, output to `artifacts/traces/`, prints the file path and size). Run once with the owner's OK and open the trace in the Perfetto UI (the owner looks; the agent gets text such as `trace_processor` query output if the owner wants analysis). Explain what to look for: big-core frequency drops, thermal zone temperatures, main-thread gaps.

### Step 7: Soak procedure and overhead A/B
Write `docs/measurements/soak-procedure.md`:
- preconditions: battery-only, a starting battery-level band set by the owner, screen on, glasses attached, ambient temperature recorded, airplane mode for the offline check, versions recorded;
- session length: at least the M1 protocol length (task-04; provisional until then);
- what is captured: perf events, an optional Perfetto trace for a slice, start/end `dumpsys` snapshots;
- what is reported: thermal status timeline, headroom distribution, battery drain per unit time, and the frame-time distribution per thermal status.

Run the A/B (sampler on vs off) for kill criterion 3 and record it.

### Step 8: Optional perf summary
If time in the block allows and task-02's report would benefit, add `perf_summary.py` to turn `perf` events into distributions (per thermal status), with pytest tests on synthetic events.

## Testing

- [ ] EditMode: windowing math, unavailable/NaN handling, emission through a fake sink (verification: sampler logic)
- [ ] `tools/unity/run-tests.sh EditMode`: results XML parsed (total > 0, failed = 0)
- [ ] Device (rung 4): perf events present in the pulled log; values agree with `dumpsys` snapshots within the resolution of each source (verification: sampler works on device)
- [ ] A/B overhead recorded against the owner's tolerance (plan kill criterion 3)
- [ ] One Perfetto trace recorded per the recipe (file stays in gitignored `artifacts/`)
- [ ] pytest for `perf_summary.py` if created
- [ ] Existing tests still pass; `pre-commit-check` passes

## Documentation / KB Updates

- [ ] Update `docs/ai-knowledge/development/device-debugging.md` (sampler, trace recipe, soak procedure links; `last_updated` from `date`)
- [ ] `docs/measurements/soak-procedure.md` created
- [ ] Run `check-kb-index` (KB file changed)

## Owner Review Checklist

- [ ] JNI objects are created once, reused and disposed; no per-frame JNI calls
- [ ] NaN headroom and unsupported current are reported as unavailable, never as 0
- [ ] Any `ProjectSettings` change (Frame Timing Stats) went through `ProjectSettingsSetup` and was called out
- [ ] The cross-check results are recorded with full metadata
- [ ] The soak procedure would give comparable results if repeated next month

Questions you should be able to answer afterwards:
1. What is the difference between thermal status and thermal headroom, and which warns earlier?
2. Why are soak runs done on battery, and what does charging do to the numbers?
3. Why can't we attribute power to ASR vs vision with these APIs?
4. What does a Perfetto trace show that our event log cannot?
5. Why do frame timings arrive a few frames late, and does that matter for windowed statistics?

## Completion Criteria

- [ ] Perf events emitted on device and cross-checked against `dumpsys`
- [ ] Perfetto recipe works once; soak procedure written
- [ ] Sampler overhead A/B within tolerance
- [ ] Documentation / KB updates done
- [ ] Changes committed on `task/m1-evaluation/task-03-perf-thermal-capture`
- [ ] `status.md` updated

## Kill Criteria

- Sampler overhead exceeds the owner's tolerance (plan kill criterion 3): lower the rates or move work off the main thread before any soak run.
- If both `getThermalHeadroom` and thermal status listeners are unusable on the S25 (always NaN, never changing under a load that `dumpsys thermalservice` shows changing), stop and switch to the documented alternative with the owner (sampling `dumpsys` from the Mac during soak runs, timestamped and aligned by markers).

## Risks, Open Questions, Decisions Needed

- **Risk**: `BATTERY_PROPERTY_CURRENT_NOW` is unsupported or uses an unexpected sign or unit on the S25. Mitigation: cross-check against `dumpsys battery`; report as unavailable if unclear.
- **Risk**: the glasses draw power from the phone, so battery drain mixes phone and glasses load. That is fine for the product question (session length), and the reports state it.
- **Open**: is Frame Timing Stats already enabled? Provisional: check `ProjectSettings` through the Editor API. If enabling it is needed, it is an owner-approved settings change.
- **Decision needed from owner**: sampling intervals, A/B tolerance, starting battery band for soak runs.

## Conflict Avoidance Notes

- Task-02 owns the metrics modules. This task adds only `perf_summary.py` and its test, and does not edit task-02 files.
