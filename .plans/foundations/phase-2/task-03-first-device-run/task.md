# Task: First SCS device run with the Android 17 workarounds

**Plan**: Foundations: SCS runs on the glasses, with tests and a device loop (foundations)
**Phase**: 2
**Task ID (phase-local)**: task-03
**Task Path**: phase-2/task-03-first-device-run
**Depends On**: phase-1/task-02-build-and-deploy
**Issue**: none
**Milestone**: M0 ([ROADMAP section 1](../../../ROADMAP.md#1-product-goal-and-milestones))
**Verification rung required**: 4 (installs over wireless adb, launches from Control Glasses, no errors in logcat), plus the owner's rung 5 checks (world-locked cube, clear lenses)
**Revisit before executing**: none
**Risk area**: native interop and device (fresh-context and cross-agent reviews, then re-review)

## Objective

Install the SCS dev APK and launch it on the S25 + One Pro. Prove from logs that SCS's own glasses-network binding runs before XREAL initializes, that the XREAL session starts, and that the lens reset sets Clear. Run Wi-Fi-off and airplane-mode checks and record the app's network traffic per interface. Close the TODO.md gate and leave a reusable device check list.

## Why it matters

The workarounds are proven only in throwaway sample apps (DEV_SETUP 8a, "An SCS APK with these changes has not been built or run yet"). Everything in M1 depends on an SCS session starting reliably. The check list becomes the regression routine after every SDK, Control Glasses, firmware or Android update (ROADMAP section 4, device workflow). The traffic record backs the amended offline rule (AGENTS.md constraint 1, D2): the offline check is the airplane-mode run (run C) **plus** the per-UID `netstats` record (Step 5). The airplane-mode run shows the app works without Wi-Fi or mobile data; the per-UID record is what shows the app's traffic stays on the glasses link.

## Concepts you will learn

- **Process network binding on Android**: `ConnectivityManager.bindProcessToNetwork` routes all of a process's new sockets over one network. SCS needs it because Android 17 refuses `SO_BINDTODEVICE` for apps, so the XREAL SDK's socket to the glasses (169.254.2.1 on `eth0`) would otherwise leave over Wi-Fi and time out. Links: [bindProcessToNetwork](https://developer.android.com/reference/android/net/ConnectivityManager#bindProcessToNetwork(android.net.Network)), repo DEV_SETUP section 8a.
- **ContentProvider init order**: providers are created before `Application.onCreate`, in descending `android:initOrder`. That is how `GlassesNetworkBinder` (1000) runs before XREAL's `GlassesInitProvider` (100) and before Unity starts. Link: [`<provider>` element](https://developer.android.com/guide/topics/manifest/provider-element).
- **XR Plug-in Management lifecycle**: the XREAL loader initializes and starts subsystems at startup ("Init on Startup"). `Loader init success` and session creation are the lines to watch. Links: [XR Plug-in Management](https://docs.unity3d.com/Packages/com.unity.xr.management@4.6/manual/index.html), [XREAL Getting Started](https://docs.xreal.com/Getting%20Started%20with%20XREAL%20SDK).
- **Reading device state without changing it**: `logcat` with tag filters, a dump of the ring buffer after the fact (`-d`), and `dumpsys netstats`/`connectivity`/`package` give evidence without touching settings (constraint 12). Links: [logcat](https://developer.android.com/tools/logcat), [dumpsys](https://developer.android.com/tools/dumpsys).

## Context

- Diagnosis steps already written: `docs/ai-knowledge/development/device-debugging.md` "Android 17 glasses-link diagnosis":
  - `ip -4 addr show eth0`;
  - `run-as … ping -I eth0` (debuggable build only);
  - the `SCS.NetBind` lines `start: sdk=…`, `rescan(start): glasses network … iface=eth0`, `bindProcessToNetwork(...) [start] -> true`;
  - the failure signatures `Plugin Start failed: retcode=1, id=nr_leopard_mcu_id` and `retcode=12 … nr_display_id`;
  - the harmless `[NRSDK] Failed to bind to device!`;
  - lens `[SCS.XREAL] Lens dimming set to Clear…`.
- Launch: plug in the glasses, open (patched) Control Glasses, wait until it shows the SDK as detected, then open SCS from Control Glasses or the phone. `adb shell am start` entering the glasses session is unverified: try it once, record the result, never depend on it.
- Phone settings to confirm (read-only checks; never change them without asking): DeX connected display Mirrored, Auto Blocker off.
- **Wi-Fi-off design.** Wireless adb needs Wi-Fi, so logs are read after reconnecting:
  1. Before the runs, check `adb logcat -g` (buffer size). If it is too small to hold a run, ask the owner before `adb logcat -G <size>` (a logd setting).
  2. **Run A (Wi-Fi drop during a session)**: start SCS with Wi-Fi on. The owner turns Wi-Fi off for a fixed span chosen before the run and watches the cube and tracking in the glasses, then turns Wi-Fi back on. After adb reconnects: `adb logcat -d -v threadtime > artifacts/device/run-a.log`.
  3. **Run B (cold start without Wi-Fi)**: the owner turns Wi-Fi off, launches from Control Glasses, uses it for the agreed span, turns Wi-Fi on, and the agent dumps the log.
  4. **Run C (airplane mode)**: same as B with airplane mode. Expectation (not yet verified; run C checks it): airplane mode leaves the USB-Ethernet link to the glasses up, because it is a wired interface. The owner toggles it on the phone. Toggling from the Mac (`cmd connectivity airplane-mode`) is a settings change: ask first.
- **Traffic record**: get the app UID from `dumpsys package io.github.enscrypted.scs | grep userId`. Then read `dumpsys netstats detail` before and after a session and compare bytes for that UID per interface (`eth0`/glasses vs `wlan0`). Bucket granularity is coarse, so record exactly what is shown. The expected result under D2 is traffic only on the glasses interface, but record whatever is observed, even if it differs.
- Versions to record (DEV_SETUP section 11): fingerprint, model, glasses firmware (read on the glasses by the owner: X button > Others > Version), Control Glasses version (patched variant B), SDK 3.1.9 Preview, editor 6000.0.85f2.

## Before You Start

- [ ] Every task in `Depends On` is `complete` or `adapted` with review `passed` or `waived` on the plan branch (merged)
- [ ] This task's `status.md` is not already `in-progress` or `complete`
- [ ] Read `device-debugging.md`, DEV_SETUP 8a, `build-and-deploy.md`, ROADMAP section 7
- [ ] Hardware: S25 charged, glasses with the Eye attached, patched Control Glasses installed, phone on the dev Wi-Fi with wireless adb paired
- [ ] Owner present for launch, glasses checks and every install or setting change

## Scope

**In**:
- Install and launch the dev APK, then verify with logs.
- Owner visual checks: world-locked cube; Clear lenses, confirming level 0 = Clear.
- Wi-Fi-off, cold-start and airplane-mode runs; per-UID traffic record.
- One `am start` attempt.
- `tools/device/check-session.sh` log checker.
- Device check list in the KB; versions recorded; TODO gate closed.

**Out**: Permission prompts and lifecycle (task-05; no camera or mic is used here). Debug HUD (task-04). Fixing Control Glasses. Any change to glasses firmware, DeX or XREAL settings.

## File Ownership

Paths in this table are repo-relative. Short paths starting with `Assets/`, `Packages/` or `ProjectSettings/` (in Do NOT Modify and the steps) are relative to `SCS-Unity-Project/`.

| File | Action | Notes |
|------|--------|-------|
| `tools/device/check-session.sh` | create | Reads a log file or live `logcat -d`; PASS/FAIL on: bind line before `Loader init success`, no `nr_leopard_mcu_id`/`nr_display_id` failures, lens line present; prints line numbers as evidence |
| `docs/measurements/README.md` | create | Convention for every measurement file in the project: naming (`{topic}-{YYYY-MM-DD}.md`), and the AGENTS.md constraint-2 metadata template (device, Android build/fingerprint, glasses firmware, XREAL SDK, Control Glasses, Unity editor, app commit, model/runtime versions, conditions, sample count, median plus tail, "not measured" rule). Later plans write `docs/measurements/*.md` against it |
| `docs/measurements/first-device-run-{YYYY-MM-DD}.md` | create | Runs A–C, traffic table, versions, conditions, sample count (constraint 2); date from `date` |
| `docs/ai-knowledge/development/device-debugging.md` | modify | New "SCS device check list" section (re-run after any update) |
| `DEV_SETUP.md` | modify | Section 8a / "Current verification limit": SCS APK verified, versions |
| `RESEARCH.md` | modify | Evidence row: SCS's own APK, gate result, Wi-Fi-off result |
| `TODO.md` | modify | Check the gate "SCS's own APK with the Android 17 workarounds…" with a short result |
| `SCS-Unity-Project/Assets/SCS/XREAL/Runtime/LensDimmingReset.cs` | modify (only if needed) | Comment update once level 0 = Clear is confirmed (or a fix if it is not) |

### Do NOT Modify

- `Assets/SCS/Core/**`, `Assets/SCS/Runtime/**`, `Assets/SCS/Android/**`, `docs/ai-knowledge/README.md`: owned by phase-2/task-04-logging-and-session-info in this phase. Report KB index needs; task-04 or `check-kb-index` at the end of the phase applies them
- `Assets/Plugins/Android/ScsGlassesNet.androidlib/**`: read-only unless a defect is found (then `add-defect`, owner decides)
- Glasses firmware, Control Glasses, phone settings (constraint 12)

## Implementation Steps

### Step 1: Explain the startup sequence
Draw the timeline: process start, then providers by `initOrder` (`SCS.NetBind` binds), then `Application.onCreate`, Unity, the XR loader (`Loader init success`), the XREAL session, and finally the lens reset coroutine. Map each step to the log line that proves it. Explain why the order matters on Android 17. No code.

### Step 2: The log checker
Write `tools/device/check-session.sh`: input is a log file, or none to dump live. Checks: the bind-true line occurs before `Loader init success`; no failure signatures; lens line present; `[NRSDK] Failed to bind to device!` reported as "expected". Exit 0/1. Explain and show. Rejected: eyeballing logs (not repeatable).

### Step 3: Install and first launch
With the owner's OK, run `deploy.sh` with the dev APK. Read-only checks: `eth0` address, `device-info.sh`. The owner launches from Control Glasses. Run `logcat.sh`, then `check-session.sh`. The owner confirms:
- the cube stays world-locked while walking and turning;
- the lenses are clear (record the `before`/`after` levels from the lens line).

If anything fails, follow the diagnosis list step by step and record each result. Also try one `am start -n io.github.enscrypted.scs/com.unity3d.player.UnityPlayerActivity` launch (adjust the activity per the `aapt2` dump) and record whether it entered the glasses session.

### Step 4: Wi-Fi-off, cold-start and airplane-mode runs
Agree the run span with the owner first and record it. Execute runs A, B and C as designed in Context, dumping logs after each reconnect into `artifacts/device/`. Run `check-session.sh` on each. Note what the owner saw during each run (tracking, rendering, any freeze).

### Step 5: Traffic record
Take per-UID `netstats` snapshots around a session. Tabulate bytes per interface for the app UID. Explain what the numbers can and cannot show (bucket granularity; other processes are not included). Record the result in the measurement doc.

### Step 6: Write it down
First write `docs/measurements/README.md` (naming and the constraint-2 metadata template every later measurement file follows; explain why a template stops numbers without context). Then the measurement doc (constraint 2 metadata, conditions, sample count = number of launches and runs; no rounding up). Device check list in the KB: an ordered, copy-pasteable list (scripts + expected lines + owner checks) to re-run after any update. DEV_SETUP, RESEARCH and TODO updates.

## Testing

- [ ] `check-session.sh` PASS on the first launch log and on runs A–C (or each failure recorded with the diagnosis outcome) → "SCS runs on the glasses with the workarounds"
- [ ] Owner confirmations recorded: world-locked cube, lenses clear, level semantics
- [ ] Traffic table recorded → "Offline rule (as amended)"
- [ ] `run-tests.sh EditMode` still passes (no code regressions)
- [ ] `pre-commit-check` passes
- Test data: none (no camera, mic or recordings involved)

## Documentation / KB Updates

- [ ] `device-debugging.md`: SCS device check list; `last_updated` from `date`
- [ ] DEV_SETUP 8a and "Current verification limit"; RESEARCH evidence row; TODO gate
- [ ] `docs/measurements/README.md` created with the constraint-2 template before the first measurement file is written
- [ ] `check-kb-index` (the index edit lands with task-04 if the README changes)

## Owner Review Checklist

- [ ] The logs prove the order (line numbers), not just presence
- [ ] The measurement doc names every version and condition, and states single runs as single runs
- [ ] No phone or glasses setting was changed without your OK
- [ ] The check list is something you could run alone after an update
- Questions you should be able to answer:
  - Why does the binding have to happen in a ContentProvider rather than in a Unity script?
  - What does `nr_leopard_mcu_id` failing tell you, and what does `nr_display_id` failing tell you?
  - What does the traffic record show about the offline rule, and what can't it show?
  - Why is `[NRSDK] Failed to bind to device!` harmless here?

## Completion Criteria

- [ ] A session starts with `check-session.sh` PASS, on at least the first launch and the three runs (or the failure is recorded and escalated)
- [ ] Owner rung 5 checks recorded
- [ ] Measurement doc, KB check list, DEV_SETUP, RESEARCH and TODO updated
- [ ] Changes committed on `task/foundations/phase-2/task-03-first-device-run` (after the owner's review)
- [ ] `status.md` updated

## Kill Criteria

- No XREAL session after the full diagnosis list on two separate cold starts. This is plan kill criterion 1: stop and decide with the owner.
- The cube is not world-locked with the legacy `TrackedPoseDriver`. Try the Input System fallback as an owner-approved adaptation (package addition with license check). If that also fails, plan kill criterion 3.

## Risks, Open Questions, Decisions Needed

- Risk: Wi-Fi-off behavior differs from the samples (e.g. the binder logs `onLost`/rebinds). Record it; it is information, not failure, unless the session breaks.
- Risk: the logcat buffer overwrites the run. Mitigation: size check and owner-approved `-G`.
- Open: is level 0 Clear? Provisional: yes (sample icons); confirmed here by the owner.
- Decision needed: run span for runs A–C (owner, before the runs).
