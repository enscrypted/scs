# Driver: Appium (iOS simulator)

This file provides Appium-specific instructions for the `write-scenarios`
skill. The generic workflow lives in `../SKILL.md`; this file fills in the
platform details for Steps 0, 3 (source reading), and 4a-4f (live app
verification).

<!-- CUSTOMIZE: paths to your Appium setup doc and helper scripts -->
Setup, build/install, quirks and deep links: `{your Appium setup doc, e.g. docs/ai-knowledge/testing/appium-ios.md}`.
Helper scripts: `.qa/tools/appium/`.
<!-- end CUSTOMIZE -->
Execution-side REST vocabulary: `../../run-scenarios/drivers/appium-ios.md`.

## STRICT: Appium Only

Use Appium only: Appium MCP tools if configured, otherwise the W3C WebDriver
REST API on `http://127.0.0.1:4723` (works in any agent). Do not fall back to
`browser_*` tools or other automation frameworks. If Appium is not available,
stop and report the error (see Step 0).

---

## Step 0: Verify Appium is Available

**This must run before any data work or app work. Do not skip.**

```bash
curl -sf http://127.0.0.1:4723/status | grep -Eq '"ready"[[:space:]]*:[[:space:]]*true' && echo ready
```

Proceed only if it prints `ready` (HTTP success and Appium's top-level `ready: true`;
this means the server accepts new sessions, not that every session will succeed).

If it fails, start the Appium server (<!-- CUSTOMIZE: your start script -->) and retry.
Confirm a booted simulator with the app installed (`xcrun simctl list devices booted`;
<!-- CUSTOMIZE: your build/install command -->).

If Appium, a simulator or the app cannot be made available:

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
Please fix the Appium setup and re-run write-scenarios.
```

---

## Step 3: Source Reading (iOS-Specific Selector Extraction)

<!-- CUSTOMIZE: where the iOS source lives if it is a separate repo -->
For each changed file in `*.swift`, `*.m`, `*.xib`, `*.storyboard` (and
`Localizable.strings`):

- Extract `accessibilityIdentifier` assignments (many apps have few)
- Extract visible labels: `setTitle("...", for:)`, `placeholder`, `NavigationTitle`, `Button("Label")`
- Resolve `NSLocalizedString("key", ...)` against the `.strings` file

Build a **selector candidate list** (identifiers, labels, visible text). Expect
most elements to need label, class-chain or coordinate selectors.

---

## Steps 4a-4f: Live App Verification

### Step 4a - Launch and navigate to the starting screen

Create a session and capture the launch tree:
```
POST /session   (see run-scenarios driver for capabilities)
GET  $S/source  capture the launch screen tree
```
If login is needed, use your repo's login helper
<!-- CUSTOMIZE: login helper and credential source -->
so credentials are read from `.qa/.env` (gitignored) without printing them.
Never ask for or print the password. Dismiss any post-login alert without
accepting an action that opens Safari.

### Step 4b - Navigate to each affected screen

For each screen from the plan and source reading:
```
POST $S/element {"using": "-ios class chain", "value": "..."}   find
POST $S/element/<id>/click                                      tap
GET  $S/source                                                  capture tree
```
Or deep link: `xcrun simctl openurl <UDID> '<url>'`
<!-- CUSTOMIZE: your app's custom URL scheme / universal-link patterns -->

### Step 4c - Cross-check selector candidates against the page source

For each candidate, search `GET $S/source` for the identifier or text. Record
confirmed selectors; note discrepancies (different screen state, collapsed
section, needs data). If PRELIMINARY_TESTS_PRESENT, flag seeds that refer to
states not reachable in the live tree for REMOVAL in Step 6.

### Step 4d - Discover native component structure

Examine the XML hierarchy for pickers, sheets, lists. Find by `accessibility id`,
`-ios class chain` or `-ios predicate string`. Text fields: target the inner
`XCUIElementTypeTextField` / `XCUIElementTypeSecureTextField`.

### Step 4e - Take reference screenshots

`GET $S/screenshot` (base64 PNG), decoded to
`.qa/evidence/{TICKET-ID}-write-{what}.png`. `.qa/evidence/` is gitignored:
never commit screenshots or page sources; they can contain real user data.

### Step 4f - Build the verified selector map

Produce `element description -> verified selector (strategy + value)`, e.g.:
```
Name field   -> accessibility id: nameField (inner TextField via class chain) confirmed
Done button  -> -ios class chain: **/XCUIElementTypeButton[`label == 'Done'`] confirmed
Yes button   -> coordinate tap (182,318) on iPhone 16; not in tree
```
Flag any selector that could NOT be confirmed and why.

---

## Scenario Step Annotations (Appium REST Vocabulary)

Annotate each scenario step with the REST call or helper used:

```markdown
1. new session              - create session on <UDID>
2. `GET /source`            - assert: "{screen heading}" visible
3. `find` class chain + `click` - "{button label}"
4. `find` + `POST /value`   - "{field}" with "{value}"
5. `POST /actions` (drag)   - pull-to-refresh on the list
6. `simctl openurl`         - deep link to the record
7. `GET /screenshot`        - save to `.qa/evidence/{results-basename}-s{N}-{what}.png`
```

---

## iOS Native Control Quirks

- **UIAlertController**: use `/alert/text`, `/alert/accept`, `/alert/dismiss` (optional `buttonLabel`)
- **Photo picker**: out-of-process; add media with `simctl addmedia`, pre-grant photos permission with `simctl privacy`
- **Pull-to-refresh**: custom controls may need a slow W3C-actions drag; plain swipe does nothing
- **Unlabelled controls**: coordinate taps from page source geometry; device-specific
<!-- CUSTOMIZE: app-specific behaviours that affect assertions and a pointer to your quirks doc -->
