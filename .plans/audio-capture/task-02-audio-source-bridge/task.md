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

Implement the device `IAudioSource` in `SCS.Android`. Once per frame it drains the Java ring buffer from task-01 into reused C# arrays and emits `AudioChunk`s, each with a first-sample timestamp on the BOOTTIME timebase computed from the `AudioTimestamp` mapping. It detects gaps and overruns, sets the contract's `discontinuity` flag, emits `audio/chunk_gap` pipeline events, has an Editor stub, and reports the effective sample rate and continuity on device.

## Why it matters

Every later audio consumer (resampler, VAD, ASR, recorder, association) takes `IAudioSource` and never knows whether audio came from the glasses or a replayed session (roadmap section 2, rule 2). This block puts the live glasses stream behind that interface with correct timestamps, so replay and device behave the same.

## Concepts you will learn

- **JNI cost and data transfer.** Each call from C# into Java crosses JNI. That is cheap once per frame, expensive per sample. Moving a block of floats can use a Java array copied with `AndroidJNI`/`AndroidJavaObject` calls into a reused C# array, or a *direct* `ByteBuffer` that both sides can address without copying. The choice trades simplicity against copies and garbage.
  Links: [JNI tips (Android)](https://developer.android.com/training/articles/perf-jni) · [AndroidJNI (Unity)](https://docs.unity3d.com/ScriptReference/AndroidJNI.html) · [ByteBuffer](https://developer.android.com/reference/java/nio/ByteBuffer)
- **Pull vs push across threads.** The Java reader thread *pushes* into a ring buffer, and Unity's main thread *pulls* from it once per frame. Pulling avoids native callbacks into C#, which IL2CPP cannot marshal when they capture closures. It also keeps all Unity work on the main thread (AGENTS.md constraint 10).
  Links: [AndroidJavaObject](https://docs.unity3d.com/ScriptReference/AndroidJavaObject.html) · [AndroidJavaProxy](https://docs.unity3d.com/ScriptReference/AndroidJavaProxy.html)
- **Frame index → capture time.** Because the ring buffer counts total frames written, every chunk knows the frame index of its first sample. The `AudioTimestamp` line from task-01 turns that index into BOOTTIME nanoseconds. Gaps show up as jumps in frame index; drift shows up as the fitted slope differing from 1/48 000 s.
  Links: [AudioTimestamp](https://developer.android.com/reference/android/media/AudioTimestamp) · [Circular buffer](https://en.wikipedia.org/wiki/Circular_buffer)

## Context

- Contract: `../../timebase-replay/contracts/sensor-samples.md` defines `AudioChunk` (PCM, channel count, sample rate, first-sample timestamp) and `IAudioSource`. After `timebase-replay` merges, the code is the source of truth; follow its names.
- task-01's Java API: `start/stop`, ring buffer with total-frames counter, the fitted frame→BOOTTIME mapping, stats. This task may add Java methods for block reads (`readInto(float[] dst, long fromFrame)` or a direct-buffer variant). Coordinate in the Java files task-01 created; this task now owns them.
- Native bridge pattern: SCS-Unity-Project/AGENTS.md (C# interface + Editor stub + Android impl; `AndroidJavaObject` in `using`; `#if UNITY_ANDROID && !UNITY_EDITOR`).
- No allocations in `Update` (AGENTS.md constraint 10): preallocate arrays; one JNI call per frame for data, one occasionally for the mapping.
- The debug HUD from `foundations` `phase-2/task-04-logging-and-session-info` displays stats (effective rate, gaps, overruns, latency summary). Add lines through the `HudLines` registry in `SCS.Core` (ROADMAP section 3, convention 8); do not edit HUD internals.
- Pipeline events: `IEventSink` (in `SCS.Core`, from `timebase-replay` `phase-4/task-08-pipeline-event-log`; contract `../../timebase-replay/contracts/pipeline-events.md`). This block emits `audio/chunk_gap` (`capture_ns` = expected time of the missing samples, `missing_samples`). Emitting is cheap and allocation-free on the tick path (convention 1).
- `AudioChunk.discontinuity` is part of the frozen `sensor-samples` contract (set on the first chunk after a gap or route change), and the session-format audio index carries it, so replay reproduces it.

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
- Java block-read method(s) in the task-01 module
- Timestamp assignment per chunk, gap/overrun detection, stats
- Removal of the throwaway `ScsAudioProbe` (replaced by this source plus a small diagnostics component)
- KB doc `features/audio-pipeline.md` (first version)

### Out
- Resampling/VAD (tasks 03–04), recording (task-05)
- Any consumer wiring beyond a diagnostics display

## File Ownership

| File | Action | Notes |
|------|--------|-------|
| `SCS-Unity-Project/Assets/SCS/Android/Audio/GlassesAudioSource.cs` | create | Device implementation (`#if UNITY_ANDROID && !UNITY_EDITOR`) |
| `SCS-Unity-Project/Assets/SCS/Android/Audio/GlassesAudioSourceEditorStub.cs` | create | Editor stub: reports "unavailable in Editor", emits nothing |
| `SCS-Unity-Project/Assets/SCS/Android/Audio/AudioChunkAssembler.cs` | create | Pure logic: frame index + mapping → `AudioChunk` timestamps, gap detection (testable without Android) |
| `SCS-Unity-Project/Assets/SCS/Android/Audio/ScsAudioProbe.cs` | delete | Throwaway from task-01 (this task depends on task-01) |
| `SCS-Unity-Project/Assets/SCS/Android/Audio/AudioDiagnostics.cs` | create | Registers stats lines with `HudLines` (Core) and logs a low-rate stats line; stays in `SCS.Android`, so no `SCS.Runtime` reference |
| `SCS-Unity-Project/Assets/Plugins/Android/ScsAudio.androidlib/src/main/java/io/github/enscrypted/scs/audio/*.java` | modify | Block-read API (created by task-01, which this task depends on) |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Audio/AudioChunkAssemblerTests.cs` | create | EditMode tests |
| `docs/ai-knowledge/features/audio-pipeline.md` | create | KB doc (task-05, which depends on this task, extends it) |
| `RESEARCH.md` | modify | Sustained-run figures on task-01's evidence row (or a new row) |

If `AudioChunkAssembler` needs no engine types, put it in `SCS.Core` (`Assets/SCS/Core/Audio/`) instead and note it. Task-03 then has to avoid that file name.

### Do NOT Modify

- `SCS-Unity-Project/Assets/SCS/Core/Audio/Resampler*.cs`, `LevelMeter*.cs`, `EnergyVad*.cs` — tasks 03–04
- Contract types from `timebase-replay` (propose changes via `manage-contracts`/an adaptation, do not edit silently)
- HUD internals from `foundations`
- `SCS-Unity-Project/Assets/SCS/Core/Telemetry/**` — `timebase-replay` code; only call `IEventSink`

## Implementation Steps

Execution gates: [ROADMAP section 7](../../ROADMAP.md#7-how-blocks-are-executed-learning-mode).

### Step 1: Explain the data path
Draw the path reader thread → ring buffer → per-frame pull → `AudioChunk` → consumers. Compare two transfer options:
- (a) `readInto(float[])`, returning a Java array copied into a reused C# array;
- (b) a direct `ByteBuffer` allocated once, whose address C# reads with `AndroidJNI.GetDirectBufferAddress`.

Recommend (a) first for clarity; measure, then switch to (b) only if profiling shows the copy matters. Show how a per-frame chunk size follows from frame time (variable), and why that is fine for downstream consumers that buffer.

### Step 2: Pure assembler logic with tests first
Write `AudioChunkAssembler`: given `(firstFrameIndex, frameCount, mapping)` it produces the first-sample timestamp. It detects:
- gaps (next index ≠ previous end);
- overlaps;
- mapping updates (keeps continuity).

Write the EditMode tests first:
- contiguous blocks;
- a gap (the next chunk has `discontinuity = true` and exactly one `audio/chunk_gap` event with the right `missing_samples` reaches a recording test sink);
- a mapping slope ≠ nominal;
- the mapping updating mid-stream with no timestamp jump beyond the residual;
- the counter growing past 32 bits (use `long`).

Run `tools/unity/run-tests.sh EditMode`.

### Step 3: Java block read
Add `readInto(float[] dst, long fromFrame, int maxFrames)`, returning frames copied and the actual start index (older data may have been overwritten → gap). Add a cheap `getMapping(double[] out)`. Show the thread-safety reasoning.

### Step 4: `GlassesAudioSource`
`Start()` asks task-01's capture to start (after permission and XREAL session, per the `foundations` lifecycle). The per-frame `Update`/tick does one `readInto` call into a preallocated array, assembles the chunk, and raises or enqueues it per the contract. The mapping is refreshed at a low rate. `Stop()`, plus pause/resume handling. The Editor stub implements the same interface and reports unavailable. No allocations in the tick; prove it with the Profiler's GC Alloc column in a development build, or by reasoning plus a test that the tick path reuses buffers.

### Step 5: Diagnostics and events
Wire the assembler's gap output to `IEventSink` (`audio/chunk_gap`), using the sink the composition root provides (a null sink when none is set). `AudioDiagnostics` registers HUD lines through `HudLines` showing effective sample rate (frames per BOOTTIME second over a window), gap count, overrun count, latest mapping residual and capture-latency summary on the HUD, and logs a stats line at a low rate under `SCS.Audio`.

### Step 6: Device long run
Build, install (ask first) and launch. Run with the XREAL session and Eye capture active for an owner-chosen sustained duration. Record from logs (text only):
- effective rate vs 48 000;
- total gaps and overruns;
- residual summary;
- timestamp monotonicity checks;
- the longest main-thread frame time observed, and the ring capacity chosen to cover it (see Risks).

If gaps appear, tune buffer sizes and reader priority, and record each change. Plan kill criterion 2 applies if gaps persist.

### Step 7: KB doc
Write `docs/ai-knowledge/features/audio-pipeline.md`: architecture of the capture path, timestamp mapping, stats and what they mean, logcat lines, failure modes, D4. Run `check-kb-index`.

## Testing

- [ ] EditMode `AudioChunkAssemblerTests` (contiguous, gap with `discontinuity` and one `audio/chunk_gap` event, overlap, slope, mapping update, long counters) pass — results XML parsed, total > 0 (rung 2)
- [ ] Batchmode compile clean in Editor and Android build (rung 1)
- [ ] Device (rung 4): sustained run with XREAL session + Eye capture; zero unexplained gaps/overruns; effective rate and residual summary recorded in `status.md` Artifacts with constraint-2 metadata
- [ ] Test data: synthetic in EditMode; live audio on device, not saved
- [ ] Existing tests still pass
- [ ] `pre-commit-check` passes

## Documentation / KB Updates

- [ ] Create `docs/ai-knowledge/features/audio-pipeline.md`; run `check-kb-index`
- [ ] Update RESEARCH.md platform-evidence row from task-01 with the sustained-run figures (or a new row)

## Owner Review Checklist

- [ ] Tick path allocates nothing and makes one data JNI call per frame
- [ ] Timestamps come from the frame index plus mapping, never from `Time.realtimeSinceStartup` or call time
- [ ] Gaps are reported, not papered over (no zero-filling without a flag)
- [ ] The Editor stub compiles and behaves predictably in EditMode
- Questions you should be able to answer:
  - How does a chunk's first-sample timestamp get computed, end to end?
  - What does a gap look like in the frame indices, and what does the source do about it?
  - Why poll once per frame instead of letting Java call C# per buffer?
  - When would the direct `ByteBuffer` path be worth its complexity?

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
- Settled: `AudioChunk.discontinuity` is in the `sensor-samples` contract (set on the first chunk after a gap or route change). Also set the contract's `time_quality` field to indicate an `AudioTimestamp`-derived time vs arrival-time fallback.
- Risk: IL2CPP stripping of JNI targets. Mitigation: `[Preserve]`/`link.xml` per constraint 10; test in a release-config build too.
- Risk: the main thread drains once per frame, so a frame hitch (scene load, GC, shader compile) starves the pull and shows up as overruns in the Java ring buffer. Mitigation: the ring capacity must cover the worst main-thread hitch observed in the device long run (Step 6 records the longest frame time seen and the capacity chosen against it; a capacity choice, not a latency target). Alternative, recorded as a later option: let a worker thread (for example the resampler/ASR worker) drain the Java side instead of the main thread.

## Conflict Avoidance Notes

- Flat plan (ROADMAP section 3, convention 10): this task modifies task-01's Java files, deletes `ScsAudioProbe.cs` and edits `RESEARCH.md` after task-01 (dependency). task-05 later extends `audio-pipeline.md` and `RESEARCH.md`; it depends on this task, so they never run in parallel.
