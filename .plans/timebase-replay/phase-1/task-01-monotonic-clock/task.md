# Task: Monotonic clock abstraction

**Plan**: Timebase and sensor interfaces with record and replay (timebase-replay)
**Phase**: 1
**Task ID (phase-local)**: task-01
**Task Path**: phase-1/task-01-monotonic-clock
**Depends On**: None (plan `foundations` merged)
**Issue**: none
**Milestone**: [M0 Foundations](../../../ROADMAP.md#1-product-goal-and-milestones)
**Verification rung required**: 2 (EditMode tests), plus a rung 4 device log check
**Revisit before executing**: none

## Objective

Create one clock that every part of SCS uses to stamp samples: nanoseconds on Android's `CLOCK_BOOTTIME`, read cheaply from C# on the device, with an Editor implementation and a controllable test implementation.

## Why it matters

The product rule "all stages carry one monotonic capture timebase" (AGENTS.md constraint 5) starts here. Matching a word to a face means comparing an audio time with a frame time; if they come from different clocks, or from a clock that jumps (wall time), attribution is wrong in ways no test notices. Every later block stamps with this clock.

## Concepts you will learn

- **Clocks on Linux/Android.** A wall clock (`CLOCK_REALTIME`, `System.currentTimeMillis()`) can jump when the network or the user changes the time, so it must never order events. `CLOCK_MONOTONIC` only moves forward but stops while the device is suspended. `CLOCK_BOOTTIME` is monotonic *and* keeps counting through suspend; Android exposes it as `SystemClock.elapsedRealtimeNanos()`, and `AudioTimestamp` can report it directly. We pick `CLOCK_BOOTTIME` so audio timestamps need no conversion.
  - [clock_gettime(2) man page](https://man7.org/linux/man-pages/man2/clock_gettime.2.html)
  - [Android SystemClock](https://developer.android.com/reference/android/os/SystemClock)
  - [Android AudioTimestamp (TIMEBASE_BOOTTIME)](https://developer.android.com/reference/android/media/AudioTimestamp)
- **Unity's clocks are not capture clocks.** `Time.time` is scaled game time sampled once per frame; `Time.realtimeSinceStartup` is unscaled but still a different origin and resolution from the OS clocks that sensors use. They are fine for animation, not for stamping sensor data.
  - [Time.realtimeSinceStartup](https://docs.unity3d.com/ScriptReference/Time-realtimeSinceStartup.html)
  - [Time.time](https://docs.unity3d.com/ScriptReference/Time-time.html)
- **P/Invoke under IL2CPP.** C# can call a C function in a native library with `[DllImport]`. Under IL2CPP the call becomes a direct native call (no JNI hop), which makes it cheap enough to call per sample. On Android, `clock_gettime` lives in bionic's `libc`; the `timespec` struct on arm64 is two 64-bit fields (`tv_sec`, `tv_nsec`), which the C# struct must match exactly.
  - [Unity: native plug-ins](https://docs.unity3d.com/Manual/NativePlugins.html)
  - [.NET: Platform Invoke](https://learn.microsoft.com/en-us/dotnet/standard/native-interop/pinvoke)
  - [.NET: native interop best practices](https://learn.microsoft.com/en-us/dotnet/standard/native-interop/best-practices)
- **Dependency injection of time.** Code that reads "now" through an interface can be tested with a fake clock you advance by hand, which makes timing logic deterministic.
  - [.NET Stopwatch](https://learn.microsoft.com/en-us/dotnet/api/system.diagnostics.stopwatch)

## Context

- Roadmap section 2, rule 1 (one timebase), and the Decisions table in this plan's overview.
- `CLOCK_BOOTTIME` is chosen because it keeps counting through deep sleep and `AudioTimestamp` can report it directly (`TIMEBASE_BOOTTIME`), so audio needs no conversion. (The throwaway audio probe of 2026-12-24 also stamped with it; that probe is field-test history outside the repo, not RESEARCH.md evidence.)
- Assembly direction (ROADMAP section 2): `SCS.Core` references nothing; `SCS.Android`, `SCS.XREAL` and `SCS.Replay` reference `SCS.Core` only; `SCS.Runtime` is the composition root. Every assembly therefore gets "now" from `SCS.Core`: the platform clock (`BootTimeSource`, a plain P/Invoke with no UnityEngine dependency) and the process-wide holder `ScsTime` live in Core; `ScsClock` in Runtime only logs the choice at startup and runs the dev-build cross-check that needs `AndroidJavaClass`. Sources in other assemblies take an `ITimeSource` through their constructor (default `ScsTime.Source`), which keeps them testable with `ManualTimeSource`.
- `foundations` created `SCS.Core` (engine-free, `noEngineReferences: true`), `SCS.Android` (Android + Editor platforms), `SCS.Runtime`, the EditMode/PlayMode test assemblies, `ScsLog`, and `tools/unity/run-tests.sh`. Read those files before starting; this block adds to them.
- Native bridge pattern: C# interface + Editor stub + Android implementation (`SCS-Unity-Project/AGENTS.md`). Platform code behind `#if UNITY_ANDROID && !UNITY_EDITOR` (constraint 8).

## Before You Start

- [ ] Every task in `Depends On` is merged (plan `foundations` merged to master; this plan's branch cut from master)
- [ ] This task's `status.md` is not already `in-progress` or `complete`
- [ ] Read: ROADMAP sections 2 and 7; `SCS-Unity-Project/AGENTS.md`; `docs/ai-knowledge/development/headless-verification.md`; the `foundations` KB docs it created (build/deploy, logging)
- [ ] Confirm the Editor is closed before batchmode runs (`SCS-Unity-Project/Temp/UnityLockfile` absent)

## Scope

### In
- `ITimeSource` (`long NowNs { get; }`, plus a `Name`/description for logs)
- `StopwatchTimeSource` (Editor and fallback), `ManualTimeSource` (tests), `BootTimeSource` via `clock_gettime(CLOCK_BOOTTIME)` (P/Invoke compiled only under `UNITY_ANDROID && !UNITY_EDITOR`; platform defines apply to engine-free assemblies too)
- `ScsTime` in Core: the process-wide `ITimeSource` (`ScsTime.Source`), defaulting to `BootTimeSource` on an Android device and `StopwatchTimeSource` elsewhere; tests may swap it and must restore it
- `ScsClock` in Runtime: logs the active source at startup through `ScsLog`
- A dev-build startup check that samples the P/Invoke clock and `SystemClock.elapsedRealtimeNanos()` back to back and logs the difference distribution
- KB doc `docs/ai-knowledge/architecture/timebase.md` (new)

### Out
- Mapping other clocks (XREAL, audio) — task-03 (`ClockMapper`)
- Sample types — task-02

## File Ownership

| File | Action | Notes |
|------|--------|-------|
| `SCS-Unity-Project/Assets/SCS/Core/Time/ITimeSource.cs` | create | Interface, ns `long` |
| `SCS-Unity-Project/Assets/SCS/Core/Time/StopwatchTimeSource.cs` | create | `Stopwatch.GetTimestamp` → ns, overflow-safe |
| `SCS-Unity-Project/Assets/SCS/Core/Time/ManualTimeSource.cs` | create | `Set`, `Advance` |
| `SCS-Unity-Project/Assets/SCS/Core/Time/TimeUnits.cs` | create | ns/ms/s helpers, no magic numbers |
| `SCS-Unity-Project/Assets/SCS/Core/Time/BootTimeSource.cs` | create | P/Invoke on device; outside a device build the type reports itself unavailable and `ScsTime` never selects it |
| `SCS-Unity-Project/Assets/SCS/Core/Time/ScsTime.cs` | create | Process-wide `ITimeSource` holder with platform default |
| `SCS-Unity-Project/Assets/SCS/Runtime/Time/ScsClock.cs` | create | Startup log of the active source; dev-build comparison with `SystemClock.elapsedRealtimeNanos()`; JNI fallback installer; self-installs via `[RuntimeInitializeOnLoadMethod(BeforeSceneLoad)]` (ROADMAP convention 7) |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Time/TimeSourceTests.cs` | create | |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/SCS.Tests.EditMode.asmdef` | modify | add a `SCS.Runtime` reference only if `foundations` `phase-2/task-04-logging-and-session-info` has not already added it (needed for the `ScsClock` test) |
| `docs/ai-knowledge/architecture/timebase.md` | create | KB doc |
| `docs/ai-knowledge/README.md` | modify | Index row (via `check-kb-index`) |

Folders get their `.meta` from an import (constraint 6).

### Do NOT Modify

- `SCS-Unity-Project/Assets/SCS/Core/Sensors/`, `Core/Buffers/` — owned by phase-1/task-02-sample-types-and-buffers
- `ProjectSettings/*`, `Packages/manifest.json` — no changes needed
- `foundations` files other than the EditMode test asmdef reference listed above (record any other asmdef edit in Adaptations)
- `SCS-Unity-Project/Assets/SCS/Android/` — not needed: the clock lives in Core so `SCS.XREAL` and `SCS.Replay` can use it without referencing `SCS.Android`

## Implementation Steps

### Step 1: Explain the clocks and choose one
Explain wall vs monotonic vs boottime clocks and Unity's frame clocks, using the concept links. Show (in a short table) which clock each sensor in SCS reports or will be mapped from: Eye frames (unknown, task-03), XREAL pose (unknown, task-03), `AudioRecord` (`AudioTimestamp` can report BOOTTIME), Unity frame time (not a capture clock). Alternatives rejected: `CLOCK_MONOTONIC` (stops in suspend and is not `AudioTimestamp`'s BOOTTIME option), `Time.realtimeSinceStartup` (float/double seconds, own origin), wall clock (jumps).

### Step 2: `ITimeSource`, `TimeUnits`, `ManualTimeSource`
Write the interface and the test fake first. Explain why `long` nanoseconds (no float rounding; about 292 years of range) and why the interface is tiny. Show the EditMode tests for `ManualTimeSource` (advance, set, never negative).

### Step 3: `StopwatchTimeSource`
Implement with `Stopwatch.GetTimestamp()` and `Stopwatch.Frequency`, converting to ns without overflow (split seconds and remainder rather than multiplying ticks by 1e9). Explain the overflow trap with numbers from `long.MaxValue`. Tests: monotonic over many calls; conversion correctness on crafted tick values (factor the conversion into a pure static method so it is testable).

### Step 4: `BootTimeSource` (P/Invoke)
Show the `timespec` struct (`[StructLayout(LayoutKind.Sequential)]`, two `long` fields for arm64) and the `[DllImport("libc")] static extern int clock_gettime(int clockId, out Timespec ts)` declaration, with `CLOCK_BOOTTIME` as a named constant (value from the Linux headers; cite the man page, do not hard-code without a comment). Guard with `#if UNITY_ANDROID && !UNITY_EDITOR`; elsewhere the type compiles to a stub reporting "unavailable". It lives in `SCS.Core` (P/Invoke needs no UnityEngine reference), so `SCS.XREAL`, `SCS.Android` and `SCS.Replay` can stamp samples without referencing `SCS.Runtime` (ROADMAP section 2). Explain why P/Invoke beats a JNI call to `SystemClock` per sample (no JNI transition, no Java objects). Alternative kept as fallback: `AndroidJavaClass("android.os.SystemClock").CallStatic<long>("elapsedRealtimeNanos")` if the P/Invoke fails at startup: `ScsClock` (Runtime, which may use `AndroidJavaClass`) installs a JNI-backed source into `ScsTime` and logs loudly. Note the IL2CPP preservation rule (constraint 10): extern methods are kept, but add `[Preserve]`/`link.xml` only if a build strips something — verify, do not guess.

### Step 5: `ScsTime`, `ScsClock` and the dev-build check
`ScsTime.Source` defaults to `BootTimeSource` on a device build and `StopwatchTimeSource` elsewhere (falling back to the JNI route only if the P/Invoke check fails, see Kill Criteria). Explain why a process-wide holder in Core plus constructor injection in sources is the compromise: one clock for the whole app, while every consumer can still be tested with `ManualTimeSource`. `ScsClock` (Runtime) logs the active source at startup through `ScsLog`; it installs itself with a `[RuntimeInitializeOnLoadMethod(RuntimeInitializeLoadType.BeforeSceneLoad)]` static method (ROADMAP convention 7), so no scene object or contributor is needed and the clock is chosen before any source starts. In Development Builds only, sample both the P/Invoke clock and `elapsedRealtimeNanos()` N times back to back (N a named constant) and log min/median/max of the difference, so the owner can see they are the same clock. Explain that this is a sanity check, not a measurement for the docs. Keep it out of `Update`.

### Step 6: KB doc
Write `docs/ai-knowledge/architecture/timebase.md`: the rule (BOOTTIME ns everywhere), how to get "now" (`ScsTime.Source.NowNs`, or the `ITimeSource` a component was constructed with), forbidden clocks, and a placeholder section "Mapping other clocks" that task-03 fills. Run `check-kb-index`.

## Testing

- [ ] EditMode: `ManualTimeSource`, tick→ns conversion (including large tick values), `StopwatchTimeSource` monotonic, `ScsTime` selects `StopwatchTimeSource` in the Editor and can be swapped and restored by a test — `tools/unity/run-tests.sh EditMode`, XML parsed (total > 0, failed = 0)
- [ ] Rung 1: batchmode compile of both the Editor and an Android player build (the `#if` branches both compile) using the `foundations` build script
- [ ] Rung 4: dev build on the S25; `adb logcat -s Unity` shows the active clock name and the back-to-back difference summary (owner OK before install)
- [ ] Existing tests still pass; `pre-commit-check` passes
- Test data: none (synthetic values only)

## Documentation / KB Updates

- [ ] Create `docs/ai-knowledge/architecture/timebase.md`; run `check-kb-index`
- [ ] No root doc changes needed (TECHNICAL_DESIGN already requires one monotonic clock)

## Owner Review Checklist

- [ ] The C# `timespec` layout matches arm64 (two 64-bit fields) and the clock id constant is documented
- [ ] No code path stamps with `Time.time`, `DateTime.Now` or `realtimeSinceStartup`
- [ ] The device log shows `BootTimeSource` active and a back-to-back difference consistent with "same clock" (small and stable; numbers stay in the log, not in docs)
- Questions you should be able to answer:
  - Why BOOTTIME rather than MONOTONIC for SCS?
  - What happens to a `float` seconds timestamp after the app has been up for a day, and why does that matter?
  - Why is P/Invoke cheaper than JNI for this call, and what is the fallback if it fails?
  - How would you test code that waits 500 ms without waiting 500 ms?

## Completion Criteria

- [ ] All files above exist; EditMode tests pass with parsed results
- [ ] Android player build compiles; device log shows the P/Invoke clock active and the comparison summary
- [ ] KB doc written and indexed
- [ ] Changes committed on `task/timebase-replay/phase-1/task-01-monotonic-clock` (owner approved the commit)
- [ ] `status.md` updated

## Kill Criteria
- If `clock_gettime` via P/Invoke is unavailable or returns a different clock from `elapsedRealtimeNanos()` on the S25 (differences not small and stable in the dev-build check), switch the device implementation to the JNI fallback (cache the `AndroidJavaClass`), record the adaptation, and measure its call cost before task-05 relies on it.

## Risks, Open Questions, Decisions Needed

- Library name resolution: `"libc"` vs `"c"` under IL2CPP on Android — provisional: `"libc"`, verified by the device run; adapt if the build or runtime fails.
- Editor P/Invoke on macOS would hit a different libc — the stub avoids this by never calling it in the Editor.
- No owner decision needed before starting.

## Conflict Avoidance Notes

- task-02 runs in the same phase and creates `Core/Sensors/` and `Core/Buffers/`; it does not depend on this block's files. If task-02 needs `ITimeSource` for tests, it uses its own local fake until this block merges.
