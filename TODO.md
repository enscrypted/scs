# Project Roadmap & TODO

## Phase 1: The Hardware Handshake
- [ ] **Unity I/O Manager**
    - [ ] Implement `Android.Hardware.Usb` permission handling.
    - [ ] Verify USB enumeration of Rode Wireless Micro.
    - [ ] Verify USB enumeration of XREAL Air 2 Ultra sensors.
- [ ] **Stress Test**
    - [ ] Validate simultaneous Mic and Camera usage without crash.

## Phase 1.5: The Adaptive Core (v2.0)
- [ ] **Hardware Profiling**
    - [ ] Implement `HardwareProfiler.cs` to detect Snapdragon 8 Elite.
    - [ ] Implement `ModelLoader.cs` to handle Tier 1/2/3 model selection.
- [ ] **Thermal Management**
    - [ ] Integrate Unity Adaptive Performance API.
    - [ ] Implement dynamic tier downgrading on thermal throttling (>40°C).

## Phase 2: The NPU Core (Audio)
- [ ] **Whisper.cpp Integration**
    - [ ] Compile `libwhisper_qnn.so` for `arm64-v8a` with QNN/INT4 support.
    - [ ] Implement `InferenceEngine.cs` bridge (P/Invoke).
    - [ ] Benchmark `Medium.en-q4_0` model speed (<200ms target on S25 Ultra).
- [ ] **Sliding Ring Buffer**
    - [ ] Implement 30s circular buffer in `AudioManager.cs`.
    - [ ] Implement 500ms overlapping inference logic.
    - [ ] Implement stable vs. unstable token diffing.

## Phase 3: The Spatial Anchor (Vision)
- [ ] **Face Tracking**
    - [ ] Integrate MediaPipe Face Mesh task.
    - [ ] Implement `FaceTracker.cs` to extract lip landmarks (13, 14).
    - [ ] Implement Visual VAD logic (LipDelta > 5mm).
- [ ] **Spatial Rendering**
    - [ ] Integrate NRSDK 2.2.
    - [ ] Implement `AnchorSystem.cs` to map 2D face coords to 3D depth mesh.
    - [ ] Implement `OneEuroFilter.cs` for coordinate stabilization.
    - [ ] Implement inertial prediction for occlusion handling.

## Phase 4: UI & UX
- [ ] **Phone UI (`UIManager.cs`)**
    - [ ] Create settings screen (Anchoring mode, Translation toggle, Colors).
    - [ ] Implement `SettingsData.cs` serialization.
- [ ] **In-Glass UI**
    - [ ] Design subtitle text prefab (SDF font for readability).
    - [ ] Implement fade-in/out animations.

## Phase 5: Translation (Stretch Goal)
- [ ] **NLLB Integration**
    - [ ] Compile `libonnxruntime.so` for Android.
    - [ ] Implement translation pipeline in `InferenceEngine.cs`.

## Phase 6: Testing & Optimization
- [ ] **Unit Tests**
    - [ ] Write NUnit tests for Ring Buffer logic.
    - [ ] Write Native tests for Whisper inference.
- [ ] **Profiling**
    - [ ] Run Valgrind on native code to check for memory leaks.
    - [ ] Profile thermal performance on S24.
