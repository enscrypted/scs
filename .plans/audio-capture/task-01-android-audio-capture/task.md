# Task: Android `AudioRecord` capture on the glasses input with BOOTTIME timestamps

**Plan**: Audio pipeline (audio-capture)
**Phase**: —
**Task ID (phase-local)**: task-01
**Task Path**: task-01-android-audio-capture
**Depends On**: None within this plan (requires plans `foundations` and `timebase-replay` merged into `master`)
**Issue**: none
**Milestone**: M1 — one speaker, quiet room ([roadmap section 1](../../ROADMAP.md#1-product-goal-and-milestones))
**Verification rung required**: 4 (device build installs over wireless adb, launches, `adb logcat` shows the evidence below)
**Revisit before executing**: none

## Objective

Build `ScsAudio.androidlib`, a small Java Android library that opens the XREAL glasses' USB microphone input with `AudioRecord`, reads it on its own thread into a ring buffer, and maps frame positions to `CLOCK_BOOTTIME` with `AudioRecord.getTimestamp(…, AudioTimestamp.TIMEBASE_BOOTTIME)`. It logs everything needed to trust the stream: device, preset, format, attached effects, routing changes, timestamps and overruns. A minimal C# start/stop hook writes stats to the log; the full C# source comes in task-02.

## Why it matters

Speaker association matches *when* someone spoke (audio) against *whose* mouth moved at that time (Eye frames). That needs every audio sample on the same clock as the frames (roadmap section 2, rule 1). The SDK's `XREALAudioCapture` provides no timestamp, so this block decides capture path D4 with device evidence. It is the first link of the M1 audio chain.

## Concepts you will learn

- **The Android audio input stack.** An app's `AudioRecord` talks to the audio server (AudioFlinger and the audio policy), which picks an input device and a hardware path. Pre-processing effects (noise suppression, AGC, echo cancellation) may sit in between, depending on the *input preset* (audio source) you ask for. What you request is not always what you get, so a capture path has to log what was actually granted.
  Links: [Android audio architecture](https://source.android.com/docs/core/audio) · [AudioRecordingConfiguration](https://developer.android.com/reference/android/media/AudioRecordingConfiguration)
- **USB audio class devices.** The glasses expose their microphones as a standard USB audio input ("USB-Audio - XREAL One Pro", type USB_HEADSET, 2 ch, 48 kHz only, float/32-bit; RESEARCH.md). Android's USB host audio support presents it as an `AudioDeviceInfo` you can select with `AudioRecord.setPreferredDevice`.
  Links: [Android USB digital audio](https://source.android.com/docs/core/audio/usb) · [AudioDeviceInfo](https://developer.android.com/reference/android/media/AudioDeviceInfo) · [AudioManager.getDevices](https://developer.android.com/reference/android/media/AudioManager)
- **AudioRecord buffers and overruns.** `AudioRecord` has an internal buffer. If your reader does not call `read()` often enough, the buffer fills and samples are lost (an overrun). You size the buffer from `getMinBufferSize` plus headroom, and read on a dedicated thread with blocking reads. Overrun counts are evidence to log, not to hide.
  Links: [AudioRecord](https://developer.android.com/reference/android/media/AudioRecord) · [AudioRecord.Builder](https://developer.android.com/reference/android/media/AudioRecord.Builder) · [Android audio latency](https://source.android.com/docs/core/audio/latency)
- **Input presets and effects.** `MediaRecorder.AudioSource` values (`MIC`, `VOICE_RECOGNITION`, `UNPROCESSED`, …) ask the platform for different processing. `UNPROCESSED` is meant to bypass processing where the device supports it (`AudioManager.PROPERTY_SUPPORT_AUDIO_SOURCE_UNPROCESSED`). `VOICE_RECOGNITION` is the conventional choice for ASR. Effects such as `NoiseSuppressor` can be queried for the session.
  Links: [MediaRecorder.AudioSource](https://developer.android.com/reference/android/media/MediaRecorder.AudioSource) · [NoiseSuppressor](https://developer.android.com/reference/android/media/audiofx/NoiseSuppressor)
- **AudioTimestamp.** `getTimestamp` returns a pair: a frame position and the time that frame passed the input, on the clock you choose (`TIMEBASE_MONOTONIC` or `TIMEBASE_BOOTTIME`). Two or more pairs give a line (frames → nanoseconds), so any sample's capture time is interpolated instead of guessed from when `read()` returned. `CLOCK_BOOTTIME` equals `SystemClock.elapsedRealtimeNanos()`, the SCS timebase.
  Links: [AudioTimestamp](https://developer.android.com/reference/android/media/AudioTimestamp) · [SystemClock](https://developer.android.com/reference/android/os/SystemClock)

## Context

- RESEARCH.md platform evidence (2026-12-24): the glasses mic is an Android USB audio input. `XREALAudioCapture` (mic-only) records from it as 16-bit stereo; its constants (2 ch / 48 kHz / 2 bytes) describe the *requested* encoder config. Its `OnAudioData(IntPtr, uint)` fires on a native thread with **no timestamp**, and capture is started from the render thread. The two channels are identical for speech.
- The pattern for an Android library plug-in is `SCS-Unity-Project/Assets/Plugins/Android/ScsGlassesNet.androidlib/`: own `AndroidManifest.xml` and `build.gradle`, so Unity's main manifest stays generated ([Unity: create an Android Library plug-in](https://docs.unity.com/en-us/engine/6000.0/manual/platform-specific/android/developing/plugins-for/plugin-types/aarplugins/library-plugin-create)). Package namespace: `io.github.enscrypted.scs.audio`.
- RECORD_AUDIO uses the `foundations` `phase-3/task-05-permissions-and-lifecycle` permission API: **declare** it with a one-line addition to `XrealSettingsSetup.ManifestPermissions` (the single manifest list; call the edit out) and **register the need** with `PermissionRequirements.Register("android.permission.RECORD_AUDIO", order, reason, requiredForRunning)` (`SCS.Core`), so the gate (`IPermissionGate`, implemented by `PermissionGate` in `SCS.Android`) requests it after CAMERA and later plans never edit its state machine. The registration lives in this task's `AudioPermissionRegistration.cs` in `SCS.Android` (references `SCS.Core` only; ROADMAP section 2). Do not request the permission directly.
- The timebase (`ITimeSource`, BOOTTIME ns) and the `AudioChunk`/`IAudioSource` shapes come from `timebase-replay` (contract `../../timebase-replay/contracts/sensor-samples.md`). This task does not implement `IAudioSource`; task-02 does.
- The log facade (`ScsLog`) and the `HudLines` registry (in `SCS.Core`) come from `foundations` `phase-2/task-04-logging-and-session-info`. Use the facade's tag/level rules (no audio content in logs).
- The Android 17 network binding (`ScsGlassesNet`) and the XREAL session must keep working. Capture runs **while** the XREAL session and Eye capture run.
- Native bridge rules: SCS-Unity-Project/AGENTS.md (C# interface + Editor stub + Android impl; `AndroidJavaObject` in `using`; no closure-capturing native callbacks under IL2CPP; prefer polling).

## Before You Start

- [ ] Every task in `Depends On` is `complete` or `adapted` with review `passed` or `waived` on the plan branch (merged); `foundations` and `timebase-replay` PRs merged into `master`
- [ ] This task's `status.md` is not already `in-progress` or `complete` (if it is, investigate first)
- [ ] Read the referenced docs and contracts:
  - `../../ROADMAP.md` sections 2 and 7
  - `../../timebase-replay/contracts/sensor-samples.md` (or the merged code + its KB doc)
  - `docs/ai-knowledge/development/device-debugging.md` (wireless adb, logcat, launch)
  - RESEARCH.md rows on the glasses microphone and `XREALAudioCapture`
- [ ] Hardware: S25 + glasses + patched Control Glasses as in DEV_SETUP 8a; wireless adb connected
- [ ] Owner sets, **before measuring**, the bound for "timestamp mapping residual stays bounded" (kill criterion 1), and it is written into `status.md`

## Scope

### In
- Java library: device discovery, `AudioRecord.Builder` with preferred device, preset/format negotiation with fallbacks, reader thread, ring buffer, `getTimestamp` sampling, routing listener, stats, logging (tag `SCS.Audio`)
- A minimal C# hook (`ScsAudioProbe` in `SCS.Android`) that starts/stops capture and logs the stats every few seconds. Throwaway-simple; task-02 replaces it with the real source
- A device run proving D4

### Out
- `IAudioSource` implementation, chunk timestamps in C#, gap detection in C# (task-02)
- Resampling, VAD (tasks 03–04), recording (task-05)
- Noise processing choices for loud halls (roadmap `noisy-audio`)
- Any change to `ScsGlassesNet.androidlib`

## File Ownership

| File | Action | Notes |
|------|--------|-------|
| `SCS-Unity-Project/Assets/Plugins/Android/ScsAudio.androidlib/build.gradle` | create | Mirror ScsGlassesNet's; no extra dependencies |
| `SCS-Unity-Project/Assets/Plugins/Android/ScsAudio.androidlib/src/main/AndroidManifest.xml` | create | No permissions (RECORD_AUDIO is declared through `XrealSettingsSetup.ManifestPermissions`) |
| `SCS-Unity-Project/Assets/SCS/XREAL/Editor/XrealSettingsSetup.cs` | modify | One-line addition of `RECORD_AUDIO` to `ManifestPermissions` (foundations' single manifest list); called out in the report |
| `SCS-Unity-Project/Assets/Plugins/Android/ScsAudio.androidlib/src/main/java/io/github/enscrypted/scs/audio/GlassesAudioCapture.java` | create | Capture + reader thread + timestamp sampling |
| `SCS-Unity-Project/Assets/Plugins/Android/ScsAudio.androidlib/src/main/java/io/github/enscrypted/scs/audio/PcmRingBuffer.java` | create | Fixed-size float ring buffer with frame counters |
| `SCS-Unity-Project/Assets/SCS/Android/Audio/ScsAudioProbe.cs` | create | Minimal start/stop + stats logging (deleted by task-02, which depends on this task) |
| `SCS-Unity-Project/Assets/SCS/Android/Audio/AudioPermissionRegistration.cs` | create | Calls `PermissionRequirements.Register(...)` for RECORD_AUDIO at startup (`[RuntimeInitializeOnLoadMethod]`); Editor stub path is a no-op |
| `.meta` files for the above | created by import | Never hand-written (constraint 6) |
| `RESEARCH.md` | modify | Platform-evidence row with what this run observed (later also edited by task-02 and task-05, which depend on this task) |
| `TECHNICAL_DESIGN.md` | modify | D4 outcome in the audio section (task-05 may add a timebase note later) |
| `docs/ai-knowledge/development/device-debugging.md` | modify | `SCS.Audio` tag and key log lines |

### Do NOT Modify

- `SCS-Unity-Project/Assets/Plugins/Android/ScsGlassesNet.androidlib/**` — network binding; out of scope
- `SCS-Unity-Project/Assets/SCS/Core/**` — owned by tasks 03–04 and `timebase-replay`
- `SCS-Unity-Project/Assets/SCS/Android/Permissions/PermissionGate.cs`, `SCS-Unity-Project/Assets/SCS/Core/Permissions/*` — `foundations` code; only call `PermissionRequirements.Register`
- `SCS-Unity-Project/Packages/com.xreal.xr/**` — vendor, never edited
- `ProjectSettings/*` — no settings changes expected; if one is needed, stop and ask (AGENTS.md "Things to avoid" 3)

## Implementation Steps

Execution gates: [ROADMAP section 7](../../ROADMAP.md#7-how-blocks-are-executed-learning-mode). Each step below is one reviewable chunk.

### Step 1: Explain the plan and decide what "good" looks like
Explain the concepts above and the D4 reasoning, both from the Context section: no timestamp and native-thread callbacks in `XREALAudioCapture`, versus `getTimestamp` on our own `AudioRecord`. Rejected alternatives:
- AAudio/Oboe in C++: lower latency, but adds a native toolchain and `libc++_shared.so` handling before we know we need it.
- `XREALAudioCapture` with arrival-time stamps: kept as the fallback.

Agree with the owner on the residual bound for kill criterion 1 and record it in `status.md`.

### Step 2: Library skeleton
Create the `.androidlib` with `build.gradle` and its (permission-free) manifest, add `RECORD_AUDIO` to `XrealSettingsSetup.ManifestPermissions`, plus an empty `GlassesAudioCapture` with `start()`, `stop()` and `logStats()`. Show how Gradle merges the manifest, and confirm with a batchmode build plus `aapt2 dump permissions` on the APK. Explain why a library module is used instead of a custom main manifest.

### Step 3: Find the glasses input
Enumerate `AudioManager.getDevices(GET_DEVICES_INPUTS)` and log each device's type, product name, id, channel counts, sample rates and encodings. Pick the glasses by type (`TYPE_USB_HEADSET`/`TYPE_USB_DEVICE`) and product name. If none is found, log a clear error and do not silently fall back to `BUILTIN_MIC`: a phone-mic result says nothing about the glasses (TECHNICAL_DESIGN, Acquisition). Register an `AudioDeviceCallback` to log hot-plug.

### Step 4: Open `AudioRecord` with negotiation
Build with `AudioRecord.Builder`:
- **Preset:** try in order `UNPROCESSED` (only if supported), `VOICE_RECOGNITION`, `MIC`.
- **Encoding:** try `ENCODING_PCM_FLOAT`, then `ENCODING_PCM_16BIT`.
- **Format:** 48 kHz, stereo channel mask.
- **Buffer:** `getMinBufferSize` × a documented headroom factor.

Then call `setPreferredDevice(glasses)` and log what was granted: `getFormat()`, `getRoutedDevice()`, `getAudioSource()`, and the session's attached effects (`NoiseSuppressor.isAvailable()` etc.). Explain each choice and its fallback.

### Step 5: Reader thread and ring buffer
Use a dedicated thread at audio priority (`Process.setThreadPriority(THREAD_PRIORITY_URGENT_AUDIO)`) that does blocking `read()` into a reused array and writes into `PcmRingBuffer`. The buffer keeps a monotonically increasing *total frames written* counter, so a consumer knows exactly which frame index each sample has. Count:
- short reads;
- consumer overruns (the ring buffer overwrote unread data);
- `read()` errors.

Explain the locking choice: a simple lock is fine at this rate; lock-free is shown as an alternative and rejected for now. Show the code.

### Step 6: Timestamp sampling
Periodically, at a documented interval, the reader calls `getTimestamp(ts, AudioTimestamp.TIMEBASE_BOOTTIME)` and keeps the latest pairs `(framePosition, nanoTime)`. A method exposes the fitted mapping (slope = effective ns per frame, offset), with the residuals of recent pairs logged. Compare the effective rate implied by the timestamps with 48 kHz, and the timestamped time of a frame with `SystemClock.elapsedRealtimeNanos()` at `read()` return. That difference is roughly the capture latency; log its distribution summary (median, max) and label it as single-run evidence. Explain why `read()` return time is *not* the capture time.

### Step 7: Routing changes and lifecycle
Use `addOnRoutingChangedListener` to log device changes. If the route leaves the glasses, mark the stream as interrupted: log and stop the stats, no silent device switch. Glasses unplug/replug produces a defined state: stopped, with a reason. Pause/resume follows the lifecycle hooks from `foundations` `phase-3/task-05-permissions-and-lifecycle`.

### Step 8: Minimal C# hook and the device run
`AudioPermissionRegistration` calls `PermissionRequirements.Register` for RECORD_AUDIO at startup, so the `foundations` lifecycle requests it in order (after CAMERA and the USB permission). `ScsAudioProbe` (Android only, Editor stub logs "skipped") starts capture once the gate reports RECORD_AUDIO granted and the XREAL session runs. It calls `logStats()` every few seconds via a coroutine, polling with no callbacks. Build, then install (ask the owner first, AGENTS.md constraint 12) and launch from Control Glasses. Run for a sustained period chosen with the owner, with Eye capture active if the `timebase-replay` frame source is available. Collect `adb logcat -s SCS.Audio SCS.NetBind Unity` as text evidence.

### Step 9: Record D4
Write the observations to RESEARCH.md (platform-evidence row with full versions) and set D4's status in TECHNICAL_DESIGN.md's audio section:
- device;
- granted preset and format;
- effects;
- whether `getTimestamp` works on this input;
- residual summary;
- effective rate;
- overruns;
- whether concurrent capture with the XREAL session worked.

If kill criterion 1 or 3 trips, stop and bring the options.

## Testing

- [ ] Batchmode import/compile clean (rung 1); `aapt2 dump permissions` lists `RECORD_AUDIO` (from `ManifestPermissions`) — record output in `status.md`
- [ ] Device: the permission prompt for RECORD_AUDIO appears through the gate (after CAMERA/USB), and a denial leaves capture stopped with a logged reason
- [ ] EditMode: none required for Java code. If any C# logic beyond logging appears in `ScsAudioProbe`, it gets a test; keep the probe logic-free
- [ ] Device (rung 4), evidence lines in `SCS.Audio`:
  - [ ] glasses device found, with its reported capabilities
  - [ ] granted preset/encoding/format/routed device
  - [ ] `getTimestamp` success/failure counts and fitted ns-per-frame vs nominal
  - [ ] residual summary against the owner's bound
  - [ ] overruns = 0 over the run, or explained
  - [ ] XREAL session still created (no `Failed to create XREAL session`) and `SCS.NetBind` lines unchanged
- [ ] Test data: live room audio only, no recording, nothing saved; no audio content in logs
- [ ] Existing tests still pass (`tools/unity/run-tests.sh EditMode`)
- [ ] `pre-commit-check` passes

## Documentation / KB Updates

- [ ] RESEARCH.md: new platform-evidence row (versions per constraint 2)
- [ ] TECHNICAL_DESIGN.md audio section: D4 outcome (one or two sentences)
- [ ] KB: no new doc yet (task-02 creates `docs/ai-knowledge/features/audio-pipeline.md` once the C# side exists); add the `SCS.Audio` tag and its key lines to `docs/ai-knowledge/development/device-debugging.md` "Logs" section; run `check-kb-index`

## Owner Review Checklist

- [ ] RECORD_AUDIO is declared via `XrealSettingsSetup.ManifestPermissions` and registered with `PermissionRequirements`, not requested ad hoc
- [ ] The Java code never falls back to a phone microphone silently
- [ ] The reader thread never blocks on the consumer; overruns are counted, not hidden
- [ ] Logged facts match what you expect from RESEARCH.md (device name, 48 kHz, 2 ch)
- [ ] No audio samples or text written to logs; no files written
- Questions you should be able to answer:
  - Why is the time `read()` returns not the capture time of those samples?
  - What does one `AudioTimestamp` pair mean, and how do two pairs give a sample's capture time?
  - What happens, step by step, when the ring buffer is full?
  - Which input preset did we get, which effects did Android attach, and why does that matter for ASR later?
  - Why is `XREALAudioCapture` the fallback and not the default?

## Completion Criteria

- [ ] Capture runs on the glasses input during an XREAL session, with the granted configuration logged
- [ ] `getTimestamp(…, TIMEBASE_BOOTTIME)` behaviour on this input is known (works, with the residual summary within the owner's bound; or does not work, and kill criterion 1 is handled)
- [ ] Zero unexplained overruns over the owner-chosen sustained run
- [ ] D4 recorded in RESEARCH.md and TECHNICAL_DESIGN.md
- [ ] Documentation / KB updates done
- [ ] Changes committed on `task/audio-capture/task-01-android-audio-capture` with the owner's OK
- [ ] `status.md` updated

## Kill Criteria

- No timestamp mapping within the owner's residual bound with any preset/encoding → plan kill criterion 1 (fallback to `XREALAudioCapture`, amend D4, re-plan task-02).
- The glasses input cannot be opened while the XREAL session runs → plan kill criterion 3.

## Risks, Open Questions, Decisions Needed

- **Decision needed first**: owner's residual bound for the timestamp mapping (Step 1).
- Open: does `UNPROCESSED` exist for this USB input? Provisional: probably not reported; `VOICE_RECOGNITION` is then used. Recorded either way.
- Open: does Android 17 require anything beyond RECORD_AUDIO for USB capture? Provisional: no; log any `SecurityException` verbatim.
- Risk: the XREAL SDK might open its own capture and conflict. Mitigation: SCS does not start `XREALAudioCapture`; check `getActiveRecordingConfigurations` for other clients.
- Risk: a lock in the reader thread contends with the consumer. Mitigation: the consumer copies blocks out quickly (task-02); measure overruns.

## Conflict Avoidance Notes

- Flat plan (ROADMAP section 3, convention 10): the Java files and `ScsAudioProbe.cs` created here are later modified/deleted by task-02, and `RESEARCH.md`/`TECHNICAL_DESIGN.md` are later edited by task-02/task-05. All of those tasks depend (directly or transitively) on this one, so they never run in parallel with it.
- `device-debugging.md` is also edited by other plans; merge sequentially per ROADMAP section 3 "Parallelism".
