# Driver: Unity on Android (AltTester + adb)

This file provides Unity-on-Android instructions for the `run-scenarios`
skill. The generic workflow lives in `../SKILL.md`; this file fills in the
platform details for Step 0 (availability probe) and Step 5 (scenario
execution).

A Unity app renders its UI into one surface, so Android accessibility tools
(UiAutomator2, `uiautomator dump`, Appium) **cannot see Unity scene objects**.
This driver splits the work:

| Need | Tool |
|---|---|
| Find, read and operate Unity GameObjects (buttons, text, scene state) | **AltTester Unity SDK** (Python `AltDriver`) |
| Screenshots, logs, app install/launch, permissions, device state | **adb** |
| Android system UI the app cannot draw (runtime-permission dialogs, launcher) | `adb shell pm grant` first; **Appium UiAutomator2** only if a dialog must be operated |

Facts below were checked against the AltTester Unity SDK documentation
(alttester.com/docs/sdk/latest, December 2026). Items marked `[unverified]`
could not be confirmed there — check them against your installed SDK version.

Consider a lower level first. Logic that does not need a device (scoring,
parsing, state machines) is cheaper and more reliable to verify with Unity Test
Framework EditMode/PlayMode tests run in batchmode. Use device scenarios for
what only a device shows: real input, permissions, rendering, performance, and
integration with Android services.

<!-- CUSTOMIZE: your setup doc, helper scripts, app id, and scenes -->
Setup doc: `{e.g. docs/ai-knowledge/testing/unity-android-qa.md}`.
Helper scripts: `.qa/tools/alttester/` (a Python venv with `AltTester-Driver`
plus small wrappers; this skill ships none).
App id (Android package): `app-id` in `.qa/config.md`, e.g. `com.example.tasktracker`.
<!-- end CUSTOMIZE -->

## STRICT: AltTester + adb Only

Operate the app only through AltTester (`AltDriver`) for in-scene objects and
`adb` for device-level actions. Do not tap by screen coordinates through
`adb shell input` to operate Unity UI (it bypasses the object tree, so the step
proves nothing about the element), do not use web `browser_*` tools, and do not
use screenshot-reading "mobile MCP" servers (they send every frame to a remote
model; see Privacy below). If AltTester or the device is not available, stop
and report the error (see Step 0).

## Privacy: camera, microphone and bystanders

If the app shows a live camera feed, microphone captions, or anything else
captured from the real world, screenshots, screen recordings and verbose logs
can contain **people who did not consent** (faces, speech, locations).

- Prefer synthetic test scenes or recorded synthetic inputs for QA runs.
- Evidence stays in `.qa/evidence/` (gitignored). Never commit it, attach it
  to an issue or PR, or upload it anywhere.
- **Do not open or read such screenshots with the agent** (reading an image
  sends it to the model provider) unless the user has confirmed the capture
  contains only consenting participants or synthetic content. Assert on text
  evidence (AltTester object properties, filtered logcat) instead.
- When a final-assertion screenshot could contain bystanders, do not take it:
  note `screenshot withheld (privacy)` under `### Evidence`. The report then
  lists the scenario as having no screenshot, which is correct.

---

## Step 0: Verify the Device, App and AltTester

**This must run before any data work or app work. Do not skip.**

Requirements: an **instrumented development build** of the app (AltTester
inserted, `ALTTESTER` scripting define symbol, Development Build enabled), the
**AltTester Server** running on the host (bundled with AltTester Desktop; it
listens on port 13000 by default, and both the app and the tests connect to
it), and the `AltTester-Driver` Python package in a venv. Never ship an
instrumented build to users.

Run in order (Appium, if used, must start before step 4 — see below):

```bash
# 1. Exactly one device (or set ANDROID_SERIAL)
adb devices -l
# 2. App installed
adb shell pm list packages | grep -x "package:{app-id}"
# 3. AltTester Server listening on the host
nc -z 127.0.0.1 13000 && echo server-up
# 4. Reverse port forwarding so the app on the device reaches the host server
adb reverse tcp:13000 tcp:13000 && adb reverse --list
# 5. Launch the app and confirm the driver connects
adb shell monkey -p {app-id} -c android.intent.category.LAUNCHER 1
.qa/tools/alttester/.venv/bin/python - <<'PY'
from alttester import AltDriver
d = AltDriver(host="127.0.0.1", port=13000, connect_timeout=30)
print("connected; scene:", d.get_current_scene())
d.stop()
PY
```

Proceed only if every step succeeds. If any fails:

**STOP immediately. Do not attempt any other automation tool. Output this error exactly:**

```
Unity Android driver is not available.

This skill requires: one adb device, the instrumented development build of
{app-id} installed, the AltTester Server listening on 127.0.0.1:13000,
`adb reverse tcp:13000 tcp:13000`, and AltTester-Driver in .qa/tools/alttester/.venv.

Failed check: {step number and output}

To fix:
  1. adb devices -l   (enable USB debugging; authorize this computer)
  2. Build and install a development build with AltTester instrumentation
  3. Start AltTester Desktop (or its batchmode server) on port 13000
  4. adb reverse tcp:13000 tcp:13000
  5. python3 -m venv .qa/tools/alttester/.venv && .qa/tools/alttester/.venv/bin/pip install AltTester-Driver
     (look up the current version and pin it)

Do NOT drive Unity UI with coordinate taps or a screenshot-based tool instead.
Please fix the setup and re-run run-scenarios.
```

**Appium ordering caveat.** If a scenario needs Appium for a system dialog,
create the Appium session **before** step 4: Appium clears existing adb
reverse rules when it starts, which silently disconnects AltTester. After
Appium is up, redo `adb reverse tcp:13000 tcp:13000`.

---

## Step 5 Tool Mapping (Unity on Android)

AltTester calls run in the QA venv, either through your helper scripts
(CUSTOMIZE) or a `python - <<'PY' … PY` heredoc. `d` is a connected
`AltDriver`; `By` comes from `from alttester import By`.

| Step type | Tool |
|---|---|
| Launch app | `adb shell monkey -p {app-id} -c android.intent.category.LAUNCHER 1` |
| Restart clean | `adb shell am force-stop {app-id}` then launch; `adb shell pm clear {app-id}` only when the scenario says to wipe app data |
| Load a scene | `d.load_scene("{Scene}")`; read it back with `d.get_current_scene()` |
| Find an object | `d.find_object(By.NAME, "{GameObject name}")`; `By.PATH` for a hierarchy path `[unverified: check the path syntax in your SDK's By reference]` |
| Wait for an object | `d.wait_for_object(By.NAME, "{name}")` (optional timeout) |
| Tap / click | `d.find_object(...).tap()` (`.click()` also exists) |
| Read text | `obj.get_text()` `[unverified: confirm the method name for your text component]` |
| Read a component property | `obj.get_component_property("{Component}", "{property}", "{Assembly}")` |
| Dump the object tree | `d.get_all_elements(enabled=False)`; write names/paths to `.qa/evidence/{results-basename}-s{N}-tree.txt` |
| Assert scene / object state | print the observed value from the calls above and redirect it to `.qa/evidence/{results-basename}-s{N}-{what}.txt` |
| Screenshot (device screen) | `adb exec-out screencap -p > .qa/evidence/{results-basename}-s{N}-{what}.png` (subject to Privacy above) |
| Screenshot (Unity frame) | `d.get_png_screenshot(".qa/evidence/{results-basename}-s{N}-{what}.png")` |
| App log | `adb logcat -c` before the scenario; after it `adb logcat -d -s Unity:V AndroidRuntime:E > .qa/evidence/{results-basename}-s{N}-logcat.txt` |
| Grant a runtime permission | `adb shell pm grant {app-id} android.permission.{NAME}` (before launch) |
| System dialog (if it must be operated) | Appium UiAutomator2 session (see `appium-ios.md` for the REST vocabulary, with `platformName=Android`, `appium:automationName=UiAutomator2`); read-only alternative: `adb shell uiautomator dump /sdcard/ui.xml && adb pull /sdcard/ui.xml .qa/evidence/…` |
| End | `d.stop()`; `adb reverse --remove tcp:13000` when the run is finished |

The checker accepts `.txt` and `.log` evidence files, so object-property
prints and logcat dumps are valid raw evidence for Assertions rows. Write them
with redirection from the tool, never by hand (`../references/assess-criteria.md`
rule 2a).

---

## Core Execution Loop (Unity on Android)

For every scenario step:
1. Read the current state: `d.get_current_scene()` and, when locating a new
   element, `d.get_all_elements()` or `d.find_object(...)`
2. Find the target object by the selector in the scenario's "Verified
   Selectors" section (GameObject name or path)
3. Execute the action (`tap()`, a property read, an adb command)
4. Capture the resulting state as raw evidence in `.qa/evidence/` (property
   value, object list, filtered logcat)
5. Check the expected value is present and record it per `../SKILL.md` Step 5a
6. If a step fails (object not found, timeout, exception): record the failure,
   save logcat, take a screenshot only if Privacy allows, then continue to the
   next scenario — do not abort the whole run

---

## Login Shared Steps

Most device builds have no login. If yours does, resolve the steps from
`.qa/shared-steps.md` and drive the login UI through AltTester like any other
screen.
<!-- CUSTOMIZE: login screen object names and credential source (`.qa/.env`) -->

---

## XR / Head-Mounted Display Notes

If the app renders to XR glasses or a headset, `adb exec-out screencap` and
`get_png_screenshot` capture what the **phone** composites, which may not be
what the wearer sees (display mirroring and XR compositors vary by device and
SDK). Until you have verified a capture path that shows the headset view for
your hardware, treat headset-only visuals as `## Deferred / Manual QA` flows
and assert on object state and logs instead.

<!-- CUSTOMIZE: verified capture path for your headset, if any -->
