# Development setup

The checked-in `SCS-Unity-Project` is an **early Unity project shell**: no scene, speech model or XREAL SDK; its only code is the project-settings scripts, the Android 17 glasses-network plug-in and the lens-dimming reset (section 8a). This guide sets up a macOS (Apple silicon) development machine, the Galaxy S25 and the XREAL One Pro + Eye. Versions below were checked on 2026-12-23; look up the current version of each tool at install time and record what you installed.

**Current state (2026-12-23):** the reference Mac has an external APFS dev drive (section 3) with Unity 6000.0.85f2 (Apple silicon) and its Android modules installed via the Unity CLI, the XREAL SDK 3.1.9 Preview embedded locally (gitignored), the package and Gradle caches on the drive, scrcpy, and the Python evaluation venv. Control Glasses 3.1.2 Preview is installed on the phone and wireless adb works. The project has been opened, its first-open settings applied with **SCS > Apply Project Settings** and committed, and it compiles cleanly with the XREAL package.

**Update (2026-12-24):** glasses firmware is 15.1.03.714 (updated 2026-12-23). XREAL's own sample scenes ran on the S25 under Android 17 with three workarounds, all described in section 8a; SCS carries two of them (network binding, Gradle flag), and the third (Control Glasses) is a local, never-distributed patch. An SCS APK with these changes has not been built or run yet.

## 1. Toolchain checklist

| Tool | Version (2026-12-23) | Needed for | Notes |
| --- | --- | --- | --- |
| Unity Hub | 4.0.4 | Personal license sign-in, opening projects | Stays on the internal disk. Hub 4 removed the `--headless` command line; use the Unity CLI for scripted installs |
| Unity editor | **6000.0.85f2** (Apple silicon) | Everything | Pinned in `ProjectVersion.txt`; see section 2 |
| Android Build Support module | bundled with the editor: OpenJDK 17.0.18, NDK r27c, SDK build-tools 36.0.0, platform-tools 37.0.1, platforms 34–37, command-line tools 16.0 | Android builds | About 15 GB installed with the editor (Unity release API). CMake is not bundled; install it with `sdkmanager` only when C/C++ plugins exist |
| adb | platform-tools 37.0.0 or newer | Device link | Use one adb on `PATH` (see section 7) |
| XREAL Unity SDK + Control Glasses | SDK 3.1.0 stable or 3.1.9 Preview with Control Glasses 3.1.2 Preview | Glasses | Local only, never committed (section 5) |
| IDE | Rider 2026.3.2 (free non-commercial license) or VS Code with the Unity extension | C# editing and debugging | Rider 2025.1.2 is unverified with Unity 6.3/6.7; update before evaluating those lines |
| .NET SDK | 11.0.101 | `csharp-ls` 0.30.0 and CSharpier 1.4.3 (both need .NET 11) | Optional; Unity itself does not need a system .NET SDK. Language servers also need the `.csproj` files an IDE package generates |
| Unity CLI (`unity`) | 1.4.0, macOS 14+ | Scripted editor/module installs; driving an open Editor | Install with `UNITY_CLI_SKIP_SETUP=1` so it does not auto-configure agents. Shares its install path with the Hub |
| Android Studio | Rabbit 3 (2026.2.3) Patch 1 (build AI-262.10968.63.2623.17261753), Apple-chip build | Kotlin/C++ plugin projects, native debugging, profiler | Installed on the dev drive (section 3); about 3.2 GB plus its SDK |
| Python | 3.13, in a venv | Evaluation and audio-analysis tools (section 10) | Never install packages globally |
| scrcpy | 5.2 | Optional: mirror and tap the phone while wearing the glasses | |
| Chrome | current | Glasses firmware updates (WebUSB) | |

## 2. Unity version decision

- **Pinned: 6000.0.85f2** (2026-11-03, revision b028303d8e7d), the latest patch of Unity 6.0 LTS, which is the only Unity 6 line XREAL lists ([XREAL Getting Started](https://docs.xreal.com/Getting%20Started%20with%20XREAL%20SDK)). It replaces 6000.0.23f1, which is affected by CVE-2025-59489 (fixed in 6000.0.58f2; [Unity advisory](https://unity.com/security/sept-2025-01)).
- Unity 6.0 standard support ended in October 2026 for Personal users ([Unity 6 support](https://unity.com/releases/unity-6/support)); whether more 6.0 patches ship is unknown.
- **6000.3 LTS (6000.3.31f1, supported to December 2027) is evaluated at the first XREAL test build** (TODO gate). 6000.0.85f2 itself already built the XREAL samples with Gradle 9.3.1 / AGP 9.1.1 (observed 2026-12-23), which needs the `android.uniquePackageNames=false` flag (section 8a); a duplicate `libc++_shared.so` may still need handling when native plugins arrive. Move only if an empty XREAL scene builds and runs on the S25; otherwise stay on 6.0. 6000.7 LTS is the newest line and the least tested with XREAL.
- An editor change is a deliberate, reviewed commit of `ProjectVersion.txt` and any regenerated settings.

## 3. External APFS development drive

The internal disk is too small for the editor, Android modules, `Library/`, Gradle caches, models and recordings (roughly 45–60 GB plus models and recordings; partly estimated). Put the toolchain on an external SSD.

- **Format**: APFS (case-insensitive), optionally encrypted. Not exFAT (no POSIX permissions or symlinks, which `.app` bundles, NDK toolchains and Gradle need) and not case-sensitive APFS (Unity has refused case-sensitive volumes; partial evidence).
- **Hardware**: an NVMe SSD over Thunderbolt or USB4, or at least USB 3.2 Gen 2. Never a hard disk or USB stick. Size 500 GB–1 TB is comfortable.
- **macOS**: grant removable-volume access when Unity, Hub, the IDE and the terminal prompt; exclude the volume (at least caches and `Library/`) from Spotlight and Time Machine.

Example layout (volume name without spaces):

```text
/Volumes/<DevDrive>/
  Unity/Hub/Editor/<version>/   Hub > Settings > Installs > Installs location
  Unity/Downloads/              Hub > Settings > Installs > Downloads location
  Unity/cache/upm/              cacheRoot in ~/.upmconfig.toml (GUI apps ignore shell env vars)
  Unity/cache/GiCache/          Unity Preferences > GI Cache
  gradle/                       Gradle user home: GRADLE_USER_HOME in the shell profile, plus
                                launchctl setenv from a login LaunchAgent for Dock-launched apps
                                (it must run in the GUI/Aqua session; a terminal's launchctl may not)
  Applications/                Android Studio (brew install --cask --appdir=/Volumes/<DevDrive>/Applications android-studio)
  Android/sdk/                  Android Studio's own SDK (choose it in the setup wizard; never point Studio at Unity's bundled SDK)
  Android/avd/                  emulator images (ANDROID_AVD_HOME)
  Android/studio/               idea.properties (STUDIO_PROPERTIES) moving Studio's system, log and plugin dirs to the drive
  vendor/xreal/                 downloaded XREAL SDK archives (outside git)
  models/                       ASR/vision models (outside git)
  recordings/                   consenting/synthetic session recordings (outside git)
  repos/scs/                    this checkout; Library/ lives with the project
```

Keep on the internal disk: Unity Hub, its configuration and licensing data, `~/.upmconfig.toml`, `~/.android` (adb keys), and shell configuration. With the drive unplugged, Hub shows the editors as missing.

## 4. Unity Hub, license and Android module

1. Install Unity Hub and sign in with a Unity ID. Choose **Unity Personal** (allowed below US $200,000 in total finances over 12 months; [Unity terms](https://unity.com/legal/editor-terms-of-service/software)). Personal is activated only through the Hub sign-in; command-line serial activation does not apply. Batchmode then uses the same user's license (community reports; not stated by Unity).
2. Point the editor install location and download cache at the external drive (section 3): `unity install-path -s /Volumes/<DevDrive>/Unity/Hub/Editor` and `unity config set downloadCache /Volumes/<DevDrive>/Unity/Downloads` (the Hub uses the same install path).
3. Install 6000.0.85f2 for Apple silicon with **Android Build Support**, **Android SDK & NDK Tools** and **OpenJDK**. CLI equivalent: `unity install 6000.0.85f2 -c b028303d8e7d -a arm64 -m android --cm --accept-eula`. The Android SDK, NDK and OpenJDK child modules require accepting their license terms (`--accept-eula`); without it the install stops with exit code 6. Installed size is about 14 GB plus about 5.4 GB of installer packages in the download cache.
4. Use the bundled JDK, SDK and NDK; Unity warns that it supports only the versions it provides through the Hub. Build any native code with the bundled NDK r27c.

## 5. Open the project and import the XREAL SDK locally

1. Hub > **Add project from disk** > `SCS-Unity-Project/`. Unity generates `Library/`, `UserSettings/` and default settings; switch the build target to Android.
2. Review the generated settings and commit them in one dedicated commit (the checklist is in `SCS-Unity-Project/AGENTS.md`: IL2CPP, ARM64, OpenGL ES3, minimum API, Force Text, Visible Meta Files, Internet Access **Require** (the XREAL SDK needs the INTERNET permission for its socket to the glasses but its AARs do not declare it, and Unity adds it only to Development Builds; root `AGENTS.md` constraint 1 allows it; **SCS > Apply Project Settings** sets it; record `aapt2 dump permissions` for each tested build)). Commit `Packages/packages-lock.json` once it exists.
3. Download the XREAL Unity SDK and the matching Control Glasses app from [developer.xreal.com](https://developer.xreal.com/download/) (you must accept the XREAL APIs Terms of Service). Prefer a stable release that covers the S25's Android version; record exact versions.
4. Extract the SDK's `com.xreal.xr` package into `SCS-Unity-Project/Packages/com.xreal.xr/` as an **embedded package**. That path is gitignored, so the SDK is never committed, and `manifest.json` gains no machine-specific `file:` path (which installing from a tarball would add). Never commit the SDK, its tarball, or its binaries.
5. Configure XR Plug-in Management and XREAL settings per the vendor guide. For Samsung Android 16 (3.1.9 Preview notes; assume the same on Android 17 until tested): disable **Support Multi Resume**. Install XR Interaction Toolkit or AR Foundation only when a feature needs them.

## 6. Phone (Galaxy S25)

1. Developer options (tap Build number 7 times) > **USB debugging** and **Wireless debugging**; add the Wireless debugging Quick Settings tile.
2. **Auto Blocker off** (Settings > Security and privacy > Auto Blocker): it blocks sideloaded apps and USB commands and is on by default ([Samsung](https://www.samsung.com/us/support/answer/ANS10003636/)).
3. Samsung DeX > Connected display: **Mirrored** (XREAL 3.1.9 Preview notes).
4. Pair wireless adb once (`adb pair`), then rely on mDNS discovery: [device debugging](docs/ai-knowledge/development/device-debugging.md#pair-and-connect).
5. Do not change Android version, firmware or DeX/XREAL settings during a test series without recording it.

## 7. adb

Homebrew platform-tools and the Unity-bundled SDK each ship an adb; mismatched client and server versions restart the server and drop wireless sessions. Put one adb (37.0.0+) first on `PATH` and point Unity's External Tools at the same SDK where possible. Do not use the legacy `adb tcpip 5555` method alongside Wireless debugging.

## 8. Glasses (One Pro + Eye)

1. **Firmware**: plug the glasses directly into the Mac, open Chrome at https://www.xreal.com/ota/, Connect, then Update (about 5 minutes). The Eye updates with the glasses. Check the version on the glasses (double-click the X button > Others > Version). XREAL documents no rollback.
2. **Control Glasses**: install the version that matches the SDK (3.1.2 Preview for SDK 3.1.9 Preview; 3.1.0 for 3.1.0). AR apps do not run without it; it switches the glasses to 3D and launches apps.
3. In the app, request CAMERA before USB permission (XREAL FAQ #9).
4. On Android 17 the stock Control Glasses and the SDK inside the app cannot reach the glasses: see section 8a before the first test.

## 8a. Android 17 and XREAL

Verified 2026-12-23/24 on a Galaxy S25 (SM-S931U1, Android 17 / One UI 9, build CP2A.260605.016.S931U1UESEDZL3), XREAL One Pro firmware 15.1.03.714 with the Eye, SDK 3.1.9 Preview, Control Glasses 3.1.2 Preview, Unity 6000.0.85f2. The tests used throwaway builds of XREAL's sample scenes (HelloMR, RGBCameraAndCapture), not SCS itself, with Wi-Fi on and wireless adb connected; a Wi-Fi-off run was not recorded.

**Root cause.** Android 17 does not let apps bind a socket to a network interface (`SO_BINDTODEVICE`): run as an app, `ping -I eth0 169.254.2.1` fails with "Operation not permitted". The glasses' USB-Ethernet link is `eth0` (phone 169.254.2.10/24, glasses 169.254.2.1; a second link, `eth1` on 169.254.1.x, is not the one used). Traffic that relied on that binding leaves over the default network (Wi-Fi) and times out. Diagnosis steps: [device debugging](docs/ai-knowledge/development/device-debugging.md#android-17-glasses-link-diagnosis).

1. **Control Glasses (local workaround, outside this repo).** Stock 3.1.2 Preview stops with "errCode 1: Phone does not expose the network interface", because its connectivity check is an interface-bound ping. What has to change in it, following the approach in [issue #8](https://github.com/MarkPronkin/the-unbound-launcher/issues/8): bind its process to the glasses network (`ConnectivityManager.bindProcessToNetwork`) at startup, before it starts its SDK service, and replace the interface-bound ping with a probe over a socket bound to that network. Keep its 3D-mode switch (`set2D3D(5)`): on the S25 it works and gives the 3840x1080 side-by-side mode; skipping it leaves the glasses in 1920x1080 2D and SDK apps then fail with `nr_display_id`. This means modifying and re-signing XREAL's APK for your own phone (uninstall the original first; reinstall the original to revert). **The patched APK and the patch are never committed, uploaded or distributed by this project.** Drop the patch as soon as XREAL ships a Control Glasses build that supports Android 17.
2. **SCS's own process binding (in this repo).** The SDK inside the app opens its own connection to the glasses. Without a fix the log shows `[NRSDK] Failed to bind to device!`, then about 20 s later `Plugin Start failed: retcode=1, id=nr_leopard_mcu_id` and `Failed to create XREAL session`. The Android library plug-in `Assets/Plugins/Android/ScsGlassesNet.androidlib` registers a ContentProvider (`io.github.enscrypted.scs.xreal.GlassesNetworkBinder`, `initOrder` 1000, above the SDK's own providers at 100) that binds the process to the glasses network before Unity and the XR loader start, rebinds when the network changes and unbinds when it goes away. It binds only to a network with an address in 169.254.2.0/24, or to `eth0` while it carries no routable IPv4 address. It logs with the tag `SCS.NetBind`. The `[NRSDK] Failed to bind to device!` line still appears and is harmless. While the glasses are connected, all of the app's network traffic uses the glasses link (SCS needs no network; for the Unity Profiler use the adb tunnel, not Wi-Fi). The plug-in follows Unity's documented Android Library layout ([Unity 6000.0: create an Android Library plug-in](https://docs.unity.com/en-us/engine/6000.0/manual/platform-specific/android/developing/plugins-for/plugin-types/aarplugins/library-plugin-create)) with its own `build.gradle`, so Unity's main manifest stays generated.
3. **Gradle flag.** Both XREAL AARs (`nr_loader`, `nr_common`) declare the namespace `nrsdk.pack`, and the Android Gradle Plugin used by Unity 6000.0.85f2 (AGP 9.1.1) stops with `Namespace 'nrsdk.pack' is used in multiple modules and/or libraries`. `Assets/Plugins/Android/gradleTemplate.properties` is Unity's default template plus `android.uniquePackageNames=false` (the same workaround as [googleads-mobile-unity #4212](https://github.com/googleads/googleads-mobile-unity/issues/4212)). Unity uses it only with Player Settings > Publishing Settings > **Custom Gradle Properties Template** on ([Unity 6000.0 Android Player settings](https://docs.unity.com/en-us/engine/6000.0/manual/platform-specific/android/getting-started/class-player-settings)); **SCS > Apply Project Settings** turns it on.
4. **Phone settings.** DeX connected display Mirrored and Auto Blocker off (section 6).
5. **Launch.** Plug in the glasses, open Control Glasses and wait until it shows the SDK as detected; the app can then be opened directly from the phone.
6. **Lens dimming.** The One Pro keeps its electrochromic dimming level (Clear, Shade, Theatre) between sessions and was found dark. SCS sets it to Clear once the XREAL session runs (`Assets/SCS/XREAL/Runtime/LensDimmingReset.cs`, log prefix `[SCS.XREAL]`). That level 0 is Clear is read from the SDK sample's icons; confirm it on the device.

**Results with these workarounds (sample builds):** SDK session started; HelloMR content stayed world-locked while walking and looking away (6DoF, visual check by the owner); the Eye RGB camera streamed through the SDK at about 30 fps (3076 frames in 103 s, YUV default), each frame with an HMD timestamp. Resolution was not recorded. These are single runs, not measurements of SCS.

## 9. Profiling tools

- **Unity Profiler** over the adb tunnel (`AndroidProfiler(ADB@127.0.0.1:34999)`), Memory Profiler package (1.2.2), Android Logcat package (1.5.0), Project Auditor (3.2.0).
- **Perfetto** (v60.0): record with the on-device `perfetto` or `record_android_trace` (macOS arm64 supported) and open traces at https://ui.perfetto.dev (runs locally in the browser). Traces are gitignored.
- **Android Studio** profiler and native debugger (optional).
- Not usable or unverified on this setup: Snapdragon Profiler (reported broken on Apple silicon), Android GPU Inspector (Adreno 830 not listed), Samsung GPUWatch (S25 not listed).

## 10. Python environment for evaluation tools

```sh
python3.13 -m venv tools/eval/.venv          # gitignored
tools/eval/.venv/bin/pip install <packages>  # look up current versions first
```

Candidates (versions current on 2026-12-23): jiwer 4.0.0 (WER), numpy 2.5.5, scipy 1.18.1, soundfile 0.14.0, pyannote.metrics 4.3.0 (diarization error), pyroomacoustics 0.11.1 (GCC-PHAT/DOA prototyping), onnxruntime 1.32.0, sherpa-onnx 2.0.4. Keep datasets and recordings outside git and record their licenses (RESEARCH.md).

## Optional local NPU compile path

Not needed for milestone 1: run ASR on the CPU first and measure it. When the NPU is worth trying (power and thermals over long sessions), keep compilation local:

1. **On-device compile (preferred, no extra host).** ONNX Runtime with Qualcomm's QNN execution provider (`com.qualcomm.qti:onnxruntime-android-qnn` 2.9.0, validated with ORT 1.30.0 and `com.qualcomm.qti:qnn-runtime` 2.53.0; [QNN EP docs](https://github.com/onnxruntime/onnxruntime-qnn/blob/main/docs/execution_providers/QNN-ExecutionProvider.md)). The first session compiles on the phone; `ep.context_enable=1` writes a context cache that later launches load. Key the cache on model hash, QNN runtime version and `Build.FINGERPRINT`, and recompile on mismatch or load failure. Constraints: fixed input shapes, an operator subset, QDQ models for INT8/INT16. The v79 runtime libraries add about 123 MB to the APK. sherpa-onnx has no QNN execution provider, so this path means an own decoder loop around ORT.
2. **x86_64 Ubuntu 22.04 VM, only if precompiled context binaries or custom sherpa-onnx QNN model libraries are needed.** QAIRT has no macOS host, and Qualcomm does not support an Ubuntu VM on Apple-silicon macOS, so use a separate x86_64 machine: a KVM VM with CPU type `host` (AVX2), 4 vCPU, 6–8 GB RAM plus swap, about 48 GB disk (the 2.52 SDK zip is about 3 GB and 7.65 GB unpacked), Python 3.10 and the Android NDK. Start it only to compile, keep it LAN-only after the one-time package install, and copy models in and artifacts out with `rsync`/`ssh`. 0.5B+ parameter models need more memory than this.
3. Never commit Qualcomm SDK files, runtime libraries or compiled artifacts (`artifacts/` is gitignored). Read the Qualcomm license terms before shipping them (RESEARCH.md, Licensing).

## 11. Record with every test

Phone model and Android build (`adb shell getprop ro.build.fingerprint`), glasses firmware (MCU/DP/DSP), Control Glasses version, XREAL SDK version, Unity editor version, model and runtime versions, conditions, sample count, and median plus tail. Without these, a number is not a result.

## Current verification limit

The project opens and compiles in 6000.0.85f2 with XREAL SDK 3.1.9 Preview. XREAL's sample scenes have run on the phone and glasses (section 8a), but no SCS APK has been built or run yet. Do not interpret a clean compile, a blank scene or a sample build as a functioning SCS build.
