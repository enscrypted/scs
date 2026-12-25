---
last_updated: 2026-12-24
owner: maintainer
scope: Debugging on the Galaxy S25 + XREAL One Pro/Eye from a Mac (wireless adb, mDNS, logcat, scrcpy, Unity Profiler, Control Glasses launch, Android 17 glasses-link diagnosis)
---

# Device debugging (phone + glasses)

Context: wireless debugging, adb pair, adb connect, mDNS, dns-sd, logcat, scrcpy, Unity Profiler, adb forward, Control Glasses, ControlGlasses, DeX Mirrored, Auto Blocker, Android 17, eth0, SO_BINDTODEVICE, bindProcessToNetwork, SCS.NetBind, nr_leopard_mcu_id, run-as, firmware, OTA.

## Overview

The glasses take the phone's only USB-C port (DisplayPort video plus USB data for the SDK, Eye camera and microphones), so the Mac reaches the phone over **wireless adb**. XREAL "strongly recommend[s]" Wi-Fi adb for this reason ([XREAL Getting Started](https://docs.xreal.com/Getting%20Started%20with%20XREAL%20SDK)). Status on this project's phone (Galaxy S25 SM-S931U1, Android 17 / One UI 9): pairing from macOS and mDNS discovery **worked** on 2026-12-23. XREAL's sample scenes ran on the glasses on 2026-12-23/24 with the Android 17 workarounds in [DEV_SETUP section 8a](../../../DEV_SETUP.md#8a-android-17-and-xreal).

Agent rules for everything below: read-only commands (`devices`, `logcat`, `getprop`, `dumpsys`, `mdns`) are fine; installs, permission grants, settings, forwards, pulls, screen capture and anything that restarts adbd need the user's OK (root `AGENTS.md`, constraint 12). Agents view screen or camera images only with the owner's permission for that case, and never images that include non-consenting bystanders (constraint 3).

## One-time phone setup (user)

1. Developer options: tap Build number 7 times; enable **USB debugging** and **Wireless debugging** ([Android developer options](https://developer.android.com/studio/debug/dev-options)). Add the Wireless debugging Quick Settings tile.
2. **Auto Blocker off** (Settings > Security and privacy > Auto Blocker). Samsung says it blocks apps from unauthorized sources and commands by USB cable, and it is on by default on devices that shipped with One UI 6.1.1+ ([Samsung ANS10003636](https://www.samsung.com/us/support/answer/ANS10003636/)). Needed to sideload Control Glasses and test APKs.
3. Samsung DeX > Connected display = **Mirrored**, as the XREAL SDK 3.1.9 Preview notes require for Samsung Android 16 ([release notes](https://docs.xreal.com/release-notes/xreal-sdk-3-1-9-preview)). XREAL's FAQ #6 says to disable DeX instead ([FAQ](https://docs.xreal.com/Frequently%20Asked%20Questions)); the notes are newer. One Android 17 report saw DeX start in extended mode despite the setting ([issue #3](https://github.com/MarkPronkin/the-unbound-launcher/issues/3)), so check it each session.
4. Optional: add the app and Control Glasses to Never sleeping apps (Battery settings); a community project reports Samsung battery management killing long capture sessions (partial evidence).

## Pair and connect

From the Android docs ([adb](https://developer.android.com/tools/adb), [run on a device](https://developer.android.com/studio/run/device)):

1. Mac and phone on the **same Wi-Fi network** that allows mDNS and client-to-client traffic (home LAN; guest/enterprise networks often block it). The network does not need internet access.
2. On the phone: Wireless debugging > allow, tick "Always allow on this network".
3. Pair once: **Pair device with pairing code**, then `adb pair <ip>:<pairing-port>` and enter the 6-digit code. Pairing persists until you forget it or revoke authorizations.
4. Connect: with mDNS the device appears by itself in `adb devices -l`; otherwise `adb connect <ip>:<connect-port>`. The connect port (top of the Wireless debugging screen) differs from the pairing port.
5. Check discovery: `adb server-status` (version 37.0.0+, mDNS enabled), `adb mdns check`, `adb mdns services`. On Android 17 with adb 37+, the phone reconnects by itself when it rejoins a trusted network.

Gotchas:

| Gotcha | Mitigation |
|---|---|
| The connect port changes when Wireless debugging restarts or the phone reboots (third-party reports) | Rely on mDNS; re-read the port from the phone; update Unity's Run Device entry |
| Wireless debugging switches off on leaving the network or rebooting | One tap on the Quick Settings tile |
| `adb tcpip 5555` or `adb usb` restarts adbd and kills the wireless session | Do not mix XREAL FAQ #7's legacy `tcpip` method with Wireless debugging |
| Two adb binaries (Homebrew platform-tools and the Unity-bundled SDK) restart each other's server | Keep one adb first on `PATH` and point Unity's External Tools at the same SDK |
| `adb devices` and `adb mdns services` list nothing although the phone is on the network (seen 2026-12-23 with Homebrew adb) | Browse with macOS's own mDNS: `dns-sd -B _adb-tls-connect._tcp`, resolve the service with `dns-sd -L <service-name> _adb-tls-connect._tcp local.`, then `adb connect <host-or-ip>:<port>` |
| One UI 9 Wi-Fi drop reports ([Android Authority](https://www.androidauthority.com/one-ui-9-wi-fi-mobile-data-sim-issues-galaxy-users-3731894/)) | 5 GHz home Wi-Fi, phone near the access point |

In Unity: Build Profiles > Run Device > `<Enter IP>` and add `ip:port` ([Unity: debug on Android](https://docs.unity.com/en-us/engine/6000.3/manual/platform-specific/android/developing/testing-and-debugging/debugging-on-an-android-device)).

## Logs and read-only diagnostics

```bash
adb devices -l; adb shell getprop ro.build.fingerprint; adb shell getprop ro.product.model
adb logcat -s Unity            # add the app's own tag; AndroidRuntime:E for crashes
adb shell dumpsys audio        # audio routing and active recorders
adb shell dumpsys media.audio_flinger   # input devices, formats, channel masks
adb shell dumpsys thermalservice; adb shell dumpsys battery
```

Never log recognized speech at verbose levels in builds that run near other people. Unity's Android Logcat package is an Editor-side alternative.

## Seeing the phone screen (human only)

With glasses on, the phone screen must stay on and the app in the foreground (Multi Resume is disabled), so prompts appear on the phone. Options for the human: glance under the glasses; **scrcpy**, which mirrors and controls a device "connected via USB or TCP/IP" ([scrcpy](https://github.com/Genymobile/scrcpy)); or Android Studio Device Mirroring. Over TCP/IP scrcpy's `--stay-awake` has no effect, `--screen-off-timeout=<s>` does ([scrcpy device options](https://github.com/Genymobile/scrcpy/blob/master/doc/device.md)). Avoid `--turn-screen-off`: one report says turning the phone screen off also turns off the glasses (unverified for XREAL on Samsung). In the app, keep the screen awake in development builds (`Screen.sleepTimeout = SleepTimeout.NeverSleep`). Agents do not start scrcpy or capture the screen without asking, and read frames only with the owner's per-case permission.

## Unity Profiler and debugger

From the Unity Android profiling page ([6000.0](https://docs.unity.com/en-us/engine/6000.0/manual/platform-specific/android/developing/testing-and-debugging/profile-on-an-android-device)) and the dev-loop research:

- Development Build (+ Autoconnect Profiler). Prefer the adb tunnel target `AndroidProfiler(ADB@127.0.0.1:34999)`; manually: `adb forward tcp:34999 localabstract:Unity-<package name>`. That the tunnel works over wireless adb is expected (adb forwards over any transport) but unverified.
- Once SCS binds its process to the glasses network (`SCS.NetBind`, Android 17 workaround), the player's own Wi-Fi traffic goes over the glasses link, so Wi-Fi profiling and Wi-Fi debugger discovery are expected to fail while the glasses are connected (not tested). The adb tunnel uses adb's own connection and is not affected.
- Wi-Fi profiling instead needs the same subnet and outbound ports 54998–55511 on the Mac. With glasses attached the phone has a second network interface (the glasses' USB-Ethernet link, 169.254.2.x), which can confuse Wi-Fi discovery; Unity's advice to put the device in airplane mode except Wi-Fi does not remove that link.
- C# debugger (Rider or VS Code): Development Build + Script Debugging. Players advertise on multicast 225.0.0.222:54997 ([Rider troubleshooting](https://www.jetbrains.com/help/rider/Troubleshooting-debugging-Unity-players.html)); if discovery fails, read the player's `Multi-casting "[IP] ... [Port] ..."` line from logcat and add the player address manually.
- Native code: Android Studio "Attach debugger to Android process" (Native Only or Dual) works over adb ([Android Studio debug](https://developer.android.com/studio/debug)).
- Turn mobile data and power saving off while profiling. Record results as measurements (root constraint 2).

## Launching on the glasses

1. Install **Control Glasses** at the version matching the SDK: 3.1.2 Preview for SDK 3.1.9 Preview, 3.1.0 for 3.1.0. AR apps do not run without it (FAQ #6). Record its version with every test.
2. Plug the glasses into the phone: Control Glasses opens and switches them to 3D (side-by-side) mode.
3. Open the app from Control Glasses ([Getting Started](https://docs.xreal.com/Getting%20Started%20with%20XREAL%20SDK)). On the S25 (2026-12-23, sample builds) opening the app directly from the phone also worked once Control Glasses showed the SDK as detected. Whether Unity's Build And Run auto-launch (an `adb shell am start`) enters the glasses session is **unverified**; plan on Patch (install only) and a tap. Patch And Run needs a Development Build ([Unity application patching](https://docs.unity.com/en-us/engine/6000.0/manual/platform-specific/android/developing/testing-and-debugging/app-patching)).
4. Permissions: CAMERA must be granted before the USB permission request on Android 16 (FAQ #9; assume the same on 17 until tested). Runtime permissions can be pre-granted (`adb install -g`, `adb shell pm grant <pkg> android.permission.CAMERA`; ask first); the USB device prompts cannot, and reinstalling reportedly revokes them.

## First glasses test: Android 17 Wi-Fi / SDK conflict

XREAL lists Android 17 as unverified (FAQ #10). A community report (Galaxy S26 Ultra, Android 17) traced "SDK initialization failed" to the SDK's socket to the glasses (169.254.2.1) leaving over Wi-Fi ([issue #8](https://github.com/MarkPronkin/the-unbound-launcher/issues/8)). **Reproduced on this project's S25 on 2026-12-23** and worked around; the fixes, versions and results are in [DEV_SETUP section 8a](../../../DEV_SETUP.md#8a-android-17-and-xreal). The verified runs had Wi-Fi on with wireless adb connected; a Wi-Fi-off run was not recorded, so it stays a useful extra check after any SDK, Control Glasses, firmware or Android update.

## Android 17 glasses-link diagnosis

Use these when Control Glasses or the app cannot reach the glasses. All are read-only except `run-as`, which only works for debuggable builds of our own app and changes nothing.

1. **Is the glasses link up?** `adb shell ip -4 addr show eth0` should show 169.254.2.10/24 while the glasses are plugged in (`eth1` on 169.254.1.x also appears and is not the link the SDK uses). `adb shell dumpsys connectivity | grep -i eth0` shows whether Android tracks it as a network.
2. **Is interface binding blocked?** `adb shell run-as io.github.enscrypted.scs ping -c 1 -W 1 -I eth0 169.254.2.1` (debuggable build only). "Operation not permitted" means Android refuses `SO_BINDTODEVICE` for apps, as on this S25; then anything that must reach the glasses needs the process binding. The same ping from plain `adb shell` runs as the shell user, which may be allowed what the app is not, so it does not test the app's case.
3. **Did SCS bind before XREAL?** `adb logcat -s SCS.NetBind Unity` and look for `start: sdk=37`, `rescan(start): glasses network ... iface=eth0` and `bindProcessToNetwork(...) [start] -> true`, before the XREAL loader's `Loader init success`. `rescan(...): no glasses network` means the link was not up when the app started (the callback binds later when it appears, which can be too late for XREAL; restart the app).
4. **Did XREAL reach the glasses?** In `adb logcat`, `Plugin Start failed: retcode=1, id=nr_leopard_mcu_id` followed by `Failed to create XREAL session` means the SDK's traffic still left over the default network (step 3 failed). `retcode=12 ... nr_display_id` means the glasses are not in 3D mode (Control Glasses did not switch them; check its version and patch). `[NRSDK] Failed to bind to device!` alone is expected and harmless.
5. **Control Glasses state.** Its connectivity error is "errCode 1: Phone does not expose the network interface" (stock build on Android 17). `adb shell dumpsys display | grep -i -A3 xreal` shows whether the glasses run the 3840x1080 side-by-side mode.
6. **Lens dimming.** `adb logcat -s Unity | grep SCS.XREAL` shows `Lens dimming set to Clear: levels=... before=... after=...`; a warning after 20 attempts means the XREAL session never started or EC control is unavailable.

## Firmware and what to record

Glasses firmware updates run from the Mac: glasses plugged directly into the Mac, Chrome at https://www.xreal.com/ota/, Connect, Update; the Eye updates with the glasses ([XREAL One series FAQ](https://tutorials.xreal.com/docs/glasses/one-series/faq/)). XREAL documents no rollback; ask before any update and re-run the baseline afterwards. Check the version on the glasses (double-click the X button > Others > Version). Record with every test: phone model and Android build, glasses firmware (MCU/DP/DSP), Control Glasses version, SDK version, editor version.

## Related Documentation

- [Headless verification](./headless-verification.md)
- [DEV_SETUP.md](../../../DEV_SETUP.md): phone, glasses and toolchain setup
- [RESEARCH.md](../../../RESEARCH.md): evidence ledger, including the Android 17 risk

Last Updated: December 2026
