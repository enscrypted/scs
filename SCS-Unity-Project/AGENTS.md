---
last_updated: 2026-12-27
owner: maintainer
scope: Unity project specifics for SCS-Unity-Project (layout, packages, XREAL integration, settings)
---

# SCS-Unity-Project — Nested Context

This file is scoped to `SCS-Unity-Project/` only. It is **additive to the root `AGENTS.md`, never a contradiction of it**; if anything here conflicts with root, root wins and this file has a bug.

## Scope summary

The Unity 6 (6000.0.85f2) Android project for SCS. It has been opened and configured for Android (first-open settings committed). No scenes yet. Code so far: the settings scripts, the Android 17 glasses-network plug-in, the lens-dimming reset (below), `SCS.Core` (`ProductVersion`), `SCS.Runtime` (`RuntimeInfo`) and the EditMode/PlayMode test assemblies (run with `tools/unity/run-tests.sh`). `Assets/SCS/Editor/ProjectSettingsSetup.cs` re-applies the reviewed settings (**SCS > Apply Project Settings**, or batchmode `-executeMethod SCS.Editor.ProjectSettingsSetup.Apply` with `-buildTarget Android`); change settings there, not by hand.

## Key files

| Path | Purpose |
|------|---------|
| `ProjectSettings/ProjectVersion.txt` | Editor pin. Change only when the owner asks (root "Things to Avoid") |
| `Packages/manifest.json` + `packages-lock.json` | Dependencies. Commit both; the lock file appears after the first open |
| `Packages/com.xreal.xr/` | XREAL SDK as an embedded package: provisioned locally, gitignored, never edited or committed |
| `Assets/StreamingAssets/Models/` | Local model files: gitignored, never committed |
| `Assets/SCS/` | All project code (planned layout below) |
| `Assets/Plugins/Android/ScsGlassesNet.androidlib/` | Android library plug-in: binds the process to the glasses network (Android 17) |
| `Assets/Plugins/Android/gradleTemplate.properties` | Unity's default Gradle properties template plus `android.uniquePackageNames=false` |

## Planned assembly layout

```text
Assets/SCS/Core/           SCS.Core.asmdef     engine-free ("noEngineReferences": true):
                                               timebase, ring buffers, association scoring, caption text model
Assets/SCS/Runtime/        SCS.Runtime.asmdef  MonoBehaviours, rendering, caption layout
Assets/SCS/Android/        SCS.Android.asmdef  JNI/AndroidJavaObject bridge (includePlatforms: Android, Editor)
Assets/SCS/XREAL/Runtime/  SCS.XREAL.asmdef    XREAL glue; versionDefines on com.xreal.xr -> SCS_XREAL,
                                               defineConstraints SCS_XREAL (clones without the SDK still compile);
                                               Editor/ beside it holds SCS.XREAL.Editor (same gating)
Assets/SCS/Sensors/Replay/ SCS.Replay.asmdef   file-backed frame/audio/pose sources for Editor and tests
Assets/SCS/Editor/         SCS.Editor.asmdef   build scripts and -executeMethod entry points
Assets/SCS/Tests/EditMode/ and Tests/PlayMode/ one test asmdef each
Assets/Plugins/Android/    .androidlib modules (own manifest + build.gradle), .aar, Gradle templates
```

Create the layout only when the first feature needs it; folders are committed with their `.meta` and never left empty. Generated build artifacts in gitignored folders (`Assets/Scenes/`, `Assets/SCS/Generated/`) are the one exception to committing with `.meta`; root `AGENTS.md` constraint 6 states it (owner-approved 2026-12-24).

### Assembly reference direction

Assembly references point one way only; a cycle cannot compile, because each assembly needs the other's DLL first. Check every new or changed `.asmdef` reference against this list (source: `.plans/ROADMAP.md` section 2):

- `SCS.Core` references nothing and keeps `"noEngineReferences": true`. Hooks that lower assemblies need (HUD lines, the pipeline event sink, permissions) are interfaces or registries in `SCS.Core`.
- `SCS.Android`, `SCS.XREAL` and `SCS.Replay` reference `SCS.Core` only (plus their vendor and Unity packages).
- `SCS.Runtime` is the composition root: it references `SCS.Core`, `SCS.Android`, `SCS.Replay` and, gated by `SCS_XREAL` (a `versionDefines` entry in `SCS.Runtime`), `SCS.XREAL`. Nothing references `SCS.Runtime` except `SCS.Editor` and tests.
- `SCS.Editor` may reference the runtime assemblies (`SCS.Core`, `SCS.Runtime`, `SCS.Android`, `SCS.Replay`, gated `SCS.XREAL`), never `SCS.XREAL.Editor`, which references `SCS.Editor`. Editor-only implementations register through a registry in `SCS.Core` or `SCS.Runtime`, never by a runtime assembly referencing `SCS.Editor`.
- Test assemblies reference what they test: one EditMode asmdef (`SCS.Tests.EditMode`, Editor only) and one PlayMode asmdef (`SCS.Tests.PlayMode`). Tests of `SCS_XREAL`-gated code go in an extra test asmdef gated the same way (`versionDefines` + `defineConstraints`), for example `SCS.Tests.EditMode.XREAL`, so a clone without the SDK still compiles its other tests.

## Local conventions

- **Packages**: add only what a feature needs, with its license noted in the PR. Expected first additions: `com.unity.test-framework`, an IDE package (`com.unity.ide.rider` or `com.unity.ide.visualstudio`, which also generates `.csproj` for language servers), XR Plug-in Management and XR Core Utils (XREAL dependencies). The XREAL package also needs the built-in uGUI, Android JNI, Audio, ImageConversion, Animation and Video modules (its code uses them unconditionally; without them it fails to compile). Never paste a full legacy module list.
- **First-open settings** (one dedicated, reviewed commit): Android target, IL2CPP, ARM64 only, OpenGL ES3 only, minimum API per the XREAL SDK in use (29 for 3.1.0), Force Text serialization, Visible Meta Files, package name, Internet Access **Require** (the XREAL SDK needs the INTERNET permission for its socket to the glasses but its AARs do not declare it, and Unity adds it only to Development Builds; root `AGENTS.md` constraint 1 allows it; **SCS > Apply Project Settings** sets it; record `aapt2 dump permissions` for each tested build). Disable XREAL **Support Multi Resume** (Samsung Android 16+ requirement in the 3.1.9 Preview notes).
- **XREAL runtime facts**: Eye camera frames, glasses audio capture and real 6DoF exist only on device (the SDK compiles them out in the Editor). Request the Android CAMERA permission before the USB permission. Launch from Control Glasses, or directly from the phone once Control Glasses shows the SDK as detected (seen on the S25); an `adb shell am start` launch is unverified.
- **Android 17 (required, `DEV_SETUP.md` section 8a)**: the app cannot reach the glasses unless its process is bound to the glasses network before XREAL starts. `ScsGlassesNet.androidlib` does this with a ContentProvider (`initOrder` 1000, above XREAL's 100; log tag `SCS.NetBind`). Keep it an `.androidlib` with its own manifest (no custom main manifest), keep its `initOrder` above XREAL's, and never let it bind to any network other than the glasses link. Control Glasses needs a local patch that is never committed or distributed.
- **Gradle flag**: XREAL's two AARs share the namespace `nrsdk.pack`, which AGP 9 rejects; `gradleTemplate.properties` sets `android.uniquePackageNames=false`, and **SCS > Apply Project Settings** enables Custom Gradle Properties Template. Remove both only when XREAL ships unique namespaces.
- **Lens dimming**: `SCS.XREAL` (`Assets/SCS/XREAL/Runtime/`) sets the electrochromic level to Clear once the XREAL session runs; level 0 = Clear is inferred from the SDK sample.
- **Sensor interfaces**: code reads frames, audio and pose through interfaces with timestamped samples (root "Testing Approach"); device implementations live in `SCS.XREAL`/`SCS.Android`, replay implementations in `SCS.Replay`.
- **Native bridge**: C# interface + Editor stub + Android implementation; `AndroidJavaObject`/`AndroidJavaClass` in `using`; callbacks via `AndroidJavaProxy`, marshalled to the main thread. Audio capture logs route, channel count, format, sample rate and processing settings.
- **Native libraries**: ship exactly one `libc++_shared.so` (several candidate plugins bundle their own); build any C/C++ with Unity's bundled NDK r27c.
- **Patterns**: `[SerializeField] private` fields; cache references in `Awake`; subscribe in `OnEnable`, unsubscribe in `OnDisable`. Move the XR Origin, never the tracked camera.

## Additive-only reminder

This file must never restate or override root `AGENTS.md`. If a rule here looks like it belongs everywhere, move it to root instead and delete it from here.
