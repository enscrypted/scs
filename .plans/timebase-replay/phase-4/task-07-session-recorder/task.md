# Task: Dev-build session recorder

**Plan**: Timebase and sensor interfaces with record and replay (timebase-replay)
**Phase**: 4
**Task ID (phase-local)**: task-07
**Task Path**: phase-4/task-07-session-recorder
**Depends On**: phase-3/task-04-session-format, phase-3/task-05-xreal-device-sources
**Issue**: none
**Milestone**: [M0 Foundations](../../../ROADMAP.md#1-product-goal-and-milestones)
**Verification rung required**: 4 (plus owner checks at rung 5 for the indicator and consent step)
**Revisit before executing**: ⚠ task-04 decision D5 (frame encoding, resolution, rate) and its write-cost results; task-05's device rates

What may change: default frame storage and caps; whether frames are recorded at full rate.

## Objective

Build a recorder, present only in development builds, that captures frames and head pose (and later audio) from the device sources into a session directory, with an explicit start/stop control, a consent confirmation step, a visible recording indicator in the glasses, size and duration caps, and a script to pull sessions to the Mac.

## Why it matters

Golden sessions are the test data for all of M1: replayed in the Editor they make speech, vision and association testable without the glasses. Recording people is also the most privacy-sensitive thing SCS does, so this block encodes the rules (AGENTS.md constraint 3): consent, no recordings in release builds, local storage only, never committed.

## Concepts you will learn

- **Compile-time exclusion.** Code inside `#if DEVELOPMENT_BUILD || UNITY_EDITOR` does not exist in a release build at all, which is stronger than a runtime flag that could be flipped.
  - [Unity: conditional compilation](https://docs.unity3d.com/Manual/platform-dependent-compilation.html)
  - [Debug.isDebugBuild](https://docs.unity3d.com/ScriptReference/Debug-isDebugBuild.html)
- **App-specific storage on Android.** Files under the app's own external files directory need no storage permission and are removed when the app is uninstalled. Whether `adb pull` can read them does not depend on the build being debuggable; how Android 17 behaves here is recorded by `phase-2/task-03-clock-domain-probe`'s first pull — use what it found.
  - [Android: app-specific storage](https://developer.android.com/training/data-storage/app-specific)
  - [Application.persistentDataPath](https://docs.unity3d.com/ScriptReference/Application-persistentDataPath.html)
  - [adb](https://developer.android.com/tools/adb)
- **Backpressure.** When the disk cannot keep up, a bounded queue must drop and count rather than grow until the app runs out of memory; counts make the loss visible in the manifest.
  - [Producer–consumer problem](https://en.wikipedia.org/wiki/Producer%E2%80%93consumer_problem)
- **Consent as a product step.** The recorder asks the wearer to confirm that everyone in view agreed before it starts, and records only the confirmation and a participant count — never names.

## Context

- `BackgroundSessionWriter`, track writers, `SessionContext` and the frozen `session-format` contract from task-04 (with the D5 decision); `XrealFrameSource`/`XrealPoseSource` from task-05; `ScsTime.Source` from task-01. Starting a recording calls `SessionContext` to begin a **new** session (ROADMAP convention 2), so the recording and the events logged during it share one directory; the event log (task-08) follows the session change on its own.
- Testable logic lives in `SCS.Core` (`Core/Recording/`: the recorder state machine, caps, `IRecorderTrack`), so EditMode tests need only the `SCS.Core` reference the test assembly already has. `SCS.Runtime` holds only the Unity-facing parts (wiring real sources, UI, indicator) — it is the composition root that may reference `SCS.XREAL` (ROADMAP section 2). The gated `SCS.Runtime` → `SCS.XREAL` reference (with its `versionDefines`) is added by `foundations` `phase-3/task-05-permissions-and-lifecycle`; this block does not modify `SCS.Runtime.asmdef` (phase-4/task-06-replay-sources owns it in this phase).
- Installation (ROADMAP convention 7): the recorder is a dev-only tool, so it is installed by a `[RuntimeInitializeOnLoadMethod]` driver (`RecorderDevDriver`, compiled only into development builds) that creates the controller, indicator and recorder once `AppStateHost.Current == Running` (`AppStateHost` in `SCS.Core/App/`, written by `foundations` `phase-3/task-05-permissions-and-lifecycle`'s `AppController`); release builds get only the stub, installed the same way under the opposite condition. No scene edits, no contributor, no `SCS.Editor` change.
- Record mode (ROADMAP convention 13; `sensor-samples` requirement 8): sources have one consumer. This block adds the single arbiter, `SourceModeGate` in `SCS.Core/Recording/` (modes `Idle`, `Record`, `Pipeline`; `TryEnterRecord()`, `TryEnterPipeline()`, `Exit()`, `Mode`, `Changed` event raised on the main thread). The recorder calls `TryEnterRecord()` before starting and `Exit()` when it stops; if the gate is already in `Pipeline`, `RecorderController` refuses and says why. `RecorderStatus.IsRecording` is a read-only view of the gate (`Mode == Record`). Later users: `captions-anchoring` `task-05-m1-pipeline-wiring`'s `M1Pipeline` enters `Pipeline`; dev drivers and taps (`audio-capture`'s `AudioDevDriver` and `AudioAnalysisDevTap`, this plan's `XrealSensorsDevDriver` from phase-3/task-05-xreal-device-sources, vision dev probes) consume sources only while the gate is `Idle` or they own the mode, and stand down otherwise; `vision-face-tracking`'s `FaceDetectionDriver` stays idle until an owner of the mode starts it.
- Audio: `IAudioSource` exists but has no device implementation yet. `IRecorderTrack` plus its registration point `RecorderTracks.Register(Func<IRecorderTrack> factory)` (both in Core) let `audio-capture` `task-05-audio-recording-and-av-sync` register the audio track later as a thin adapter over task-04's `AudioTrack` writer, without changing the recorder's core.
- UI: the XREAL SDK's samples use a world-space canvas targeted with the phone acting as a controller ray, but that sample path relies on the Input System and XR Interaction Toolkit, which `foundations` does not install; whether `XREALVirtualController` alone can hit-test uGUI is unverified. Use the same control approach as phase-4/task-08-pipeline-event-log's marker input (task-08 owns that decision; provisional fallback: a screen-space uGUI panel on the phone display), implemented in this block's own files (`RecorderController`); adding a package needs the owner's approval. The glasses display is visible only to the wearer, so the indicator informs the wearer; bystanders are informed verbally under the consent protocol (limitation recorded in the KB doc).
- Risk area (recordings and privacy): fresh-context reviewer plus cross-agent reviewer, then a re-review (AGENTS.md risk areas; ROADMAP section 7).
- Devices: installing builds and `adb pull` need the owner's OK (constraint 12).

## Before You Start

- [ ] task-04 and task-05 merged into the plan branch
- [ ] This task's `status.md` is not already `in-progress` or `complete`
- [ ] **Revisit**: read the D5 decision and write-cost results; set default caps and frame options accordingly (plan edit, owner OK)
- [ ] Owner sets default caps (maximum duration, maximum size, minimum free storage) before step 4

## Scope

### In
- `RecorderStateMachine` and `RecordingCaps` in Core (idle → consent → recording → stopping → idle; duration, size and free-storage caps), with EditMode tests
- `SourceModeGate` in Core (modes `Idle`/`Record`/`Pipeline`; `TryEnterRecord`, `TryEnterPipeline`, `Exit`, `Mode`, `Changed`), with EditMode tests, and `RecorderStatus.IsRecording` as a read-only view of it; the recorder enters `Record` and refuses while the gate is in `Pipeline` (ROADMAP convention 13; used by `audio-capture` `task-02-audio-source-bridge`/`task-04-levels-and-vad` dev drivers, `captions-anchoring` `task-05-m1-pipeline-wiring`, `vision-face-tracking` drivers and phase-3/task-05-xreal-device-sources' `XrealSensorsDevDriver`)
- `IRecorderTrack` hook and the `RecorderTracks` registry in Core; frame and pose track adapters registered by default
- `SessionRecorder` in Runtime (wires real sources to the writer through the state machine, begins a new session via `SessionContext`, fills the manifest: versions via `foundations`' `DeviceInfo`/`RuntimeInfo`, clock mapping summary, camera calibration from task-03 values, consent fields, `recording: true`)
- `RecorderController` UI: start → consent confirmation ("everyone in view has agreed", participant count, and an "evaluation session: log transcript text" choice that defaults to off) → recording; stop; status (elapsed, size, drops). The consent fields and the `eval_session` choice go into `SessionContext.Begin(...)`; task-08's event log allows transcript text only when a dev build's session has consent confirmed and `eval_session` on
- `RecordingIndicator`: head-locked marker in the glasses while recording
- Caps: duration, size, free-storage floor; clean stop and manifest close
- Release-build stub that logs "recorder compiled out" once
- `tools/sessions/pull-session.sh` (lists sessions on the device, pulls one into a given local folder outside git; `--events-only` pulls just a session's `events/` directory for event-log checks; prints the reminder that pulls need the owner's OK). This is the only pull script; the event log (task-08) uses it too
- `RecorderDevDriver` (dev builds) and the release stub, each installed by `[RuntimeInitializeOnLoadMethod]`

### Out
- Audio track (`audio-capture` `task-05-audio-recording-and-av-sync`)
- Public-space recording (D12, M3)
- Any upload or sharing path (never)

## File Ownership

| File | Action | Notes |
|------|--------|-------|
| `SCS-Unity-Project/Assets/SCS/Core/Recording/RecorderStateMachine.cs` | create | lifecycle, consent required before recording |
| `SCS-Unity-Project/Assets/SCS/Core/Recording/RecordingCaps.cs` | create | duration, size, free-storage floor |
| `SCS-Unity-Project/Assets/SCS/Core/Recording/IRecorderTrack.cs` | create | track hook (audio adapter added by `audio-capture` `task-05-audio-recording-and-av-sync`) |
| `SCS-Unity-Project/Assets/SCS/Core/Recording/SourceModeGate.cs` | create | single arbiter of source consumers (`Idle`/`Record`/`Pipeline`); `RecorderStatus.IsRecording` view; EditMode-tested |
| `SCS-Unity-Project/Assets/SCS/XREAL/Runtime/Sensors/XrealSensorsDevDriver.cs` | modify | created by phase-3/task-05-xreal-device-sources; make it drain (and publish taps) only while `SourceModeGate.Mode == Idle`, releasing its `SensorSourceRegistry` drainer claim on any other mode so the mode owner takes over the same registered instances (the only phase-4 task touching it) |
| `SCS-Unity-Project/Assets/SCS/Core/Recording/RecorderTracks.cs` | create | Registration point: `RecorderTracks.Register(Func<IRecorderTrack>)`; the recorder instantiates every registered track at start; EditMode-tested |
| `SCS-Unity-Project/Assets/SCS/Runtime/Recording/SessionRecorder.cs` | create | `#if DEVELOPMENT_BUILD \|\| UNITY_EDITOR`; wires sources, frame/pose track adapters |
| `SCS-Unity-Project/Assets/SCS/Runtime/Recording/RecorderController.cs` | create | UI flow |
| `SCS-Unity-Project/Assets/SCS/Runtime/Recording/RecordingIndicator.cs` | create | |
| `SCS-Unity-Project/Assets/SCS/Runtime/Recording/RecorderReleaseStub.cs` | create | release builds only; installed by `[RuntimeInitializeOnLoadMethod]` under `#if !DEVELOPMENT_BUILD` |
| `SCS-Unity-Project/Assets/SCS/Runtime/Recording/RecorderDevDriver.cs` | create | `#if DEVELOPMENT_BUILD`; `[RuntimeInitializeOnLoadMethod]` driver that creates recorder, controller and indicator once the app is `Running` (ROADMAP convention 7) |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Recording/*.cs` | create | state machine and caps with fakes (Core only; no asmdef change needed) |
| `tools/sessions/pull-session.sh` | create | refuses destinations inside the repository; destination (the dev drive's `recordings/`) given as an argument; `--events-only` pulls just `events/` (the only pull script; task-08 uses it) |
| `docs/ai-knowledge/development/session-recording.md` | create | How to record and pull a session; privacy rules, consent, limits |
| `docs/ai-knowledge/development/device-debugging.md` | modify | one line pointing to `pull-session.sh` |
| `docs/ai-knowledge/README.md` | modify | index row via `check-kb-index` |

### Do NOT Modify

- `SCS-Unity-Project/Assets/SCS/Sensors/Replay/*`, `Assets/SCS/Editor/Replay/*`, `Tests/PlayMode/*` — owned by phase-4/task-06-replay-sources
- `Core/Sessions/*` (frozen), `XREAL/Runtime/Sensors/*` other than `XrealSensorsDevDriver.cs` (merged)
- `docs/ai-knowledge/architecture/session-format.md` — task-06 adds its replay section in this phase
- `SCS-Unity-Project/Assets/SCS/Runtime/SCS.Runtime.asmdef`, `Assets/SCS/Editor/SCS.Editor.asmdef` — owned by phase-4/task-06-replay-sources in this phase (this block needs no asmdef change)
- `SCS-Unity-Project/Assets/SCS/Core/Telemetry/*`, `Runtime/Telemetry/*`, `Assets/SCS/Editor/Build/Contributors/EventLogContributor.cs` — owned by phase-4/task-08-pipeline-event-log

## Implementation Steps

### Step 1: Explain the privacy rules and pick the control surface
Restate constraint 3 as concrete behaviour: dev builds only, consent step, indicator, app-specific storage on the phone (external `Android/data/<package>/files`, readable by `adb pull`; path as recorded by task-03), never committed, agents open media only with the owner's per-case permission. Choose the start/stop surface, using task-08's marker-input approach (provisional: a screen-space uGUI panel on the phone display; the world-space panel with the phone controller ray needs Input System/XRI, which are not installed, and `XREALVirtualController` uGUI hit-testing is unverified); rejected: adb-triggered recording (agents must not be able to start recordings), automatic recording on launch.

### Step 2: Lifecycle and caps in `SCS.Core`
Implement `RecorderStateMachine` (idle → consent → recording → stopping → idle), `RecordingCaps` and `SourceModeGate` as plain C# in `Core/Recording/`, with EditMode tests using fake tracks and a fake writer: stops at duration cap, at size cap, at low storage; consent required before recording; stop always closes the manifest; the gate refuses `TryEnterRecord` while in `Pipeline` (and the reverse), `Exit` returns to `Idle`, `Changed` fires once per transition, `RecorderStatus.IsRecording` tracks `Record`. Explain why one gate in Core beats each consumer checking the recorder: dev drivers in `SCS.XREAL`/`SCS.Android` can read it without referencing `SCS.Runtime`.

### Step 3: Wire real sources and the writer
Take the **registered** frame and pose source instances from `SensorSourceRegistry` (phase-3/task-05-xreal-device-sources; never create a second frame source, the SDK capture is already running), claim the drainer role after `TryEnterRecord()` succeeds (the dev driver has stopped draining on the gate change), and connect them through `IRecorderTrack` adapters into `BackgroundSessionWriter`; on stop, release the drainer claim and `Exit()` the gate so the dev driver resumes draining in `Idle`; on start, begin a new session through `SessionContext`; fill the manifest (versions, clock summary, camera block, consent fields, conditions text entered by the owner or left empty). Main thread only enqueues.

### Step 4: UI and indicator
Build the controller panel and the head-locked indicator, created from code by `RecorderDevDriver` (no scene or YAML edits). Show elapsed time, size and drops while recording. The controller enters record mode through `SourceModeGate.TryEnterRecord()` and refuses, with a visible reason, while the gate is in `Pipeline` (ROADMAP convention 13).

### Step 5: Release stub and exclusion check
Add the release stub (installed by `[RuntimeInitializeOnLoadMethod]` under `#if !DEVELOPMENT_BUILD`). Build a release variant with the `foundations` build script and confirm in logcat (or the build log) that the recorder is compiled out (stub line present, no recorder UI).

### Step 6: Device session and pull
Dev build, deploy (owner OK). The owner records a short consenting session (themself, or synthetic content on a monitor), stops it, and pulls it with `pull-session.sh` into the dev drive's `recordings/` folder, the canonical Mac location outside the repository (owner OK). The pulled directory also contains the `events/` written by task-08 if that block has merged. Run `inspect_session.py` on it: monotonic times, rates, drops (agents may run the inspector; it outputs text only). Then replay it in the Editor with task-06's visualizer (if merged; otherwise record it as a follow-up check in `status.md`).

## Testing

- [ ] EditMode: lifecycle and cap tests — `tools/unity/run-tests.sh EditMode`, XML parsed
- [ ] Rung 4: device session recorded; `inspect_session.py` reports zero drops or the counted drops; recorded rates match task-05's live rates
- [ ] Rung 5 (owner): indicator visible in the glasses while recording; consent step cannot be skipped
- [ ] Release build shows the compiled-out stub
- [ ] Existing tests still pass; `pre-commit-check` passes
- Test data: a short consenting or synthetic-content recording, kept outside git

## Documentation / KB Updates

- [ ] `docs/ai-knowledge/development/session-recording.md` (new); `check-kb-index`
- [ ] `docs/ai-knowledge/development/device-debugging.md`: one line pointing to `pull-session.sh`

## Owner Review Checklist

- [ ] No recorder code in release builds (stub check done)
- [ ] Consent step required; manifest stores only a flag and a count
- [ ] Recordings land only in the app-specific storage on the phone; the pull script refuses any destination inside the repository (canonical Mac location: the dev drive's `recordings/`)
- [ ] The recorder is installed only by its dev-only driver; the generated Bootstrap scene is not touched
- [ ] Caps stop recording cleanly and the manifest closes
- Questions you should be able to answer:
  - Why compile the recorder out instead of hiding it behind a setting?
  - What does the manifest record about consent, and what does it deliberately not record?
  - What happens when the disk cannot keep up, and where would you see it?
  - Who can see the recording indicator, and what covers bystanders?

## Completion Criteria

- [ ] Recorder works on device with consent, indicator, caps; session pulled and inspected
- [ ] Release build excludes the recorder
- [ ] Both reviews passed plus re-review (risk area)
- [ ] Changes committed on `task/timebase-replay/phase-4/task-07-session-recorder` (owner approved)
- [ ] `status.md` updated

## Kill Criteria
- If the recorder cannot keep up with frames plus pose at the live rate even with the D5 option chosen (drops in the device session beyond a handful at start-up, or a queue that keeps growing), the plan's second kill criterion applies.

## Risks, Open Questions, Decisions Needed

- Heat from recording during long sessions — note duration and any thermal warnings in `status.md`; measured properly in `m1-evaluation` `task-02-perf-thermal-capture`.
- Phone screen locking stops the app (field notes) — keep `NeverSleep` from `foundations`.
- Decisions needed from the owner: control surface (step 1), default caps (before step 4).
