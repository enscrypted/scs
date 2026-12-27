# Task: Sample types, source interfaces, timed ring buffers

**Plan**: Timebase and sensor interfaces with record and replay (timebase-replay)
**Phase**: 1
**Task ID (phase-local)**: task-02
**Task Path**: phase-1/task-02-sample-types-and-buffers
**Depends On**: None (plan `foundations` merged)
**Issue**: none
**Milestone**: [M0 Foundations](../../../ROADMAP.md#1-product-goal-and-milestones)
**Verification rung required**: 2
**Revisit before executing**: none

## Objective

Define the in-memory shapes of camera frames, audio chunks and head poses, the pull/drain interfaces every sensor source implements, pooled buffers so steady-state capture allocates nothing, a time-indexed ring buffer, and pose interpolation at an arbitrary time.

## Why it matters

These types are the seam between "where data comes from" (glasses or a recording) and "what we do with it" (speech, vision, anchoring). If logic code only sees these interfaces, every later block can be tested in the Editor by replaying sessions. Interpolating the head pose at a frame's capture time is what keeps captions on a moving person instead of where they were a frame ago.

## Concepts you will learn

- **Interfaces as seams for testing.** Code that depends on `IFrameSource` rather than on the XREAL SDK can be given a replay or fake source in tests. The interface is the contract; implementations are swappable.
- **Pull/drain vs callbacks.** Instead of the source calling our code on its own thread (callbacks), the consumer *drains* queued samples when it is ready. This avoids threading bugs in consumer code and IL2CPP's restriction on closure-capturing native callbacks.
  - [Producer–consumer problem](https://en.wikipedia.org/wiki/Producer%E2%80%93consumer_problem)
  - [Unity: scripting restrictions (IL2CPP)](https://docs.unity3d.com/Manual/ScriptingRestrictions.html)
- **Pooling and the garbage collector.** Allocating a new `byte[]` per frame makes the GC run often, which shows up as frame hitches in the glasses. Renting buffers from a pool and returning them keeps steady state allocation-free (AGENTS.md constraint 10).
  - [.NET ArrayPool<T>](https://learn.microsoft.com/en-us/dotnet/api/system.buffers.arraypool-1)
- **Ring buffers indexed by time.** A fixed-size circular buffer keeps the last N samples; a binary search over timestamps finds the samples around a query time.
  - [Circular buffer](https://en.wikipedia.org/wiki/Circular_buffer)
- **Interpolating poses.** Position interpolates linearly; rotation needs spherical linear interpolation (slerp) on unit quaternions, taking the shorter arc (flip the sign of one quaternion if their dot product is negative). Extrapolating beyond the newest sample is risky and must be limited.
  - [Slerp](https://en.wikipedia.org/wiki/Slerp)
  - [System.Numerics.Quaternion.Slerp](https://learn.microsoft.com/en-us/dotnet/api/system.numerics.quaternion.slerp)
- **YUV frame layout.** Cameras deliver luma (Y) at full resolution and chroma (U, V) at quarter resolution (I420/YUV_420_888); each plane has a row stride that can exceed its width.
  - [Android ImageFormat (YUV_420_888)](https://developer.android.com/reference/android/graphics/ImageFormat)
  - [YCbCr](https://en.wikipedia.org/wiki/YCbCr)

## Context

- Contract: [`contracts/sensor-samples.md`](../../contracts/sensor-samples.md) (draft). This block implements it, resolves all four of its Open Questions (1 and 2 here; 3 and 4 are already settled in the contract by the planning review: no pose on `FrameSample`, add later through the change protocol if needed; `discontinuity` flag on `AudioChunk`: yes), and freezes it with `manage-contracts` (every consuming task in this plan listed under Reviewed by; later plans reference the merged code).
- `SCS.Core` is engine-free: use `System.Numerics.Vector3`/`Quaternion`, not `UnityEngine` types. Conversions to Unity types live in Runtime/XREAL assemblies (task-05).
- Unity world axes are left-handed with Y up; document that `PoseSample` uses Unity's axes so no conversion happens between XREAL/Unity and Core.

## Before You Start

- [ ] Plan `foundations` merged; this plan's branch cut from master
- [ ] This task's `status.md` is not already `in-progress` or `complete`
- [ ] Read: the `sensor-samples` contract; ROADMAP section 2; `SCS-Unity-Project/AGENTS.md`

## Scope

### In
- `FrameSample`, `FramePlane`, `FrameFormat`, `AudioChunk` (including the `Discontinuity` flag), `PoseSample`, quality enums, `TrackingState`
- `ISampleSource<T>` plus `IFrameSource`, `IAudioSource`, `IPoseSource`
- `BufferPool` (byte and float arrays by size class) with rent/return accounting
- `TimedRingBuffer<T>` (fixed capacity, push, find bracketing samples for time t, oldest/newest)
- `PoseInterpolator` (lerp + shortest-arc slerp, clamp, maximum extrapolation window as a parameter)
- `FakeFrameSource`/`FakeAudioSource`/`FakePoseSource` in the test assembly for later tests

### Out
- Real sources (task-05 device, task-06 replay, `audio-capture` `task-02-audio-source-bridge`)
- Session files (task-04)

## File Ownership

| File | Action | Notes |
|------|--------|-------|
| `SCS-Unity-Project/Assets/SCS/Core/Sensors/FrameSample.cs` | create | incl. `FramePlane`, `FrameFormat` |
| `SCS-Unity-Project/Assets/SCS/Core/Sensors/AudioChunk.cs` | create | |
| `SCS-Unity-Project/Assets/SCS/Core/Sensors/PoseSample.cs` | create | incl. `TrackingState`, quality enum |
| `SCS-Unity-Project/Assets/SCS/Core/Sensors/ISampleSource.cs` | create | plus the three typed interfaces |
| `SCS-Unity-Project/Assets/SCS/Core/Buffers/BufferPool.cs` | create | |
| `SCS-Unity-Project/Assets/SCS/Core/Buffers/TimedRingBuffer.cs` | create | |
| `SCS-Unity-Project/Assets/SCS/Core/Sensors/PoseInterpolator.cs` | create | |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Sensors/*.cs` | create | tests and fakes |
| `.plans/timebase-replay/contracts/sensor-samples.md` | modify | resolve open questions, Change Log, freeze |
| `docs/ai-knowledge/architecture/sensor-samples.md` | create | KB doc for this block (links to task-01's `timebase.md`) |

### Do NOT Modify

- `SCS-Unity-Project/Assets/SCS/Core/Time/*`, `Assets/SCS/Runtime/Time/*`, `Tests/EditMode/SCS.Tests.EditMode.asmdef` — owned by phase-1/task-01-monotonic-clock in this phase
- XREAL, Runtime or Replay code — later tasks

## Implementation Steps

### Step 0: Compile check for `System.Numerics` in an engine-free assembly
Before anything else, add a throwaway type using `System.Numerics.Vector3`/`Quaternion` to `SCS.Core` (`noEngineReferences: true`, .NET Standard 2.1) and run a rung-1 batchmode compile for the Editor and an Android (IL2CPP) player build. Expected to work (they are part of .NET Standard 2.1), but it is unverified in this project. If either build fails, fall back to small own structs (`Vec3`, `Quat`) in `Core/Sensors/` with the same fields, record the adaptation, and amend the contract's notation note. Remove the throwaway type once the real types exist.

### Step 1: Walk through the contract
Explain each field of the three sample types and why it exists (capture vs read time, quality flags, sequence for drop detection, strides). Decide contract Open Question 1 (structs vs pooled classes): show the trade-off (struct copies of plane arrays vs class allocation once per pool slot) and pick; record it in the contract Change Log. Decide Open Question 2 (keep `RGB24` in the enum or not). Walk the owner through the two answers the planning review already settled (no pose on `FrameSample`; the `discontinuity` flag on `AudioChunk`, which `audio-capture` `task-02-audio-source-bridge` sets on route changes and gaps) so the contract can be frozen with no open questions.

### Step 2: Sample types
Write the types. No Unity references; `System.Numerics` only. Show how the I420 plane sizes follow from width/height (Y = w×h, U and V = (w/2)×(h/2) when even) and where strides come in.

### Step 3: `BufferPool`
Implement rent/return by size class with outstanding-count accounting (so tests can assert that every rented buffer came back). Explain why not `ArrayPool<T>.Shared` directly (no accounting, may hand out larger arrays than asked — acceptable but makes `length` bookkeeping essential); choose and justify.

### Step 4: `ISampleSource<T>` and fakes
Write the interfaces and simple fake sources (scripted timestamps, a configurable drop pattern). Tests show `drain` honouring `max`, `droppedCount` and sequence gaps, and `release` returning buffers.

### Step 5: `TimedRingBuffer<T>`
Implement push (overwrite oldest when full), `TryGetBracket(t, out before, out after)` by binary search over the circular index, and oldest/newest accessors. Tests: empty, one element, exactly full, wraparound, t before oldest, t after newest, duplicate timestamps.

### Step 6: `PoseInterpolator`
Implement position lerp and shortest-arc slerp; clamp inside the bracket; allow extrapolation only up to a maximum window passed in by the caller (no hidden constant), returning a "not available" result beyond it. Tests: midpoint, endpoints, hemisphere flip (q and -q), extrapolation limit, renormalization.

### Step 7: Allocation checks and contract freeze
Add tests asserting `drain`/`release`/`TryGetBracket` do not allocate in steady state (Unity Test Framework's `Is.Not.AllocatingGCMemory()` constraint, if it works in the EditMode assembly; otherwise a GC-count check around a loop). Update the contract (resolved questions, Change Log) and freeze it with `manage-contracts` once task-05/06/07 are listed as reviewers-by-plan (attended: confirm with the owner).

## Testing

- [ ] EditMode tests listed in steps 3–7 — `tools/unity/run-tests.sh EditMode`, XML parsed (total > 0, failed = 0)
- [ ] Rung 1 compile clean (Editor and Android player; Step 0 and at the end)
- [ ] Existing tests still pass; `pre-commit-check` passes
- Test data: synthetic values only

## Documentation / KB Updates

- [ ] Create `docs/ai-knowledge/architecture/sensor-samples.md` (sample types, source drain/release semantics, ring buffers, pose interpolation) with a link to `timebase.md`; this block never edits `timebase.md`, which task-01 owns in this phase (ROADMAP convention 10). Run `check-kb-index`
- [ ] Contract updated and frozen

## Owner Review Checklist

- [ ] Types match the contract; no `UnityEngine` reference in `SCS.Core`
- [ ] Every rented buffer is returned in tests; drop accounting is tested
- [ ] Slerp takes the shortest arc; extrapolation is bounded by a caller parameter
- Questions you should be able to answer:
  - Why do frames carry both `captureTimeNs` and `sourceTimestamp`?
  - What goes wrong if a consumer keeps a `FrameSample` after calling `release`?
  - Why does slerp need the sign check on the quaternion dot product?
  - Why is a pull/drain interface safer than native callbacks under IL2CPP?

## Completion Criteria

- [ ] Types, interfaces, pool, ring buffer and interpolator implemented with passing EditMode tests (parsed XML)
- [ ] Steady-state allocation tests pass (or a documented GC-count alternative)
- [ ] `System.Numerics` compile check done (or own-struct fallback recorded)
- [ ] `sensor-samples` contract open questions 1–2 resolved (3–4 were settled at planning), Open Questions section empty, contract frozen
- [ ] Changes committed on `task/timebase-replay/phase-1/task-02-sample-types-and-buffers` (owner approved)
- [ ] `status.md` updated

## Risks, Open Questions, Decisions Needed

- Head pose on `FrameSample`: settled "no" at planning. If task-03 later shows consumers need `GetHeadPoseAtTime` results attached to frames, add an optional field through the contract change protocol (`manage-contracts`), not by editing the frozen type.
- `Discontinuity` on `AudioChunk`: settled "yes" at planning; the session-format audio index carries the same column so replay stays byte- and flag-identical.
- `System.Numerics` under IL2CPP in a `noEngineReferences` assembly is assumed, not verified — Step 0 checks it first.
- No owner decision needed before starting.

## Conflict Avoidance Notes

- task-01 runs in parallel and owns `Core/Time/`. This block stores timestamps as `long` and does not need `ITimeSource`.
