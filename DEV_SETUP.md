# Development Environment Setup (Ubuntu)

This guide outlines the steps to set up your development environment for the Spatial Captioning System (SCS) v2.0 on Ubuntu.

## Prerequisites

*   Ubuntu 20.04 or later
*   Admin (sudo) access
*   Samsung Galaxy S25 Ultra (for on-device testing)
*   XREAL Air 2 Ultra

## 1. System Dependencies

Install essential build tools, libraries, and memory profiling tools:

```bash
sudo apt update
sudo apt install -y build-essential cmake git git-lfs curl unzip tar
sudo apt install -y libvulkan-dev vulkan-tools # For NPU/GPU acceleration
sudo apt install -y valgrind # For memory profiling
sudo apt install -y python3-pip # For Python scripts
sudo apt install -y adb # Android Debug Bridge
```

## 2. Android SDK & NDK

1.  Download the **Android Command Line Tools** from [developer.android.com](https://developer.android.com/studio#command-tools).
2.  Extract to a location like `~/Android/Sdk`.
3.  Set environment variables in your `~/.bashrc` or `~/.zshrc`:

    ```bash
    export ANDROID_HOME=$HOME/Android/Sdk
    export PATH=$PATH:$ANDROID_HOME/cmdline-tools/latest/bin
    export PATH=$PATH:$ANDROID_HOME/platform-tools
    export PATH=$PATH:$ANDROID_HOME/ndk/25.2.9519653 # Adjust version as needed
    ```

4.  Install SDK components:

    ```bash
    sdkmanager --install "platform-tools" "platforms;android-34" "build-tools;34.0.0" "ndk;25.2.9519653" "cmake;3.22.1"
    ```

## 3. Qualcomm AI Stack (QNN SDK)

Required for Snapdragon 8 Elite NPU support.

1.  Register and download the **Qualcomm AI Engine Direct SDK (QNN)** from [Qualcomm Developer Network](https://developer.qualcomm.com/software/qualcomm-ai-engine-direct-sdk).
2.  Extract to `~/Qualcomm/QNN`.
3.  Set environment variable:
    ```bash
    export QNN_SDK_ROOT=$HOME/Qualcomm/QNN
    ```

## 4. Unity Hub & Editor

1.  Install **Unity Hub**:
    ```bash
    sudo sh -c 'echo "deb https://hub.unity3d.com/linux/repos/deb stable main" > /etc/apt/sources.list.d/unityhub.list'
    wget -qO - https://hub.unity3d.com/linux/keys/public | sudo apt-key add -
    sudo apt update
    sudo apt install unityhub
    ```

2.  Install **Unity 2022.3 LTS** via Unity Hub.
3.  **Modules:** Ensure you check:
    *   Android Build Support
    *   OpenJDK
    *   Android SDK & NDK Tools

## 5. Unity Packages

### NRSDK (XREAL)
1.  Download `NRSDKForUnity_Release_2.2.0.unitypackage` from the [XREAL Developer Site](https://developer.xreal.com/download).
2.  In Unity: **Assets > Import Package > Custom Package...**

### MediaPipe Unity Plugin
1.  Download the latest release from [homuler/MediaPipeUnityPlugin](https://github.com/homuler/MediaPipeUnityPlugin).
2.  Follow the installation instructions to import the package via UPM or `.unitypackage`.

## 6. Linux USB Rules (udev)

To allow non-root access to the S25 Ultra and XREAL glasses:

1.  Create `/etc/udev/rules.d/51-android.rules`:
    ```bash
    # Samsung Galaxy S25 Ultra
    SUBSYSTEM=="usb", ATTR{idVendor}=="04e8", MODE="0666", GROUP="plugdev"
    # XREAL Air 2 Ultra
    SUBSYSTEM=="usb", ATTR{idVendor}=="3318", MODE="0666", GROUP="plugdev"
    ```
2.  Reload rules:
    ```bash
    sudo udevadm control --reload-rules
    sudo udevadm trigger
    ```

## 7. Model Acquisition

Download the required models to `SCS-Unity-Project/Assets/StreamingAssets/Models/`:

```bash
cd SCS-Unity-Project/Assets/StreamingAssets/Models/

# Whisper Models (Quantized)
wget https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-medium.en-q4_0.bin -O whisper-medium-q4.bin
wget https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-small.en-q5_0.bin -O whisper-small-q5.bin
wget https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-base.en-q5_0.bin -O whisper-base-q5.bin

# NLLB-200 (Translation)
# (Add link to quantized ONNX model when available)
```

## 8. C++ Native Plugin Build

1.  Navigate to `Native/`:
    ```bash
    cd SCS-Unity-Project/Native
    ```
2.  Build with QNN support (ensure `QNN_SDK_ROOT` is set):
    ```bash
    mkdir build && cd build
    cmake -DCMAKE_TOOLCHAIN_FILE=$ANDROID_NDK_HOME/build/cmake/android.toolchain.cmake \
          -DANDROID_ABI=arm64-v8a \
          -DQNN_SDK_ROOT=$QNN_SDK_ROOT \
          ..
    make
    ```

## 9. Testing

*   **Unity Tests:** Run via Test Runner.
*   **Native Tests (Valgrind):**
    ```bash
    cd SCS-Unity-Project/Native/tests
    ./run_native_tests.sh
    ```
