# Task: Native engine bridge on a worker thread

**Plan**: Streaming ASR in the app on the capture timebase (asr-integration)
**Phase**: 2
**Task ID (phase-local)**: task-03
**Task Path**: phase-2/task-03-native-engine-bridge
**Depends On**: phase-1/task-01-recognizer-interface, phase-1/task-02-model-provisioning
**Issue**: none
**Milestone**: [M1 One speaker, quiet room](../../../ROADMAP.md#1-product-goal-and-milestones)
**Verification rung required**: 4 (device build installs, launches from Control Glasses, live text in the glasses debug HUD, no errors in `adb logcat`)
**Revisit before executing**: ⚠ after `asr-benchmark` `phase-4/task-06-engine-decision` (engine/model choice, D6), and with the benchmark app's working engine code as the reference

What may change after D6:
- **sherpa-onnx branch**: the release AAR (a GitHub release asset, not on a Maven repository; fetched by `tools/models/fetch-models.sh` per task-02) with its Kotlin/Java API: an online recognizer with a stream object; `acceptWaveform`, `isReady`/`decode`, `getResult`, endpoint detection, `reset`. Its bundled native libraries include ONNX Runtime and `libc++_shared.so`. Because it is a local AAR, how it enters the Gradle build is part of this block's spike (Step 2).
- **Moonshine branch**: the Maven Central library (`ai.moonshine:moonshine-voice`) with its Java API (streaming transcriber per its API reference), CPU-only ONNX Runtime by design, its own native libraries; an ordinary Maven dependency of `ScsAsr.androidlib`.
- Thread count, chunk size and endpoint settings: start from the values the benchmark measured best (`asr-benchmark` `phase-2/task-03-sherpa-onnx-zipformer`, `phase-2/task-04-moonshine-streaming`, `phase-4/task-06-engine-decision`).
- Whether results include token/word timestamps (contract Open Question 1, resolved in task-01).

## Objective

Wrap the chosen engine in Android code (provisionally an Android library module, `ScsAsr.androidlib`; see Step 2 for a local AAR) that decodes on its own worker thread from a bounded input queue and posts results to an output queue. Implement `IStreamingRecognizer` in C# (`SCS.Android`) on top of it, polling results each frame and converting engine offsets to capture time with task-01's `CaptureTimeAnchors` in the pump-assigned input index space (contract rule 2), with `GetStats` for load counters, an Editor stub, and registration in `RecognizerRegistry`. Drive it from the live audio pipeline through task-01's `AudioToRecognizerPump` in a dev-only harness build and show live recognized text in the glasses debug HUD.

## Why it matters

This is where speech recognition first runs inside SCS on the real device, next to the XREAL session. Getting the threading, native-library packaging and data path right here decides whether captions can be timely without starving rendering (frame budget is a risk area). It also produces the device side of the `recognizer-events` contract that association and evaluation rely on.

## Concepts you will learn

- **Android library plug-ins in Unity.** An `.androidlib` folder is a small Gradle module with its own manifest and `build.gradle`; Unity merges it into the app build. Engine libraries published on a Maven repository come in as dependencies of that module. A loose `.aar` file is different: AGP does not support a library module depending directly on a local `.aar` when it builds an AAR, but Unity also accepts `.aar` files placed under `Assets/Plugins/Android/` (they become dependencies of the generated `unityLibrary` module), so a local AAR changes where the wrapper code lives. Links: [Unity 6000.0: create an Android Library plug-in](https://docs.unity.com/en-us/engine/6000.0/manual/platform-specific/android/developing/plugins-for/plugin-types/aarplugins/library-plugin-create), [Call Java code from C#](https://docs.unity3d.com/6000.0/Documentation/Manual/android-plugins-java-code-from-c-sharp.html).
- **Worker threads and bounded queues.** Decoding takes real CPU time, so it runs on a dedicated thread that takes audio from a bounded queue. If decoding falls behind, the queue fills; a bounded queue makes that visible (drops are counted) instead of silently growing memory and latency. Links: [HandlerThread](https://developer.android.com/reference/android/os/HandlerThread), [LinkedBlockingQueue](https://developer.android.com/reference/java/util/concurrent/LinkedBlockingQueue).
- **Crossing the JNI boundary efficiently.** Each `AndroidJavaObject.Call` crosses JNI and may allocate. Batching (several chunks per call, reusable arrays) and polling results once per frame keep the cost low. `AndroidJavaObject` should be disposed (`using`). Link: [AndroidJavaObject](https://docs.unity3d.com/6000.0/Documentation/ScriptReference/AndroidJavaObject.html).
- **One C++ runtime per app.** Native libraries built with the NDK share `libc++_shared.so`. If several AARs each bundle a copy, the APK must ship exactly one compatible copy; a mismatch can crash at load time. Gradle `packaging { jniLibs { pickFirsts } }` rules decide which copy wins, but whether rules written in a *library* module's `build.gradle` apply to the app's native-library merge is unverified (ROADMAP convention 11), so this block checks the built APK instead of trusting the rule. Links: [NDK C++ library support](https://developer.android.com/ndk/guides/cpp-support), [Android Gradle plugin release notes (packaging DSL)](https://developer.android.com/build/releases/gradle-plugin).
- **Streaming decode loop.** The engine is fed small chunks; when it has enough frames it decodes; an *endpoint* rule (trailing silence, maximum utterance length) closes a segment. Link: [sherpa-onnx real-time recognition with endpoint detection](https://k2-fsa.github.io/sherpa/onnx/python/real-time-speech-recongition-from-a-microphone.html), [Moonshine docs quickstart](https://moonshine-voice.readthedocs.io/en/latest/quickstart/).

## Context

- Contract (frozen in task-01): `.plans/asr-integration/contracts/recognizer-events.md`. Behaviour rules 1–3, 6–9 apply here. Time conversion uses `CaptureTimeAnchors` (task-01), never a running `first + sampleIndex/16000` clock.
- Native bridge pattern (SCS-Unity-Project/AGENTS.md): C# interface + Editor stub + Android implementation; `AndroidJavaObject`/`AndroidJavaClass` in `using`; no closure callbacks under IL2CPP; marshal to the main thread. Results are polled; no `AndroidJavaProxy` per result.
- Existing Android library pattern to copy (structure only): `Assets/Plugins/Android/ScsGlassesNet.androidlib/` (own `build.gradle`, own manifest, no custom main manifest).
- Audio input: `audio-capture` delivers 16 kHz mono chunks from `task-03-resampler` (group delay already corrected there, the single place) and speech regions from `task-04-levels-and-vad`. task-01's `AudioToRecognizerPump` turns them into `RecognizerInputChunk`s (`sequence`, `vad_speech`). The bridge records an anchor per accepted chunk (`sequence`, the pump-assigned `stream_first_sample`, count, first-sample capture ns) in C#, and forwards samples **together with their `stream_first_sample`** to Java. The Java side never keeps a sample counter of its own: it remembers the input index of the first sample fed to the engine since the engine's last reset (the segment base), adds the engine's own offset to it (sherpa-onnx result and token timestamps are relative to the last endpoint `reset` of the stream; Moonshine per its API reference), and reports results as input-index offsets. C# converts them through the anchors (contract rule 2). Java never sees capture times. A dropped chunk therefore leaves a hole in the index space and cannot shift any later word.
- Models: `ModelProvisioner` (task-02, `SCS.Runtime`) yields the on-disk model directory; the Runtime component passes the path to the bridge (`SCS.Android` never references `SCS.Runtime`; ROADMAP section 2).
- Debug HUD from `foundations` `phase-2/task-04-logging-and-session-info`: lines are added through the `HudLines` registry in `SCS.Core` (ROADMAP convention 8). Recognized text is shown there, never logged above debug (contract rule 9; AGENTS.md constraint 3).
- **Getting the harness onto the device** (ROADMAP convention 7): `SpeechHudFeed` is a dev tool, so it is installed by a `[RuntimeInitializeOnLoadMethod]` driver compiled only when the build variant define `SCS_ASR_HARNESS` is set. This block adds an `asr-harness` variant to `ScsBuild` (the same pattern `timebase-replay` `phase-2/task-03-clock-domain-probe` used for its probe variant), so a normal development build never contains the harness. That also keeps convention 13: in a harness build the harness is the audio source's only consumer.
- Pipeline events: `asr/partial` and `asr/final` are emitted by task-04's `TranscriptEventEmitter` (it knows the stable prefix), not by this block. task-04 runs in parallel with this block, so this block's dev harness does not wire the emitter; phase-3/task-06-device-load-test wires both together, and `captions-anchoring` `task-05-m1-pipeline-wiring` does so in the app pipeline. Here the HUD is the only output.
- Licenses: task-02 recorded the engine library's license in `RESEARCH.md` before this block adds the dependency; confirm the row exists and matches the version you add.
- XREAL's AARs bring their own native libraries; check the merged APK for duplicates (`unzip -l build.apk | grep '\.so$'`).
- Risk areas: native interop, threading, frame budget, licensing → both reviews and a re-review (AGENTS.md).

## Before You Start

- [ ] Every task in `Depends On` is `complete` or `adapted` with review `passed` or `waived` on the plan branch (merged)
- [ ] This task's `status.md` is not already `in-progress` or `complete`
- [ ] D6 recorded; delete the non-chosen engine branch in this file (plan edit)
- [ ] Confirm `RESEARCH.md` has task-02's license row for the exact engine library version you are about to add (if the version changed since task-02, stop: task-02's row must be updated first through the owner)
- [ ] Read: the contract; `asr-benchmark` engine code and KB notes; `docs/ai-knowledge/development/device-debugging.md`; ROADMAP section 7

## Scope

### In
- Engine wrapper: Java (or Kotlin, matching the benchmark app) class with `start(modelDir, config)`, `accept(float[] samples, int count, int sequence, long streamFirstSample)`, `flush()`, `reset()`, `pollResults(...)` (results carry input-index offsets), `stop()`, and stats getters (`queuedChunks()`, `droppedChunks()`, `gaps()`, `decodedThroughIndex()`); worker thread; bounded input queue (capacity as a maximum buffered audio duration, recorded in the KB doc; contract rule 8); output queue. Provisionally in `ScsAsr.androidlib`; for a local release AAR, Step 2 decides between that and loose Java sources under `Assets/Plugins/Android/ScsAsr/` compiled into `unityLibrary` beside the fetched AAR
- `SCS.Android` C# `AndroidStreamingRecognizer : IStreamingRecognizer` (anchors via `CaptureTimeAnchors`; `GetStats` fills `RecognizerStats`, computing `BehindNs` from the newest accepted chunk's capture time and the anchor of `decodedThroughIndex()`) plus `EditorStreamingRecognizerStub` (logs once, returns no results), both registered in `RecognizerRegistry` at load time
- Native-library packaging so the APK carries one `libc++_shared.so` (and one ONNX Runtime if both XREAL and the engine bundle it), verified on the built APK (convention 11)
- A dev harness in `SCS.Runtime`, installed only in `asr-harness` builds, that runs audio source → resampler → VAD → `AudioToRecognizerPump` → recognizer each frame and shows live text and `GetStats` counters (queue depth, drops, gaps, behind) in the HUD and logs
- A small device conformance check: a known synthetic chunk stream (e.g. a TTS-free sine/silence pattern for timing plus the owner reading a short script) to confirm events and timing direction, including a forced drop (a debug switch that makes the worker drop one queued chunk) followed by speech whose word times must not shift (contract "Verification Approach")
- KB doc for the ASR bridge

### Out
- Transcript stability (task-04); the HUD shows raw partial/final text
- Caption rendering (`captions-anchoring`)
- Latency/thermal measurement under full load (task-06)
- NPU execution providers (`npu-acceleration`)

## File Ownership

| File | Action | Notes |
|------|--------|-------|
| `SCS-Unity-Project/Assets/Plugins/Android/ScsAsr.androidlib/build.gradle` | create | Engine dependency (Maven case), packaging rules if they prove effective |
| `SCS-Unity-Project/Assets/Plugins/Android/ScsAsr.androidlib/src/main/AndroidManifest.xml` | create | No permissions needed beyond the app's |
| `SCS-Unity-Project/Assets/Plugins/Android/ScsAsr.androidlib/src/main/java/io/github/enscrypted/scs/asr/ScsRecognizer.java` | create | Worker thread, queues, engine calls |
| `SCS-Unity-Project/Assets/Plugins/Android/ScsAsr/ScsRecognizer.java` | create (alternative, local-AAR case only) | Same class compiled into `unityLibrary` beside the fetched AAR, if Step 2 shows the androidlib cannot use a local AAR; then the androidlib files above are not created |
| `SCS-Unity-Project/Assets/SCS/Android/Speech/AndroidStreamingRecognizer.cs` | create | `IStreamingRecognizer` over JNI, polling, anchors |
| `SCS-Unity-Project/Assets/SCS/Android/Speech/EditorStreamingRecognizerStub.cs` | create | Editor stub |
| `SCS-Unity-Project/Assets/SCS/Android/Speech/AndroidRecognizerRegistration.cs` | create | Registers the Android implementation (or the stub in the Editor) in `RecognizerRegistry` |
| `SCS-Unity-Project/Assets/SCS/Runtime/Speech/SpeechHudFeed.cs` | create | Dev harness: drives audio → pump → recognizer each frame, drains results, feeds `HudLines` (no event emission; see Context); contains its own static `[RuntimeInitializeOnLoadMethod]` installer, compiled only under `SCS_ASR_HARNESS` (convention 7) |
| `SCS-Unity-Project/Assets/SCS/Editor/Build/ScsBuild.cs` | modify | Add the `asr-harness` build variant (development build + `SCS_ASR_HARNESS` define for that build only); a `foundations` file, modified after that plan merged |
| `tools/unity/build.sh` | modify (only if it has no variant argument yet) | Pass the variant name through, as `timebase-replay` `phase-2/task-03-clock-domain-probe` did |
| `SCS-Unity-Project/Assets/SCS/Runtime/SCS.Runtime.asmdef` | modify (only if `SCS.Android` is not referenced yet) | `SpeechHudFeed` uses the audio source and the Android registration; an earlier plan (`audio-capture`) may already have added the reference; record which in status.md |
| `SCS-Unity-Project/Assets/link.xml` or `[Preserve]` attributes | create/modify | Keep JNI-reached members (constraint 10) |
| `docs/ai-knowledge/development/asr-bridge.md` | create | KB doc |
| `SCS-Unity-Project/AGENTS.md` | modify | One line in the key files table |

### Do NOT Modify

- `SCS-Unity-Project/Assets/SCS/Core/Speech/Transcript*.cs`, `TranscriptEventEmitter.cs`, `StabilityPolicy.cs`, their tests, `docs/ai-knowledge/development/transcript-timing.md` — owned by phase-2/task-04-transcript-model
- Editor backend files (`SCS-Unity-Project/Assets/SCS/Editor/Asr/**`, `SCS-Unity-Project/Assets/SCS/Sensors/Replay/PrecomputedRecognizer.cs`, `SCS-Unity-Project/Assets/SCS/Tests/PlayMode/Speech/**`, `tools/asr/**`, `docs/ai-knowledge/development/editor-asr-backend.md`) — owned by phase-2/task-05-editor-asr-backend
- Everything task-01 created in `SCS-Unity-Project/Assets/SCS/Core/Speech/` (interface, types, anchors, pump, registry, fake) — frozen contract surface; change only via the contract change protocol
- `RESEARCH.md`, `tools/models/**`, `.gitignore` — task-02 (merged; if the AAR destination must change, record an adaptation and ask the owner)
- `SCS-Unity-Project/Assets/Plugins/Android/ScsGlassesNet.androidlib/**`, `gradleTemplate.properties` — foundations/Android 17 workarounds (read only); a custom launcher Gradle template is a `ProjectSettings` change only the owner approves (convention 11)
- `SCS-Unity-Project/Assets/SCS/Editor/SCS.Editor.asmdef`, `SCS-Unity-Project/Assets/SCS/Tests/PlayMode/SCS.Tests.PlayMode.asmdef` — owned in this phase by phase-2/task-05-editor-asr-backend
- `BootstrapSceneBuilder` and the generated Bootstrap scene — foundations; never edited (convention 7)

## Implementation Steps

### Step 1: Design walkthrough
Draw the data path: audio source → resampler → VAD → `AudioToRecognizerPump` on the main thread → `Accept` (anchor recorded) → JNI → bounded queue → worker thread → engine decode → result with stream sample offsets → output queue → `TryDequeue` on the main thread → anchors convert to capture ns → HUD. Explain each boundary. Alternatives rejected: decoding on Unity's main thread (blocks rendering); `AndroidJavaProxy` callback per result (cross-thread managed calls, allocation, IL2CPP limits); C# P/Invoke into the engine's C API on Android (possible, but the AAR's Java API is what the benchmark proved; keep one proven path).

### Step 2: Gradle module and packaging
Get the engine into the Gradle build with an empty wrapper class:
- **Maven case (Moonshine)**: `ScsAsr.androidlib` with the dependency pinned to the version task-02 recorded.
- **Local AAR case (sherpa-onnx release AAR)**: run `tools/models/fetch-models.sh --kind android-aar`, then try, in order: (a) the AAR in its gitignored `Assets/Plugins/Android/ThirdParty/` folder (Unity adds it to `unityLibrary`) with the wrapper as loose Java under `Assets/Plugins/Android/ScsAsr/`, which compiles in the same module and can see the AAR's classes; (b) `ScsAsr.androidlib` referencing the AAR only if the Unity build accepts it (AGP rejects direct local-AAR dependencies when a library module is bundled as an AAR; Unity's build may or may not trigger that check, which is unverified). Pick the first that builds and runs, explain why, and record it in the KB doc. Confirm the fetched AAR and its `.meta` stay ignored (`git status`).

Then build an APK and list the `.so` files (`unzip -l build.apk | grep '\.so$'`). If duplicates of `libc++_shared.so` or ONNX Runtime appear (XREAL plus the engine), decide which copy is newer and ABI-compatible, add `packaging { jniLibs { pickFirsts ... } }`, rebuild, and **check the built APK** to see whether a rule in a library module took effect (ROADMAP convention 11). If it did not, the app-level fix is a custom launcher Gradle template: stop and ask the owner, because enabling it is a `ProjectSettings` change. Explain the risk of a wrong pick. Record what was found in the KB doc. Kill criterion 3 applies if no single copy works.

**Split point** (ROADMAP convention 16): after Step 2 the APK builds with the engine packaged and exactly one `libc++_shared.so`, and the XREAL session still starts. The owner may stop here, commit on the task branch and continue with Step 3 in a new session.

### Step 3: Java worker
Implement `ScsRecognizer`: worker thread started in `start`, engine created on the worker thread, bounded `LinkedBlockingQueue` of chunk objects (each carrying `sequence` and `streamFirstSample`) drawn from a small reusable pool (avoid per-chunk allocation), decode loop, endpoint → final. **No independent sample counter**: the worker keeps the segment base and reports every offset as `segmentBase + engineRelativeOffset`, which also absorbs sherpa-onnx's endpoint-relative timestamps. After a gap the base is the `streamFirstSample` of the first chunk fed to the fresh stream. After an endpoint reset the base is derived from the engine's processed position at the reset (previous base plus processed frames × frame shift in samples, from the engine's own counter), because an endpoint can fall mid-chunk and samples already fed after it belong to the new segment (contract rule 2). Whether sherpa-onnx (or the chosen engine) keeps already-fed frames across a reset and what its timestamps are relative to is **unverified**: check it in the engine source or docs at execution and record the answer in `asr-bridge.md`. Gap detection by `sequence` (finalize, reset the engine stream, new segment base, before decoding the new chunk); drop-oldest when full, counted, and treated as a gap for the next decoded chunk (contract rules 7–8). Results go to an output queue as compact records (kind, segment id, revision, text, segment start/end stream sample offsets, optional token offsets, worker clock reading `SystemClock.elapsedRealtimeNanos()` as `emitted_capture_ns`). Show the decode loop and explain endpointing settings taken from the benchmark.

### Step 4: C# bridge
Implement `AndroidStreamingRecognizer`: one `AndroidJavaObject`, cached method IDs where Unity allows it; `Accept` records an anchor in `CaptureTimeAnchors` from the chunk's own fields (sequence, pump-assigned `stream_first_sample`, count, first-sample capture ns; the bridge computes no index itself), passes the chunk to Java (if the managed-array call allocates per call, use the direct-`ByteBuffer` approach `audio-capture` `task-02-audio-source-bridge` chose and say so) and calls once per chunk (or batches several chunks if profiling shows JNI cost matters); `TryDequeue` polls a batch of results once per frame into a managed queue and converts input-index offsets to capture nanoseconds through the anchors, pruning anchors behind the oldest open segment. `GetStats` reads the Java counters at most once per frame (cached), so the HUD and `AsrQueueReporter` (phase-3/task-06) can call it freely. Guard with `#if UNITY_ANDROID && !UNITY_EDITOR`, plus the Editor stub, and register both in `RecognizerRegistry` (`AndroidRecognizerRegistration`). Show the code and point out every place an allocation could happen per frame.

### Step 5: HUD feed and conformance check
`SpeechHudFeed` (dev harness in `SCS.Runtime`, the composition root; installed by its `SCS_ASR_HARNESS`-gated `[RuntimeInitializeOnLoadMethod]` installer) gets the recognizer from `RecognizerRegistry`, each frame drains the audio source through the resampler and VAD into `AudioToRecognizerPump`, pumps into the recognizer, drains results, and shows the latest partial/final plus the `GetStats` counters through `HudLines`. Add the `asr-harness` variant to `ScsBuild` and show that a normal development build does not contain the harness (compile both, check the define). Device run (deploy script with the `asr-harness` build; ask before install): launch from Control Glasses, speak a short script, see the text in the glasses. Then flip the forced-drop debug switch once and confirm in debug-level logs that the open segment was finalized and that the next words' capture times follow their own chunks' anchors. Logcat shows worker start, model load time, queue depth bounded, no drops in a quiet session, no text above debug. Use the Unity Profiler over the adb tunnel to check main-thread cost of `Accept` + `TryDequeue` (record observations as observations, not measurements, unless constraint-2 metadata is captured).

### Step 6: KB doc
Write `docs/ai-knowledge/development/asr-bridge.md`: architecture, threading, the input index space and segment-base rebasing, the queue capacity chosen (maximum buffered audio duration, from the observed worst frame hitch; contract rule 8), packaging findings, the `asr-harness` build variant, how to read the logs, known gotchas. Run `check-kb-index`.

## Testing

- [ ] EditMode: existing tests (including task-01's anchor and pump tests) pass; this block adds no Core logic, so no new EditMode tests unless a helper is extracted (then it goes to a new file and gets tests)
- [ ] Rung 1: batchmode compile clean
- [ ] Rung 4: device run (`asr-harness` build) with live text in the glasses; logcat proof lines recorded in status.md (worker started, model loaded, queue depth, zero drops in quiet speech); `unzip -l` shows exactly one `libc++_shared.so`; the packaging mechanism that achieved it is named
- [ ] Forced-drop check on device: `GetStats` shows one drop and one gap; later word times are not shifted (debug-level logs, consenting speech)
- [ ] Mid-chunk-endpoint conformance case: feed a synthetic or recorded utterance pair whose endpoint falls inside a chunk (e.g. speech, short silence that triggers the endpoint, speech, all within a few chunks); the second segment's word times land on its known onset within one engine frame shift (contract rule 2). Run on device in the `asr-harness` build, or in the Editor through task-05's backend if that merged first
- [ ] A normal development build contains no `SpeechHudFeed` installer (define absent; compile check)
- [ ] Conformance: event sequence obeys contract rules 1–3, 6–8 on device (checked from debug-level logs in a private dev session with consenting speech only)
- [ ] `pre-commit-check` passes
- Test data: owner's own speech reading a short script (consenting), synthetic tone/silence patterns

## Documentation / KB Updates

- [ ] `docs/ai-knowledge/development/asr-bridge.md` created; `check-kb-index` run
- [ ] Confirmed task-02's RESEARCH.md license row matches the added engine library version (no edit here)
- [ ] SCS-Unity-Project/AGENTS.md key files table: add `ScsAsr.androidlib` (one line)

## Owner Review Checklist

- [ ] No managed callbacks from Java or native threads; results only via polling
- [ ] Bounded queue with visible drop counter; decode never on the main thread
- [ ] Exactly one `libc++_shared.so` in the APK, and the pick is justified
- [ ] No recognized text in logs above debug; HUD only
- [ ] Engine license was recorded (task-02) before the dependency was added
- [ ] Times come from the anchors in the pump-assigned index space, not a running sample clock in Java
- [ ] The harness is installed only in `asr-harness` builds (convention 7)
- [ ] No assembly reference from `SCS.Android` to `SCS.Runtime`; the recognizer is obtained from `RecognizerRegistry`

Questions you should be able to answer:
1. Why does decoding run on its own thread, and what happens when it falls behind?
2. How does a result's engine offset become a capture timestamp, why does the pump (not the Java worker) own the input sample index, and what would go wrong after a dropped chunk if Java counted samples itself?
3. Why can two copies of `libc++_shared.so` break the app, how did we pick one, and how did we prove the rule took effect?
4. Why can a library module not simply depend on a local `.aar`, and where did the release AAR end up?
5. Where are the per-frame costs on Unity's main thread, and how did we keep them allocation-free?
6. How does the harness get into a build, and why is it not in every development build?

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

- Risk: ONNX Runtime bundled twice with different versions (engine and a later vision/NPU library) → record versions in the KB doc; revisit when `vision-face-tracking` adds MediaPipe (that plan's `task-02-face-landmarker-bridge` performs the same convention-11 APK check).
- Risk: Samsung battery management or app pause kills the worker → stop/start on pause/resume using `foundations` `phase-3/task-05-permissions-and-lifecycle` lifecycle hooks.
- Risk: the main-thread pump runs once per frame, so a long frame delays audio into the recognizer → the audio source's Java ring (audio-capture) is sized for the worst observed frame hitch; queue depth is visible in the HUD.
- Open: Java vs Kotlin for the wrapper. Provisional: whichever the benchmark app used, to reuse proven code patterns.
- Open: chunk batching. Provisional: one JNI call per audio chunk; batch only if the profiler shows a cost.
- Decision needed first: D6.
