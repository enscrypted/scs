---
last_updated: 2026-12-23
owner: maintainer
scope: Unity project specifics for SCS-Unity-Project (layout, packages, XREAL integration, settings)
---

# SCS-Unity-Project — Nested Context

This file is scoped to `SCS-Unity-Project/` only. It is **additive to the root `AGENTS.md`, never a contradiction of it**; if anything here conflicts with root, root wins and this file has a bug.

## Scope summary

The Unity 6 (6000.0.85f2) Android project for SCS. It has been opened and configured for Android (first-open settings committed), but has no scenes or app code yet. `Assets/SCS/Editor/ProjectSettingsSetup.cs` re-applies the reviewed settings (**SCS > Apply Project Settings**, or batchmode `-executeMethod SCS.Editor.ProjectSettingsSetup.Apply` with `-buildTarget Android`); change settings there, not by hand.

## Key files

| Path | Purpose |
|------|---------|
| `ProjectSettings/ProjectVersion.txt` | Editor pin. Change only when the owner asks (root "Things to Avoid") |
| `Packages/manifest.json` + `packages-lock.json` | Dependencies. Commit both; the lock file appears after the first open |
| `Packages/com.xreal.xr/` | XREAL SDK as an embedded package: provisioned locally, gitignored, never edited or committed |
| `Assets/StreamingAssets/Models/` | Local model files: gitignored, never committed |
| `Assets/SCS/` | All project code (planned layout below) |

## Planned assembly layout

```text
Assets/SCS/Core/           SCS.Core.asmdef     engine-free where possible ("noEngineReferences": true):
                                               timebase, ring buffers, association scoring, caption text model
Assets/SCS/Runtime/        SCS.Runtime.asmdef  MonoBehaviours, rendering, caption layout
Assets/SCS/Android/        SCS.Android.asmdef  JNI/AndroidJavaObject bridge (includePlatforms: Android, Editor)
Assets/SCS/XREAL/          SCS.XREAL.asmdef    XREAL glue; versionDefines on com.xreal.xr -> SCS_XREAL,
                                               defineConstraints SCS_XREAL (clones without the SDK still compile)
Assets/SCS/Sensors/Replay/ SCS.Replay.asmdef   file-backed frame/audio/pose sources for Editor and tests
Assets/SCS/Editor/         SCS.Editor.asmdef   build scripts and -executeMethod entry points
Assets/SCS/Tests/EditMode/ and Tests/PlayMode/ one test asmdef each
Assets/Plugins/Android/    .kt/.java/.aar and AndroidManifest additions
```

Create the layout only when the first feature needs it; folders are committed with their `.meta` and never left empty.

## Local conventions

- **Packages**: add only what a feature needs, with its license noted in the PR. Expected first additions: `com.unity.test-framework`, an IDE package (`com.unity.ide.rider` or `com.unity.ide.visualstudio`, which also generates `.csproj` for language servers), XR Plug-in Management and XR Core Utils (XREAL dependencies). The XREAL package also needs the built-in uGUI, Android JNI, Audio, ImageConversion, Animation and Video modules (its code uses them unconditionally; without them it fails to compile). Never paste a full legacy module list.
- **First-open settings** (one dedicated, reviewed commit): Android target, IL2CPP, ARM64 only, OpenGL ES3 only, minimum API per the XREAL SDK in use (29 for 3.1.0), Force Text serialization, Visible Meta Files, package name, Internet Access not required. Disable XREAL **Support Multi Resume** (Samsung Android 16+ requirement in the 3.1.9 Preview notes).
- **XREAL runtime facts**: Eye camera frames, glasses audio capture and real 6DoF exist only on device (the SDK compiles them out in the Editor). Request the Android CAMERA permission before the USB permission. The app is launched from Control Glasses; a plain `adb` launch may not enter the glasses session (unverified, test it).
- **Sensor interfaces**: code reads frames, audio and pose through interfaces with timestamped samples (root "Testing Approach"); device implementations live in `SCS.XREAL`/`SCS.Android`, replay implementations in `SCS.Replay`.
- **Native bridge**: C# interface + Editor stub + Android implementation; `AndroidJavaObject`/`AndroidJavaClass` in `using`; callbacks via `AndroidJavaProxy`, marshalled to the main thread. Audio capture logs route, channel count, format, sample rate and processing settings.
- **Native libraries**: ship exactly one `libc++_shared.so` (several candidate plugins bundle their own); build any C/C++ with Unity's bundled NDK r27c.
- **Patterns**: `[SerializeField] private` fields; cache references in `Awake`; subscribe in `OnEnable`, unsubscribe in `OnDisable`. Move the XR Origin, never the tracked camera.

## Additive-only reminder

This file must never restate or override root `AGENTS.md`. If a rule here looks like it belongs everywhere, move it to root instead and delete it from here.
