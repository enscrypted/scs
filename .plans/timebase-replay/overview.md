# Plan: Timebase and sensor interfaces with record and replay

**Status**: not-started
**Type**: technical
**Created**: 2026-12-24
**Target Date**: none
**Issue**: none
**Base branch**: master
**Plan branch**: plan/timebase-replay
**Unattended**: not checked
**Roadmap**: [ROADMAP](../ROADMAP.md) — milestone M0 (Foundations)
**Risk areas** (AGENTS.md; both reviews plus a re-review): timebase (task-01, task-03, task-05), native interop (task-01 P/Invoke, task-03/05 XREAL calls), camera capture (task-03, task-05), serialization (task-04, task-08), privacy and recordings (task-07, task-08)

## Outcome

**Before**: SCS has no notion of time beyond Unity's frame clock. Eye frames, head pose and audio arrive on different, partly unknown clocks (the XREAL frame timestamp is in "native units"; the SDK audio callback has no timestamp at all). Nothing can be tested in the Editor because the SDK compiles the camera, glasses audio and real 6DoF out of Editor builds.
**After**: every frame, pose sample and audio chunk carries a capture timestamp in nanoseconds on one monotonic clock (`CLOCK_BOOTTIME`), with a measured mapping from the XREAL clock. Logic code reads sensors only through small interfaces. A development build can record a session (frames, pose, later audio, and a manifest of versions), and the Editor can replay that session through the same interfaces, so later plans test speech, vision, association and layout headlessly. Every stage can emit timestamped pipeline events through one `IEventSink` into the session directory, and ground truth has one label format (`labels.csv`), so later plans measure against the same data.
**Measure**: (1) the clock-domain probe's recorded offset, drift and jitter distributions in `docs/measurements/clock-domains-{date}.md`; (2) EditMode and PlayMode test results (parsed XML, total > 0, failed = 0); (3) a recorded device session that replays in the Editor with sample order and timestamps preserved (PlayMode test plus the owner watching the replay visualizer); (4) recorder drop counters at the capture rate in a recorded device session; (5) the event log's writer cost and drop counts on device in `docs/measurements/event-log-writer-{date}.md`.
**Hypothesis**: if every sample is stamped once, at capture, on one clock, and the Editor can replay real sessions, then audio/video matching and all downstream logic become deterministic and testable without the glasses.

## Objective

Deliver the clock abstraction, sensor sample types and interfaces, a measured XREAL-to-BOOTTIME clock mapping, the session format with the canonical label format, XREAL device sources, replay sources, a dev-build-only recorder, and the pipeline event log (`IEventSink`).

## Scope

### In Scope
- `ITimeSource` with device (`clock_gettime(CLOCK_BOOTTIME)` via P/Invoke), Editor (`Stopwatch`) and manual (test) implementations, all in `SCS.Core`, plus the process-wide `ScsTime` holder (so `SCS.XREAL`, `SCS.Android` and `SCS.Replay` never need `SCS.Runtime`; ROADMAP section 2)
- Sample types (`FrameSample`, `AudioChunk`, `PoseSample`), source interfaces, buffer pooling, `TimedRingBuffer<T>`, pose interpolation
- A device clock-domain probe and Mac analysis script; recording Eye resolution, intrinsics, extrinsics and frame-interval jitter (closing RESEARCH gate 3 gaps)
- `ClockMapper` (offset, or offset plus drift, chosen from the probe results)
- `SessionContext` and the session directory format (`scs/{session_id}/`: manifest, pose, frames, audio track format, `events/`, optional tracks with an extension rule), the canonical `labels.csv` ground-truth format (ROADMAP convention 3), Core writer/reader with a background writer thread, synthetic-session generators, an inspect tool, a track-registration helper
- XREAL pose and frame sources (`SCS_XREAL` gated)
- `SCS.Replay` sources, replay clock, Editor replay visualizer
- Dev-build-only recorder with consent confirmation, on-glasses indicator, caps, and the single pull script `tools/sessions/pull-session.sh` (with `--events-only`) (testable lifecycle and caps in `SCS.Core`); record mode as the sources' only consumer (ROADMAP convention 13)
- Pipeline event log: `IEventSink` in `SCS.Core` (plus `MemoryEventSink` for tests), background JSONL writer into the session's `events/`, privacy gate, `app`/`log` events, `EventLogHost` installed by a scene contributor (on by default in dev builds; compiled out of release builds, owner decision 2026-12-24), a dev "Mark" input for `app/marker` (ROADMAP convention 14), writer cost measured on device, the `pipeline-events` contract (moved here from `m1-evaluation`)
- Python tooling base: the `scs_eval` package with `tools/eval/pyproject.toml` (editable install into `tools/eval/.venv`, pytest config) and `tools/eval/requirements.txt` (ROADMAP convention 5), with dev-only `RESEARCH.md` license rows written before each install (convention 9)

### Out of Scope
- Audio capture device implementation — `audio-capture` `task-01-android-audio-capture` and `task-02-audio-source-bridge` (this plan only defines `IAudioSource`, the audio track format and writer, and the recorder's track hook)
- Face detection, ASR, association — later M1 plans
- Stage events (`audio`, `asr`, `vision`, `association`, `caption`) — each stage plan emits its own through `IEventSink` (ROADMAP convention 1); `perf` events and the full-pipeline logging overhead comparison — `m1-evaluation` `task-02-perf-thermal-capture`
- Video compression (H.264/MediaCodec) — rejected for M0 as too heavy; revisit only if D5 storage options all fail
- Public-space recording — decision D12 in M3; this plan's recorder is for consenting participants and synthetic scenes only
- The switch between record mode and pipeline mode — `captions-anchoring` `task-05-m1-pipeline-wiring` (this plan only makes the recorder refuse to start while another consumer holds the sources)

## Kill Criteria

- If the probe (task-03) shows XREAL frame timestamps cannot be mapped onto BOOTTIME with residuals that stay bounded over a probe session (residual spread grows with time, or unexplained jumps recur across at least two runs), stop (an absolute offset that is only bounded, not proven, is expected from arrival times and is not this criterion; it is checked independently by `audio-capture` `task-05-audio-recording-and-av-sync`): fall back to arrival-time stamping with a measured arrival-latency distribution, and revisit task-05 and the `captions-anchoring` assumption that the head pose can be taken at frame time.
- If the recorder (task-07) cannot keep up with frames plus pose at the measured capture rate — the writer queue grows without bound or frames are dropped in a recorded test session — even with the smallest frame option chosen under D5 (Y plane only at reduced resolution/rate), stop full-frame recording and decide with the owner between frame-index-only sessions plus Mac-side annotation and a different capture design.
- If a replayed session does not reproduce the recorded sample order and timestamps exactly (PlayMode test in task-06), the format or reader is wrong: no downstream plan may build on replay until fixed.

## Verification Strategy

- Clock implementations are correct and monotonic → task-01 EditMode tests (`tools/unity/run-tests.sh EditMode`, XML parsed) plus a device logcat comparison of `clock_gettime(CLOCK_BOOTTIME)` and `SystemClock.elapsedRealtimeNanos()` (rung 4)
- Ring buffer and interpolation behave at edges → task-02 EditMode tests (empty, single sample, wraparound, out-of-range, extrapolation limit, quaternion hemisphere flip)
- Clock mapping is measured, not assumed → task-03 probe CSV + `tools/sessions/analyze_clock_probe.py` output recorded in `docs/measurements/clock-domains-{date}.md` with constraint-2 metadata, the absolute offset reported as a bound with its uncertainty (independent check: `audio-capture` `task-05-audio-recording-and-av-sync`); `ClockMapper` EditMode tests on synthetic offset/drift/jitter data; Python checks reported as `pytest: N passed` (ROADMAP convention 15)
- Session format round-trips → task-04 EditMode tests (write then read, byte-exact PCM, identical timestamps, manifest fields) and `tools/sessions/inspect_session.py` on a Python-generated synthetic session
- Device sources deliver monotonic, mapped timestamps at the real rate → task-05 device run (rung 4): logged rates, monotonic counters, mapping residual stats in logcat
- Replay preserves order and timing → task-06 PlayMode test (`tools/unity/run-tests.sh PlayMode`, rung 3) plus owner viewing the replay visualizer in the Editor
- Recorder is dev-only, consented, indicated and loss-free at capture rate → task-07 device session (rung 4): drop counters zero or reported, indicator visible (owner, rung 5), release build logs the compiled-out stub; risk area (recordings/privacy) gets both reviews and a re-review
- Event log is non-blocking, bounded, private, installed in dev builds and absent from release builds → task-08 EditMode tests (schema round trip, privacy truth table, drops with `seq` gaps equal to `log/drop` totals, rotation, session switch), a PlayMode test of `EventLogHost` (installs the sink), a release-APK check that the writer type is absent, plus a device run without manual setup (contributor installed the host; a marker from the dev panel present) with the writer cost recorded against the owner's tolerance and a manual privacy pass on a pulled log (risk area, no waiver)
- Ground truth has one format → task-04 EditMode and Python selftests for `labels.csv` (both time bases, validation rules)
- Reviewed by fresh-context reviewer agents (Claude) and a cross-agent reviewer (Codex) on 2026-12-24 during the planning PR: 3 rounds; rounds 1–2 findings fixed and re-reviewed; round-3 findings fixed in a final pass that was not re-reviewed (3-round cap reached; see the planning PR summary)

## Phases

| Phase | Name | Tasks | Dependencies | Description |
|-------|------|-------|--------------|-------------|
| 1 | Clock and samples | task-01, task-02 | `foundations` merged | Engine-free clock abstraction, sample types, interfaces, ring buffers |
| 2 | Measure the clocks | task-03 | Phase 1 (task-01) | Device probe of XREAL timestamps, intrinsics, resolution; `ClockMapper` design |
| 3 | Format and device sources | task-04, task-05 | Phases 1–2 | Session format; XREAL pose and frame sources on the mapped clock |
| 4 | Replay, record, event log | task-06, task-07, task-08 | Phase 3 | Replay sources in the Editor; dev-build recorder on device; pipeline event log |

## Task Summary

| Task Path | Title | Phase | Depends On | Blocks |
|-----------|-------|-------|------------|--------|
| phase-1/task-01-monotonic-clock | Monotonic clock abstraction | 1 | — | — |
| phase-1/task-02-sample-types-and-buffers | Sample types, source interfaces, timed ring buffers | 1 | — | — |
| phase-2/task-03-clock-domain-probe | Clock-domain probe on device and ClockMapper | 2 | phase-1/task-01-monotonic-clock | — |
| phase-3/task-04-session-format | Session format, writer, reader, synthetic sessions | 3 | phase-1/task-02-sample-types-and-buffers, phase-2/task-03-clock-domain-probe | — |
| phase-3/task-05-xreal-device-sources | XREAL pose and frame sources | 3 | phase-1/task-01-monotonic-clock, phase-1/task-02-sample-types-and-buffers, phase-2/task-03-clock-domain-probe | — |
| phase-4/task-06-replay-sources | Replay sources and replay clock | 4 | phase-3/task-04-session-format | — |
| phase-4/task-07-session-recorder | Dev-build session recorder | 4 | phase-3/task-04-session-format, phase-3/task-05-xreal-device-sources | — |
| phase-4/task-08-pipeline-event-log | Pipeline event log (IEventSink, JSONL writer, privacy gate) | 4 | phase-1/task-01-monotonic-clock, phase-1/task-02-sample-types-and-buffers, phase-3/task-04-session-format | — |

## Branch Convention

Plan branch: `plan/timebase-replay`, cut from `origin/master` when the plan starts (roadmap section 7: plan files reach master through the planning PR); holds these plan files and every merged task. Task branches: `task/timebase-replay/{task-path}`, cut from the plan branch tip and merged back (`--no-ff`) after review and the owner's OK. One PR, plan branch → master, at completion (plan-lifecycle.md sections 6 and 8).

## Contract References

| Contract | Purpose | Status | Consumed By |
|----------|---------|--------|-------------|
| `contracts/sensor-samples.md` | Sample types, source interfaces, ownership and timestamp rules | draft | task-05, task-06, task-07 (here); `audio-capture` `task-02-audio-source-bridge`; `vision-face-tracking` `task-01-frame-preprocessing`; `captions-anchoring` `task-02-face-to-world-anchoring` |
| `contracts/session-format.md` | Session directory: manifest, tracks, `events/`, optional tracks, canonical `labels.csv` | draft | task-06, task-07, task-08 (here); `audio-capture` `task-05-audio-recording-and-av-sync`; `vision-face-tracking` `task-03-session-face-annotation`; `asr-integration` `phase-2/task-05-editor-asr-backend`; `asr-benchmark` `phase-1/task-01-corpus-and-metrics`; `captions-anchoring` `task-04-association-v1`; `m1-evaluation` `task-01-metrics-scripts` |
| `contracts/pipeline-events.md` | Pipeline event records (JSONL), privacy gate, additive evolution | draft | task-08 (here, producer of writer); stage producers in `audio-capture`, `asr-integration`, `vision-face-tracking`, `captions-anchoring`, `m1-evaluation` `task-02-perf-thermal-capture`; consumer `m1-evaluation` `task-01-metrics-scripts` |

`sensor-samples` is frozen (via `manage-contracts`) at the end of task-02; `session-format` at the end of task-04; `pipeline-events` at the end of task-08. Once this plan merges, the code and the KB docs `docs/ai-knowledge/architecture/timebase.md` and `docs/ai-knowledge/architecture/session-format.md` are the source of truth (roadmap section 3, cross-plan interfaces).

## Key Files

| File/Directory | Relevance |
|----------------|-----------|
| `SCS-Unity-Project/Assets/SCS/Core/Time/` | Clock abstraction, `BootTimeSource`, `ScsTime`, `ClockMapper` (engine-free) |
| `SCS-Unity-Project/Assets/SCS/Core/Sensors/`, `Core/Buffers/` | Sample types, interfaces, pooling, ring buffers, pose interpolation |
| `SCS-Unity-Project/Assets/SCS/Core/Sessions/` | `SessionContext`, manifest, writer, reader, `LabelsFile` |
| `SCS-Unity-Project/Assets/SCS/Core/Recording/` | Recorder state machine, caps, `IRecorderTrack` (testable) |
| `SCS-Unity-Project/Assets/SCS/Core/Telemetry/`, `Runtime/Telemetry/` | `IEventSink`, event writer, privacy gate; `EventLogHost` |
| `SCS-Unity-Project/Assets/SCS/Runtime/Time/ScsClock.cs` | Startup log and dev-build clock cross-check |
| `SCS-Unity-Project/Assets/SCS/XREAL/Runtime/Sensors/`, `XREAL/Runtime/Diagnostics/` | XREAL sources; clock probe (references `SCS.Core` only) |
| `SCS-Unity-Project/Assets/SCS/Sensors/Replay/` | `SCS.Replay` assembly |
| `SCS-Unity-Project/Assets/SCS/Runtime/Recording/` | Dev-build recorder (Unity-facing parts) |
| `tools/eval/scs_eval/` | The project's single Python package, created by task-03 (`clock_probe.py`); task-04 adds `sessions/` (labels reader, track registration, session reader, synthetic generator). Later plans extend it |
| `tools/sessions/` | Thin CLI wrappers over `scs_eval` (probe analysis, synthetic session generator, inspect tool, track helper) and the pull script |
| `tools/eval/requirements.txt`, `tools/eval/pyproject.toml` | Python dependency list and package/pytest configuration (created by task-03; editable install) |
| `SCS-Unity-Project/Assets/SCS/Editor/Build/Contributors/EventLogContributor.cs` | Installs `EventLogHost` in every build (task-08; ROADMAP convention 7) |
| Dev-only drivers: `XREAL/Runtime/Diagnostics/ClockDomainProbe.cs`, `XREAL/Runtime/Sensors/XrealSensorsDevDriver.cs`, `Runtime/Diagnostics/SessionWriteBenchmark.cs`, `Runtime/Recording/RecorderDevDriver.cs`, `Runtime/Telemetry/DevMarkerInput.cs` | `[RuntimeInitializeOnLoadMethod]` installation of dev tools (ROADMAP convention 7) |
| `docs/ai-knowledge/architecture/timebase.md`, `docs/ai-knowledge/architecture/session-format.md`, `docs/ai-knowledge/architecture/pipeline-event-log.md`, `docs/ai-knowledge/development/session-recording.md` | New KB docs |
| `docs/measurements/clock-domains-{date}.md`, `session-write-{date}.md`, `event-log-writer-{date}.md` | Measurement records (constraint 2) |
| `TECHNICAL_DESIGN.md` (Sensor interfaces and replay), `RESEARCH.md` (gate 3 evidence) | Root docs updated by task-03/04 |

## Defects

| Defect Task | Title | Severity | Found During | Blocks |
|-------------|-------|----------|--------------|--------|

## Open Questions

- What clock does `XREALRGBCameraTexture.GetTimeStamp()` use, and in what unit? — provisional: unknown; task-03 measures it against BOOTTIME and the XREAL pose clock before anything depends on it.
- Does `GetHeadPoseAtTime` accept the frame timestamp directly (same domain) and return a pose for past times? — provisional: assume yes only after task-03 shows plausible poses; otherwise interpolate SCS's own pose buffer at the mapped frame time.
- Which frame storage (D5): raw YUV, Y plane only, or per-frame JPEG; full or reduced resolution/rate? — provisional: Y plane at reduced resolution plus full-resolution samples on demand; decided in task-04 from task-03's resolution and a write-cost measurement.
- JSON in the engine-free Core (no `JsonUtility`)? — provisional: CSV or packed binary for high-rate streams; a small hand-written writer/reader for the flat manifest; Newtonsoft (`com.unity.nuget.newtonsoft-json`) only if the hand-written route proves brittle, with its license recorded first.
- How does the wearer start and stop a recording on device? — provisional: a world-space panel targeted with the XREAL phone controller ray (as in the SDK's camera sample), decided in task-07 step 1.
- Can glasses firmware and the Control Glasses version be read at run time for the manifest? — provisional: Control Glasses version via Android `PackageManager`; glasses firmware only if the SDK exposes it, otherwise entered by the owner in the manifest notes.

## Decisions

| Date | Decision | Reason |
|------|----------|--------|
| 2026-12-24 | Canonical timebase is `CLOCK_BOOTTIME` in nanoseconds (`long`) | Same clock as `SystemClock.elapsedRealtimeNanos()`; keeps counting in deep sleep; `AudioTimestamp` can report it directly (`TIMEBASE_BOOTTIME`) (roadmap section 2) |
| 2026-12-24 | Clock, sessions, recorder logic and event sink live in `SCS.Core`; `SCS.XREAL`/`SCS.Replay` reference `SCS.Core` only; `SCS.Runtime` composes | ROADMAP section 2 assembly direction (planning review) |
| 2026-12-24 | One session directory per session (`scs/{session_id}/`); a recording begins a new session; events always go to its `events/` | ROADMAP convention 2 (planning review) |
| 2026-12-24 | One ground-truth format, `labels.csv`, defined in the session-format contract | ROADMAP convention 3 (planning review) |
| 2026-12-24 | Pipeline event log built here (task-08), moved from `m1-evaluation` | Stage plans emit as they are built (ROADMAP convention 1) |
| 2026-12-24 | Canonical Mac location for sessions is the dev drive's `recordings/` (outside the repo); the repo-root `/recordings/` is a gitignored safety net only | Avoids ambiguity (planning review) |
| 2026-12-24 | Sources use a pull/drain model with pooled buffers | No per-sample allocations or closures in hot paths (AGENTS.md constraint 10); no IL2CPP closure-callback issues |
| 2026-12-24 | The probe's absolute vendor-to-BOOTTIME offset is reported as a bound with uncertainty; the A/V event test in `audio-capture` `task-05-audio-recording-and-av-sync` is the independent check | Arrival times contain an unknown minimum capture-to-poll delay (review round 2) |
| 2026-12-24 | SCS polls Eye frames itself (`TryAcquireLatestImage` / `TryGetRGBCameraDataPlane` / `DisposeRGBCameraDataHandle`); no `XREALRGBCameraTexture` in SCS scenes; missed frames from source-timestamp gaps | The texture component disposes the handle before its event fires; "latest image" has one consumer (review round 2) |
| 2026-12-24 | Event `seq` is assigned at the emit attempt; `revision` = transcript segment revision, plus `decision_seq` for re-emits | Gaps equal drops; one join key for decisions and shown captions (review round 2) |
| 2026-12-24 | Single consumer per source; record mode and pipeline mode are mutually exclusive | ROADMAP convention 13 (review round 2) |
| 2026-12-24 | M1 `pN`→track mapping rule defined in the session-format contract | One rule for `m1-evaluation` and `captions-anchoring` tests (review round 2) |
| 2026-12-24 | One pull script (`tools/sessions/pull-session.sh`, `--events-only`) | No duplicate pull logic (review round 2) |
| 2026-12-24 | Installation: `EventLogHost` by a scene contributor in every build; dev tools by `[RuntimeInitializeOnLoadMethod]` drivers; phase-4 `.asmdef` edits all in task-06 | ROADMAP conventions 7 and 10 (review round 2) |
| 2026-12-24 | Final planning pass (review round 3): `SourceModeGate` in Core (phase-4/task-07-session-recorder) arbitrates record vs pipeline vs dev-driver consumers; replay runs call `SessionContext.BeginReplay` (phase-4/task-06-replay-sources) and write `events/replay-NNN/` in the recorded session with inherited consent and `eval_session` (manifest `consent.eval_session`, phase-3/task-04-session-format); event headers carry `session_kind`, `replay_of`, `models` (`SessionContext.SetModels`); the `pN`→track mapping is implemented once in task-04 (Python and C#) with a named margin constant, outcome `unmapped`; dev drivers wait on `AppStateHost` (from `foundations` `phase-3/task-05-permissions-and-lifecycle`); marker and recorder UI surface provisional (screen-space phone button fallback); `caption/anchor` in tracking space | Review round 3 findings; ROADMAP conventions 7, 13, 14 |
| 2026-12-24 | Owner decisions: event log compiled out of release builds (dev builds only, on by default; the live demo runs a dev build); `association/decision` gains placement `hidden` with reason `wearer` | Owner: the release APK is for distribution and carries no event log; self-speaker recognition and hiding is the design target (contract Change Log) |
| 2026-12-24 | Round-4 review: Core `SensorSourceRegistry` + fan-out taps (phase-3/task-05); the dev driver is the only idle drainer, dev probes consume taps, mode owners take over the same registered instances (phase-4/task-07); `BeginReplay(sessionDirectory, manifest)` takes the directory explicitly (phase-4/task-06); model metadata moves from the event header to an `app/models` event on `SetModels` (task-04, task-08, pipeline-events contract); `events/` exists only in development builds | Claude and Codex round-4 findings (sources drained by several dev consumers, pulled sessions at arbitrary paths, header written before provisioning) |

## Risks

- The XREAL frame timestamp is not on a usable clock — the probe runs before anything depends on it; arrival-time fallback is in the kill criteria.
- Pose read in `Update` is a display-time *predicted* pose, not the pose at capture time — task-05 stamps poses honestly and prefers `GetHeadPoseAtTime` at frame time where the probe validates it.
- Recording frames costs storage bandwidth, CPU and heat — D5 options, drop counters, caps; measured in task-07.
- Recordings contain faces and voices — dev builds only, consent step, indicator, app-specific storage on the phone (external `Android/data/<package>/files`, readable by `adb pull`), never committed (constraint 3); both reviews.
- Transcript text in event logs — written only for dev-build sessions with consent and `eval_session` on, enforced in the writer (task-08); both reviews.
- Plane memory ownership bugs (use after release) — explicit ownership rules in the contract and tests for pool return.

## Success Criteria

- [ ] `ITimeSource` implementations exist with EditMode tests; device logs show the Android clock matching `elapsedRealtimeNanos()`
- [ ] Sample types, interfaces, `TimedRingBuffer<T>` and pose interpolation exist with EditMode tests; `sensor-samples` contract frozen
- [ ] Clock-domain probe results (offset, drift, jitter, frame interval distribution, Eye resolution, intrinsics, extrinsics) recorded in `docs/measurements/` and RESEARCH.md with constraint-2 metadata; `ClockMapper` implemented and tested
- [ ] Session format implemented with round-trip tests; `session-format` contract frozen; synthetic generator and inspect tool work
- [ ] XREAL pose and frame sources deliver monotonic mapped timestamps on device (rung 4)
- [ ] A recorded device session replays in the Editor through `SCS.Replay` with order and timestamps preserved (PlayMode test, rung 3)
- [ ] Dev-build recorder works on device with consent step, indicator and caps; compiled out of release builds
- [ ] Pipeline event log writes bounded JSONL into the session's `events/` with the privacy gate verified; installed by its contributor; on by default in dev builds and compiled out of release builds (owner decision 2026-12-24); dev marker input works; writer cost recorded on device; `pipeline-events` contract frozen
- [ ] `labels.csv` readers (C# and Python) exist with tests; the format is documented for hand-labelling
- [ ] All tests pass
- [ ] Required KB / documentation updates are complete or explicitly marked not needed
- [ ] No regressions in existing functionality (`foundations` tests and device check list still pass)

## References

- **Related plans**: [`foundations`](../foundations/overview.md) (prerequisite), [`audio-capture`](../audio-capture/overview.md), [`asr-benchmark`](../asr-benchmark/overview.md), [`asr-integration`](../asr-integration/overview.md), [`vision-face-tracking`](../vision-face-tracking/overview.md), [`captions-anchoring`](../captions-anchoring/overview.md), [`m1-evaluation`](../m1-evaluation/overview.md)
- **Design / spec docs**: [TECHNICAL_DESIGN — Sensor interfaces and replay](../../TECHNICAL_DESIGN.md#sensor-interfaces-and-replay), [RESEARCH — hardware validation gates](../../RESEARCH.md#hardware-validation-gates), [SCS-Unity-Project/AGENTS.md](../../SCS-Unity-Project/AGENTS.md), [headless verification](../../docs/ai-knowledge/development/headless-verification.md), [device debugging](../../docs/ai-knowledge/development/device-debugging.md)
- Concept links in the task files were checked on 2026-12-24 (HTTP 200 after redirects).
