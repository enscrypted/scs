# Status: Build entry points, Bootstrap scene, deploy scripts

**Current Status**: in-progress
**Review**: —
**Last Updated**: 2026-12-28
**Agent**: Claude Code (Opus 5.5), unattended standalone (owner asleep)
**Branch**: task/foundations/phase-1/task-02-build-and-deploy

<!-- Current Status: not-started | in-progress | blocked | complete | adapted
     Review: — until the task completes, then pending | passed | escalated | waived
     Rules: plan-lifecycle.md section 2. Only execute-task marks a task
     in-progress. Branch: task/foundations/phase-1/task-02-build-and-deploy. Status edits ride with
     this task's own commits on its task branch; there are no separate
     status-only commits. -->

## Status History

| Timestamp (UTC) | Status | Agent | Notes |
|-----------|--------|-------|-------|
| 2026-12-24 | not-started | — | Task created |
| 2026-12-28 08:48 | in-progress | Claude Code (Opus 5.5) | Task branch cut from plan/foundations (c26160d, fast-forwarded locally to origin/master; not pushed). Owner switched the session to unattended mid-start: no commit/merge gates can be asked, so work stays on the local task branch |

<!-- Append a row for every status or review change. Never delete rows. -->

## Blockers

None

## Artifacts

Runs on 2026-12-28 in the main checkout (XREAL SDK 3.1.9 Preview embedded, Editor closed, agent command sandbox; Unity 6000.0.85f2). Logs, APKs and dumps are in the gitignored `artifacts/`.

- Scene builder, `-executeMethod SCS.Editor.Build.BootstrapSceneBuilder.Rebuild` (rung 1): Unity exit 0, 0 `error CS`; object list `XR Origin [Transform, XROrigin]`, `XR Origin/Camera Offset [Transform]`, `XR Origin/Camera Offset/Main Camera [Transform, Camera, AudioListener, TrackedPoseDriver]`, `SCS [Transform]`, `Reference Cube [Transform, MeshFilter, MeshRenderer]`; `git status` shows nothing under `Assets/Scenes/` (ignored)
- Extension point: two throwaway contributors (gitignored `Assets/Scenes/ThrowawayProbe/` with an `.asmref` into `SCS.Editor`; Order 10 declared first, Order -5 second) ran Early then Late and appeared under `SCS`; probe folder removed, scene regenerated: object list identical to the first run (5 objects, `diff` empty)
- `tools/unity/build.sh dev`: `PASS`, `[SCS.Build] profile=dev result=Succeeded errors=0 warnings=2 reportedSize=311050806 duration=39s`, APK `artifacts/builds/scs-dev-20261228T085519Z-47901.apk`, 40577866 bytes, sha256 `33fa011cde112bf9c50973a170fa22c55105247468176ad07861fdd4df057253`, Unity exit 0
- `tools/unity/build.sh release`: `PASS`, `[SCS.Build] profile=release result=Succeeded errors=0 warnings=7 reportedSize=216195585 duration=39s`, APK `artifacts/builds/scs-release-20261228T085425Z-47251.apk`, 27594936 bytes, sha256 `73ddb284136d6fa5273136a0a5feaad387bf284a5996bfdb01a957bbcae50a6b`, Unity exit 0. (An earlier dev build, before the `applicationEntry`/summary-field changes, also passed: 62 s, 40491187 bytes)
- `aapt2` (Unity SDK build-tools 36.0.0) dumps in `artifacts/apk-dumps/`:
  - permissions, dev: `INTERNET`, `HIGH_SAMPLING_RATE_SENSORS`, `FOREGROUND_SERVICE`, `ACCESS_NETWORK_STATE`, `ACCESS_LOCAL_NETWORK`; release: the same **without `INTERNET`**
  - providers (identical in both): `io.github.enscrypted.scs.xreal.GlassesNetworkBinder` `initOrder=1000`; `com.xreal.glassesdisplayplugevent.provider.GlassesInitProvider` `initOrder=100`; `com.xreal.evapro.autologcat.AutoLogProvider` (no initOrder, default 0)
  - `debuggable=true` / `application-debuggable` in dev only; both: `com.unity3d.player.UnityPlayerActivity`, minSdk 29, targetSdk 36, `arm64-v8a`, versionName 1.0, versionCode 1
- `tools/unity/check-no-sdk-compile.sh` before the `manifest.json` declarations: `FAIL: 21 compile error line(s) without the XREAL SDK (Unity exit 1)` (`Unity.XR` and `UnityEngine.SpatialTracking` missing in `SCS.Editor`), which is why the direct declarations are needed; temp copy removed by the script
- `tools/unity/run-tests.sh EditMode`: `PASS: 66 tests (total=66 passed=66 failed=0 skipped=0; Unity exit 0)`; `run-tests.sh PlayMode`: `PASS: 1 tests (total=1 passed=1 failed=0 skipped=0; Unity exit 0)`
- `tools/device/device-info.sh` (read-only, phone over wireless adb, glasses unplugged): SM-S931U1, fingerprint `samsung/pa1quew/pa1q:17/CP2A.260605.016/S931U1UESEDZL3_OYMEDZL3:user/release-keys`, Android 17 (SDK 37), security patch 2026-12-05, Control Glasses 3.1.2.20260626155612, SCS not installed, no `eth0`
- `tools/device/deploy.sh dev < /dev/null` and `printf 'n\n' | deploy.sh release`: both printed device/package/APK/SHA-256, then `Not installed.`, exit 1; SCS still not installed afterwards. No install was run
- `tools/device/logcat.sh -d`: exit 0, no matching lines (no SCS/XREAL session since boot)
- Review round 1 (ed70c0a): reviewer (Claude, fresh context) + Codex (read-only) — 4 blocking, 10 notes — blocking fixed in-session (owner asleep, unattended): `deploy.sh` could offer an APK from a run `build.sh` failed (now `build.sh` writes `{apk}.sha256` only on PASS and `deploy.sh dev|release` installs only the newest APK whose pass record still matches); an explicit APK path was labelled as the SCS package (explicit paths removed); `device-info.sh` printed blank fields with exit 0 when adb failed (all three device scripts now require `adb get-state` = `device`; `device-info.sh` exits 1 on an empty model); the code comment and KB said the profiles differ only in debugging flags although Unity also adds `INTERNET` to Development Builds (reworded). Notes taken: duplicate mDNS/ip listing hint, `XROrigin` applies the camera Y offset only at runtime (KB, task-03 check), sample counts for the build durations and the untimed adb reappearance. Declined: `[ -t 0 ]` in `deploy.sh` (the owner's `!` shell may have no tty; instead suggest adding `Bash(tools/device/deploy.sh*)` to the project ask rules, which wrap `adb install` today only when called directly; `.claude/settings.json` is outside this task); refactoring contributor sorting for a future test (belongs to the block that adds the test); trailing whitespace in the Unity-generated `Build.meta` (`.meta` files are never hand-edited); the README date/row cleanup is `check-kb-index` bookkeeping (Adaptations). Process note: the reviewer ran `git checkout --detach` by mistake and returned to the task branch at once (HEAD unchanged, nothing edited)
- After the round-1 fixes: `build.sh dev` `PASS` (APK `artifacts/builds/scs-dev-20261228T165737Z-43120.apk`, 40577866 bytes, sha256 `f99e2625e66f32c506ccc7ccfa934b0883f48e6372fa27624a21d409579ca76d`, pass record written); `deploy.sh dev < /dev/null` offered it and refused (`Not installed.`, exit 1); `deploy.sh release` with no passed release APK: exit 2; a newer dev APK without a pass record was skipped; a tampered one with a record was refused (exit 2); an explicit APK path: usage, exit 2; `device-info.sh -s 10.255.255.1:5555` and `logcat.sh -s nosuch -d`: `not ready (state: unreachable)`, exit 2. `sh -n` and `shellcheck -s sh -S warning` clean on all scripts
- Review round 2 (ed70c0a..8ffa5b5): reviewer (Claude, fresh context) `pass`, 0 blocking, 8 notes; Codex (read-only) 2 blocking, 1 note — fixed in-session: a failed hash command could write an empty pass record that `deploy.sh` then accepted (both scripts now require a 64-hex SHA-256); `device-info.sh` could still print blank fields after a mid-run disconnect (it now collects every field, requires model/fingerprint/release/SDK and re-checks `get-state` before printing). Notes taken: contributor ties also break on assembly name (Codex); `deploy.sh` prints the build time and notes a newer build without a pass record (reviewer: stale APK); `logcat.sh` rejects wildcard filters, and the KB notes constraint 3 for `Unity:V` (reviewer); run the SDK-less check from the committed tree (reviewer). Others restate round-1 items (test gap, README cleanup, release `INTERNET`, `SceneTemplateSettings.json`) already recorded
- Step 3 `manifest.json` declarations added (the edit went through without a permission stop): `com.unity.xr.core-utils` 2.6.0, `com.unity.xr.legacyinputhelpers` 2.1.12, `com.unity.xr.management` 4.6.1. Unity's re-resolve changed only `depth` in `packages-lock.json` (the three 1/2/1 -> 0; built-in `physics` 3->2, `subsystems` 2->1, `vr` 3->1, `xr` 2->1); no version changed
- Final builds (after the round-2 fixes and the declarations): `build.sh dev` `PASS`, `artifacts/builds/scs-dev-20261228T193052Z-9370.apk`, 40577866 bytes, sha256 `956ec9916db7385f4dafa93202799653aee852f703ea858b96a5afddda23c807`, `duration=12s`, Unity exit 0; `build.sh release` `PASS`, `artifacts/builds/scs-release-20261228T193118Z-9583.apk`, 27594940 bytes, sha256 `577904290a507bfc48f6a4c07e1b17d6b826efa6e194d0b8673d2ee02eafdbdd`, `duration=30s`, Unity exit 0. aapt2: dev 5 permissions incl. `INTERNET`, `debuggable`; release 4 permissions, no `INTERNET`, not debuggable; both `initOrder` 100 (XREAL) and 1000 (ours)
- After those: `run-tests.sh EditMode` `PASS: 66 tests (… Unity exit 0)`, `run-tests.sh PlayMode` `PASS: 1 tests (… Unity exit 0)`; `device-info.sh` exit 0 (same fields as above); `deploy.sh release < /dev/null` offered the passed release APK with its build time and refused; `logcat.sh -d '*:V'` exit 2; a newer dev APK without a pass record produced the `note:` line; an emptied pass record was refused

## Adaptations

- Owner switched the session to unattended at the start (asleep): the learning-mode gates (concept walkthrough, per-step review, commit approval) could not be asked. Explanations went into the learning deck (`artifacts/learning/task-02-walkthrough.html`); the work stays on the local task branch, not merged into `plan/foundations` and not pushed
- Build outputs use per-run names (`artifacts/builds/scs-{profile}-{UTC}-{pid}.{apk,log}`) instead of `artifacts/build-{profile}.log` / `scs-{profile}.apk`, with a provenance check (the run's own `[SCS.Build]` summary must name exactly this run's new APK path): the owner's task-01 correction (mistake log, testing)
- `ScsBuild` takes the APK path from a custom `-scsBuildOutput` argument (set by `build.sh`); without it the path is `artifacts/builds/scs-{profile}-{UTC}.apk`
- Project validation: Core Utils' validation query (`BuildValidator.GetCurrentValidationIssues`) is internal, so `ScsBuild` does not run or log it (reflection rejected as fragile). Instead the rules were read from source: XREAL's Android rules (min API 29, IL2CPP, ARM64, OpenGL ES3) are already set by `ProjectSettingsSetup`; XR Plug-in Management's Run In Background rule failed, so `ProjectSettingsSetup` now sets `PlayerSettings.runInBackground = true` (`ProjectSettings.asset` `runInBackground: 0 -> 1`)
- `ProjectSettingsSetup` also sets `PlayerSettings.Android.applicationEntry = Activity` (`androidApplicationEntry: 2 -> 1`): the XREAL SDK's `XREALBuildProcessor.OnPreprocessBuild` forces Activity on every build, so the committed GameActivity value never shipped and every build left `ProjectSettings.asset` modified. No APK change. Its natural home is `XrealSettingsSetup` (read-only for this task); move it there when a block owns that file
- Rig values follow the XREAL SDK's own rig as read (not copied) from its `XR Interaction Setup` prefab, which nests the XR Interaction Toolkit 3.7.0 starter rig (read from the scratch project's package cache): tracking origin Not Specified (the SDK never requests one), camera Y offset 1.36144 m, near/far 0.01/1000 m, Solid Color black. The reference cube sits at that eye height, 1 m ahead
- Reference cube built from the built-in cube mesh without `CreatePrimitive`, which would add a `BoxCollider` and need the physics module (resolved today only through other packages)
- No committed EditMode test for contributor ordering: `Assets/SCS/Tests/**` is Do-NOT-Modify here and the test assemblies do not reference `SCS.Editor`; the throwaway-contributor run above stands in, as the Testing section asks. Follow-up: a contributor-ordering EditMode test once a block owns a test asmdef that references `SCS.Editor`
- `RESEARCH.md` had no dependency ledger; a new section "Project dependency licenses" holds the four rows (columns per ROADMAP convention 9). Packages declared earlier (test-framework, Rider, uGUI, modules) are not back-filled (out of scope). The TMP essentials also contain EmojiOne sprites whose terms were not checked: noted for task-04
- `logcat.sh` filters `NRSDK` and `XREAL` as assumed XREAL tag names (none seen in the phone buffer); confirm in task-03
- KB index: besides the new row and the `headless-verification` refresh, `check-kb-index` rewrote `Dec 2026` dates to ISO and dropped the mistake-log categories row (the category tables are indexed by `mistake-log.md`)
- Not committed, owner's call: `ProjectSettings/SceneTemplateSettings.json` (created by Unity on import, untracked)
