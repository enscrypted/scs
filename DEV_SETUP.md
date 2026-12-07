# Development setup

The checked-in `SCS-Unity-Project` is an **empty Unity project shell**. It does not contain a scene, app scripts, speech model, XREAL SDK, or Android plugin. Open it to start implementation after the hardware and SDK gates are understood. No QNN, Whisper, NRSDK 2.2, external mic, native build chain, or Ubuntu-only setup is required to open this project.

## Editor and phone

1. Install [Unity Hub](https://unity.com/download) and a **Unity 6000.0 LTS** editor with **Android Build Support**, **Android SDK & NDK Tools**, and **OpenJDK**. The project version file requests `6000.0.23f1`; Hub may offer a compatible 6000.0 LTS patch instead. If the editor upgrades the project, review generated settings before committing them. [XREAL's phone guide](https://docs.xreal.com/Getting%20Started%20with%20XREAL%20SDK) lists Unity 6000.0.X LTS as supported.
2. In Hub choose **Add project from disk** and select `SCS-Unity-Project/`. Let Unity generate its `Library/`, `UserSettings/`, and default settings. Switch the build target to Android when implementation starts.
3. Enable Android developer options and USB debugging on the S25+. Use `adb devices` to confirm the phone is visible. For glasses development, wireless debugging can free the phone's USB-C port for the glasses.
4. Begin with the phone camera and mic. Unity alone does not establish a good low-latency Android audio capture path; profile the native Android route when implementing it.

## Adding XREAL locally when glasses are available

1. Obtain the current matching [XREAL Unity SDK and Control Glasses app](https://docs.xreal.com/Getting%20Started%20with%20XREAL%20SDK) from XREAL. The inspected research copy was `com.xreal.xr` **3.1.9 Preview**; it is held outside this repo. Prefer a later stable release if it resolves the same host issues.
2. Install the vendor package locally through Unity Package Manager (package from disk/tarball as supplied), then configure XR Plug-in Management and XREAL settings with the vendor guide. The package declares dependencies on Unity XR Management and XR Core Utils. Install other packages such as XR Interaction Toolkit or AR Foundation only when a feature actually needs them; XREAL's One Series compatibility table does not grant depth mesh or spatial anchors through those optional packages.
3. On Samsung Android 16, follow the [3.1.9 Preview release notes](https://docs.xreal.com/release-notes/xreal-sdk-3-1-9-preview): use matching **Control Glasses 3.1.2 Preview**, set DeX connected display to **Mirrored**, and disable XREAL **Support Multi Resume** before rebuilding. These are preview-specific instructions; recheck on a later release.
4. Capture exact editor, Android, SDK, Control Glasses, and glasses firmware versions alongside test results. Check camera and microphone runtime permissions and verify that the expected audio device is actually selected.

The vendor SDK and Control Glasses app are separate distributions with their own terms. Keep downloaded packages and large model files outside Git while evaluating licenses. The repository's `.gitignore` excludes local package copies and generated Android/Unity output, but a release plan still needs explicit redistribution review.

## Current verification limit

No Unity editor is installed in this workspace, so this shell has been checked structurally, not opened or built in Unity. `Packages/manifest.json` is intentionally empty and Unity will populate local generated settings when first opened. Do not interpret opening a blank Unity scene as a functioning SCS build.
