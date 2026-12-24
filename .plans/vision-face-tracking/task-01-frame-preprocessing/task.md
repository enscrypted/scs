# Task: Eye frame preprocessing (YUV → downscaled RGBA)

**Plan**: Vision: faces in Eye frames, tracking, and visual speech activity (vision-face-tracking)
**Phase**: —
**Task ID (phase-local)**: task-01
**Task Path**: task-01-frame-preprocessing
**Depends On**: None within this plan (requires the `timebase-replay` plan merged)
**Issue**: none
**Milestone**: [M1 one speaker, quiet room](../../ROADMAP.md#1-product-goal-and-milestones)
**Verification rung required**: 2 (EditMode) for conversion correctness; 4 (device timing) for the cost comparison
**Revisit before executing**: ⚠ `timebase-replay` `phase-2/task-03-clock-domain-probe` (clock-domain probe: Eye resolution, plane strides, frame interval) and task-05 (how the XREAL frame source exposes planes)

What may change: the target downscale size; whether the frame source hands over CPU plane pointers, copied managed arrays or textures; whether a GPU path is worth measuring at all.

## Objective

Turn each Eye frame (YUV 4:2:0, three planes) into a small RGBA image (8 bits per channel, alpha fixed at 255) in the layout MediaPipe's `ByteBuffer` image path accepts, without per-frame allocations, and measure on the S25 whether a CPU or a GPU conversion path costs less in the full XR app.

## Why it matters

The face model (task-02) wants a small RGB image; the Eye delivers larger YUV frames. Conversion runs for every processed frame alongside stereo rendering, so its cost directly eats the frame budget (an AGENTS.md risk area). Getting colour and orientation right here prevents subtle accuracy loss later.

## Concepts you will learn

- **YUV 4:2:0 and planes/strides.** Cameras usually deliver brightness (Y) at full resolution and colour difference (U, V / Cb, Cr) at half resolution in both directions, because eyes notice brightness detail more than colour detail. Each plane is a 2D array, but rows can be padded: the *stride* (bytes per row) may exceed the width, so code must index with stride, not width. I420 stores Y, then U, then V as separate planes.
  Links: [Android `ImageFormat.YUV_420_888`](https://developer.android.com/reference/android/graphics/ImageFormat#YUV_420_888), [Chroma subsampling](https://en.wikipedia.org/wiki/Chroma_subsampling)
- **YUV → RGB conversion: matrix and range.** Converting needs the right matrix (BT.601 for SD-style cameras, BT.709 for HD) and the right range (limited "video" range 16–235 vs full 0–255). Getting either wrong shifts colours and contrast; a face model trained on correct RGB may lose accuracy. The camera does not document which it uses, so we test with synthetic colour bars and confirm against the SDK's own RGB_888 output on device.
  Links: [YCbCr](https://en.wikipedia.org/wiki/YCbCr), [ITU-R BT.601](https://www.itu.int/rec/R-REC-BT.601), [ITU-R BT.709](https://www.itu.int/rec/R-REC-BT.709)
- **Downscaling and aliasing.** Throwing away pixels (nearest neighbour) is fast but creates aliasing (jagged edges, shimmering) that can make landmarks jitter frame to frame. Averaging blocks of pixels (box filter) or bilinear sampling is a cheap low-pass filter. Downscaling by an integer factor with box averaging is simple and well behaved.
  Links: [Image scaling](https://en.wikipedia.org/wiki/Image_scaling)
- **CPU vs GPU path and readback cost.** A shader can convert and scale on the GPU almost for free, but getting pixels *back* to the CPU (for MediaPipe's Java API) costs a readback; `AsyncGPUReadback` avoids stalling but adds frames of latency. A CPU loop has no readback but uses CPU time the ASR also needs. Only a device measurement decides.
  Links: [Unity `AsyncGPUReadback`](https://docs.unity3d.com/6000.0/Documentation/ScriptReference/Rendering.AsyncGPUReadback.html), [Unity Compute shaders](https://docs.unity3d.com/6000.0/Documentation/Manual/class-ComputeShader.html)
- **What the model's image input accepts.** MediaPipe's Java image type (`MPImage`) built from a `ByteBuffer` (`ByteBufferImageBuilder`) is turned into a model input by `AndroidPacketCreator.createImage`, which accepts only `IMAGE_FORMAT_RGBA` (4 channels), `IMAGE_FORMAT_RGB` (3 channels) and `IMAGE_FORMAT_ALPHA` for `ByteBuffer` storage and rejects YUV formats (read in the MediaPipe source on `master`, 2026-12-24). Its RGB path computes a row step padded to a multiple of 4 bytes, so a tightly packed RGB buffer is only unambiguous when `width × 3` is a multiple of 4. We therefore emit **RGBA**: every row is `width × 4` bytes with no padding question, at the cost of one extra byte per pixel.
  Links: [MediaPipe `ByteBufferImageBuilder`](https://ai.google.dev/edge/api/mediapipe/java/com/google/mediapipe/framework/image/ByteBufferImageBuilder), [MediaPipe `MPImage`](https://ai.google.dev/edge/api/mediapipe/java/com/google/mediapipe/framework/image/MPImage), [`AndroidPacketCreator.java` (source)](https://github.com/google-ai-edge/mediapipe/blob/master/mediapipe/java/com/google/mediapipe/framework/AndroidPacketCreator.java)
- **Direct ByteBuffers across JNI.** A Java direct `ByteBuffer` wraps native memory that both C# (via its address) and Java can see, so a frame can be handed to Java without copying a managed array through JNI on every frame.
  Links: [Java `ByteBuffer`](https://developer.android.com/reference/java/nio/ByteBuffer), [Android JNI tips](https://developer.android.com/training/articles/perf-jni)

## Context

- Frame source and sample type: `timebase-replay` plan (`contracts/sensor-samples.md`, task-05 XREAL frame source, task-06 replay source). Use the names that contract froze; this task consumes the frame sample (planes, width, height, strides, capture timestamp) and does not modify it.
- XREAL facts (local 3.1.9 Preview package, read only): frames default to YUV_I420; the SDK reads CPU plane pointers internally via `XREALPlugin.TryGetRGBCameraDataPlane(frameHandle, plane, out IntPtr, out Vector2Int)` and also offers RGB_888 via `SetRGBCameraImageFormat` (useful as a colour reference). Never copy SDK code.
- Field test: about 30 fps, resolution not recorded (RESEARCH.md gate 3). Resolution comes from `timebase-replay` `phase-2/task-03-clock-domain-probe`.
- Prior art (third-party, no license, do not copy code) downscaled Eye frames to about 640 px before face landmarks (research digest; unverified for our camera).
- Conventions: AGENTS.md constraints 8–10 (asmdefs, C# 9, no allocations in `Update`); SCS-Unity-Project/AGENTS.md native bridge pattern.
- Execution gates: [ROADMAP section 7](../../ROADMAP.md#7-how-blocks-are-executed-learning-mode).

## Before You Start

- [ ] Every task in `Depends On` is `complete` or `adapted` with review `passed` or `waived` on the plan branch (merged); the `timebase-replay` plan PR is merged into `master`
- [ ] This task's `status.md` is not already `in-progress` or `complete` (if it is, investigate first)
- [ ] Read `timebase-replay` `phase-2/task-03-clock-domain-probe`'s measurement record (Eye resolution, strides, frame interval) and adjust the downscale target here (⚠ revisit)
- [ ] Read the referenced docs and contracts:
  - `.plans/timebase-replay/contracts/sensor-samples.md` (or its merged KB doc)
  - `.plans/vision-face-tracking/contracts/face-observations.md` (output coordinates are relative to the original frame)
  - `docs/ai-knowledge/development/headless-verification.md`
- [ ] Owner decides the target downscale size (long side in pixels) from the measured resolution and records it in `status.md` before step 3

## Scope

**In**: YUV I420 → RGBA conversion (matrix and range selectable), integer-factor box downscale, pooled output buffers, a preprocessor component that turns a frame sample into a model-input buffer plus the scale factors needed to map back to original coordinates; a direct-buffer handoff helper; a measured CPU vs GPU comparison on device.
**Out**: running any face model (task-02); colour correction or exposure handling; rotating/cropping to regions of interest (later optimisation); storing frames.

## File Ownership

| File | Action | Notes |
|------|--------|-------|
| `SCS-Unity-Project/Assets/SCS/Core/Vision/YuvToRgb.cs` | create | Engine-free conversion + box downscale over spans/arrays, stride-aware |
| `SCS-Unity-Project/Assets/SCS/Core/Vision/ModelInputFrame.cs` | create | Pooled RGBA output buffer (row = width × 4 bytes) + scale/offset metadata + source capture time |
| `SCS-Unity-Project/Assets/SCS/Core/Vision/FramePreprocessor.cs` | create | Chooses factor, owns pool, converts one frame sample |
| `SCS-Unity-Project/Assets/SCS/Runtime/Vision/GpuFramePreprocessor.cs` | create | Measurement-only GPU path (shader + `AsyncGPUReadback`); deleted or kept per the decision in step 5 |
| `SCS-Unity-Project/Assets/SCS/Runtime/Vision/Shaders/YuvToRgbDownscale.shader` (or `.compute`) | create | Only if the GPU path is measured |
| `SCS-Unity-Project/Assets/SCS/Runtime/Vision/VisionTimingProbe.cs` | create | Dev-build timing log (tag `SCS.Vision`) |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Vision/YuvToRgbTests.cs` | create | Synthetic colour bars, gradients, odd strides |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Vision/FramePreprocessorTests.cs` | create | Scale metadata, pooling (no growth), coordinate mapping |
| `docs/measurements/vision-preprocess-{YYYY-MM-DD}.md` | create | Device timing record (date from `date`) |
| folder `.meta` files | create via import | Never by hand (constraint 6) |

### Do NOT Modify

- `timebase-replay` frame source, sample types and replay code — consume only; propose changes as a plan edit
- `SCS-Unity-Project/Assets/SCS/XREAL/Runtime/LensDimmingReset.cs`, `SCS-Unity-Project/Assets/Plugins/Android/ScsGlassesNet.androidlib/` — unrelated
- `SCS-Unity-Project/ProjectSettings/*` — call out any needed change to the owner instead (AGENTS.md "Things to Avoid" 3)

## Implementation Steps

Follow the [learning-mode gates](../../ROADMAP.md#7-how-blocks-are-executed-learning-mode): explain concepts and approach first, then one step at a time.

### Step 1: Explain the frame layout we get and the layout the model wants
Read `timebase-replay` `phase-2/task-03-clock-domain-probe`'s record and the frame sample type. Explain to the owner, with a small diagram, the three planes, their sizes and strides for the measured resolution, and which conversion matrix/range is the working assumption. Then confirm the output layout against the MediaPipe version pinned for task-02 (re-check `AndroidPacketCreator.createImage` / `ByteBufferImageBuilder` docs for that release): the plan's decision is RGBA, 8 bits per channel, tightly packed rows, alpha 255. If that release no longer accepts RGBA from a `ByteBuffer`, switch to RGB with the model-input width chosen as a multiple of 4 and record the adaptation. Alternatives rejected: converting via `Texture2D` reads on the main thread (stalls); asking the SDK for RGB_888 for every frame (SDK conversion cost is unknown and doubles memory traffic; keep it as a colour reference only).

### Step 2: Engine-free conversion with tests first
Write `YuvToRgbTests` first: synthetic I420 colour bars (known Y/U/V per bar → expected RGB within ±2 per channel for both BT.601 and BT.709, limited and full range; alpha always 255), a gradient, a frame with stride > width, and a check that each output row is exactly `width × 4` bytes. Then implement `YuvToRgb` (integer fixed-point math, stride-aware, combined with integer-factor box downscale so each output pixel averages a block of Y and the matching chroma sample). Show the inner loop and explain why it allocates nothing. Rejected: floating-point per pixel (slower on CPU, no accuracy benefit at 8-bit), nearest-neighbour (aliasing).

### Step 3: Preprocessor, pooling and coordinate mapping
Implement `ModelInputFrame` (RGBA bytes, width, height, `scaleX/scaleY`, offsets, source `frame_capture_ns`, source frame index) and `FramePreprocessor` (picks the integer factor from the owner's target long side, keeps a small fixed pool so a buffer in use by the model is never overwritten). Tests: mapping a model-input pixel back to original normalised coordinates; pool never grows over many frames; odd dimensions handled. Explain why coordinates must map back to the *original* frame (contract requirement 3; intrinsics belong to the original resolution).

### Step 4: Direct-buffer handoff (no model yet)
Add a helper that exposes a pooled buffer as a Java direct `ByteBuffer` (allocated once, reused) so task-02 can hand frames to Java without per-frame managed→Java copies. In this task the Java side only reads the buffer size and one checksum to prove the handoff works on device; keep that throwaway check out of committed production code or behind a dev flag. Explain JNI cost: one call per frame vs copying arrays through JNI. Rejected: `AndroidJavaObject.Call` with a `byte[]` per frame (copies and allocates).

### Step 5: Measure CPU vs GPU on device
Build a development APK with the XREAL session, Eye capture and stereo render running and `VisionTimingProbe` logging, per frame, conversion time and (GPU path) readback latency, using the SCS clock. Run both paths for the same session length on the same day; pull the log (text only) and compute median and tail with a small script or by hand. Write `docs/measurements/vision-preprocess-{date}.md` with all constraint-2 metadata (device, Android build, glasses firmware, SDK, Control Glasses, editor, resolution in/out, path, sample count, median, p95/max). Owner picks the path; delete the losing path's code or keep it behind a define with a one-line reason in `status.md`. Note whether the SDK's own Y/U/V texture uploads already cost main-thread time (they happen inside the SDK).

### Step 6: Colour sanity on device
With the owner's per-case permission only (constraint 3) — or with a synthetic target such as a printed colour chart in view and no people — compare a converted frame against the SDK's RGB_888 output numerically (mean absolute difference per channel via a dev-only log line or a dumped frame the owner inspects). Record which matrix/range matches. If no permission, record the matrix/range as "assumed, unverified" in the KB doc.

## Testing

- [ ] `YuvToRgbTests`, `FramePreprocessorTests` pass: `tools/unity/run-tests.sh EditMode`, results XML total > 0, failed = 0 (serves Verification Strategy "frame conversion correctness")
- [ ] Device run (rung 4): logcat `SCS.Vision` timing lines for both paths; no errors in `adb logcat -s Unity`; measurement file written (serves "conversion cost on device")
- [ ] Hot-path check: no allocations per frame (Unity Profiler GC Alloc column over the adb tunnel, or the pool-growth test plus code review)
- [ ] Test data: synthetic frames only in tests; live device run with no people in view, or consenting people only
- [ ] Existing tests still pass
- [ ] `pre-commit-check` passes

## Documentation / KB Updates

- [ ] Create `docs/ai-knowledge/architecture/vision-pipeline.md` (owned along the plan's dependency chain: tasks 02–05 extend it; see Conflict Avoidance Notes) (frontmatter with `last_updated` from `date`, Context keywords: YUV, I420, stride, BT.601, downscale, direct ByteBuffer) with the preprocessing section; later tasks extend it
- [ ] Run `check-kb-index`
- [ ] No RESEARCH.md change unless the measured resolution/strides add to the Eye evidence row (then update it with the measurement link)

## Owner Review Checklist

Check:
- [ ] Tests cover limited and full range, both matrices, and stride > width
- [ ] No allocations in the per-frame path; pool size and reuse are clear
- [ ] Output coordinates map back to the original frame
- [ ] The measurement file has every constraint-2 field and no rounded or estimated numbers

Questions you should be able to answer:
1. Why can't we index the Y plane with `y * width + x`?
2. What visual symptom would a limited/full range mix-up cause, and how would our test catch it?
3. Why does box averaging reduce landmark jitter compared with dropping pixels?
4. Where does the GPU path's extra latency come from, and why might the CPU path still lose?
5. Why do model results have to be expressed in original-frame coordinates?

## Completion Criteria

- [ ] Conversion and preprocessing tests pass (rung 2)
- [ ] Device timing for the chosen path (and the rejected one) recorded with full metadata (rung 4)
- [ ] Chosen path and the matrix/range assumption recorded in `status.md` and the KB doc
- [ ] Documentation / KB updates done
- [ ] Changes committed on `task/vision-face-tracking/task-01-frame-preprocessing`
- [ ] `status.md` updated

## Kill Criteria

- If neither path converts frames within the per-frame budget the owner sets before measuring (record it in `status.md`, e.g. a fraction of the measured frame interval) under XREAL render load → reduce the processed frame rate (process every Nth frame, timestamps kept) and record it; if even that fails the plan-level kill criterion 1 discussion starts early.

## Risks, Open Questions, Decisions Needed

- Resolution, strides and plane exposure unknown until `timebase-replay` `phase-2/task-03-clock-domain-probe` / `phase-3/task-05-xreal-device-sources` — ⚠ revisit; provisional: CPU plane pointers, integer downscale to the owner's target.
- Camera colour matrix/range undocumented — provisional: BT.601 limited range, verified in step 6 if permitted.
- Output layout RGBA vs RGB — decided RGBA (MediaPipe `ByteBuffer` path accepts RGBA/RGB/ALPHA only; RGBA avoids row-padding ambiguity); re-confirmed in step 1 for the pinned release.
- `unsafe` code may be needed to read native plane pointers efficiently — needs `allowUnsafeCode` in the asmdef; ask the owner, explain the trade-off (speed vs safety), alternative `Marshal.Copy` into a pooled array.
- Decision needed from the owner: target downscale long side (step 3), chosen path (step 5).

## Conflict Avoidance Notes

- `docs/ai-knowledge/architecture/vision-pipeline.md` is created here and extended by tasks 02, 03, 04 and 05. The plan is a strict chain (01 → 02 → 03 → 04 → 05), so no two of these tasks run in parallel (ROADMAP section 3, convention 10).
