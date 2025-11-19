# Technical Specification: Spatial Captioning System (SCS) v2.0

## 1. System Overview

**Project Title:** SCS (Spatial Captioning System)
**Target Hardware:** Samsung Galaxy S25 Ultra (Snapdragon 8 Elite) + XREAL Air 2 Ultra
**Core Constraints:**
* **100% Offline Operation:** No cloud APIs (AWS/Azure/Google).
* **Privacy First:** Zero data egress.
* **Ultra-Low Latency:** <300ms glass-to-glass latency (leveraging Snapdragon 8 Elite NPU).
* **Spatial Computing:** 6DoF text anchoring with "Adaptive Tiering" based on available hardware compute.

---

## 2. Hardware Architecture

The system utilizes a **Tethered Compute** topology. The S25 Ultra serves as the high-performance edge node, capable of running Transformer-class models (Whisper Medium) locally due to the ~45% NPU performance uplift of the Snapdragon 8 Elite over the Gen 3.

### 2.1 Bill of Materials (BOM)

| Component | Model | Technical Justification |
| :--- | :--- | :--- |
| **Compute Node** | **Samsung Galaxy S25 Ultra** | **Snapdragon 8 Elite**. The Hexagon NPU in this chipset is 45% faster than the S24, enabling the use of `Small` or `Medium` Whisper models at real-time speeds. **12GB/16GB RAM** enables simultaneous execution of LLM translation and SLAM tracking. |
| **Visual Interface** | **XREAL Air 2 Ultra** | **Dual 3D Environment Sensors**. Provides raw SLAM/Depth data for 6DoF anchoring. Essential for "World Locking" text to a moving speaker. |
| **Audio Capture** | **Rode Wireless Micro** | **USB-C Receiver (2.4GHz)**. Bypasses Bluetooth latency (~150ms). The S25 Ultra's advanced USB controller handles high-throughput simultaneous audio/video streams efficiently. |
| **I/O Hub** | **Viture USB-C XR Adapter** | **Power/Data Splitter**. Splits the S25's USB-C 3.2 port into **DP Alt Mode** (Video) and **USB 3.0 Data** (Audio/Power). |

### 2.2 Signal Flow & NPU Offload

```mermaid
graph TD
    Mic[Rode Wireless Micro] -->|PCM 16kHz| CPU[Oryon CPU]
    CPU -->|Ring Buffer Control| NPU[Hexagon NPU]
    NPU -->|Whisper Inference| NPU
    NPU -->|NLLB Translation| NPU
    Camera[XREAL Sensors] -->|SLAM Data| GPU[Adreno 840]
    GPU -->|Depth Mesh Generation| GPU
    NPU -->|Text Output| GPU
    GPU -->|Composited AR Frame| Display[XREAL Glasses]
```

---

## 3. Software Architecture: The Adaptive Core

To support "beefed up" capabilities on the S25 Ultra while remaining compatible with older hardware, the architecture implements an **Adaptive Model Loader**.

### 3.1 Hardware Handshake & Tiering
On application launch, the system queries `SystemInfo.processorType` and `SystemInfo.systemMemorySize` to assign a **Hardware Tier**.

* **Tier 1 (Legacy/Base):** S23/S24 Base (8GB RAM).
    * *Model:* Whisper `Base.en-q5_0`.
    * *Vision:* Face Mesh @ 15 FPS.
* **Tier 2 (Performance):** S24 Ultra / S25 Base (12GB RAM).
    * *Model:* Whisper `Small.en-q5_0`.
    * *Vision:* Face Mesh @ 30 FPS.
* **Tier 3 (Elite/Ultra):** S25 Ultra (Snapdragon 8 Elite + 12/16GB RAM).
    * *Model:* Whisper `Medium.en-q5_0` (High Accuracy).
    * *Vision:* Face Mesh @ 60 FPS + Iris Tracking.
    * *Feature:* "Multimodal VAD" (Lip Reading + Audio Fusion).

### 3.2 The "Hearing" Pipeline (S25 Ultra Optimized)
**Objective:** Run higher-accuracy models without sacrificing latency.

* **Engine:** `Whisper.cpp` (Vulkan/NPU Backend).
* **Model:** `Small.en` or `Medium.en` (Quantized).
* **S25 Optimization:** The Snapdragon 8 Elite NPU supports **INT4** precision natively. By quantizing the `Medium` model to 4-bit (`q4_0`), it fits entirely in the NPU's dedicated High Performance Memory (HPM), reducing inference time to <200ms.

### 3.3 The "Seeing" Pipeline (Vision)
**Objective:** High-precision anchoring.

* **Engine:** MediaPipe Face Mesh.
* **S25 Optimization:** The Adreno 840 GPU allows for **Dense Mesh** tracking (478 landmarks) at 60 FPS.
* **Logic:**
    * **V-VAD (Visual Voice Activity Detection):** On Tier 3 hardware, compute `LipDelta` on every frame (60Hz) for millisecond-level synchronization between lip movement and text appearance.

---

## 4. Technical Implementation Roadmap

### Phase 1: The Adaptive Loader
* **Task:** Implement `HardwareProfiler.cs`.
* **Logic:**
    ```csharp
    if (SystemInfo.systemMemorySize > 11000 && SystemInfo.processorType.Contains("Snapdragon 8 Elite")) {
        ModelPath = "whisper-medium-q4_0.bin"; // Load the heavy model
        TrackingRate = 60;
    } else {
        ModelPath = "whisper-base-q5_0.bin"; // Fallback
        TrackingRate = 30;
    }
    ```
* **Goal:** Ensure the app doesn't crash on lower-end devices while unlocking full power on the S25 Ultra.

### Phase 2: NPU-Specific Compilation
* **Task:** Compile `libwhisper.so` with **QNN (Qualcomm Neural Network)** delegates.
* **Why:** Standard Android builds use CPU or generic GPU delegates. The S25 Ultra requires QNN drivers to access the Hexagon NPU's "INT4" acceleration features.

### Phase 3: Thermal Management (Adaptive Performance)
* **Task:** Integrate **Unity Adaptive Performance (Samsung Provider)**.
* **Logic:** The Snapdragon 8 Elite runs hot under full load.
    * *Monitor:* `AdaptivePerformance.Instance.ThermalStatus.ThermalMetrics.TemperatureLevel`.
    * *Action:* If Temp > 40°C, dynamically downgrade Tier 3 -> Tier 2 (Switch to `Small` model and 30 FPS tracking) to prevent OS-level throttling.

---

## 5. Technical Differentiators (The "Moats")

### 5.1 The "Accuracy" Moat (Medium Model)
Most real-time captioning apps use `Tiny` or `Base` models due to compute constraints.
* **Advantage:** With the S25 Ultra, running `Whisper Medium` locally allows for near-perfect transcription of accents, technical jargon, and fast speech—capabilities usually reserved for cloud APIs.

### 5.2 The "Multimodal" Moat
The S25 Ultra's compute headroom allows for **Sensor Fusion**.
* **Implementation:** Instead of relying solely on audio volume to detect speech, Tier 3 hardware runs a lightweight CNN (Convolutional Neural Network) on the mouth region to perform **Visual Speech Recognition (Lip Reading)**.
* **Result:** Text only appears when the *specific person you are looking at* is physically moving their lips, completely solving the "Cocktail Party Problem" (speech in noise).

---

## 6. Proposed Project Structure

```text
/SCS-Unity-Project
├── /Assets
│   ├── /Plugins/Android
│   │   ├── libwhisper_qnn.so      # Qualcomm QNN Optimized Library
│   ├── /Scripts
│   │   ├── /Core
│   │   │   ├── HardwareProfiler.cs # Detects S25 Ultra vs S24
│   │   │   ├── ModelLoader.cs      # Swaps .bin files at runtime
│   ├── /StreamingAssets
│   │   ├── /Models
│   │   │   ├── whisper-medium-q4.bin  # Tier 3 (S25 Ultra)
│   │   │   ├── whisper-small-q5.bin   # Tier 2 (S24 Ultra)
│   │   │   ├── whisper-base-q5.bin    # Tier 1 (Fallback)
```
