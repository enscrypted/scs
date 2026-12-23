# Driver: Unity on Android (AltTester + adb)

This file provides Unity-on-Android instructions for the `write-scenarios`
skill. The generic workflow lives in `../SKILL.md`; this file fills in the
platform details for Steps 0, 3 (source reading), and 4a–4f (live
verification). Setup, the Step 0 probe, the privacy rule, and the execution
vocabulary are in `../../run-scenarios/drivers/unity-android.md` — read it
first; this file does not repeat it.

Unity UI is not visible to Android accessibility tools, so selectors are
**GameObject names and hierarchy paths** confirmed through the AltTester
object tree, not resource IDs or accessibility labels.

Before writing device scenarios, check whether a criterion can be verified at
a lower level: pure logic belongs in Unity Test Framework EditMode tests, and
scene behaviour that needs no real device in PlayMode tests run in batchmode.
Write device scenarios for what only a device shows (real input, permissions,
rendering, Android services), and say in the scenario's Notes when a
criterion is also covered by an automated test.

## STRICT: AltTester + adb Only

Same rule as the run side: AltTester for in-scene objects, adb for
device-level actions, Appium UiAutomator2 only for Android system dialogs. No
coordinate taps on Unity UI, no web tools, no screenshot-reading MCP servers.

---

## Step 0: Verify the Device, App and AltTester

**This must run before any data work or app work. Do not skip.**

Run the probe in `../../run-scenarios/drivers/unity-android.md` Step 0
(device, installed instrumented build, AltTester Server on port 13000,
`adb reverse tcp:13000 tcp:13000`, driver connects). If any check fails, STOP
and output that file's error block, ending with "re-run write-scenarios".
Remember the ordering caveat: start any Appium session **before**
`adb reverse`, because Appium clears existing reverse rules.

---

## Step 3: Source Reading (Unity-Specific Selector Extraction)

Never edit scene, prefab or `.meta` files to "fix" a selector; they are
read-only inputs here. For each changed file:

**C# scripts (`*.cs`):**
- Serialized UI references: `[SerializeField] Button addTaskButton;`,
  `public TMP_Text titleLabel;` → the GameObject they are wired to is found in
  the scene/prefab YAML (below), not in the script
- Lookups by name or path: `GameObject.Find("AddTaskButton")`,
  `transform.Find("Panel/AddTaskButton")` → direct selector candidates
- Text assigned in code: `titleLabel.text = "Tasks"`,
  `string.Format("{0} open", n)` → expected-text candidates (expected *values*
  still come from the plan, Source Approach)
- UI Toolkit: `root.Q<Button>("add-task")` → element names (also in `*.uxml`
  `name="add-task"`) `[unverified: AltTester's support for UI Toolkit elements
  depends on the SDK version; check before relying on it]`
- Scene names in `SceneManager.LoadScene("TaskList")` → scene candidates

**Scenes and prefabs (`*.unity`, `*.prefab`, text-serialized YAML):**
- GameObject names: `m_Name: AddTaskButton` lines
  ```bash
  grep -n "m_Name:" Assets/Scenes/TaskList.unity | head -50
  ```
- Static UI text: `m_text:` (TextMeshPro) and `m_Text:` (legacy `UI.Text`)
  values near the GameObject
- Hierarchy: parent/child links are `m_Father`/`m_Children` file IDs — prefer
  confirming the path live (Step 4) over reconstructing it from YAML

**Localization tables:** if the app uses a localization package, resolve each
key used by the changed UI to its displayed string in the project's string
tables (format depends on the package; CUSTOMIZE below).

<!-- CUSTOMIZE: your scene list, UI root object names, localization package and table location -->

Build a **selector candidate list** — GameObject names, likely hierarchy
paths, scene names, and visible strings.

---

## Steps 4a–4f: Live Verification

### Step 4a — Launch and reach the starting scene

```
adb shell monkey -p {app-id} -c android.intent.category.LAUNCHER 1
d.get_current_scene()                       → record the launch scene
```
If the app has a login, follow `.qa/shared-steps.md` (credentials from
`.qa/.env`, never printed).

### Step 4b — Navigate to each affected scene or screen

Prefer the real user path (taps through the UI) — that is what Step 3b's
upstream chain needs. Use `d.load_scene("{Scene}")` only to reach a scene that
has no UI path in a development build, and say so in the scenario.

### Step 4c — Cross-check selector candidates against the object tree

Dump the live tree to a file and search it:
```
d.get_all_elements(enabled=False)  → write name, path and enabled state per
                                     object to .qa/evidence/{TICKET-ID}-write-tree-{scene}.txt
d.find_object(By.NAME, "{candidate}") → confirm each candidate
```
- If found: record the name (and a unique path if the name repeats) and
  whether it is enabled
- If NOT found: note why — not instantiated until an action, disabled,
  renamed in the prefab, or created at runtime with a generated name (`(Clone)`
  suffixes)

**If PRELIMINARY_TESTS_PRESENT:** flag seeds whose state cannot be reached in
the live tree for REMOVAL in Step 6.

### Step 4d — Discover component structure

For interactive objects, check which component carries the state the criteria
need, e.g. `obj.get_component_property("TMPro.TMP_Text", "text", "Unity.TextMeshPro")`
`[unverified: component and assembly names depend on your Unity and package
versions — confirm them in the live tree]`. Record the component, property and
assembly triplet in Verified Selectors so `run-scenarios` reads the same value.

### Step 4e — Reference screenshots (privacy rule applies)

Only when the screen cannot show real people (see the run-side Privacy
section): `adb exec-out screencap -p > .qa/evidence/{TICKET-ID}-write-{what}.png`.
Otherwise rely on the object-tree dump.

### Step 4f — Build the verified selector map

```
Add task button  → By.NAME "AddTaskButton" (enabled) ✓ confirmed in tree
Task title label → By.PATH "//TaskList/Row0/Title" + TMP_Text.text ✓ confirmed   [path syntax per your SDK]
Empty-state text → By.NAME "EmptyState" — only present when the list is empty ✓ confirmed after data reset
```

Flag anything that could NOT be confirmed and how to discover it at run time.
Visuals that only appear on XR glasses or a headset go to Step 3b's
Downstream — Deferred list unless a verified capture path exists.

---

## Scenario Step Annotations (Unity Android Vocabulary)

```markdown
1. `adb` — `shell pm grant {app-id} android.permission.CAMERA` _(pre-grant; no system dialog)_
2. `adb` — launch `{app-id}`
3. `wait_for_object` — By.NAME "TaskList"
4. `find_object` + `tap` — By.NAME "AddTaskButton"
5. `get_component_property` — By.NAME "TaskCount", TMP_Text.text → assert: `3 open` _(print to .qa/evidence/…-s{N}-count.txt)_
6. `adb logcat` — `-d -s Unity:V` → `.qa/evidence/{results-basename}-s{N}-logcat.txt`
7. `adb screencap` — `.qa/evidence/{results-basename}-s{N}-final.png` _(only if the privacy rule allows)_
```

---

## Unity Quirks

- Objects instantiated from prefabs at runtime are named `{Prefab}(Clone)`
  unless code renames them; select by a stable parent path plus index, or have
  the code assign a stable name (a code change, so note it as a finding, not a
  workaround)
- Disabled objects are invisible to default queries; pass `enabled=False`
  when the criterion is "hidden"
- Scene loads are asynchronous: `wait_for_object` on an object of the target
  scene before asserting
<!-- CUSTOMIZE: app-specific behaviours that affect assertions -->
