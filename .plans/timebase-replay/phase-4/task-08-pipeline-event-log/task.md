# Task: Pipeline event log (IEventSink, JSONL writer, privacy gate)

**Plan**: Timebase and sensor interfaces with record and replay (timebase-replay)
**Phase**: 4
**Task ID (phase-local)**: task-08
**Task Path**: phase-4/task-08-pipeline-event-log
**Depends On**: phase-1/task-01-monotonic-clock, phase-1/task-02-sample-types-and-buffers, phase-3/task-04-session-format
**Issue**: none
**Milestone**: [M0 Foundations](../../../ROADMAP.md#1-product-goal-and-milestones)
**Verification rung required**: 2 (EditMode), plus a rung 4 device run with the log active
**Revisit before executing**: none (stage events are added later by the plans that build each stage)

## Objective

Give every SCS pipeline stage one cheap, non-blocking way to record what it did and when: an `IEventSink` interface in `SCS.Core`, a bounded JSON Lines writer that runs on a background thread and writes into the current session's `events/` directory, and a privacy gate that lets transcript text through only in consenting evaluation sessions of development builds.

## Why it matters

M1's "done" is a set of measured distributions (ROADMAP section 1), and every one of them is a difference between timestamps or a comparison against ground truth. Building the event log here, in M0, means each later plan can emit its own events from the block that builds its stage (ROADMAP section 3, convention 1) instead of retrofitting emit calls at the end. `m1-evaluation` only consumes the result.

## Concepts you will learn

- **Structured logging.** Each log line is a machine-readable record with named fields, not a free-text sentence, so scripts can filter and join it reliably. JSON Lines (one JSON object per line) is easy to append and to stream-parse, and a truncated last line costs only that line.
  - [JSON Lines](https://jsonlines.org/)
  - [OpenTelemetry: logs concept](https://opentelemetry.io/docs/concepts/signals/logs/)
- **Capture time vs emit time.** A stage processes data captured earlier. Recording both "when the data was captured" and "when the stage finished" gives stage latency directly (`emit_ns - capture_ns`), and end-to-end latency as differences between events. Both come from one monotonic clock (task-01); wall-clock time can jump, so it never measures intervals.
  - [Android `SystemClock` (elapsedRealtimeNanos)](https://developer.android.com/reference/android/os/SystemClock)
- **Observer effect.** Measuring a system changes it: writing logs costs CPU, memory and I/O, and can delay the very frame being measured. The defence is a cheap, allocation-free enqueue on the hot path, batching on a background thread, and measuring the cost instead of assuming it.
  - [Observer effect (information technology)](https://en.wikipedia.org/wiki/Observer_effect_(information_technology))
- **Bounded queues and back-pressure.** A producer faster than its consumer must either block, grow memory without limit, or drop. On a real-time path the only acceptable choice is to drop and *count* the drops, so the gap stays visible in the data.
  - [.NET `ConcurrentQueue<T>`](https://learn.microsoft.com/en-us/dotnet/api/system.collections.concurrent.concurrentqueue-1)
- **Interfaces at the bottom of the dependency graph.** Stages in `SCS.Android`, `SCS.XREAL` and `SCS.Runtime` all need to emit, but only `SCS.Core` is visible to all of them (ROADMAP section 2). Putting the interface (`IEventSink`) in Core and the Unity-facing host in Runtime is dependency inversion: low-level code depends on an abstraction, the composition root plugs in the implementation.
  - [Dependency inversion principle](https://en.wikipedia.org/wiki/Dependency_inversion_principle)

## Context

- Schema and rules: [`contracts/pipeline-events.md`](../../contracts/pipeline-events.md) (draft, owned by this plan since the planning review). This block implements the header, the writer, the privacy gate, the `app` and `log` events, resolves the contract's writer-side open questions, and freezes it with `manage-contracts`. Stage plans then add their event types additively (new types and new enum values are allowed; consumers ignore unknowns).
- Session directory: `SessionContext` from task-04 owns `session_id` and the directory `scs/{session_id}/`; the event log writes into `SessionContext.EventsDirectory` (normally `events/events-NNN.jsonl` inside the session) and follows its "session changed" event (a recording starts a new session, ROADMAP convention 2; a replay run started with `SessionContext.BeginReplay` from phase-4/task-06-replay-sources points `EventsDirectory` at `events/replay-NNN/` inside the recorded session). `SessionContext` also carries the consent fields and the `eval_session` flag (set by the recorder's consent step in task-07, or copied from the replayed manifest), `SessionKind` and `Models`, which this block copies into each file header as `session_kind`, `replay_of` and `models` (contract). The writer only reads these; it never edits `SessionContext.cs` (task-06 owns it in this phase).
- Clock: `ScsTime.Source` / an injected `ITimeSource` from task-01; tests use `ManualTimeSource`.
- Logging facade and privacy levels: `foundations` `phase-2/task-04-logging-and-session-info` (`ScsLog` in Core; no transcript text above debug level in non-dev builds). The event log is separate from that diagnostic log but follows the same privacy rule; writer warnings go through `ScsLog`. HUD lines (events per second, drops) go through the `HudLines` registry (ROADMAP convention 8).
- Constraints: AGENTS.md 3 (privacy), 9 (C# 9), 10 (no allocations, LINQ or closures in `Update`-family methods; Unity APIs main thread only). `SCS.Core` has `noEngineReferences: true`: no `UnityEngine` types in `Core/Telemetry/`.
- This block adds **no** emit calls to other plans' code: each stage plan emits from the block that builds the stage (producers are listed in the contract).
- Installation (ROADMAP convention 7): `EventLogHost` is placed on the `SCS` root of the generated Bootstrap scene by an `IBootstrapSceneContributor` owned here (`EventLogContributor`). Owner decision 2026-12-24 (contract requirement 10): the event log exists only in development builds (including the Editor and the dev build used for the live demo), on by default there. Release builds, the distributable APK, compile it out: `EventLogWriter`, the session-file code and the host's logic sit under `#if DEVELOPMENT_BUILD || UNITY_EDITOR`; in release `EventLogHost` is an empty stub (so the generated scene's component reference stays valid) and `EventSinks.Current` stays `NullEventSink` (Core, always compiled, so every emitter still compiles), so a release build writes no event files. The contributor needs `SCS.Editor` to reference `SCS.Runtime`, which `foundations` `phase-2/task-04-logging-and-session-info` added for its own contributor; this block does not modify any `.asmdef`.
- Marker input (ROADMAP convention 14): live pipeline runs need a way for the owner to mark protocol moments (`app/marker`). This block owns the decision and delivers a concrete dev-only input, plus a keyboard key in the Editor. **Provisional surface:** the XREAL sample ray (`XREALLaser`) depends on the Input System and the XR Interaction Toolkit UI module, which `foundations` does not install (its Decisions: legacy input, no XRI), and whether the runtime `XREALVirtualController` can hit-test uGUI without them is unverified. Step 6 first tries a head-locked "Mark" panel driven by `XREALVirtualController`; the fallback is a screen-space uGUI "Mark" button on the phone display (the phone stays on and in the foreground during sessions). Adding a package (Input System, XRI) needs the owner's approval and a `RESEARCH.md` row first. phase-4/task-07-session-recorder uses the same approach for its consent and start/stop UI, implemented in its own files. It is installed by a dev-only `[RuntimeInitializeOnLoadMethod]` driver; agents never trigger markers.
- Pulling: there is one pull script, `tools/sessions/pull-session.sh` from phase-4/task-07-session-recorder; its `--events-only` option pulls just a session's `events/`. If task-07 has not merged when this block runs its device check, use the equivalent `adb pull` command written in the KB doc (owner OK).
- Overhead on the full M1 pipeline cannot be measured yet (no ASR or vision exists in M0). This block measures the writer's own cost under a synthetic load; the full-pipeline logging-on/logging-off comparison belongs to `m1-evaluation` `task-02-perf-thermal-capture`.
- Execution gates: ROADMAP section 7 (learning mode).

## Before You Start

- [ ] task-01, task-02 and task-04 merged into the plan branch
- [ ] This task's `status.md` is not already `in-progress` or `complete` (if it is, investigate first)
- [ ] Read: `../../contracts/pipeline-events.md`, `../../contracts/session-format.md`, `../../overview.md`, ROADMAP sections 2, 3 and 7, the KB docs `docs/ai-knowledge/architecture/timebase.md` and `session-format.md`, and the `foundations` logging KB doc
- [ ] The owner records, *before* Step 7, the event rate to test with (events per second, from the contract's expected producers) and the tolerance for the writer's cost on the main thread, in `docs/measurements/event-log-writer-{date}.md` (kill criterion below)

## Scope

### In
- Event types (`PipelineEvent`, header, `Stage`), a flat payload representation without per-event heap allocation on the hot path
- `IEventSink` (with a null sink for tests and for builds where logging is off) and a process-wide holder so any assembly can emit without referencing `SCS.Runtime`
- Privacy gate (`text_allowed` derived from build type, consent and `eval_session`, enforced in the writer)
- Bounded queue plus background writer thread, JSONL serialization, rotation, per-session budget, drop counting, session switching
- Unity host component (`EventLogHost`) that owns the writer's lifetime (start/stop with app lifecycle, flush on pause/quit)
- App events (`session_start`/`session_end`/`marker`/`models`; `app/models` is emitted whenever `SessionContext` raises `ModelsChanged`, because the header is written before models are provisioned) and `log/drop`/`log/rotate`; the dev marker panel (`DevMarkerInput`)
- `EventLogContributor` (installs `EventLogHost` on the generated scene; the host does work only in development builds and is an empty stub in release, contract requirement 10)
- A dev-only synthetic load generator to measure writer cost on device
- EditMode tests, a device run

### Out
- Stage events (`audio`, `asr`, `vision`, `association`, `caption`) — emitted by the stage plans (contract producers list)
- `perf` events — `m1-evaluation` `task-02-perf-thermal-capture`
- Metrics computation — `m1-evaluation` `task-01-metrics-scripts`
- The full-pipeline logging overhead comparison — `m1-evaluation` `task-02-perf-thermal-capture`
- Uploading logs anywhere (never: AGENTS.md constraint 1)

## File Ownership

| File | Action | Notes |
|------|--------|-------|
| `SCS-Unity-Project/Assets/SCS/Core/Telemetry/PipelineEvent.cs` | create | Event struct, `Stage` enum, payload slots |
| `SCS-Unity-Project/Assets/SCS/Core/Telemetry/IEventSink.cs` | create | `Emit(...)`; `NullEventSink`; `EventSinks.Current` holder (set by the host, default null sink) |
| `SCS-Unity-Project/Assets/SCS/Core/Telemetry/MemoryEventSink.cs` | create | In-memory `IEventSink` that records events for assertions; every later stage plan's emit tests use it (lives in Core so any test assembly can reference it) |
| `SCS-Unity-Project/Assets/SCS/Core/Telemetry/EventPrivacyGate.cs` | create | `text_allowed` derivation and field stripping |
| `SCS-Unity-Project/Assets/SCS/Core/Telemetry/EventLogWriter.cs` | create | Bounded queue, background thread, JSONL, rotation, budget, drop counter, session switch; whole file under `#if DEVELOPMENT_BUILD \|\| UNITY_EDITOR` (compiled out of release builds) |
| `SCS-Unity-Project/Assets/SCS/Core/Telemetry/EventJson.cs` | create | Minimal allocation-aware JSON writer for flat records (no reflection) |
| `SCS-Unity-Project/Assets/SCS/Runtime/Telemetry/EventLogHost.cs` | create | MonoBehaviour owning the writer; lifecycle; installs the sink; HUD lines; all logic under `#if DEVELOPMENT_BUILD \|\| UNITY_EDITOR`, empty stub in release builds |
| `SCS-Unity-Project/Assets/SCS/Editor/Build/Contributors/EventLogContributor.cs` | create | `IBootstrapSceneContributor`: puts `EventLogHost` on the `SCS` root of the generated scene (ROADMAP convention 7); in release builds the component is the empty stub |
| `SCS-Unity-Project/Assets/SCS/Runtime/Telemetry/DevMarkerInput.cs` | create | `#if DEVELOPMENT_BUILD \|\| UNITY_EDITOR`; "Mark" control (provisional: head-locked panel via `XREALVirtualController`, fallback screen-space uGUI button on the phone display) and Editor key; tolerated by PlayMode tests (does nothing without input); installed by its own `[RuntimeInitializeOnLoadMethod]` driver; emits `app/marker` |
| `SCS-Unity-Project/Assets/SCS/Tests/PlayMode/Telemetry/EventLogHostTests.cs` | create | host installs the sink and writes a header into a temp session directory; release builds are verified on the built APK instead (see Testing), because Editor tests always compile with `UNITY_EDITOR` (PlayMode asmdef already references `SCS.Runtime`; no asmdef change) |
| `SCS-Unity-Project/Assets/SCS/Runtime/Telemetry/EventLoadGenerator.cs` | create | Dev-only (`#if DEVELOPMENT_BUILD \|\| UNITY_EDITOR`) synthetic emitter at an owner-set rate |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Telemetry/*Tests.cs` | create | Schema round-trip, privacy gate, queue/drop, rotation, session switch, load (Core only; no asmdef change) |
| `.plans/timebase-replay/contracts/pipeline-events.md` | modify | Resolve writer-side open questions; freeze via `manage-contracts` |
| `docs/measurements/event-log-writer-{date}.md` | create | Owner's rate and tolerance (before) and the device results (after) |
| `docs/ai-knowledge/architecture/pipeline-event-log.md` | create | KB doc: how to emit, privacy rule, pulling, event volume |

### Do NOT Modify

- `SCS-Unity-Project/Assets/SCS/Sensors/Replay/*`, `Assets/SCS/Editor/Replay/*`, `Tests/PlayMode/Replay/*`, and every `.asmdef` (incl. `Tests/PlayMode/SCS.Tests.PlayMode.asmdef`, `Tests/EditMode/SCS.Tests.EditMode.asmdef`, `SCS.Runtime.asmdef`, `SCS.Editor.asmdef`) — owned by phase-4/task-06-replay-sources in this phase
- `SCS-Unity-Project/Assets/SCS/Core/Recording/*`, `Runtime/Recording/*`, `tools/sessions/pull-session.sh`, `docs/ai-knowledge/development/device-debugging.md` — owned by phase-4/task-07-session-recorder
- `Core/Time/*`, `Core/Sensors/*`, `Core/Sessions/*` — merged earlier; read-only (amend `Core/Sessions` only through the `session-format` change protocol)
- Any other plan's code; scenes, prefabs, `ProjectSettings/*`; any `.meta` by hand (constraint 6)

## Implementation Steps

### Step 1: Walk the contract and the measurement goals
Explain how each M1 metric (ROADMAP section 1) will be computed from events — for example first-useful-text latency = an `asr/partial` event's `emit_ns` minus the labelled speech onset from `labels.csv` — and which plan will emit each event type (the contract's producers list). Show why the log lives in the session directory (events join with recordings and labels by construction). Alternatives to discuss and reject: logcat parsing (unstructured, shared buffer, may drop lines); Unity Profiler markers only (no join with ground truth, needs an attached profiler); Perfetto app tracing for everything (excellent for timing, poor for semantic payloads like placement decisions; `m1-evaluation` `task-02-perf-thermal-capture` uses it for system-level traces).

### Step 2: Event types, payload and `IEventSink`
Build `PipelineEvent` as a struct with fixed fields (`seq` — assigned by the sink with an atomic increment at the emit attempt, *before* the enqueue, so a dropped event leaves a gap (contract requirements 4 and 6), `stage`, `type` as a static string constant or small id, `captureNs`, `emitNs`, optional segment/track ids) plus a small fixed-capacity payload of key/value slots (numeric, bool, or a reference to an existing string). Define `IEventSink`, `NullEventSink` and the `EventSinks.Current` holder (default: null sink). Explain why the holder lives in Core (every assembly can emit; ROADMAP section 2) and why emitting from `Update`-family code must not allocate (constraint 10). Show a test that serializes every type in the contract table. Alternative rejected: `Dictionary<string, object>` payload (allocates, boxes).

### Step 3: JSON serialization without reflection
Write `EventJson` to emit a flat object into a reusable buffer owned by the writer thread, with correct JSON string escaping, `snake_case` keys and invariant-culture number formatting; nanosecond values are written as integers (ROADMAP convention 4). Show escaping tests (quotes, newlines, non-ASCII) and invariant-culture tests (no decimal commas). Alternatives rejected: `JsonUtility` (UnityEngine, not allowed in Core, cannot do flat dynamic payloads); a third-party JSON library (a new dependency for a trivial flat format).

### Step 4: Privacy gate
`EventPrivacyGate` derives `text_allowed` = development build (the Editor counts as development) AND the session's consent is confirmed AND the session's `eval_session` flag is on (all read from `SessionContext` at session start; a replay run inherits them from the recorded session's manifest). The writer strips `text` keys when `text_allowed` is false, so no emitter can bypass it. Show the truth-table test (8 combinations: only one allows text). Explain the AGENTS.md constraint 3 rationale and why stripping happens in the writer rather than at the emitters. **Risk area: privacy. Both reviews apply.**

### Step 5: Bounded queue, writer thread, rotation, budget and session switch
Build a fixed-capacity queue (a preallocated ring of structs with interlocked head/tail, or `ConcurrentQueue<T>` if its per-enqueue allocation is shown to be zero for structs under IL2CPP; measure, don't assume). A background thread drains in batches, serializes, appends to the current file, flushes on an interval and on stop, rotates at the size cap, deletes the oldest file when the per-session budget is exceeded, and counts drops. On `SessionContext`'s "session changed" event it closes the current files, writes `app/session_end`, and opens files in the new `SessionContext.EventsDirectory` with a new header (`session_id`, `session_kind`, `replay_of` for replays, `models`) and `seq` restarting at 0. Show tests: drop counting when full, the number of missing `seq` values equal to the reported `log/drop` total (seq is taken before the enqueue), sort-by-`seq` tolerance for events from two threads, rotation boundaries, session switch (old files closed, new header carries the new `session_id`), a simulated replay switch (`EventsDirectory` = `events/replay-000/`, header `session_kind: "replay"` and `replay_of`), `models` copied from `SessionContext.SetModels`, and clean shutdown without lost acknowledged events.

### Step 6: Unity host and app events
`EventLogHost` (Runtime) is placed in the generated scene by `EventLogContributor` (Editor, `IBootstrapSceneContributor`). In development builds (and the Editor) logging is on by default; in release builds the host is an empty stub, the writer code is not compiled and `EventSinks.Current` stays `NullEventSink` (owner decision 2026-12-24, contract requirement 10). Explain conditional compilation (`DEVELOPMENT_BUILD`, `UNITY_EDITOR`) and why a stub keeps the scene reference valid. When logging is on it creates the writer for the current session, installs it as `EventSinks.Current`, writes the header, emits `app/session_start`, flushes on `OnApplicationPause(true)` and on quit, stops the thread, and registers HUD lines (events per second, drops) through `HudLines`. It never touches Unity APIs from the writer thread. `DevMarkerInput` (dev builds only, installed by its `[RuntimeInitializeOnLoadMethod]` driver) first tries a small head-locked "Mark" panel driven by `XREALVirtualController`; if uGUI hit-testing does not work without the Input System/XRI (verify on device, record in `status.md`), it uses the fallback, a screen-space uGUI "Mark" button on the phone display (and a keyboard key in the Editor); each press emits `app/marker` with an incrementing label. Adding a package for the first choice needs the owner's approval and a `RESEARCH.md` row first. Show the lifecycle code and explain Android pause/resume (the activity pauses when the phone locks; microphone access ends then too).

### Step 7: Writer cost on device, pull script
`EventLoadGenerator` emits synthetic events at the owner-set rate from the main thread for an owner-set duration. Build a dev APK (`foundations` scripts), deploy (owner OK), run with the load generator on and off, and record: enqueue cost on the main thread (measured with the clock, as a distribution), drops, file sizes and rotation counts. Pull the session's `events/` with `tools/sessions/pull-session.sh --events-only` (task-07; or the equivalent `adb pull` from the KB doc if task-07 has not merged) into `artifacts/events/` (ask the owner before running pulls), then summarize file counts, line counts, `seq` continuity against `log/drop` totals, and the header with a few lines of the venv Python (agents read only the JSONL text). Record results with constraint-2 metadata in `docs/measurements/event-log-writer-{date}.md`. Agents read only the JSONL text.

### Step 8: Contract freeze and KB doc
Resolve the contract's writer-side open questions (per-session budget and rotation size from Step 7). Before freezing, move every remaining open question that this block cannot answer (for example `vision/frame` sampling, owned by `vision-face-tracking` `task-02-face-landmarker-bridge`, and engine-dependent `asr/*` details) into a "Deferred additive decisions" note in the contract, so `## Open Questions` is empty as the lifecycle requires for freezing; record all of it in the Change Log, and freeze it with `manage-contracts` (Reviewed by: this task and the owner; later plans consume the merged code and the KB doc and may only add types or enum values). Write `docs/ai-knowledge/architecture/pipeline-event-log.md` and run `check-kb-index`.

## Testing

- [ ] EditMode: every contract event type round-trips through `EventJson` and a strict parser in the test (verification: schema)
- [ ] EditMode: privacy gate truth table; `text` absent unless `text_allowed` (verification: privacy gate)
- [ ] EditMode: queue full → drops counted, `log/drop` emitted, `seq` gaps equal drops; rotation and session budget behave; session switch; shutdown flushes (verification: bounded writer)
- [ ] EditMode: enqueue-path allocation check (GC allocation measured around a loop, or the Test Framework's allocation constraint if usable); enqueue cost reported, not asserted against an invented threshold
- [ ] EditMode: calling `SessionContext.SetModels(...)` after the header was written produces exactly one `app/models` event with the `{id, version, sha256}` list, and none is emitted while no models are set
- [ ] PlayMode: `EventLogHostTests` — the host installs `EventSinks.Current`, writes a header into a temp session directory, emits `app/session_start` (verification: installation); `tools/unity/run-tests.sh PlayMode`, XML parsed
- [ ] Release build check (owner decision 2026-12-24): build a release APK with `tools/unity/build.sh` (release profile), confirm the IL2CPP metadata (`assets/bin/Data/Managed/Metadata/global-metadata.dat` inside the APK) contains no `EventLogWriter` type name (`unzip -p` plus `strings`/`grep`), and, if the owner installs it, that a short session creates no `events/` directory (read-only `adb shell ls` on the app-specific directory); rung 4 for the device part
- [ ] `tools/unity/run-tests.sh EditMode` → results XML parsed: total > 0, failed = 0
- [ ] Device (rung 4): dev APK run without any manual setup (the contributor installed the host), events pulled, header plus `app`/`log` events and at least one `app/marker` from the dev panel present, writer cost recorded against the owner's tolerance
- [ ] Manual privacy pass (risk area, no waiver): pull a log from a session without consent or with `eval_session` off and confirm with a text search that no `"text"` key exists (release builds produce no event files at all; see the release build check)
- [ ] Test data: synthetic events only
- [ ] Existing tests still pass; `pre-commit-check` passes

## Documentation / KB Updates

- [ ] Create `docs/ai-knowledge/architecture/pipeline-event-log.md` (`last_updated` from `date`, Context keywords: event log, JSONL, telemetry, IEventSink, privacy gate, capture_ns, emit_ns, drops, rotation, session directory, pull-session, marker)
- [ ] Update the contract (resolved questions, freeze)
- [ ] `docs/measurements/event-log-writer-{date}.md`
- [ ] Run `check-kb-index`

## Owner Review Checklist

- [ ] Every M1 metric can be traced to specific event fields and a producing plan (Step 1 mapping)
- [ ] The hot-path emit does not allocate; the evidence shown is a measurement, not an assertion
- [ ] Transcript text cannot reach a log unless the build is a dev build and the session has consent and `eval_session` on, whatever an emitter does
- [ ] Drops are visible (`seq` gaps plus `log/drop`), never silent
- [ ] No Unity API is called from the writer thread; `SCS.Core` gains no Unity reference
- [ ] The host is installed by `EventLogContributor`; logging is on by default in dev builds and compiled out of release builds (release APK check passes)

Questions you should be able to answer afterwards:
1. Why do we store both `capture_ns` and `emit_ns`, and which one does first-useful-text latency use?
2. Why does the writer strip text instead of trusting emitters to omit it?
3. Why does `IEventSink` live in `SCS.Core` while `EventLogHost` lives in `SCS.Runtime`?
4. What happens to the event files when the wearer starts a recording?
5. Why is dropping-and-counting better than blocking for this queue?

## Completion Criteria

- [ ] Contract event types for `app` and `log` implemented and round-trip tested; contract frozen with writer-side questions resolved
- [ ] Privacy gate tested and manually verified on a pulled log
- [ ] Device run produces bounded, rotated JSONL in the session's `events/` with continuous `seq` (or accounted drops); writer cost recorded within the owner's tolerance
- [ ] Documentation / KB updates done
- [ ] Changes committed on `task/timebase-replay/phase-4/task-08-pipeline-event-log` (owner approved)
- [ ] `status.md` updated

## Kill Criteria

- The writer's main-thread cost at the owner-set event rate exceeds the owner's pre-set tolerance on device (Step 7): stop, reduce payload size or batching, and re-measure before stage plans emit through it.
- If the enqueue path cannot be made allocation-free under IL2CPP after trying the preallocated ring, stop and bring the options to the owner (sampled emission, emitting only off the main thread).

## Risks, Open Questions, Decisions Needed

- **Risk**: `ConcurrentQueue<T>` may allocate segments under load. Mitigation: preallocated ring buffer; measure.
- **Risk**: file I/O on app storage stalls the writer thread → queue fills → drops. Mitigation: batching, flush interval, measured drop counts.
- **Open**: per-session budget and rotation size. Provisional: the owner sets them from Step 7's measured volume.
- **Provisional**: marker input is a dev "Mark" control owned by this block (ROADMAP convention 14): first choice a head-locked panel via `XREALVirtualController` (uGUI hit-testing without Input System/XRI unverified), fallback a screen-space uGUI button on the phone display; adding a package needs the owner's approval. task-07's recorder controls use the same approach in their own files.
- **Decision needed from owner (before Step 7)**: test event rate and main-thread cost tolerance.

## Conflict Avoidance Notes

- Runs in phase 4 beside task-06 (replay) and task-07 (recorder); it shares no files with them: no `.asmdef` edits (task-06 owns the asmdef changes in phase 4), its PlayMode test is a new file under `Tests/PlayMode/Telemetry/`, and it uses task-07's pull script instead of adding one. It consumes `SessionContext` (task-04, merged) rather than the recorder: the recorder begins a new session, and this block reacts to the session-changed event, so neither task edits the other's code.
- `m1-evaluation` `task-02-perf-thermal-capture` later adds `PerfSampler.cs` under `Assets/SCS/Runtime/Telemetry/`; it emits through `IEventSink` and does not modify `EventLogHost.cs`.
