# Task: Device `IAudioSource` over the capture module

**Plan**: Audio pipeline (audio-capture)
**Phase**: —
**Task ID (phase-local)**: task-02
**Task Path**: task-02-audio-source-bridge
**Depends On**: task-01-android-audio-capture
**Issue**: none
**Milestone**: M1 — one speaker, quiet room ([roadmap section 1](../../ROADMAP.md#1-product-goal-and-milestones))
**Verification rung required**: 4
**Revisit before executing**: ⚠ depends on task-01's result for D4 (whether `getTimestamp` works on the glasses input)

What may change: if task-01 tripped kill criterion 1, this task wraps `XREALAudioCapture` instead. Chunks are then stamped at callback arrival with the offset measured in task-05, and the pull design becomes a native-callback → ring buffer → main-thread drain. The interface and tests stay the same.

## Objective

Implement the device `IAudioSource` in `SCS.Android`. Once per frame it copies the newly written frames straight out of task-01's direct `ByteBuffer` ring (by address, with `Marshal.Copy`) into pooled C# arrays and emits `AudioChunk`s, each with a first-sample timestamp on the BOOTTIME timebase computed from the `AudioTimestamp` mapping. It detects gaps and overruns, sets the contract's `discontinuity` flag, emits `audio/chunk_gap` pipeline events, has an Editor stub, and reports the effective sample rate and continuity on device.

## Why it matters

Every later audio consumer (resampler, VAD, ASR, recorder, association) takes `IAudioSource` and never knows whether audio came from the glasses or a replayed session (roadmap section 2, rule 2). This block puts the live glasses stream behind that interface with correct timestamps, so replay and device behave the same.

## Concepts you will learn

- **JNI cost and zero-allocation transfer.** Each call from C# into Java crosses JNI: cheap once per frame, expensive per sample. Returning a Java `float[]` to C# allocates a new managed array every call (`AndroidJNI.FromFloatArray`), and writes Java makes into an array passed through `AndroidJavaObject.Call` are not copied back. A *direct* `ByteBuffer` avoids both: C# looks up its native address once (`AndroidJNI.GetDirectBufferAddress`) and copies bytes from that address into a pooled array with `Marshal.Copy`, no garbage. Method IDs are looked up once (`AndroidJNI.GetMethodID`) and called with `AndroidJNI.CallLongMethod` and a reused argument array, so the per-frame counter read allocates nothing either.
  Links: [JNI tips (Android)](https://developer.android.com/training/articles/perf-jni) · [AndroidJNI.GetDirectBufferAddress (Unity 6000.0)](https://docs.unity3d.com/6000.0/Documentation/ScriptReference/AndroidJNI.GetDirectBufferAddress.html) · [Marshal.Copy](https://learn.microsoft.com/en-us/dotnet/api/system.runtime.interopservices.marshal.copy)
- **Pull vs push across threads.** The Java reader thread *pushes* into a ring buffer, and Unity's main thread *pulls* from it once per frame. Pulling avoids native callbacks into C#, which IL2CPP cannot marshal when they capture closures. It also keeps all Unity work on the main thread (AGENTS.md constraint 10).
  Links: [AndroidJavaObject](https://docs.unity3d.com/ScriptReference/AndroidJavaObject.html) · [AndroidJavaProxy](https://docs.unity3d.com/ScriptReference/AndroidJavaProxy.html)
- **Frame index → capture time.** Because the ring buffer counts total frames written, every chunk knows the frame index of its first sample. The `AudioTimestamp` line from task-01 turns that index into BOOTTIME nanoseconds. Gaps show up as jumps in frame index; drift shows up as the fitted slope differing from 1/48 000 s.
  Links: [AudioTimestamp](https://developer.android.com/reference/android/media/AudioTimestamp) · [Circular buffer](https://en.wikipedia.org/wiki/Circular_buffer)

## Context

- Contract: `../../timebase-replay/contracts/sensor-samples.md` defines `AudioChunk` (PCM, channel count, sample rate, first-sample timestamp) and `IAudioSource`. After `timebase-replay` merges, the code is the source of truth; follow its names.
- task-01's Java API, used unchanged (this task edits no Java): reference-counted `acquire()`/`release()`, `PcmRingBuffer` over a direct `ByteBuffer` with `getBuffer()`, `getCapacityFrames()`, `getChannels()`, `getTotalFramesWritten()`, the fitted frame→BOOTTIME mapping, stats. If something is missing, that is a defect in task-01 (`add-defect`), not an edit here.
- Native bridge pattern: SCS-Unity-Project/AGENTS.md (C# interface + Editor stub + Android impl; `AndroidJavaObject` in `using`; `#if UNITY_ANDROID && !UNITY_EDITOR`).
- No allocations in `Update` (AGENTS.md constraint 10): preallocate arrays; one JNI call per frame for data, one occasionally for the mapping.
- The debug HUD from `foundations` `phase-2/task-04-logging-and-session-info` displays stats (effective rate, gaps, overruns, latency summary). Add lines through the `HudLines` registry in `SCS.Core` (ROADMAP section 3, convention 8) with an `IHudLineSource`; do not edit HUD internals.
- **Getting onto the device (convention 7).** Until `captions-anchoring` `task-05-m1-pipeline-wiring` composes the pipeline, a dev-only driver owned by this task runs the source on device: `AudioDevDriver` (`SCS.Runtime`, compiled only into development builds, installed by its own static `[RuntimeInitializeOnLoadMethod]`, which creates a hidden host). It creates `GlassesAudioSource`, publishes it through `AudioSourceRegistry` (`SCS.Core`) so other blocks can find it without new references, ticks it every frame, and forwards drained chunks to consumers registered with `AudioTaps` (`SCS.Core`). It starts only once `AppStateHost.Current == Running` (`foundations` `phase-3/task-05-permissions-and-lifecycle`, `SCS.Core/App/`; RECORD_AUDIO granted, XREAL session up). Task-04 adds its own consumer; task-05's recorder track drives the source itself in record mode.
- **Record mode vs pipeline mode (convention 13).** Sources are single-consumer, and the owner of the current source mode is the only code that ticks and drains them. The mode lives in `SourceModeGate` (`timebase-replay` `phase-4/task-07-session-recorder`, `SCS.Core/Recording/`; modes `Idle`/`Record`/`Pipeline`, with a `Changed` event; `RecorderStatus.IsRecording` is only a view of it). The dev driver owns nothing: it ticks and drains **only while the mode is `Idle`** and stands down completely otherwise. In `Record`, task-05's recorder track ticks and drains the source; in `Pipeline`, `captions-anchoring` `task-05-m1-pipeline-wiring`'s `M1Pipeline` does. Because the driver stands down, its taps (task-04) receive nothing while `M1Pipeline` runs, so VAD events are never emitted twice.
- Assemblies: `SCS.Android` → `SCS.Core` and `SCS.Runtime` → `SCS.Android` already exist (`foundations`); `AudioChunkAssembler` is pure logic and goes in `SCS.Core`, so the EditMode test assembly needs no new reference. This task adds no `.asmdef` reference.
- Pipeline events: `IEventSink` (in `SCS.Core`, from `timebase-replay` `phase-4/task-08-pipeline-event-log`; contract `../../timebase-replay/contracts/pipeline-events.md`). This block emits `audio/chunk_gap` (`capture_ns` = expected time of the missing samples, `missing_samples`). Emitting is cheap and allocation-free on the tick path (convention 1).
- `AudioChunk.discontinuity` is part of the frozen `sensor-samples` contract (set on the first chunk after a gap or route change), and the session-format audio index carries it, so replay reproduces it. Set the contract's timestamp-quality field (whatever in-memory name the merged code uses; `time_quality` on disk) to the value that means "mapped from `AudioTimestamp`", or the arrival-time value in the fallback.

## Before You Start

- [ ] Every task in `Depends On` is `complete` or `adapted` with review `passed` or `waived` on the plan branch (merged)
- [ ] This task's `status.md` is not already `in-progress` or `complete` (if it is, investigate first)
- [ ] Read task-01's `status.md` Artifacts and Adaptations (D4 outcome, residual bound, granted format)
- [ ] Read the referenced docs and contracts:
  - `../../timebase-replay/contracts/sensor-samples.md` / merged code
  - `../../ROADMAP.md` section 7
- [ ] Re-read the ⚠ note above and adjust the steps if D4 changed

## Scope

### In
- `GlassesAudioSource : IAudioSource` (Android) and its Editor stub
- `discontinuity` flag and `audio/chunk_gap` events
- Timestamp assignment per chunk, gap/overrun detection, stats
- `AudioDevDriver` (dev-only), `AudioSourceRegistry` and `AudioTaps` (Core) so the source runs on device and later blocks can consume it
- A device measurement record `docs/measurements/audio-capture-{date}.md`
- KB doc `features/audio-pipeline.md` (first version)

### Out
- Resampling/VAD (tasks 03–04), recording (task-05)
- Any consumer wiring beyond a diagnostics display

## File Ownership

| File | Action | Notes |
|------|--------|-------|
| `SCS-Unity-Project/Assets/SCS/Android/Audio/GlassesAudioSource.cs` | create | Device implementation (`#if UNITY_ANDROID && !UNITY_EDITOR`): cached global ref to the direct buffer, its address and method IDs; per-frame copy with `Marshal.Copy` into pooled arrays |
| `SCS-Unity-Project/Assets/SCS/Android/Audio/GlassesAudioSourceEditorStub.cs` | create | Editor stub: reports "unavailable in Editor", emits nothing |
| `SCS-Unity-Project/Assets/SCS/Android/Audio/AudioSourceHudSource.cs` | create | `IHudLineSource` with the source's stats (registered with `HudLines` by the driver) |
| `SCS-Unity-Project/Assets/SCS/Core/Audio/AudioChunkAssembler.cs` | create | Pure logic: frame index + mapping → chunk timestamps, gap/overwrite detection, `discontinuity`, `audio/chunk_gap` events (`SCS.Core`, decided) |
| `SCS-Unity-Project/Assets/SCS/Core/Audio/AudioSourceRegistry.cs` | create | Holder for the active device `IAudioSource` (set by the driver; read by task-05's recorder track and, later, the pipeline) |
| `SCS-Unity-Project/Assets/SCS/Core/Audio/AudioDevDriverPolicy.cs` | create | Engine-free "may the dev driver tick/drain now?" decision from `AppStateHost.Current` and `SourceModeGate.Mode` (EditMode-tested) |
| `SCS-Unity-Project/Assets/SCS/Core/Audio/AudioTaps.cs` | create | Registry of pipeline-mode chunk consumers (`IAudioChunkConsumer`); used by task-04's dev tap |
| `SCS-Unity-Project/Assets/SCS/Runtime/Audio/AudioDevDriver.cs` | create | Dev-only driver with its own `[RuntimeInitializeOnLoadMethod]` installer (convention 7): waits for `AppStateHost.Current == Running`, creates and registers the source, and ticks/drains it to `AudioTaps` only while `SourceModeGate.Mode == Idle` |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Audio/AudioChunkAssemblerTests.cs` | create | EditMode tests (incl. `AudioTaps`/registry behaviour) |
| `.meta` files for the above (and any new folder) | created by import | Never hand-written (constraint 6) |
| `docs/ai-knowledge/features/audio-pipeline.md` | create | KB doc for the capture module (task-01) and this bridge; this task is its only editor in this plan |
| `docs/measurements/audio-capture-{YYYY-MM-DD}.md` | create | Date from `date`; sustained-run figures with constraint-2 metadata |

### Do NOT Modify

- `SCS-Unity-Project/Assets/Plugins/Android/ScsAudio.androidlib/**`, `AudioCaptureProbe.cs`, `AudioPermissionRegistration.cs` — task-01 (missing API → `add-defect`)
- `RESEARCH.md`, `docs/ai-knowledge/development/device-debugging.md` — task-01 owns them for this plan
- `TECHNICAL_DESIGN.md` — task-05
- `SCS-Unity-Project/Assets/SCS/Core/Audio/` files of tasks 03–04 (resampler, levels, VAD)
- Contract types from `timebase-replay` (propose changes via `manage-contracts`/an adaptation, do not edit silently)
- HUD internals from `foundations`
- `SCS-Unity-Project/Assets/SCS/Core/Telemetry/**`, `Core/Recording/**` (incl. `SourceModeGate`), `Core/App/AppStateHost.cs` — `timebase-replay` / `foundations` code; only call `IEventSink`, read `SourceModeGate.Mode` and `AppStateHost.Current`

## Implementation Steps

Execution gates: [ROADMAP section 7](../../ROADMAP.md#7-how-blocks-are-executed-learning-mode).

### Step 1: Explain the data path
Draw the path reader thread → direct ring buffer → per-frame copy by address → `AudioChunk` → consumers. Explain why the direct buffer is the default:
- the rejected option (a), a Java method returning a `float[]` (or filling one passed via `AndroidJavaObject.Call`), either allocates a new managed array every frame or never copies Java's writes back, which breaks the "tick allocates nothing" rule (AGENTS.md constraint 10);
- the direct buffer is allocated once in Java; C# takes a global reference (`AndroidJNI.NewGlobalRef` on `AndroidJavaObject.GetRawObject()`), reads its address once (`AndroidJNI.GetDirectBufferAddress`), caches the `getTotalFramesWritten` method ID, and per frame makes one `AndroidJNI.CallLongMethod` (reused `jvalue[]`) plus one or two `Marshal.Copy` calls (two when the region wraps).

Show how the per-frame chunk size follows from the frame time (variable), and why that is fine for downstream consumers that buffer.

### Step 2: Pure assembler logic with tests first
Write `AudioChunkAssembler` (in `SCS.Core`): given `(firstFrameIndex, frameCount, mapping)` it produces the first-sample timestamp. It detects:
- gaps (next index ≠ previous end, including the consumer falling more than the ring capacity behind);
- a region overwritten during the copy (the counter re-read after the copy shows the producer lapped the start of the region): the chunk is dropped and the next one flagged;
- overlaps;
- mapping updates (keeps continuity).

Write the EditMode tests first:
- contiguous blocks;
- a gap (the next chunk has `discontinuity = true` and exactly one `audio/chunk_gap` event with the right `missing_samples` reaches a recording test sink);
- a mapping slope ≠ nominal;
- the mapping updating mid-stream with no timestamp jump beyond the residual;
- the counter growing past 32 bits (use `long`).

Run `tools/unity/run-tests.sh EditMode`.

### Step 3: `GlassesAudioSource` and the zero-allocation copy
`Start()` calls task-01's `acquire()` (after permission and XREAL session, per the `foundations` lifecycle) and caches the buffer's global ref, address, capacity, channel count and method IDs. The per-frame tick:
1. reads `totalFramesWritten` with one cached `CallLongMethod`;
2. computes the available range from its own read position; if it is more than the capacity behind, it skips ahead and lets the assembler flag a gap;
3. copies the range by address into a pooled array (`Marshal.Copy`, split in two at the wrap);
4. re-reads the counter to detect a lapped region;
5. assembles the chunk and queues it per the contract (`Drain` on the main thread, pooled buffers returned by the consumer).

The mapping is refreshed at a low rate through cached method IDs. `Stop()` calls `release()` and deletes the global ref; pause/resume handled. The Editor stub implements the same interface and reports unavailable. No allocations in the tick: prove it with the Profiler's GC Alloc column in a development build, and by a code-review checklist item.

### Step 4: Dev driver, registries and taps
`AudioSourceRegistry` holds the active device source; `AudioTaps` holds pipeline-mode consumers. `AudioDevDriver` (development builds only, its own `[RuntimeInitializeOnLoadMethod]` installer) waits for `AppStateHost.Current == Running`, creates `GlassesAudioSource`, registers it, and while `SourceModeGate.Mode == Idle` ticks it every frame and drains chunks to every registered consumer (convention 13); each consumer returns buffers per the contract. Put the decision logic ("may I tick/drain now?") in a small engine-free helper in `Core/Audio/` (owned here, e.g. `AudioDevDriverPolicy.cs`) so it is EditMode-testable. EditMode tests: a consumer receives every chunk once; nothing is ticked or drained while the gate is `Record` or `Pipeline`, or before the app state is `Running`; draining resumes when the gate returns to `Idle`.

### Step 5: Diagnostics and events
Wire the assembler's gap output to `IEventSink` (`audio/chunk_gap`), using `EventSinks.Current` (a null sink when none is set; tests use `MemoryEventSink`). The driver registers `AudioSourceHudSource` with `HudLines`, showing effective sample rate (frames per BOOTTIME second over a window), gap count, overrun count, latest mapping residual and capture-latency summary on the HUD, and logs a stats line at a low rate under `SCS.Audio`.

### Step 6: Device long run
Build, install (ask first) and launch. Run with the XREAL session and Eye capture active for an owner-chosen sustained duration. Record from logs (text only):
- effective rate vs 48 000;
- total gaps and overruns;
- residual summary;
- timestamp monotonicity checks;
- the longest main-thread frame time observed, and the ring capacity (set in task-01's Java constructor parameter, passed by this task's `Start()`) chosen to cover it (see Risks).

Write the figures with constraint-2 metadata to `docs/measurements/audio-capture-{date}.md` (date from `date`).

If gaps appear, tune buffer sizes and reader priority, and record each change. Plan kill criterion 2 applies if gaps persist.

### Step 7: KB doc
Write `docs/ai-knowledge/features/audio-pipeline.md`: architecture of the capture path (task-01's Java module and this bridge), the direct-buffer protocol, timestamp mapping, `AudioSourceRegistry`/`AudioTaps`, record vs pipeline mode, stats and what they mean, logcat lines, failure modes, D4. Run `check-kb-index`. Later tasks link to this doc and do not edit it.

## Testing

- [ ] EditMode `AudioChunkAssemblerTests` (contiguous, gap with `discontinuity` and one `audio/chunk_gap` event in `MemoryEventSink`, lapped region, overlap, slope, mapping update, long counters, taps and record-mode gating) pass — results XML parsed, total > 0 (rung 2)
- [ ] Batchmode compile clean in Editor and Android build (rung 1)
- [ ] Device (rung 4): sustained run with XREAL session + Eye capture; zero unexplained gaps/overruns; effective rate and residual summary recorded in `docs/measurements/audio-capture-{date}.md` with constraint-2 metadata (pointer in `status.md` Artifacts)
- [ ] Test data: synthetic in EditMode; live audio on device, not saved
- [ ] Existing tests still pass
- [ ] `pre-commit-check` passes

## Documentation / KB Updates

- [ ] Create `docs/ai-knowledge/features/audio-pipeline.md`; run `check-kb-index`
- [ ] `docs/measurements/audio-capture-{date}.md` (RESEARCH.md is task-01's; it is not edited here)

## Owner Review Checklist

- [ ] Tick path allocates nothing: one cached `CallLongMethod` for the counter, `Marshal.Copy` from the cached address, pooled arrays
- [ ] Timestamps come from the frame index plus mapping, never from `Time.realtimeSinceStartup` or call time
- [ ] Gaps are reported, not papered over (no zero-filling without a flag)
- [ ] The Editor stub compiles and behaves predictably in EditMode
- Questions you should be able to answer:
  - How does a chunk's first-sample timestamp get computed, end to end?
  - What does a gap look like in the frame indices, and what does the source do about it?
  - Why poll once per frame instead of letting Java call C# per buffer?
  - Why does a Java method returning `float[]` allocate on the C# side, and how does the direct buffer avoid it?
  - How does the source notice that Java overwrote the region it was copying?

## Completion Criteria

- [ ] `GlassesAudioSource` implements the contract's `IAudioSource`; Editor stub present
- [ ] EditMode tests pass; device run shows continuity and a reported effective rate within the residual bound set in task-01
- [ ] KB doc written
- [ ] Changes committed on `task/audio-capture/task-02-audio-source-bridge` with the owner's OK
- [ ] `status.md` updated

## Kill Criteria

- Persistent gaps/overruns under full load after buffer/priority tuning → plan kill criterion 2 (stop, re-plan the bridge before ASR builds on it).

## Risks, Open Questions, Decisions Needed

- Open: does `AudioChunk` carry interleaved stereo or planar? Provisional: whatever the contract says; keep stereo here, downmix in task-03.
- Open: chunk delivery as event vs queue? Provisional: follow the `timebase-replay` contract (`ISampleSource<AudioChunk>` with `Drain` on the main thread and pooled buffers returned by the consumer) and the replay source's pattern, for symmetry.
- Settled: `AudioChunk.discontinuity` is in the `sensor-samples` contract (set on the first chunk after a gap or route change). The timestamp-quality field is set as described in Context.
- Risk: IL2CPP stripping of JNI targets. Mitigation: `[Preserve]`/`link.xml` per constraint 10 (`Assets/link.xml`, if needed, is created by this task in this plan); test in a release-config build too.
- Risk: copying from a native address reads memory Java is writing. Mitigation: the single-producer counter protocol plus the post-copy re-check; a lapped region is dropped and flagged, never used.
- Risk: the main thread drains once per frame, so a frame hitch (scene load, GC, shader compile) starves the pull and shows up as overruns in the Java ring buffer. Mitigation: the ring capacity must cover the worst main-thread hitch observed in the device long run (Step 6 records the longest frame time seen and the capacity chosen against it; a capacity choice, not a latency target). Alternative, recorded as a later option: let a worker thread (for example the resampler/ASR worker) drain the Java side instead of the main thread; the direct-buffer protocol works the same from any attached thread.

## Conflict Avoidance Notes

- Flat plan, strict ownership (ROADMAP section 3, convention 10): this task edits no file another task in this plan owns. It uses task-01's Java API unchanged; `RESEARCH.md` and `device-debugging.md` stay with task-01; task-04 adds its own tap file and task-05 its own recorder track file instead of editing `AudioDevDriver.cs` or `audio-pipeline.md`.
