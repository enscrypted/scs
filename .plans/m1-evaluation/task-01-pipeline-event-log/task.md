# Task: Pipeline event log (schema, JSONL writer, privacy gate)

**Plan**: M1 evaluation (m1-evaluation)
**Phase**: —
**Task ID (phase-local)**: task-01
**Task Path**: task-01-pipeline-event-log
**Depends On**: `timebase-replay` plan merged (clock `Assets/SCS/Core/Time/`, session manifest `Assets/SCS/Core/Sessions/`); `foundations` plan merged (logging facade, test runner)
**Issue**: none
**Milestone**: [M1 One speaker, quiet room](../../ROADMAP.md#1-product-goal-and-milestones)
**Verification rung required**: 2 (EditMode) and 4 (device run with the log active)
**Revisit before executing**: ⚠ depends on which stage plans have already merged and what they log (`audio-capture`, `asr-integration`, `vision-face-tracking`).
What may change: the initial emitter list; whether `asr/partial` carries per-word times (contract open question 1); the event volume and therefore the default size cap.

## Objective

Define the pipeline event schema and build a non-blocking, bounded JSON Lines writer in `SCS.Core`. Every stage can then record what it did and when, on the capture clock, without slowing the pipeline down. A privacy gate guarantees that transcript text appears only in dev-build eval sessions with consenting speakers.

## Why it matters

M1's "done" is a set of measured distributions (ROADMAP section 1), and every one of them is a difference between timestamps or a comparison against ground truth. Without one timestamped record of what each stage did, latency and placement accuracy can only be guessed. This block is the measuring instrument; tasks 02–04 read from it.

## Concepts you will learn

- **Structured logging.** Each log line is a machine-readable record with named fields, not a free-text sentence, so scripts can filter and join it reliably. JSON Lines (one JSON object per line) is easy to append and to stream-parse, and a truncated last line costs only that line. Links: [JSON Lines](https://jsonlines.org/), [OpenTelemetry: logs concept](https://opentelemetry.io/docs/concepts/signals/logs/).
- **Capture time vs emit time.** A stage processes data captured earlier. Recording both "when the data was captured" and "when the stage finished" gives stage latency directly (`emit_ns - capture_ns`), and end-to-end latency as differences between events. Both must come from one monotonic clock: wall-clock time can jump, so it never measures intervals. Link: [Android `SystemClock` (elapsedRealtimeNanos)](https://developer.android.com/reference/android/os/SystemClock).
- **Observer effect.** Measuring a system changes it: writing logs costs CPU, memory and I/O, and can delay the very frame or recognition result being measured. The defence is a cheap, allocation-free enqueue on the hot path, batching on a background thread, and an A/B run with logging on and off. Link: [Observer effect (information technology)](https://en.wikipedia.org/wiki/Observer_effect_(information_technology)).
- **Bounded queues and back-pressure.** A producer faster than its consumer must either block, grow memory without limit, or drop. On a real-time path the only acceptable choice is to drop and *count* the drops, so the gap stays visible in the data. Link: [.NET `ConcurrentQueue<T>`](https://learn.microsoft.com/en-us/dotnet/api/system.collections.concurrent.concurrentqueue-1).
- **App-specific storage on Android.** `Application.persistentDataPath` maps to the app's private external files directory. It needs no storage permission, adb can pull it on debuggable builds, and it is deleted with the app. Link: [Unity `Application.persistentDataPath`](https://docs.unity3d.com/ScriptReference/Application-persistentDataPath.html).

## Context

- Schema and rules: `../contracts/pipeline-events.md` (draft). This block resolves its open questions 2 and 4, resolves question 1 provisionally, and freezes it (with `manage-contracts`) once the consuming tasks in this plan have reviewed it.
- Clock: `ITimeSource` / monotonic clock from `timebase-replay` task-01 (`Assets/SCS/Core/Time/`). Read its KB doc first. Tests use its fake/test clock.
- Session identity and metadata: session manifest from `timebase-replay` task-04 (`Assets/SCS/Core/Sessions/`). When a recording runs, the event log reuses its `session_id`, so recordings and events join.
- Logging facade and privacy levels: `foundations` task-04 (`ScsLog`, no transcript text above debug level in non-dev builds). Event logging is separate from that diagnostic log but follows the same privacy rule; writer warnings go through `ScsLog`.
- Constraints: AGENTS.md 3 (privacy), 9 (C# 9), 10 (no allocations, LINQ or closures in `Update`-family methods; Unity APIs main thread only). `SCS.Core` has `noEngineReferences: true`: no `UnityEngine` types in `Assets/SCS/Core/Telemetry/`.
- Earlier plans own the stage code. This block may add **emit calls** at stage boundaries of already-merged plans (one line per boundary, no logic change), listed under File Ownership. Plans merged later add their own emitters against the frozen contract.
- Execution gates: ROADMAP section 7 (learning mode). Do not repeat them; follow them.

## Before You Start

- [ ] Every task in `Depends On` is `complete` or `adapted` with review `passed` or `waived` on the plan branch (merged)
- [ ] This task's `status.md` is not already `in-progress` or `complete` (if it is, investigate first)
- [ ] Read: `../contracts/pipeline-events.md`, `../overview.md`, ROADMAP sections 2 and 7, the KB docs written by `timebase-replay` (clock, session format) and `foundations` (logging)
- [ ] Do the ⚠ revisit: list which stage plans have merged and which boundaries exist to emit from; update the File Ownership emitter rows and this file's Implementation Steps accordingly (plan edit, recorded in `status.md` Adaptations)
- [ ] The owner records, *before* any A/B, the tolerance for logging overhead (frame-time median/tail, ASR first-partial latency) and the minimum number of runs per arm, in `docs/measurements/event-log-overhead-{date}.md` (kill criterion 1)

## Scope

### In
- Event types (`PipelineEvent`, header, `Stage`), flat payload representation without per-event heap allocation on the hot path
- Privacy gate (`text_allowed` derivation and enforcement in the writer)
- Bounded lock-free queue plus background writer thread, JSONL serialization, rotation, per-session cap, drop counting
- Unity host component that owns the writer's lifetime (start/stop with app lifecycle, flush on pause/quit)
- App events (`session_start`/`session_end`/`marker`) and `log/drop`/`log/rotate`
- Emitters at reachable boundaries of already-merged stage plans
- `tools/eval/pull-events.sh` (adb pull into a gitignored directory)
- EditMode tests, a device run, the A/B overhead measurement

### Out
- Metrics computation (task-02); perf sampling (task-03)
- Uploading logs anywhere (never: AGENTS.md constraint 1)
- A UI for markers beyond a minimal debug-HUD or key/gesture trigger already available from `foundations` task-04 (if none exists, markers are added through an Editor/dev menu only)
- Changing stage logic in earlier plans

## File Ownership

| File | Action | Notes |
|------|--------|-------|
| `SCS-Unity-Project/Assets/SCS/Core/Telemetry/PipelineEvent.cs` | create | Event struct, `Stage` enum, payload representation |
| `SCS-Unity-Project/Assets/SCS/Core/Telemetry/EventPrivacyGate.cs` | create | `text_allowed` derivation and field stripping |
| `SCS-Unity-Project/Assets/SCS/Core/Telemetry/EventLogWriter.cs` | create | Bounded queue, background thread, JSONL, rotation, caps, drop counter |
| `SCS-Unity-Project/Assets/SCS/Core/Telemetry/EventJson.cs` | create | Minimal allocation-aware JSON writer for flat records (no reflection) |
| `SCS-Unity-Project/Assets/SCS/Core/Telemetry/IEventSink.cs` | create | Interface stages call (`Emit(...)`); null sink for tests |
| `SCS-Unity-Project/Assets/SCS/Runtime/Telemetry/EventLogHost.cs` | create | MonoBehaviour owning the writer; lifecycle; path under `persistentDataPath/events/{session_id}/` |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Telemetry/*Tests.cs` | create | Schema round-trip, privacy gate, queue/drop, rotation, load |
| Stage boundary files from merged plans (filled in at the ⚠ revisit) | modify | One emit call per boundary, no logic change |
| `tools/eval/pull-events.sh` | create | `adb pull` of `files/events/` into `artifacts/events/` (gitignored); asks nothing itself, the agent asks the owner before running it (constraint 12 is read-only-safe, but pulls need OK per device-debugging.md) |
| `.plans/m1-evaluation/contracts/pipeline-events.md` | modify | Resolve open questions, freeze via `manage-contracts` |
| `docs/measurements/event-log-overhead-{date}.md` | create | Owner tolerance (before) and A/B results (after) |
| `docs/ai-knowledge/architecture/pipeline-event-log.md` | create | KB doc for the subsystem |

### Do NOT Modify

- `tools/eval/scs_eval/**` — task-02 (and `asr-benchmark`)
- `Assets/SCS/Runtime/Telemetry/PerfSampler.cs`, `Assets/SCS/Android/Telemetry/**` — task-03
- `Assets/SCS/Core/Time/**`, `Assets/SCS/Core/Sessions/**` — `timebase-replay` (read-only here)
- Scenes, prefabs, `ProjectSettings/*`
- Any `.meta` by hand (constraint 6)

## Implementation Steps

### Step 1: Walk the contract and the measurement goals
Explain to the owner how each M1 metric (ROADMAP section 1) is computed from events, for example first-useful-text latency = `asr/partial.emit_ns` minus the labelled speech onset. Then go through the contract's event table and trace each metric to the events it needs. Show which fields are missing, if any, and propose contract edits. Alternatives to discuss and reject: logcat parsing (unstructured, lossy, shared buffer, may drop lines); Unity Profiler markers only (no join with ground truth, needs an attached profiler); Perfetto app tracing for everything (excellent for timing, poor for semantic payloads like placement decisions; task-03 uses it for system-level traces).

### Step 2: Event types and payload representation
Build `PipelineEvent` as a struct with fixed fields (`seq`, `stage`, `type` as a small interned id or a static string constant, `captureNs`, `emitNs`, optional ids) plus a small fixed-capacity payload of key/value slots (numeric, bool, or string reference to a constant or pre-existing string). Explain why: emitting from `Update`-family code must not allocate (constraint 10), and boxing values into a dictionary would. Show the struct, and a test that serializes every type in the contract table. Alternative rejected: `Dictionary<string, object>` payload (allocates, boxes).

### Step 3: JSON serialization without reflection
Write `EventJson` to emit a flat object into a reusable `StringBuilder`/`char[]` buffer owned by the writer thread, with correct JSON string escaping and invariant-culture number formatting. Show escaping tests (quotes, newlines, non-ASCII) and invariant-culture tests (no decimal commas). Alternatives rejected: `JsonUtility` (UnityEngine, not allowed in Core, cannot do flat dynamic payloads); third-party JSON libraries (a new dependency for a trivial flat format).

### Step 4: Privacy gate
`EventPrivacyGate` decides `text_allowed` from build type, eval-session flag and recorded consent. It is configured once per session, and the writer strips `text` keys when `text_allowed` is false, so no emitter can bypass it. Show the truth-table test (8 combinations: only one allows text). Explain the AGENTS.md constraint 3 rationale and why stripping happens in the writer rather than at the emitters. **Risk area: privacy. Both reviews apply.**

### Step 5: Bounded queue, writer thread, rotation and caps
Build a fixed-capacity queue (a preallocated ring of structs with an interlocked head/tail, or `ConcurrentQueue<T>` if its per-enqueue allocation is shown to be zero for structs in IL2CPP; measure, don't assume). A background thread drains in batches, serializes, appends to the current file, flushes on an interval and on stop, rotates at the size cap, deletes the oldest file when the session budget is exceeded, and counts drops. Show tests: enqueue cost with a test clock (and an allocation check via `GC.GetAllocatedBytesForCurrentThread` where available), drop counting when full, `seq` gaps matching drop counts, rotation boundaries, and clean shutdown without lost acknowledged events.

### Step 6: Unity host and app events
`EventLogHost` (Runtime) creates the writer with the session id from the manifest (or a fresh one), writes the header, emits `app/session_start`, flushes on `OnApplicationPause(true)` and on quit, and stops the thread. It never touches Unity APIs from the writer thread. Show the lifecycle code and explain the pause/resume behaviour on Android (the activity pauses when the phone locks; the probe notes say mic access ends then too).

### Step 7: Emitters at existing boundaries
For each merged stage plan, add one emit call at each boundary agreed at the ⚠ revisit, for example the VAD region start/end and the recognizer partial/final callbacks after they reach the main thread. Show each call site and explain the `capture_ns` meaning per the contract table. No logic changes. If a boundary would need logic changes, record it for `captions-anchoring` task-05 instead.

### Step 8: Pull script and device run
`tools/eval/pull-events.sh [serial] [session_id]` pulls `files/events/` into `artifacts/events/` and prints file counts, line counts, drop totals and the header. Ask the owner before running pulls. Build a dev APK (foundations scripts), run a replayed or live session, pull, and show the text summary (counts, seq continuity, drop count). Agents read only the JSONL text, never media.

### Step 9: Overhead A/B and contract freeze
Run the same session with event logging enabled and disabled, the owner-set number of runs each, capturing frame-time and ASR first-partial statistics (whatever exists at this point: frame timing from `foundations` logging or Unity stats; ASR latency if `asr-integration` has merged). Record both arms with full constraint-2 metadata in `docs/measurements/event-log-overhead-{date}.md` and compare against the pre-recorded tolerance (kill criterion 1). Resolve the contract's open questions (event volume → cap; frame event sampling), then freeze it with `manage-contracts` after tasks 02/03 are listed under Reviewed by.

## Testing

- [ ] EditMode: every contract event type round-trips through `EventJson` and a strict parser in the test (verification: schema)
- [ ] EditMode: privacy gate truth table; `text` absent unless `text_allowed` (verification: privacy gate)
- [ ] EditMode: queue full → drops counted, `log/drop` emitted, `seq` gaps equal drops; rotation and session cap behave; shutdown flushes (verification: bounded writer)
- [ ] EditMode: enqueue path allocation check and enqueue cost measured with the test clock, reported (not asserted against an invented threshold)
- [ ] `tools/unity/run-tests.sh EditMode` → results XML parsed: total > 0, failed = 0
- [ ] Device (rung 4): dev APK run, events pulled, header plus expected event types present, no `drop` events at M1 load (or drops reported and explained)
- [ ] Manual privacy pass (risk area, no waiver): pull a log from a build configured as release (or with `eval_session=false`) and confirm with a text search that no `"text"` key exists
- [ ] A/B overhead recorded against the owner's tolerance (kill criterion 1)
- [ ] Test data: synthetic sessions or the owner's consenting scripted recordings only
- [ ] Existing tests still pass; `pre-commit-check` passes

## Documentation / KB Updates

- [ ] Create `docs/ai-knowledge/architecture/pipeline-event-log.md` (`last_updated` from `date`, Context keywords: event log, JSONL, telemetry, privacy gate, capture_ns, emit_ns, drops, rotation, pull-events)
- [ ] Update the contract (resolved questions, freeze)
- [ ] Run `check-kb-index`

## Owner Review Checklist

- [ ] Every M1 metric can be traced to specific event fields (Step 1 mapping)
- [ ] The hot-path emit really does not allocate; the evidence shown is a measurement, not an assertion
- [ ] Transcript text cannot reach a release or non-eval log, whatever an emitter does
- [ ] Drops are visible (seq gaps plus `log/drop`), never silent
- [ ] No Unity API is called from the writer thread
- [ ] The A/B result is recorded with full metadata and compared against the tolerance you set beforehand

Questions you should be able to answer afterwards:
1. Why do we store both `capture_ns` and `emit_ns`, and which one does first-useful-text latency use?
2. Why does the writer strip text instead of trusting emitters to omit it?
3. What happens when the phone is locked mid-session, and what would the log show?
4. Why is dropping-and-counting better than blocking for this queue?
5. How would you notice that logging itself skewed a latency measurement?

## Completion Criteria

- [ ] Contract event types implemented and round-trip tested; contract frozen with open questions resolved
- [ ] Privacy gate tested and manually verified on a pulled log
- [ ] Device run produces bounded, rotated JSONL with continuous `seq` (or accounted drops)
- [ ] Overhead A/B recorded in `docs/measurements/` and within tolerance
- [ ] Documentation / KB updates done
- [ ] Changes committed on `task/m1-evaluation/task-01-pipeline-event-log`
- [ ] `status.md` updated

## Kill Criteria

- Logging overhead exceeds the owner's pre-set tolerance in the A/B (plan kill criterion 1): stop, reduce volume or batching, and re-measure before task-02 relies on these logs.
- If the enqueue path cannot be made allocation-free under IL2CPP after trying the preallocated ring, stop and bring the options to the owner (sampled emission, emitting only off the main thread).

## Risks, Open Questions, Decisions Needed

- **Risk**: `ConcurrentQueue<T>` may allocate segments under load. Mitigation: preallocated ring buffer; measure.
- **Risk**: file I/O on the shared storage stalls the writer thread → queue fills → drops. Mitigation: batching, flush interval, measured drop counts.
- **Open**: per-session cap and rotation size. Provisional: the owner sets them from the measured events per second (Step 9).
- **Open**: marker input on the glasses. Provisional: reuse whatever input `foundations` exposes; otherwise a dev-only key/menu.
- **Decision needed from owner (before Step 9)**: overhead tolerance and runs per arm.

## Conflict Avoidance Notes

- Task-03 also adds files under `Assets/SCS/Runtime/Telemetry/` (`PerfSampler.cs`) but runs after this task merges; it emits through `IEventSink` and does not modify `EventLogHost.cs` except through a documented registration hook created here.
