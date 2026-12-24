# Task: Performance, thermal and battery capture

**Plan**: M1 evaluation (m1-evaluation)
**Phase**: —
**Task ID (phase-local)**: task-02
**Task Path**: task-02-perf-thermal-capture
**Depends On**: `foundations` plan merged (Android bridge pattern, build and deploy scripts, debug HUD with the `HudLines` registry); `timebase-replay` plan merged (`IEventSink` and the event writer from `phase-4/task-08-pipeline-event-log`, session directory)
**Issue**: none
**Milestone**: [M1 One speaker, quiet room](../../ROADMAP.md#1-product-goal-and-milestones)
**Verification rung required**: 4 (a normal dev build installs and runs with the sampler installed by its scene contributor; sampler events pulled and cross-checked). Optional `perf_summary.py` tests are reported separately as `pytest: N passed` (ROADMAP convention 15)
**Revisit before executing**: ⚠ depends on what `asr-benchmark` `phase-3/task-05-sustained-thermal-runs` and `asr-integration` `phase-3/task-06-device-load-test` already built for thermal sampling.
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

- Events go through `IEventSink` (`SCS.Core`, built by `timebase-replay` `phase-4/task-08-pipeline-event-log`): `stage: "perf"`, types `thermal`, `battery`, `frames` in the [`pipeline-events` contract](../../timebase-replay/contracts/pipeline-events.md) (owned by `timebase-replay`; `snake_case` keys, ns as JSON integers). They land in the session directory's `events/` (ROADMAP convention 2). If a field must change, that is a cross-plan change for the owner, not an edit here.
- Assembly direction (ROADMAP section 2): interfaces and all sampling logic (intervals, frame-timing windows, unavailable handling, event building) in `SCS.Core`, so EditMode tests reference `SCS.Core` only; Android implementations in `SCS.Android` (references `SCS.Core` only); a thin `PerfSampler` MonoBehaviour in `SCS.Runtime` (composition root) that feeds the Core logic each frame. The optional HUD line registers through the `HudLines` registry in `SCS.Core` (convention 8).
- **Installation (ROADMAP convention 7).** `PerfSampler` is a permanent component, so it is installed by an owned `IBootstrapSceneContributor` (`PerfSamplerContributor`, in `SCS.Editor`), discovered by `BootstrapSceneBuilder` (`foundations` `phase-1/task-02-build-and-deploy`) when it regenerates the gitignored Bootstrap scene before every build. It never edits the builder or a saved scene. It emits through `EventSinks.Current`, so in builds where the event log is off (a `NullEventSink`) it produces nothing.
- **Record vs pipeline mode (ROADMAP convention 13).** The sampler runs in both modes; it reads no sensor source, so it does not conflict with the single-consumer rule.
- Native bridge pattern: C# interface + Editor stub + Android implementation, `AndroidJavaObject`/`AndroidJavaClass` in `using`, called on the main thread at a low rate (SCS-Unity-Project/AGENTS.md). No new `.androidlib` is needed: `PowerManager` and `BatteryManager` are reachable through `AndroidJavaObject` from the activity context. Reflection/JNI targets may need `link.xml`/`[Preserve]` (constraint 10).
- Constraint 10: no allocations, LINQ or closures in `Update`-family methods. Sampling runs on a timer at a low rate, and JNI objects are cached.
- Devices (constraint 12): reading `dumpsys thermalservice` and `dumpsys battery` is fine (read-only). Installing builds, recording Perfetto traces, and pulling files need the owner's OK. Traces are gitignored (`*.perfetto-trace`, `*.pftrace`, `artifacts/`).
- Soak runs: battery-only (a charging hub confounds thermals), screen on (Multi Resume off: the app must stay in the foreground, `Screen.sleepTimeout = NeverSleep`), glasses attached, ambient temperature noted (device-debugging.md, DEV_SETUP).
- Measurements per constraint 2 into `docs/measurements/{topic}-{date}.md`.
- Execution gates: ROADMAP section 7.

## Before You Start

- [ ] Every task in `Depends On` is `complete` or `adapted` with review `passed` or `waived` on the plan branch (merged)
- [ ] This task's `status.md` is not already `in-progress` or `complete`
- [ ] Read: the event-log KB doc from `timebase-replay` (`docs/ai-knowledge/architecture/pipeline-event-log.md`), `docs/ai-knowledge/development/device-debugging.md` (logs and diagnostics, Profiler), DEV_SETUP sections 9 and 11
- [ ] Do the ⚠ revisit: check for sampler code from `asr-benchmark` `phase-3/task-05-sustained-thermal-runs` or `asr-integration` `phase-3/task-06-device-load-test` and decide with the owner whether to reuse or replace it; record it in Adaptations
- [ ] Owner sets the sampler intervals (thermal, battery, frame window) and the sampler overhead tolerance (plan kill criterion 3) before measuring; the event-logging tolerance is set in `task-03-m1-acceptance`, where that A/B runs
- [ ] Confirm from `foundations` that `SCS.Editor` references `SCS.Runtime` (added for its `RuntimeRootContributor`) and that the EditMode test assembly can reference `SCS.Editor`; if either is missing, the asmdef rows below apply

## Scope

### In
- `IDeviceThermals`/`IDeviceBattery` interfaces in `SCS.Core` with Android implementations (`SCS.Android`) and Editor stubs
- `PerfSamplingLogic` in `SCS.Core`: timed sampling decisions, `FrameTimingManager`-style windows over preallocated arrays, unavailable/NaN handling, `perf` event building
- `PerfSampler` MonoBehaviour (thin): calls `FrameTimingManager`, feeds the Core logic, emits through `IEventSink`
- `PerfSamplerContributor` (`IBootstrapSceneContributor`) that installs `PerfSampler` in every generated Bootstrap scene, with an EditMode test
- Optional on-glasses HUD line (thermal status, headroom) registered through `HudLines` (`foundations` `phase-2/task-04-logging-and-session-info`)
- `tools/eval/perfetto/scs-trace.pbtxt` trace config and `record-trace.sh`
- `docs/measurements/soak-procedure.md`
- One device run of a normal dev build (not a probe variant) with `dumpsys` cross-checks, one Perfetto trace recorded, one sampler-only overhead check (sampler on vs off on frame timing; the A/B runs that need the full caption pipeline are in `task-03-m1-acceptance`)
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
| `SCS-Unity-Project/Assets/SCS/Core/Telemetry/PerfSamplingLogic.cs` | create | Engine-free sampling schedule, frame-time windows (preallocated), unavailable handling, `perf` event building |
| `SCS-Unity-Project/Assets/SCS/Runtime/Telemetry/PerfSampler.cs` | create | Thin MonoBehaviour: `FrameTimingManager` calls, feeds `PerfSamplingLogic`, emits through `EventSinks.Current` |
| `SCS-Unity-Project/Assets/SCS/Editor/Build/Contributors/PerfSamplerContributor.cs` | create | `IBootstrapSceneContributor` that adds the `PerfSampler` GameObject to the generated Bootstrap scene (ROADMAP convention 7) |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Telemetry/PerfSamplingLogicTests.cs` | create | Windowing math, NaN/unavailable handling (including absent or zero GPU times), emission into `MemoryEventSink` |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Telemetry/PerfSamplerContributorTests.cs` | create | The contributor adds exactly one `PerfSampler` to a scene built through `BootstrapSceneContext` |
| `SCS-Unity-Project/Assets/SCS/Editor/ProjectSettingsSetup.cs` | modify (only if Frame Timing Stats is off) | Enables the Frame Timing Stats player setting through the existing settings script, with the owner's explicit OK; called out in the report as a `ProjectSettings` change (AGENTS.md "Things to Avoid" 3). The resulting `SCS-Unity-Project/ProjectSettings/ProjectSettings.asset` change is regenerated by running the script, not hand-edited, and is part of this task's commit |
| `SCS-Unity-Project/ProjectSettings/ProjectSettings.asset` | modify (only via `ProjectSettingsSetup`, only if Frame Timing Stats is off) | Serialized result of the line above; owner-approved |
| `SCS-Unity-Project/Assets/SCS/Editor/SCS.Editor.asmdef` | modify (only if missing) | Reference `SCS.Runtime` if `foundations` did not already add it |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/SCS.Tests.EditMode.asmdef` (name as created by `foundations`) | modify (only if missing) | Reference `SCS.Editor` for the contributor test, if not already referenced |
| `SCS-Unity-Project/Assets/link.xml` (or the existing link file) | modify (if needed) | Preserve JNI targets. Only owner of this file in this plan (ROADMAP convention 10); shared with other plans, so plan PRs merge sequentially (ROADMAP section 3) |
| `tools/eval/perfetto/scs-trace.pbtxt` | create | Scheduling, CPU frequency, thermal, app sections |
| `tools/eval/perfetto/record-trace.sh` | create | Wraps on-device `perfetto` / `record_android_trace`; output to `artifacts/` |
| `tools/eval/scs_eval/perf_summary.py` + `tools/eval/tests/test_perf_summary.py` | create (optional) | Distributions of perf events |
| `docs/measurements/soak-procedure.md` | create | Procedure and required metadata |
| `docs/measurements/perf-sampler-check-{date}.md` | create | Cross-check and sampler-only overhead results |
| `docs/ai-knowledge/development/perf-capture.md` | create | KB doc for this block: sampler, events, installation, trace recipe, soak procedure, GLES3 GPU-time caveat |
| `docs/ai-knowledge/development/device-debugging.md` | modify | One pointer line to `perf-capture.md`; only owner of this file in this plan |

### Do NOT Modify

- `SCS-Unity-Project/Assets/SCS/Core/Telemetry/` event-log files (`PipelineEvent.cs`, `EventLogWriter.cs`, `EventPrivacyGate.cs`, `EventJson.cs`, `IEventSink.cs`) and `SCS-Unity-Project/Assets/SCS/Runtime/Telemetry/EventLogHost.cs`: owned by `timebase-replay` `phase-4/task-08-pipeline-event-log`. Use `IEventSink`; field changes are a cross-plan change for the owner.
- `tools/eval/scs_eval/events.py`, `script_refs.py`, `metrics_m1.py`, `report_m1.py`, `stats.py`, `report.py`, `__main__.py`, `tools/eval/requirements.txt`, `docs/ai-knowledge/development/evaluation-metrics.md`: task-01 (`scs_eval/sessions/`: owned by `timebase-replay`)
- `RESEARCH.md`, `docs/measurements/README.md`, `TODO.md`, `README.md`: task-03 (this task adds no dependency; `perf_summary.py` uses only numpy, already recorded)
- `SCS-Unity-Project/Assets/SCS/Editor/Build/BootstrapSceneBuilder.cs` and the generated scene: never edited (ROADMAP convention 7)
- `SCS-Unity-Project/ProjectSettings/*` other than the Frame Timing Stats change listed above (made only through `ProjectSettingsSetup` with the owner's OK, Step 4), scenes, prefabs (constraint 7)

## Implementation Steps

### Step 1: What to measure and why
Explain thermal status vs headroom, the battery APIs and their limits, and frame timing. Show the contract's `perf` event fields. Agree the intervals with the owner, respecting the documented minimum interval for headroom polling. Alternatives rejected for now: Adaptive Performance package (Samsung provider deprecated per the research digest, and the Android provider has no level control); periodic `dumpsys` from the Mac (needs adb throughout and is not on the app's timeline, so it is used only as a cross-check).

### Step 2: Engine-free interfaces, sampling logic and fakes
Write `DeviceHealth.cs` (in `SCS.Core`, engine-free) with readings as plain structs (status int, headroom float or "unavailable", forecast seconds; level, current or "unavailable", temperature, plugged) and interfaces. Write `PerfSamplingLogic.cs` in `SCS.Core`: given the current time from an injected `ITimeSource`, it decides when each reading is due, keeps frame-time windows in preallocated arrays, and builds `perf/thermal`, `perf/battery` and `perf/frames` events. Show fakes and tests; explain why putting the logic in `SCS.Core` keeps the tests independent of Unity and of the Runtime assembly.

### Step 3: Android implementations and Editor stubs
Get `PowerManager` and `BatteryManager` from the current activity's context once, cache the Java objects, and dispose them in `OnDestroy`. Read `getCurrentThermalStatus()`, `getThermalHeadroom(forecast)` (treat NaN as unavailable), the battery property for current (null if unsupported), and the sticky intent extras for temperature and plug state. Wrap everything in `#if UNITY_ANDROID && !UNITY_EDITOR`, and Editor stubs return "unavailable". Show the code and explain JNI object lifetime and why these calls stay on the main thread at a low rate. **Risk area: native interop. Both reviews apply.**

### Step 4: PerfSampler, frame-timing windows and installation
The thin `PerfSampler` MonoBehaviour calls `FrameTimingManager.CaptureFrameTimings()` every frame, passes the CPU/GPU times to `PerfSamplingLogic` (no allocation per frame) and, when the logic says a reading is due, reads thermals and battery through the interfaces. At each window end it emits `perf/frames` through `EventSinks.Current` with n, medians and the p95 frame time. Every `perf/*` event this sampler emits carries `source: "perf_sampler"` (the contract's `source` key, which distinguishes it from `asr-integration`'s `AsrLoadSampler`). GPU frame time may be unavailable under OpenGL ES3 (an XREAL requirement): absent or zero GPU times are reported as "unavailable" with their count, never as 0 ms. Show the windowing math with EditMode tests over synthetic frame-time sequences, including frames where timings are unavailable and windows where every GPU time is zero.

Then write `PerfSamplerContributor` (an `IBootstrapSceneContributor`) that adds one `PerfSampler` GameObject to the scene through `BootstrapSceneContext`, and an EditMode test that runs the contributor against a fresh scene and asserts exactly one sampler. Explain why a contributor (permanent component, every build) and not a dev-only `[RuntimeInitializeOnLoadMethod]` driver: thermal and frame data are wanted in every pipeline-mode run, including acceptance runs. Note: `FrameTimingManager` needs the Frame Timing Stats player setting. Check whether it is enabled; turning it on is a `ProjectSettings` change, which goes through `ProjectSettingsSetup` and is called out in the report (AGENTS.md "Things to Avoid" 3), with the owner's OK.

### Step 5: Device run and cross-check (rung 4)
Build a normal dev APK (no probe build variant; the build script regenerates the Bootstrap scene, so the contributor's sampler is in it) and run a short session. While it runs, take `adb shell dumpsys thermalservice` and `adb shell dumpsys battery` readings (read-only) at noted times. Pull the session's `events/` (the `timebase-replay` session pull tooling, owner OK), check that `perf/thermal`, `perf/battery` and `perf/frames` events are present without any manual setup, and compare: status values, battery level and temperature. Record the comparison in `docs/measurements/perf-sampler-check-{date}.md` with constraint-2 metadata. Agents read text output only.

### Step 6: Perfetto recipe
Write `scs-trace.pbtxt` (scheduling, CPU frequency, thermal zones if exposed, `atrace` app category for the SCS process) and `record-trace.sh` (duration argument, output to `artifacts/traces/`, prints the file path and size). Run once with the owner's OK and open the trace in the Perfetto UI (the owner looks; the agent gets text such as `trace_processor` query output if the owner wants analysis). Explain what to look for: big-core frequency drops, thermal zone temperatures, main-thread gaps.

### Step 7: Soak procedure and overhead A/B
Write `docs/measurements/soak-procedure.md`:
- preconditions: battery-only, a starting battery-level band set by the owner, screen on, glasses attached, ambient temperature recorded, airplane mode for the offline check, versions recorded;
- session length: at least the M1 protocol length (task-03; provisional until then);
- what is captured: perf events, an optional Perfetto trace for a slice, start/end `dumpsys` snapshots;
- what is reported: thermal status timeline, headroom distribution, battery drain per unit time, and the frame-time distribution per thermal status.

Run one **sampler-only overhead check**, repeated the owner-set number of times: the same normal dev build and the same idle-scene session with the sampler on vs off (sampler disabled through a dev setting), comparing frame-time median and tail from `FrameTimingManager`-independent evidence (a Perfetto slice or the Unity Profiler over the adb tunnel) against the owner's sampler tolerance (plan kill criterion 3). This check needs no caption pipeline. The two A/B runs that need the full M1 pipeline (full event logging on vs off, and sampler on vs off measured on ASR first-partial latency) run in `task-03-m1-acceptance` before the soak, once `captions-anchoring` `task-05-m1-pipeline-wiring` has merged.

### Step 8: Optional perf summary
If the block's scope allows and task-01's report would benefit, add `perf_summary.py` to turn `perf` events into distributions (per thermal status), with pytest tests on synthetic events.

## Testing

- [ ] EditMode: windowing math, unavailable/NaN handling (including absent/zero GPU times), emission into `MemoryEventSink` (verification: sampler logic)
- [ ] EditMode: `PerfSamplerContributor` adds exactly one `PerfSampler` to a scene built through `BootstrapSceneContext` (verification: installation)
- [ ] `tools/unity/run-tests.sh EditMode`: results XML parsed (total > 0, failed = 0)
- [ ] Device (rung 4): in a normal dev build, perf events are present in the pulled log with no manual setup; values agree with `dumpsys` snapshots within the resolution of each source (verification: sampler installed and works on device)
- [ ] Sampler-only overhead check recorded against the owner's sampler tolerance (plan kill criterion 3); the full-pipeline A/B runs are task-03's
- [ ] One Perfetto trace recorded per the recipe (file stays in gitignored `artifacts/`)
- [ ] pytest for `perf_summary.py` if created, reported as `pytest: N passed, M failed` (not a Unity rung)
- [ ] Existing tests still pass; `pre-commit-check` passes

## Documentation / KB Updates

- [ ] Create `docs/ai-knowledge/development/perf-capture.md` (sampler, installation through the contributor, events, trace recipe, soak procedure, GPU-time caveat; `last_updated` from `date`; Context keywords: thermal headroom, battery, FrameTimingManager, Perfetto, soak)
- [ ] Add one pointer line to `perf-capture.md` in `docs/ai-knowledge/development/device-debugging.md` (`last_updated` from `date`)
- [ ] `docs/measurements/soak-procedure.md` created
- [ ] Run `check-kb-index` (KB file changed)

## Owner Review Checklist

- [ ] JNI objects are created once, reused and disposed; no per-frame JNI calls
- [ ] NaN headroom, unsupported current and absent/zero GPU frame times are reported as unavailable, never as 0
- [ ] The sampler gets into the app only through `PerfSamplerContributor`; no edit to the builder or a scene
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

- [ ] Sampler installed by `PerfSamplerContributor`; perf events emitted in a normal device build and cross-checked against `dumpsys`
- [ ] Perfetto recipe works once; soak procedure written
- [ ] Sampler-only overhead within tolerance
- [ ] Documentation / KB updates done
- [ ] Changes committed on `task/m1-evaluation/task-02-perf-thermal-capture`
- [ ] `status.md` updated

## Kill Criteria

- Sampler overhead exceeds the owner's tolerance (plan kill criterion 3): lower the rates or move work off the main thread before any soak run.
- If both `getThermalHeadroom` and thermal status listeners are unusable on the S25 (always NaN, never changing under a load that `dumpsys thermalservice` shows changing), stop and switch to the documented alternative with the owner (sampling `dumpsys` from the Mac during soak runs, timestamped and aligned by markers).

## Risks, Open Questions, Decisions Needed

- **Risk**: `BATTERY_PROPERTY_CURRENT_NOW` is unsupported or uses an unexpected sign or unit on the S25. Mitigation: cross-check against `dumpsys battery`; report as unavailable if unclear.
- **Risk**: the glasses draw power from the phone, so battery drain mixes phone and glasses load. That is fine for the product question (session length), and the reports state it.
- **Open**: is Frame Timing Stats already enabled? Provisional: check `ProjectSettings` through the Editor API. If enabling it is needed, it is an owner-approved settings change.
- **Decision needed from owner**: sampling intervals, the sampler tolerance (also used by task-03's full-pipeline A/B), starting battery band for soak runs.

## Conflict Avoidance Notes

- Task-01 owns the metrics modules, `requirements.txt` and `evaluation-metrics.md`. This task adds only `perf_summary.py` and its test, and does not edit task-01 files. Task-01 and this task share no files and may run in either order (ROADMAP convention 10, strict).
- Within this plan, this task is the only owner of `SCS-Unity-Project/Assets/link.xml` and `docs/ai-knowledge/development/device-debugging.md`. Both are shared with other plans, so plan PRs merge sequentially (ROADMAP section 3).
