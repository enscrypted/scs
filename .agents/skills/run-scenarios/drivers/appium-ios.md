# Driver: Appium (iOS simulator)

This file provides Appium-specific instructions for the `run-scenarios` skill.
The generic workflow lives in `../SKILL.md`; this file fills in the platform
details for Step 0 (availability probe) and Step 5 (scenario execution).

<!-- CUSTOMIZE: paths to your Appium setup doc, app-specific selector/pitfall doc, and helper scripts (start server, build/install, new session, REST helper, login) -->
Setup, build/install, quirks and deep links: `{your Appium setup doc, e.g. docs/ai-knowledge/testing/appium-ios.md}`.
App-specific selectors and pitfalls: `{your selector/pitfall doc}`.
Helper scripts: `.qa/tools/appium/`.
<!-- end CUSTOMIZE -->

For Android *native* screens the same REST vocabulary works with
`appium:automationName=UiAutomator2`; for Unity apps on Android use the
`unity-android` driver instead (Appium cannot see Unity scene objects).

## STRICT: Appium Only

Drive the simulator through Appium only: either Appium MCP tools (if configured
in your client) or the W3C WebDriver REST API on `http://127.0.0.1:4723`
(works in any agent, no MCP needed). Do not fall back to `browser_*` tools or
other automation frameworks.

If neither is available, stop and report the error (see Step 0).

---

## Step 0: Verify Appium is Available

**This must run before any data work or app work. Do not skip.**

```bash
curl -sf http://127.0.0.1:4723/status | grep -Eq '"ready"[[:space:]]*:[[:space:]]*true' && echo ready
```

Proceed only if it prints `ready` (HTTP success and Appium's top-level `ready: true`;
this means the server accepts new sessions, not that every session will succeed).

If it fails, start the server (<!-- CUSTOMIZE: your start script, e.g. `.qa/tools/appium/start-appium.sh` -->). The server needs
`DEVELOPER_DIR` pointing at a full Xcode install (`xcode-select -p` shows the active one). Then confirm a
simulator is booted and the app is installed (`xcrun simctl list devices booted`;
<!-- CUSTOMIZE: your build/install command -->).

If the server cannot be started, or no simulator/app is available:

**STOP immediately. Do not attempt any other automation tool. Output this error exactly:**

```
Appium is not available.

This skill requires an Appium server (127.0.0.1:4723) and a booted iOS simulator with the app installed.

To fix:
  1. npm install -g appium && appium driver install xcuitest
  2. Start the Appium server
  3. Boot a simulator and build/install the app
  4. See your project's Appium setup doc

Do NOT use browser_* or any web automation substitute.
Please fix the Appium setup and re-run run-scenarios.
```

---

## Step 5 Tool Mapping (Appium REST)

Base: `S=http://127.0.0.1:4723/session/<sid>`.
<!-- CUSTOMIZE: how your repo creates a session and stores the id (e.g. a helper script that writes it to a private temp dir), and any REST helper wrapping common calls -->

| Step type | REST call |
|---|---|
| Create session | `POST /session` with `platformName=iOS`, `appium:automationName=XCUITest`, `appium:udid`, `appium:bundleId=<!-- CUSTOMIZE: app bundle id -->`, `appium:noReset=true` |
| Find element | `POST $S/element` `{"using": "accessibility id" \| "-ios class chain" \| "-ios predicate string" \| "xpath", "value": "..."}`; `/elements` for many |
| Tap | `POST $S/element/<id>/click` |
| Type text | `POST $S/element/<id>/value` `{"text": "..."}` |
| Coordinate tap | `POST $S/actions` with a touch pointer: `pointerMove` (x,y), `pointerDown`, `pause` 80, `pointerUp` |
| Drag / scroll / pull-to-refresh | `POST $S/actions`: `pointerMove` start, `pointerDown`, `pause` 100, several `pointerMove` steps (`duration` ~400, `origin` viewport), `pause` 500, `pointerUp` |
| Read screen / assert | `GET $S/source` (XML); search for expected label/name/value |
| Alert text / accept / dismiss | `GET $S/alert/text`, `POST $S/alert/accept`, `POST $S/alert/dismiss` (optional `{"buttonLabel": "..."}`) |
| Screenshot | `GET $S/screenshot` (base64 PNG) decoded to `.qa/evidence/{results-basename}-s{N}-{what}.png` (gitignored; never commit); list it under `### Evidence` |
| Raw evidence | `GET $S/source` redirected to `.qa/evidence/{results-basename}-s{N}-{what}.xml` or `.txt` |
| Open deep link | `xcrun simctl openurl <UDID> '<url>'` (outside Appium) |
| Add photo to library | `xcrun simctl addmedia <UDID> <file>`; pre-grant: `xcrun simctl privacy <UDID> grant photos <bundle-id>` |
| End session | `DELETE $S` |

Selector preference: `accessibility id`, then `-ios class chain` (e.g.
``**/XCUIElementTypeButton[`label == 'Done'`]``), then `-ios predicate string`.
<!-- CUSTOMIZE: the accessibility ids your app actually exposes (apps often have very few) -->
Text fields must be targeted by class chain on the inner `XCUIElementTypeTextField`
/ `XCUIElementTypeSecureTextField`, not the wrapper.

---

## Core Execution Loop (Appium)

For every scenario step:
1. `GET $S/source` to get the current accessibility tree
2. Find the target element using the scenario's "Verified Selectors"
3. Perform the action (click / value / coordinate tap)
4. `GET $S/source` again, saved to `.qa/evidence/`, as evidence
5. Check the expected text/element is present, and record the observed value
   per `../SKILL.md` Step 5a
6. If a step fails: record the failure, take a screenshot into `.qa/evidence/`
   (never committed), continue to the next scenario; do not abort the whole run

Server-side effects (backend state, integration output) are verified through
the scenario's data backend, not the app.

---

## Login Shared Steps

Resolve login steps from `.qa/shared-steps.md#shared-login`.
<!-- CUSTOMIZE: where test credentials live (normally `.qa/.env`, git-ignored), the variable names, how the login helper selects the environment, and any post-login alert to dismiss -->
Credentials are read from a git-ignored env file and are never printed or echoed.
If a post-login alert appears, dismiss it via `POST $S/alert/dismiss` or tap its
close button; do not accept a primary action that opens Safari.
<!-- end CUSTOMIZE -->

---

## iOS Native Control Interaction Notes

- **UIAlertController**: buttons appear at the root of the tree during an alert; use the alert endpoints
- **Photo picker**: out-of-process; tap the first thumbnail then Add (coordinates vary by device; read page source); a "Allow Full Access" alert appears on first use
- **Pull-to-refresh**: custom controls may need a slow drag (see table); a plain swipe does nothing
- **Unlabelled controls**: use coordinate taps derived from page source `x`/`y`/`width`/`height`
- **SwiftUI sheets / pickers**: search the full tree, rows are found by `label`
- **Keyboard dismissal**: tap outside the field if the keyboard blocks the next element
<!-- CUSTOMIZE: app-specific behaviours that affect assertions (e.g. auto-created records) and a pointer to your quirks doc -->
