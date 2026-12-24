# Task: MediaPipe Face Landmarker bridge on Android

**Plan**: Vision: faces in Eye frames, tracking, and visual speech activity (vision-face-tracking)
**Phase**: —
**Task ID (phase-local)**: task-02
**Task Path**: task-02-face-landmarker-bridge
**Depends On**: task-01-frame-preprocessing
**Issue**: none
**Milestone**: [M1 one speaker, quiet room](../../ROADMAP.md#1-product-goal-and-milestones)
**Verification rung required**: 4 (device build installs, launches from Control Glasses, face results in logcat and HUD, no Unity errors)
**Revisit before executing**: ⚠ task-01 result (chosen preprocessing path, model-input size, direct-buffer handoff); `timebase-replay` task-05 (frame source threading); whether the ASR plans have already added native libraries (`libc++_shared.so` packaging)

What may change: model input size; running mode; whether the GPU delegate is used; packaging options if another plugin already ships `libc++_shared.so`.

## Objective

Run MediaPipe Face Landmarker on preprocessed Eye frames inside the SCS app on a worker thread, and deliver face observations (per the `face-observations` contract) back to C#, each stamped with its source frame's capture time; measure throughput and latency on the S25 under the full XR load.

## Why it matters

Every later vision step (tracking, visual activity, anchoring) and the M1 "caption follows the speaker's face" outcome depend on face geometry arriving fast enough and tied to the right moment in time. This block also decides D8: keep MediaPipe, or fall back to detection only.

## Concepts you will learn

- **Face landmark models and blendshapes.** MediaPipe Face Landmarker first detects faces, then fits a dense mesh of 3D landmarks (478 points) and can output *blendshape* coefficients: named 0..1 scores such as `jawOpen` that summarise expressions. We use a subset: lips, eye corners, nose tip, and mouth blendshapes. It is a geometric model of the face, not recognition of who the person is.
  Links: [Face Landmarker overview](https://ai.google.dev/edge/mediapipe/solutions/vision/face_landmarker), [Face Landmarker for Android](https://ai.google.dev/edge/mediapipe/solutions/vision/face_landmarker/android), [BlazeFace paper](https://arxiv.org/abs/1907.05047)
- **Running modes and backpressure.** In LIVE_STREAM mode `detectAsync` drops frames while the model is busy and calls a listener later; in VIDEO mode `detectForVideo` blocks and requires increasing timestamps. Either way, when frames arrive faster than the model runs, something must be dropped; we choose "latest frame wins" so latency stays bounded, and every result keeps its source timestamp so dropping never corrupts timing.
  Links: [Face Landmarker for Android](https://ai.google.dev/edge/mediapipe/solutions/vision/face_landmarker/android)
- **Android library plug-ins and JNI threading.** An `.androidlib` folder is a Gradle module Unity builds into the APK, with its own manifest and `build.gradle` (the pattern `ScsGlassesNet.androidlib` already uses). Java code runs the model on its own thread; C# polls a thread-safe result queue from the main thread, because Unity APIs are main-thread only and IL2CPP cannot marshal closure-capturing callbacks.
  Links: [Unity: create an Android Library plug-in](https://docs.unity.com/en-us/engine/6000.0/manual/platform-specific/android/developing/plugins-for/plugin-types/aarplugins/library-plugin-create), [Unity `AndroidJavaObject`](https://docs.unity3d.com/6000.0/Documentation/ScriptReference/AndroidJavaObject.html), [Android JNI tips](https://developer.android.com/training/articles/perf-jni)
- **Native library packaging (ABIs, `libc++_shared.so`).** Several AARs (XREAL, MediaPipe, ASR engines) ship native `.so` files built against the shared C++ runtime; an APK must contain exactly one `libc++_shared.so` per ABI, chosen deliberately, or the build fails or crashes at runtime.
  Links: [Android ABIs](https://developer.android.com/ndk/guides/abis)
- **Latency vs throughput.** Throughput is results per second; latency is the time from a frame's capture to its result. A model can have good throughput and still be late. We measure both as distributions (median and tail), never single numbers.

## Context

- Contract: `.plans/vision-face-tracking/contracts/face-observations.md` (draft; this task resolves its open questions 1–3 and freezes it with `manage-contracts`).
- Preprocessing from task-01 (`FramePreprocessor`, `ModelInputFrame`, direct-buffer helper, chosen path).
- Library facts (verified 2026-12-24): `com.google.mediapipe:tasks-vision:1.5.0` on Google Maven; its POM depends on `tasks-core` 1.5.0, `guava` 27.0.1-android, `androidx.annotation` 1.1.0 and `litertlm-android` 0.18.0. MediaPipe code is Apache-2.0 ([LICENSE](https://github.com/google-ai-edge/mediapipe/blob/master/LICENSE)); the Face Landmarker model file is distributed as `face_landmarker.task` (Apache-2.0 per RESEARCH.md; re-check the model card and license at execution). Research digest (third-party/vendor): blendshapes run on the CPU even with the GPU delegate and are off by default; the model card lists surveillance and identification as out of scope.
- Existing pattern: `Assets/Plugins/Android/ScsGlassesNet.androidlib/` (own manifest, own `build.gradle`, no custom main manifest — keep it that way; SCS-Unity-Project/AGENTS.md).
- XREAL Eye capture must be running (`timebase-replay` XREAL frame source). CAMERA permission is handled by `foundations` task-05.
- Licensing rule: AGENTS.md constraint 4 — record license and GPL-3.0 compatibility in RESEARCH.md **before** adding the dependency; model weights are never committed (fetch script + gitignore).
- Execution gates: [ROADMAP section 7](../../ROADMAP.md#7-how-blocks-are-executed-learning-mode). Risk areas: native interop, camera capture, licensing — both reviews plus a re-review.

## Before You Start

- [ ] Every task in `Depends On` is `complete` or `adapted` with review `passed` or `waived` on the plan branch (merged)
- [ ] This task's `status.md` is not already `in-progress` or `complete` (if it is, investigate first)
- [ ] Re-check at execution: current `tasks-vision` version on Google Maven, its POM dependencies, the model file URL and license; record name, version, license, source URL, check date and GPL-3.0 compatibility in the RESEARCH.md stack table (owner approves before the dependency is added)
- [ ] Owner records the **minimum acceptable single-face result rate and latency** for the kill criterion in `status.md` before step 6 (no number is pre-set by this plan)
- [ ] Read:
  - `.plans/vision-face-tracking/contracts/face-observations.md`
  - task-01's `status.md` (chosen path, model input size) and `docs/ai-knowledge/architecture/vision-pipeline.md`
  - `docs/ai-knowledge/development/device-debugging.md` (deploy, launch, logcat)

## Scope

**In**: model fetch script; `ScsVision.androidlib` (Gradle dependency on tasks-vision, Java `FaceLandmarkerRunner` with a single worker thread, latest-frame-wins slot, result queue); C# interface + Editor stub + Android implementation; conversion of results to contract types in original-frame coordinates; HUD face box for the owner; device measurements for CPU and GPU delegates; contract freeze; decision D8.
**Out**: tracking (task-04), activity (task-05), anchoring (`captions-anchoring`); multi-face tuning (M2); NPU delegates (NPU track); recording observations into sessions (later; task-03 covers replay).

## File Ownership

| File | Action | Notes |
|------|--------|-------|
| `tools/vision/fetch_models.sh` | create | Downloads `face_landmarker.task` to a gitignored location, verifies SHA-256 recorded in the script, copies into `Assets/StreamingAssets/Models/` (already gitignored) |
| `Assets/Plugins/Android/ScsVision.androidlib/build.gradle` | create | `implementation 'com.google.mediapipe:tasks-vision:<version checked at execution>'`; packaging options for `libc++_shared.so` if needed |
| `Assets/Plugins/Android/ScsVision.androidlib/src/main/AndroidManifest.xml` | create | No permissions needed beyond what the app has |
| `Assets/Plugins/Android/ScsVision.androidlib/src/main/java/io/github/enscrypted/scs/vision/FaceLandmarkerRunner.java` | create | Worker thread, model lifecycle, result queue |
| `Assets/Plugins/Android/ScsVision.androidlib/src/main/java/io/github/enscrypted/scs/vision/FaceResultBuffer.java` | create | Flat, allocation-light result encoding polled by C# |
| `Assets/SCS/Core/Vision/FaceObservation.cs` | create | Contract types (engine-free) |
| `Assets/SCS/Core/Vision/LandmarkSubset.cs` | create | Fixed SCS name ↔ MediaPipe index table (single source for Java constants and the Python annotator) |
| `Assets/SCS/Android/Vision/IFaceLandmarker.cs` | create | Interface |
| `Assets/SCS/Android/Vision/AndroidFaceLandmarker.cs` | create | `#if UNITY_ANDROID && !UNITY_EDITOR` implementation |
| `Assets/SCS/Android/Vision/EditorFaceLandmarkerStub.cs` | create | Editor stub (returns nothing, logs once) |
| `Assets/SCS/Runtime/Vision/FaceDetectionDriver.cs` | create | Main-thread component: feeds preprocessed frames, drains results, publishes observations |
| `Assets/SCS/Runtime/Vision/FaceDebugOverlay.cs` | create | Dev-build HUD box for the owner's visual check |
| `Assets/SCS/Tests/EditMode/Vision/FaceObservationParseTests.cs` | create | Contract JSON round-trip, coordinate un-scaling |
| `Assets/link.xml` or `[Preserve]` | modify/create | JNI-reached types preserved (constraint 10) |
| `.gitignore` | modify | Add the model download cache path if outside existing ignores |
| `docs/measurements/vision-landmarker-{YYYY-MM-DD}.md` | create | Device measurement record |
| `.plans/vision-face-tracking/contracts/face-observations.md` | modify | Resolve open questions, freeze via `manage-contracts` |

### Do NOT Modify

- `Assets/Plugins/Android/ScsGlassesNet.androidlib/` — its `initOrder` and binding rules must stay as they are
- `Assets/Plugins/Android/gradleTemplate.properties` — only if a packaging fix truly needs it, and then ask the owner first
- task-01 files except to fix a bug found here (record as an adaptation)
- `ProjectSettings/*` without calling it out

## Implementation Steps

### Step 1: Concepts, license record and contract details
Explain the model pipeline (detector → mesh → blendshapes) and the two running modes. Re-check versions and licenses; draft the RESEARCH.md rows for the owner's approval. Resolve the contract's open questions from the current docs: the exact landmark subset with MediaPipe indices (lips inner/outer, mouth corners, eye outer corners, nose tip), how presence is obtained, whether the transformation matrix (head yaw) is enabled. Rejected alternatives to state: ML Kit Face Detection (proprietary, usage metrics — conflicts with offline/privacy); the homuler Unity MediaPipe plugin (heavy Bazel/Docker build burden per the research digest); running a model in Unity Sentis (no NPU, Editor-only mocks are detection-only).

### Step 2: Model provisioning
Write `tools/vision/fetch_models.sh` (download, SHA-256 check, copy to `Assets/StreamingAssets/Models/`). Explain why weights are never committed (constraint 4/11) and how the app loads the model from StreamingAssets (copy to `persistentDataPath` if MediaPipe needs a file path, or load from an asset buffer — choose from the docs and explain).

### Step 3: Java runner with backpressure
Create the `.androidlib` and `FaceLandmarkerRunner`: create the landmarker (CPU delegate first), one worker thread, a single "next frame" slot that newer frames overwrite (latest wins), conversion of the direct buffer into the MediaPipe image type, and a result buffer carrying `frame_capture_ns`, `frame_index`, `result_ns` (SCS clock read on result) and the compact face data. Show the threading diagram. Rejected: LIVE_STREAM listener calling straight into C# (callback threading + IL2CPP closure limits); per-face Java objects polled one by one (many JNI calls).

### Step 4: C# bridge and driver
Implement the interface, Editor stub and Android implementation; `FaceDetectionDriver` submits frames from the frame source (after task-01 preprocessing) and drains results each frame into contract types with coordinates un-scaled to the original frame. No allocations in `Update` (reuse arrays; parse into pooled observation objects). EditMode tests cover parsing and un-scaling with synthetic result buffers.

### Step 5: First device run
Build a development APK, deploy (ask before install, constraint 12), launch from Control Glasses. Verify in `adb logcat -s Unity SCS.Vision`: model loaded, results arriving with source timestamps, no exceptions. Owner checks the HUD face box tracks their test subject (a consenting person or a printed/displayed face; no bystanders). Inspect the merged APK's native libs (`unzip -l` on the APK, text only): exactly one `libc++_shared.so` for arm64-v8a; record APK size before/after.

### Step 6: Measure under load
With the XREAL session, Eye capture and stereo render running, log per result: capture→result latency and inter-result interval, for CPU and GPU delegates, with and without blendshapes, for one face, across the session length the owner sets. Write `docs/measurements/vision-landmarker-{date}.md` with constraint-2 metadata (device, Android build, glasses firmware, SDK, Control Glasses, editor, model id, delegate, input size, conditions, sample count, median, p95, max, dropped-frame fraction). Also note thermal status at start/end (from `m1-evaluation` tooling if merged, otherwise `adb shell dumpsys thermalservice` text).

### Step 7: Decide D8 and freeze the contract
Compare against the owner's recorded minimum. Keep MediaPipe (and the chosen delegate/mode) or trip the kill criterion and record the detection-only fallback as the next step (a plan edit). Freeze `face-observations` with `manage-contracts` listing all consumers under Reviewed by (task-03, task-04, task-05 and `captions-anchoring` may review by reading).

## Testing

- [ ] `FaceObservationParseTests` pass (`tools/unity/run-tests.sh EditMode`, total > 0, failed = 0)
- [ ] Device run (rung 4): results in logcat with source timestamps; no errors in `adb logcat -s Unity`; HUD box confirmed by the owner (serves "landmarker bridge works end to end")
- [ ] Measurement file complete (serves the kill criterion and D8)
- [ ] APK contains one `libc++_shared.so`; size change recorded
- [ ] Test data: no recordings stored; live view of consenting people or a displayed face only
- [ ] Existing tests still pass; `pre-commit-check` passes

## Documentation / KB Updates

- [ ] Extend `docs/ai-knowledge/architecture/vision-pipeline.md`: landmarker bridge, threading, landmark mapping table, packaging notes, measured results link
- [ ] RESEARCH.md stack table rows (tasks-vision, model) with license and check date; D8 outcome noted under decisions
- [ ] Run `check-kb-index`

## Owner Review Checklist

Check:
- [ ] License rows recorded before the Gradle dependency appeared in the diff
- [ ] Model file not committed; fetch script verifies a hash
- [ ] Results carry the source frame's capture time, not arrival time
- [ ] No managed allocations or Unity API calls off the main thread
- [ ] Measurement record complete and honest (no rounding, both delegates)

Questions you should be able to answer:
1. What happens to a frame that arrives while the model is still busy, and why is that the right choice?
2. Why do we pass results back through a polled queue instead of a callback into C#?
3. What does `jawOpen` measure, and why is it not lip reading?
4. Why must the APK contain exactly one `libc++_shared.so`?
5. What is the difference between the throughput and the latency numbers in the measurement file?

## Completion Criteria

- [ ] Face observations delivered on device with source timestamps (rung 4)
- [ ] Measurements recorded; D8 decided and logged in the plan overview's Decisions table (plan edit by the lead) and `status.md`
- [ ] Contract frozen
- [ ] Documentation / KB updates done
- [ ] Changes committed on `task/vision-face-tracking/task-02-face-landmarker-bridge`
- [ ] `status.md` updated

## Kill Criteria

- Single-face results below the owner's pre-recorded minimum rate/latency under XREAL render load with every reasonable lever tried (smaller input, CPU vs GPU delegate, blendshapes on/off, processing every Nth frame) → plan kill criterion 1: detection-only fallback (D8).
- Native library conflict that one shared `libc++_shared.so` plus packaging options cannot resolve → plan kill criterion 3: stop and bring options.

## Risks, Open Questions, Decisions Needed

- `litertlm-android` transitive dependency size and native libs — measure APK delta; exclude only if the docs say it is optional (provisional: keep).
- GPU delegate contention with XREAL rendering — measured, not assumed.
- Model file license wording may differ from the code license — re-check the model card at execution; stop if unclear (constraint 4).
- Decision needed: minimum result rate/latency (owner, before step 6); delegate and running mode (step 7); D8.
