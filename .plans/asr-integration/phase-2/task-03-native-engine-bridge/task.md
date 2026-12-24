# Task: Native engine bridge on a worker thread

**Plan**: Streaming ASR in the app on the capture timebase (asr-integration)
**Phase**: 2
**Task ID (phase-local)**: task-03
**Task Path**: phase-2/task-03-native-engine-bridge
**Depends On**: phase-1/task-01-recognizer-interface, phase-1/task-02-model-provisioning
**Issue**: none
**Milestone**: [M1 One speaker, quiet room](../../../ROADMAP.md#1-product-goal-and-milestones)
**Verification rung required**: 4 (device build installs, launches from Control Glasses, live text in the glasses debug HUD, no errors in `adb logcat`)
**Revisit before executing**: ⚠ after `asr-benchmark` task-06 (engine/model choice, D6), and with the benchmark app's working engine code as the reference

What may change after D6:
- **sherpa-onnx branch**: the Android AAR (Kotlin/Java API: an online recognizer with a stream object; `acceptWaveform`, `isReady`/`decode`, `getResult`, endpoint detection, `reset`). Its bundled native libraries include ONNX Runtime and `libc++_shared.so`.
- **Moonshine branch**: the Maven AAR's Java API (streaming transcriber per its API reference), CPU-only ONNX Runtime by design, its own native libraries.
- Thread count, chunk size and endpoint settings: start from the values the benchmark measured best (asr-benchmark task-03/04/06).
- Whether results include token/word timestamps (contract Open Question 1, resolved in task-01).

## Objective

Wrap the chosen engine in an Android library module, `ScsAsr.androidlib`, that decodes on its own worker thread from a bounded input queue and posts results to an output queue. Implement `IStreamingRecognizer` in C# (`SCS.Android`) on top of it, polling results each frame, with an Editor stub. Show live recognized text in the glasses debug HUD.

## Why it matters

This is where speech recognition first runs inside SCS on the real device, next to the XREAL session. Getting the threading, native-library packaging and data path right here decides whether captions can be timely without starving rendering (frame budget is a risk area). It also produces the device side of the `recognizer-events` contract that association and evaluation rely on.

## Concepts you will learn

- **Android library plug-ins in Unity.** An `.androidlib` folder is a small Gradle module with its own manifest and `build.gradle`; Unity merges it into the app build. Engine AARs come in as Maven dependencies of that module. Links: [Unity 6000.0: create an Android Library plug-in](https://docs.unity.com/en-us/engine/6000.0/manual/platform-specific/android/developing/plugins-for/plugin-types/aarplugins/library-plugin-create), [Call Java code from C#](https://docs.unity3d.com/6000.0/Documentation/Manual/android-plugins-java-code-from-c-sharp.html).
- **Worker threads and bounded queues.** Decoding takes real CPU time, so it runs on a dedicated thread that takes audio from a bounded queue. If decoding falls behind, the queue fills; a bounded queue makes that visible (drops are counted) instead of silently growing memory and latency. Links: [HandlerThread](https://developer.android.com/reference/android/os/HandlerThread), [LinkedBlockingQueue](https://developer.android.com/reference/java/util/concurrent/LinkedBlockingQueue).
- **Crossing the JNI boundary efficiently.** Each `AndroidJavaObject.Call` crosses JNI and may allocate. Batching (several chunks per call, reusable arrays) and polling results once per frame keep the cost low. `AndroidJavaObject` should be disposed (`using`). Link: [AndroidJavaObject](https://docs.unity3d.com/6000.0/Documentation/ScriptReference/AndroidJavaObject.html).
- **One C++ runtime per app.** Native libraries built with the NDK share `libc++_shared.so`. If several AARs each bundle a copy, the APK must ship exactly one compatible copy (Gradle `jniLibs` packaging rules); a mismatch can crash at load time. Links: [NDK C++ library support](https://developer.android.com/ndk/guides/cpp-support), [Android Gradle plugin release notes (packaging DSL)](https://developer.android.com/build/releases/gradle-plugin).
- **Streaming decode loop.** The engine is fed small chunks; when it has enough frames it decodes; an *endpoint* rule (trailing silence, maximum utterance length) closes a segment. Link: [sherpa-onnx real-time recognition with endpoint detection](https://k2-fsa.github.io/sherpa/onnx/python/real-time-speech-recongition-from-a-microphone.html), [Moonshine docs quickstart](https://moonshine-voice.readthedocs.io/en/latest/quickstart/).

## Context

- Contract (frozen in task-01): `.plans/asr-integration/contracts/recognizer-events.md`. Behaviour rules 1–3, 6–9 apply here.
- Native bridge pattern (SCS-Unity-Project/AGENTS.md): C# interface + Editor stub + Android implementation; `AndroidJavaObject`/`AndroidJavaClass` in `using`; no closure callbacks under IL2CPP; marshal to the main thread. Results are polled; no `AndroidJavaProxy` per result.
- Existing Android library pattern to copy (structure only): `Assets/Plugins/Android/ScsGlassesNet.androidlib/` (own `build.gradle`, own manifest, no custom main manifest).
- Audio input: `audio-capture` delivers 16 kHz mono chunks with group-delay-corrected capture timestamps (and an optional VAD flag). The bridge forwards samples plus the first-sample timestamp; the Java side keeps a running sample counter per stream and returns sample offsets, and C# converts them to capture nanoseconds (contract rule 2).
- Models: `ModelProvisioner` (task-02) yields the on-disk model directory.
- Debug HUD from `foundations` task-04 shows text on the glasses. Recognized text is shown there, never logged above debug (contract rule 9; AGENTS.md constraint 3).
- XREAL's AARs bring their own native libraries; check the merged APK for duplicates (`unzip -l build.apk | grep '\.so$'`).
- Risk areas: native interop, threading, frame budget, licensing → both reviews and a re-review (AGENTS.md).

## Before You Start

- [ ] Every task in `Depends On` is `complete` or `adapted` with review `passed` or `waived` on the plan branch (merged)
- [ ] This task's `status.md` is not already `in-progress` or `complete`
- [ ] D6 recorded; delete the non-chosen engine branch in this file (plan edit)
- [ ] Re-check the engine AAR's current version and license at execution time; record it in `RESEARCH.md` before adding the dependency
- [ ] Read: the contract; `asr-benchmark` engine code and KB notes; `docs/ai-knowledge/development/device-debugging.md`; ROADMAP section 7

## Scope

### In
- `ScsAsr.androidlib`: Java (or Kotlin, matching the benchmark app) wrapper class with `start(modelDir, config)`, `accept(float[] samples, int count, long firstSampleNs, int sequence)`, `flush()`, `reset()`, `pollResults(...)`, `stop()`, `queuedChunks()`; worker thread; bounded input queue; output queue
- `SCS.Android` C# `AndroidStreamingRecognizer : IStreamingRecognizer` plus `EditorStreamingRecognizerStub` (logs once, returns no results)
- Native-library packaging rules so the APK carries one `libc++_shared.so` (and one ONNX Runtime if both XREAL and the engine bundle it; verify)
- Live text in the debug HUD; queue depth and drop counters in the HUD and logs
- A small device conformance check: a known synthetic chunk stream (e.g. a TTS-free sine/silence pattern for timing plus the owner reading a short script) to confirm events and timing direction
- KB doc for the ASR bridge

### Out
- Transcript stability (task-04); the HUD shows raw partial/final text
- Caption rendering (`captions-anchoring`)
- Latency/thermal measurement under full load (task-06)
- NPU execution providers (`npu-acceleration`)

## File Ownership

| File | Action | Notes |
|------|--------|-------|
| `SCS-Unity-Project/Assets/Plugins/Android/ScsAsr.androidlib/build.gradle` | create | Engine dependency, packaging rules |
| `SCS-Unity-Project/Assets/Plugins/Android/ScsAsr.androidlib/src/main/AndroidManifest.xml` | create | No permissions needed beyond the app's |
| `SCS-Unity-Project/Assets/Plugins/Android/ScsAsr.androidlib/src/main/java/io/github/enscrypted/scs/asr/ScsRecognizer.java` | create | Worker thread, queues, engine calls |
| `SCS-Unity-Project/Assets/SCS/Android/Speech/AndroidStreamingRecognizer.cs` | create | `IStreamingRecognizer` over JNI, polling |
| `SCS-Unity-Project/Assets/SCS/Android/Speech/EditorStreamingRecognizerStub.cs` | create | Editor stub |
| `SCS-Unity-Project/Assets/SCS/Runtime/Speech/SpeechHudFeed.cs` | create | Drains results each frame and feeds the debug HUD |
| `SCS-Unity-Project/Assets/link.xml` or `[Preserve]` attributes | create/modify | Keep JNI-reached members (constraint 10) |
| `RESEARCH.md` | modify | Engine AAR license and version row |
| `docs/ai-knowledge/development/asr-bridge.md` | create | KB doc |

### Do NOT Modify

- `Assets/SCS/Core/Speech/TranscriptModel*.cs`, `Assets/SCS/Tests/EditMode/Speech/TranscriptModel*` — owned by phase-2/task-04-transcript-model
- Editor backend files (`Assets/Plugins/Editor/AsrNative/**`, `Assets/SCS/Editor/Asr/**`, `tools/asr/**`) — owned by phase-2/task-05-editor-asr-backend
- `Assets/SCS/Core/Speech/IStreamingRecognizer.cs` and `RecognizerTypes.cs` — frozen contract from task-01; change only via the contract change protocol
- `Assets/Plugins/Android/ScsGlassesNet.androidlib/**`, `gradleTemplate.properties` — foundations/Android 17 workarounds (read only)

## Implementation Steps

### Step 1: Design walkthrough
Draw the data path: audio chunk on main thread → `Accept` → JNI → bounded queue → worker thread → engine decode → result object → output queue → `TryDequeue` on main thread → HUD. Explain each boundary. Alternatives rejected: decoding on Unity's main thread (blocks rendering); `AndroidJavaProxy` callback per result (cross-thread managed calls, allocation, IL2CPP limits); C# P/Invoke into the engine's C API on Android (possible, but the AAR's Java API is what the benchmark proved; keep one proven path).

### Step 2: Gradle module and packaging
Create `ScsAsr.androidlib` with the engine dependency pinned to the version verified today. Build an APK with an empty wrapper class, then list `.so` files in the APK. If duplicates of `libc++_shared.so` or ONNX Runtime appear (XREAL plus the engine), add `packaging { jniLibs { pickFirsts ... } }` only after checking which copy is newer and ABI-compatible; explain the risk of a wrong pick. Record what was found in the KB doc. Kill criterion 3 applies if no single copy works.

### Step 3: Java worker
Implement `ScsRecognizer`: worker thread started in `start`, engine created on the worker thread, bounded `LinkedBlockingQueue` of chunk objects drawn from a small reusable pool (avoid per-chunk allocation), decode loop, endpoint → final, sample counter for time offsets, gap detection by `sequence`, drop-oldest when full with a counter. Results go to an output queue as compact records (kind, segmentId, revision, text, segment start/end sample offsets, optional token offsets). Show the decode loop and explain endpointing settings taken from the benchmark.

### Step 4: C# bridge
Implement `AndroidStreamingRecognizer`: one `AndroidJavaObject`, cached method IDs where Unity allows it, `Accept` copies samples into a reused `float[]` and calls once per chunk (or batches several chunks if profiling shows JNI cost matters), `TryDequeue` polls a batch of results once per frame into a managed queue and converts sample offsets to capture nanoseconds. Guard with `#if UNITY_ANDROID && !UNITY_EDITOR`, plus the Editor stub. Show the code and point out every place an allocation could happen per frame.

### Step 5: HUD feed and conformance check
`SpeechHudFeed` drains results each frame and shows the latest partial/final plus queue depth and drop count in the debug HUD. Device run (deploy script; ask before install): launch from Control Glasses, speak a short script, see the text in the glasses. Logcat shows worker start, model load time, queue depth bounded, no drops in a quiet session, no text above debug. Use the Unity Profiler over the adb tunnel to check main-thread cost of `Accept` + `TryDequeue` (record observations as observations, not measurements, unless constraint-2 metadata is captured).

### Step 6: KB doc
Write `docs/ai-knowledge/development/asr-bridge.md`: architecture, threading, packaging findings, how to read the logs, known gotchas. Run `check-kb-index`.

## Testing

- [ ] EditMode: existing tests pass; add `AndroidStreamingRecognizerConversionTests` only for pure conversion helpers if any are extracted into Core (otherwise none)
- [ ] Rung 1: batchmode compile clean
- [ ] Rung 4: device run with live text in the glasses; logcat proof lines recorded in status.md (worker started, model loaded, queue depth, zero drops in quiet speech); `unzip -l` shows exactly one `libc++_shared.so`
- [ ] Conformance: event sequence obeys contract rules 1–3, 6–8 on device (checked from debug-level logs in a private dev session with consenting speech only)
- [ ] `pre-commit-check` passes
- Test data: owner's own speech reading a short script (consenting), synthetic tone/silence patterns

## Documentation / KB Updates

- [ ] `docs/ai-knowledge/development/asr-bridge.md` created; `check-kb-index` run
- [ ] RESEARCH.md license row for the engine AAR (before adding)
- [ ] SCS-Unity-Project/AGENTS.md key files table: add `ScsAsr.androidlib` (one line)

## Owner Review Checklist

- [ ] No managed callbacks from Java or native threads; results only via polling
- [ ] Bounded queue with visible drop counter; decode never on the main thread
- [ ] Exactly one `libc++_shared.so` in the APK, and the pick is justified
- [ ] No recognized text in logs above debug; HUD only
- [ ] Engine license recorded before the dependency was added

Questions you should be able to answer:
1. Why does decoding run on its own thread, and what happens when it falls behind?
2. How does a result's sample offset become a capture timestamp?
3. Why can two copies of `libc++_shared.so` break the app, and how did we pick one?
4. Where are the per-frame costs on Unity's main thread, and how did we keep them allocation-free?

## Completion Criteria

- [ ] Live text from the chosen engine appears in the glasses debug HUD on the S25 with the XREAL session running
- [ ] Decode on a worker thread; queue bounded; zero drops in a quiet single-speaker session
- [ ] APK contains one `libc++_shared.so`; XREAL session still starts (SCS.NetBind lines before XREAL init, lens reset OK)
- [ ] Documentation / KB updates done
- [ ] Changes committed on `task/asr-integration/phase-2/task-03-native-engine-bridge` (owner OK before commit); both reviews passed (risk area)
- [ ] `status.md` updated

### Kill Criteria
- No packaging of native libraries lets both XREAL and the engine load (crash or `UnsatisfiedLinkError` persists after single-copy attempts) → plan kill criterion 3; owner decision.
- In a quiet single-speaker session with only the XREAL session running (no vision yet), the queue grows without bound for the benchmark's best configuration → stop; compare against benchmark conditions before going further.

## Risks, Open Questions, Decisions Needed

- Risk: ONNX Runtime bundled twice with different versions (engine and a later vision/NPU library) → record versions in the KB doc; revisit when `vision-face-tracking` adds MediaPipe.
- Risk: Samsung battery management or app pause kills the worker → stop/start on pause/resume using `foundations` task-05 lifecycle hooks.
- Open: Java vs Kotlin for the wrapper. Provisional: whichever the benchmark app used, to reuse proven code patterns.
- Open: chunk batching. Provisional: one JNI call per audio chunk; batch only if the profiler shows a cost.
- Decision needed first: D6.
