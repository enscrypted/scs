---
last_updated: 2026-12-28
owner: maintainer
scope: Building the SCS APK headlessly (dev/release profiles), the generated Bootstrap scene and its contributors, the SDK-less compile check, APK inspection with aapt2, and the tools/device scripts
---

# Build and deploy

Context: build.sh, ScsBuild, BuildPipeline.BuildPlayer, -executeMethod, -scsBuildOutput, BuildReport, development build, release build, debuggable, BootstrapSceneBuilder, IBootstrapSceneContributor, BootstrapSceneContext, TypeCache, generated scene, XROrigin, TrackedPoseDriver, check-no-sdk-compile.sh, SCS_XREAL, versionDefines, aapt2, dump permissions, dump xmltree, initOrder, INTERNET permission, deploy.sh, device-info.sh, logcat.sh, adb server restart, applicationEntry, Run In Background.

## Overview

One command builds the SCS APK, and the device scripts put it on the phone only after an explicit yes. Everything here was first run on 2026-12-28 (`foundations` `phase-1/task-02-build-and-deploy`); the observations are under [First-run facts](#first-run-facts-2026-12-28). Headless rules that also apply here (Editor lock, exit codes, the intermittent shutdown crash) are in [headless verification](./headless-verification.md).

## Commands

```sh
export UNITY="<Hub installs location>/6000.0.85f2/Unity.app/Contents/MacOS/Unity"
tools/unity/build.sh dev                 # Development Build + script debugging
tools/unity/build.sh release             # no Development Build, no debugging (debug-signed for now)
tools/unity/check-no-sdk-compile.sh      # a clone without the XREAL SDK still compiles
tools/device/device-info.sh              # read-only device facts (DEV_SETUP section 11)
tools/device/deploy.sh dev               # newest dev APK build.sh passed; asks y/N, then adb install -r
tools/device/logcat.sh [-d] [Tag:L ...]  # SCS.NetBind, Unity, AndroidRuntime:E (+ assumed XREAL tags)
```

All device scripts take `-s <serial>` (or `ANDROID_SERIAL`); otherwise they use the only connected device and print the `dns-sd` recovery pointer ([device debugging](./device-debugging.md)) when none is listed. One phone can be listed twice (its mDNS name and `ip:port`); then pass `-s`. They refuse a device whose `adb get-state` is not `device`. Each prints the adb binary and version it uses (two adb binaries fight; DEV_SETUP section 7).

### `build.sh dev|release`

Needs `UNITY`, a closed Editor and the XREAL SDK embedded locally. It runs `-batchmode -nographics -quit -buildTarget Android -executeMethod SCS.Editor.Build.ScsBuild.BuildDevelopment|BuildRelease -scsBuildOutput <apk>`. Every run writes its own `artifacts/builds/scs-{profile}-{UTC timestamp}-{pid}.{apk,log}`, never overwritten or deleted (prune by hand). The run passes only if all of these hold:

- no `error CS` / `Scripts have compiler errors` in this run's log;
- this run's `[SCS.Build] profile=… result=Succeeded … output=<path>` summary line names exactly the APK path the script chose (the path is new for this run, so an older APK cannot pass);
- the APK exists and is non-empty;
- Unity exited 0. A successful BuildReport with a non-zero exit (for example the shutdown crash) is reported as a FAIL and the APK is kept, never masked.

A run that ends in Unity's known analytics shutdown crash ([root cause](./headless-verification.md#shutdown-crash-root-cause-2026-12-28)) is re-run as a new run, up to 3 runs in total; the result lists the crashed logs, and a crash on the last run is a FAIL. It then prints the APK path, size in bytes and SHA-256, and writes the pass record `<apk>.sha256` (only a PASS writes one; `deploy.sh` requires it). Exit codes: 0 PASS, 1 FAIL, 2 cannot run (usage, `UNITY`, lock). The summary's `reportedSize` is `BuildReport.summary.totalSize`, which is not the APK file size; use the size the script prints.

### What a build does (`ScsBuild`)

1. Fails unless the active target is Android.
2. `ProjectSettingsSetup.Apply()` (plus the registered XREAL step), so every build uses the reviewed settings.
3. `BootstrapSceneBuilder.Rebuild()` regenerates the scene; the build passes `Assets/Scenes/Generated/Bootstrap.unity` as `BuildPlayerOptions.scenes`, so `EditorBuildSettings` is never read or changed.
4. Sets the per-user editor settings to an APK (not an App Bundle or an exported Gradle project).
5. `BuildPipeline.BuildPlayer` with `BuildOptions.Development | AllowDebugging` (dev) or `None` (release). That is the only option SCS sets differently. The resulting APKs also differ in what Unity adds for Development Builds: `debuggable=true` (and `INTERNET`, which `ProjectSettingsSetup` now requires for every build; see [First-run facts](#first-run-facts-2026-12-28)).
6. Logs the summary line and calls `EditorApplication.Exit(1)` in batchmode when the build failed (with `-quit`, Unity would otherwise exit 0).

## The Bootstrap scene

`BootstrapSceneBuilder` (menu **SCS > Rebuild Bootstrap Scene**, or `-executeMethod SCS.Editor.Build.BootstrapSceneBuilder.Rebuild`) writes the scene to the gitignored `Assets/Scenes/Generated/` (the whole `Assets/Scenes/` folder and `Assets/Scenes.meta` are ignored; root `AGENTS.md` constraint 6, ROADMAP convention 7). It is a build artifact: never edit, commit or merge it. After each run the log lists every object and its components, one line each, which is how two generations are compared:

```text
  XR Origin [Transform, XROrigin]
  XR Origin/Camera Offset [Transform]
  XR Origin/Camera Offset/Main Camera [Transform, Camera, AudioListener, TrackedPoseDriver]
  SCS [Transform]
  Reference Cube [Transform, MeshFilter, MeshRenderer]
```

- **Rig values** follow the XREAL SDK's own rig (its `XR Interaction Setup` prefab nests the XR Interaction Toolkit 3.7 starter rig and sets a solid black background): tracking origin mode Not Specified (the SDK requests none), camera Y offset 1.36144 m, near/far clip 0.01/1000 m, Solid Color black (black is transparent on the optics). `XROrigin` applies the camera Y offset only at runtime and only when the device reports a Device (or Unbounded) origin; the saved scene has `Camera Offset` at y = 0. So the reference cube is at eye height only in that case: check the origin mode and the cube's height on device in task-03.
- **Pose**: the legacy `UnityEngine.SpatialTracking.TrackedPoseDriver` (Generic XR Device, Center Eye, rotation and position, Update and Before Render). Move the `XROrigin`, never the tracked camera.
- **Reference cube**: 0.1 m, 1 m ahead of the starting head position, world-locked, for the 6DoF check. Built from the built-in cube mesh without a collider, so the physics module is not needed.

### Adding objects: `IBootstrapSceneContributor`

A block that needs a permanent component in the scene adds one class in its own files and never edits the builder:

```csharp
public sealed class MyContributor : IBootstrapSceneContributor   // SCS.Editor.Build
{
    public int Order => 100;                                      // ascending; ties by type name
    public void Contribute(BootstrapSceneContext context)         // Scene, Origin, Camera, ScsRoot
    {
        var go = new GameObject("My Component");
        go.transform.SetParent(context.ScsRoot.transform, false);
    }
}
```

The class needs a public parameterless constructor and must compile into an assembly that references `SCS.Editor` (an Editor-only assembly). The builder finds it with `TypeCache.GetTypesDerivedFrom<IBootstrapSceneContributor>()` (ties in `Order` run by full type name, then assembly name), logs `[SCS] Bootstrap contributor <type> (Order n)`, and an exception in `Contribute` fails the scene build and therefore the build. Dev-only probes use a `[RuntimeInitializeOnLoadMethod]` driver instead (ROADMAP convention 7).

## Compiles without the XREAL SDK

`check-no-sdk-compile.sh` copies the project (without `Library/`, `Temp/`, `Logs/`, `UserSettings/`, build folders, generated scenes and `Packages/com.xreal.xr/`) to a `mktemp` directory outside the repo, imports it for Android into an empty `Library/`, and deletes the copy; the log stays in `artifacts/no-sdk-runs/`. It passes when the log has no compile errors, `SCS.Editor.dll` and `SCS.Runtime.dll` were built, `SCS.XREAL.dll` and `SCS.XREAL.Editor.dll` were not (`SCS_XREAL` undefined), the copy's `packages-lock.json` lists `com.unity.xr.core-utils`, `com.unity.xr.management` and `com.unity.xr.legacyinputhelpers` at depth 0 without `com.xreal.xr`, and Unity exited 0. After Unity's known analytics shutdown crash (exit `132` following a clean import) it re-runs the import on the same copy, up to 3 runs in total, and reports every log. The normal build cannot prove this, because the SDK is always present there. Re-run it in any block that adds a reference to XREAL code or an XR package.

## Inspecting an APK

`aapt2` ships with the Unity Android module (`<editor>/PlaybackEngines/AndroidPlayer/SDK/build-tools/<version>/aapt2`; 36.0.0 here):

```sh
aapt2 dump permissions <apk>                          # the permissions that really shipped
aapt2 dump xmltree --file AndroidManifest.xml <apk>   # merged manifest: providers, initOrder, debuggable
aapt2 dump badging <apk>                              # package, versions, SDK levels, application-debuggable
```

Check on every tested build: the permission list (record it; root constraint 1), `io.github.enscrypted.scs.xreal.GlassesNetworkBinder` with `initOrder` 1000, above XREAL's `GlassesInitProvider` (100), and `debuggable=true` only in development builds. Keep the dumps as text next to the build (for example under the gitignored `artifacts/apk-dumps/`).

## Device scripts: safety rules

- `device-info.sh` runs only `getprop`, `dumpsys package` and `ip -4 addr show eth0`. Glasses firmware cannot be read over adb; read it on the glasses and record it by hand.
- `deploy.sh dev|release` offers only the newest APK with a `build.sh` pass record whose SHA-256 still matches (no arbitrary APK paths, nothing from a failed run). It shows the device, the package (and its installed version), the APK path, size, SHA-256 and build time (from the run name), notes when a newer build of that profile has no pass record (a failed run), and installs only on an explicit `y`; anything else, including empty input, exits 1 without installing. The prompt reads stdin, so the gate for agents is the rule, not the script: never answer `y` without the owner's OK. It never runs `adb tcpip`/`adb usb` and never passes `-g` (the app requests its permissions). Agents answer `y` only after the owner's OK for that install (root constraint 12). It installs only; launch from Control Glasses.
- `logcat.sh` is read-only. `SCS.NetBind`, `Unity` and `AndroidRuntime` are confirmed tags; `NRSDK` and `XREAL` are assumed names for XREAL's own tags and were not seen yet. Wildcard filters (`*:V`) are rejected because the trailing `*:S` would override them. `Unity:V` shows all Unity logging: blocks that log transcripts must keep them out of verbose levels (root constraint 3).

## First-run facts (2026-12-28)

Single observations, not benchmarks: an Apple silicon Mac on macOS 15.3, Unity 6000.0.85f2 (AGP 9.1.1 / Gradle 9.3.1 per DEV_SETUP 8a), XREAL SDK 3.1.9 Preview embedded, main checkout with a warm `Library/`, run by an agent in its command sandbox.

- **Builds**: `build.sh dev` and `build.sh release` passed with Unity exit 0. ScsBuild summary durations from 3 builds: 62 s, 39 s, 39 s (the first a dev build after a scratch project's earlier builds on this machine, so not a cold Gradle cache); not a benchmark. APK sizes: dev 40,577,866 bytes, release 27,594,936 bytes. BuildReport warnings came from the XREAL package (`CS0618` obsolete APIs) and IL2CPP's own C sources; none from SCS code.
- **Permissions (aapt2)**: XREAL adds `HIGH_SAMPLING_RATE_SENSORS` and `FOREGROUND_SERVICE`; `ScsGlassesNet.androidlib` adds `ACCESS_NETWORK_STATE` and `ACCESS_LOCAL_NETWORK`. **The XREAL AARs do not add `INTERNET`**: Unity adds it to Development Builds only, so the first release build shipped without it, although the XREAL SDK's socket to the glasses needs it (Android refuses sockets to apps without `INTERNET`). Fixed the same day: `ProjectSettingsSetup` sets `PlayerSettings.Android.forceInternetPermission = true` (Internet Access: Require; `ForceInternetPermission: 0 -> 1`), and both profiles now ship all five permissions (release `artifacts/builds/scs-release-20261228T202116Z-66549.apk`, dev `scs-dev-20261228T202159Z-66821.apk`). Unity's hardware-statistics flag (`submitAnalytics: 1` in `ProjectSettings.asset`) has no public setter in 6000.0; whether the player sends anything to Unity is checked on device with the per-UID traffic record (task-03).
- **Providers (aapt2 xmltree, both APKs identical)**: `GlassesNetworkBinder` `initOrder` 1000; XREAL `GlassesInitProvider` 100; XREAL `com.xreal.evapro.autologcat.AutoLogProvider` default order. `debuggable=true` only in dev. Activity: `com.unity3d.player.UnityPlayerActivity`; minSdk 29, targetSdk 36, `arm64-v8a` only.
- **XREAL forces Activity**: XREAL's `XREALBuildProcessor.OnPreprocessBuild` sets `PlayerSettings.Android.applicationEntry = Activity` on every build. `ProjectSettingsSetup` now sets the same value, so a build leaves `ProjectSettings.asset` unchanged.
- **Run In Background**: XR Plug-in Management registers a project-validation warning when Run In Background is off (head-locked rendering when focus is lost); `ProjectSettingsSetup` turns it on. Core Utils' validation query (`BuildValidator.GetCurrentValidationIssues`) is internal, so builds do not list validation issues; the XREAL Android rules (min API 29, IL2CPP, ARM64, OpenGL ES3) were checked against the source and are all set by `ProjectSettingsSetup`.
- **adb server killed by every batchmode run**: each Unity batchmode quit logs `Killing ADB server` and stops the Mac's adb server (afterwards: `daemon not running; starting now`). The phone then retries its wireless-debugging connection and posts a notification each time until a server runs again (`adb start-server`; the device reappeared after a few seconds). Run a device script or `adb start-server` after Unity batchmode work.
- **Direct declarations**: adding `com.unity.xr.core-utils` 2.6.0, `com.unity.xr.management` 4.6.1 and `com.unity.xr.legacyinputhelpers` 2.1.12 to `manifest.json` changed only `depth` values in `packages-lock.json` (the three to 0, and the built-in `physics`, `subsystems`, `vr` and `xr` modules up one or two levels); no version changed. The final builds after it: dev 40,577,866 bytes, release 27,594,940 bytes, same permissions, providers and `debuggable` split as above.
- **SDK-less check after the declarations**: 5 runs of `check-no-sdk-compile.sh` from the committed tree: 2 `PASS`, 3 `FAIL` on exit `132`; all 5 had 0 compile errors. A manual SDK-less copy imported 3 times exited 0, 132, 0. Cause found the same day: Unity's Editor analytics dispatcher recurses without bound at shutdown when its request to the Pi-hole-blocked `cdp.cloud.unity3d.com` fails just as the Editor quits, and short runs like this check are the most exposed ([headless verification: shutdown crash root cause](./headless-verification.md#shutdown-crash-root-cause-2026-12-28)). The check reports such a run as FAIL (never masked); re-run it and record every attempt.
- **SDK-less copy without direct package declarations**: 21 compile errors (`Unity.XR` / `UnityEngine.SpatialTracking` not found in `SCS.Editor`), because `com.unity.xr.core-utils` and `com.unity.xr.management` were resolved only through the XREAL package.

## Related Documentation

- [Headless verification](./headless-verification.md): batchmode rules, exit codes, Editor lock, shutdown crash
- [Device debugging](./device-debugging.md): wireless adb, mDNS recovery, Android 17 glasses-link diagnosis
- [DEV_SETUP.md](../../../DEV_SETUP.md): toolchain, adb, Android 17 workarounds (section 8a)
- [RESEARCH.md](../../../RESEARCH.md): dependency licenses

Last Updated: 2026-12-28
