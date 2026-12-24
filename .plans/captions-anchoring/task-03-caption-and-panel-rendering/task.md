# Task: Caption and stable-panel rendering

**Plan**: Captions anchored to one speaker, with a stable panel and abstain (captions-anchoring)
**Phase**: —
**Task ID (phase-local)**: task-03
**Task Path**: task-03-caption-and-panel-rendering
**Depends On**: None within the plan (plan dependency: `asr-integration` merged, for `TranscriptModel`/`TranscriptSegment`)
**Issue**: none
**Milestone**: [M1](../../ROADMAP.md#1-product-goal-and-milestones)
**Verification rung required**: 3 (PlayMode layout tests) and 5 (owner readability check on device)
**Revisit before executing**: ⚠ depends on the transcript model's stable-prefix/tail API as merged by `asr-integration` task-04. What may change: the view's input type and how revisions are applied.

## Objective

Render captions in the glasses: a world-space caption placed beside or below an anchored face without covering it and turned to face the wearer, and a stable panel for unknown or off-screen speech. Show stable text and the still-changing tail differently, limit line length and update rate, and pick readable defaults by visual angle. No settings UI yet.

## Why it matters

Captions are the product. Readable, calm text beside the right person is what makes SCS better than a detached transcript, and the panel is how the system stays honest when it is unsure (AGENTS.md constraint 5). M1 is "anchored and measured"; this block makes the anchored half visible.

## Concepts you will learn

- **Text legibility on an optical see-through stereo display.** The One Pro shows the image to both eyes at a fixed focal distance while the room shows through. Thin fonts, low contrast and small sizes fail first; text needs an outline or backing plate to stay readable against bright backgrounds, and rendering at a depth far from the display's comfortable range strains the eyes. Links: [Microsoft mixed-reality typography guidance](https://learn.microsoft.com/en-us/windows/mixed-reality/design/typography), [Unity single-pass stereo rendering](https://docs.unity3d.com/6000.0/Documentation/Manual/SinglePassStereoRendering.html).
- **Sizing by visual angle.** In a headset, "font size" in points means nothing; what matters is the angle the text subtends at the eye, which depends on its world height and distance. A caption at twice the distance needs twice the world size to look the same. Defaults are set in degrees and converted to world units at the anchor's distance. Link: [Visual angle](https://en.wikipedia.org/wiki/Visual_angle).
- **World-locked, head-locked and lazy-follow UI.** World-locked content stays in the room (captions beside a person); head-locked content moves rigidly with the head (uncomfortable for reading and occludes the view); lazy-follow content stays still until it drifts too far out of view, then glides back. The stable panel uses lazy-follow; anchored captions are world-locked and billboarded to face the wearer. Links: [Billboarding and tag-along](https://learn.microsoft.com/en-us/windows/mixed-reality/design/billboarding-and-tag-along), [Comfort](https://learn.microsoft.com/en-us/windows/mixed-reality/design/comfort).
- **TextMeshPro in Unity 6.** TMP ships inside `com.unity.ugui` 2.0 and renders text with signed-distance-field font atlases, which stay sharp at any scale; it needs a font asset (the TMP Essential Resources provide one). Links: [TextMeshPro in uGUI 2.0](https://docs.unity3d.com/Packages/com.unity.ugui@2.0/manual/TextMeshPro/index.html), [TMP font assets](https://docs.unity3d.com/Packages/com.unity.ugui@2.0/manual/TextMeshPro/FontAssets.html).

## Context

- Input text comes from `TranscriptModel`/`TranscriptSegment` in `Assets/SCS/Core/Speech/` (`asr-integration` task-04): stable words never change; the tail may change; the final may only append to the stable prefix. Render stable and tail differently (for example tail dimmed or italic) so revisions do not look like the whole caption jumping (TECHNICAL_DESIGN, caption presentation).
- Placement inputs: an anchor (world point + track id + quality flags, task-02) and a placement decision (anchored vs panel with a label, task-04). This task must not depend on task-02/04 code: define small engine-free input structs in `Assets/SCS/Core/Captions/` that task-05 fills from the real anchor and association outputs.
- `com.unity.ugui` 2.0.0 is already in `Packages/manifest.json`. TMP Essential Resources are **not** in the repo yet. Their batchmode import is asynchronous and unreliable (seen in the field-test project), so the owner imports them once in the Editor (Window > TextMeshPro > Import TMP Essential Resources), and the resulting assets are committed with their `.meta` files. Record the bundled font's license (LiberationSans, SIL Open Font License; check the files shipped and the [OFL text](https://openfontlicense.org/)) in RESEARCH.md before committing (AGENTS.md constraint 4).
- The XR rig and Bootstrap scene come from `foundations` task-02 (`XROrigin` with a tracked camera). Move the XR Origin, never the tracked camera (SCS-Unity-Project/AGENTS.md).
- Privacy: caption text is shown, not logged. No transcript text in logs above debug level (foundations task-04 log policy).
- C# 9, `[SerializeField] private` fields, cache references in `Awake`, no allocations in `Update` (string building for TMP: reuse a `StringBuilder`/char buffer and `SetText` overloads that avoid garbage).

## Before You Start

- [ ] `asr-integration` plan merged to `master`; this task's `status.md` is not already `in-progress` or `complete`
- [ ] Read: `asr-integration` transcript model KB doc, TECHNICAL_DESIGN "Caption presentation", foundations Bootstrap scene/rig notes and the debug HUD (`DebugHud.cs`) for reuse ideas
- [ ] Owner action: import TMP Essential Resources in the Editor (step 2), with the Editor then closed before any batchmode run (check `SCS-Unity-Project/Temp/UnityLockfile`)
- [ ] Hardware for step 6: S25 + glasses
- [ ] Execution gates: [ROADMAP section 7](../../ROADMAP.md#7-how-blocks-are-executed-learning-mode)

## Scope

**In:** engine-free layout rules (offset from the face, avoid the face box, distance-based sizing, line breaking limits, update-rate limits), caption view, stable panel view with labels, partial/stable styling, readable defaults as named constants, a dev-build demo driver for the readability check, PlayMode tests, TMP resources import.

**Out:** placement decisions (task-04), anchor math (task-02), scene wiring (task-05), settings UI, multiple simultaneous captions and correction gestures (M2 `caption-ux-room`).

## File Ownership

| File | Action | Notes |
|------|--------|-------|
| `SCS-Unity-Project/Assets/SCS/Core/Captions/CaptionPlacementInput.cs` | create | Engine-free: anchor point, face size, head position, placement kind (anchored/panel) and label |
| `SCS-Unity-Project/Assets/SCS/Core/Captions/CaptionLayoutRules.cs` | create | Offset beside/below the face in angles, face-box avoidance, size from visual angle, max chars per line and lines |
| `SCS-Unity-Project/Assets/SCS/Core/Captions/CaptionDefaults.cs` | create | Named constants for every default (angles, contrast, rates) with rationale comments |
| `SCS-Unity-Project/Assets/SCS/Core/Captions/CaptionTextComposer.cs` | create | Stable + tail → display text with style markers, last-N-lines window, no allocations per update |
| `SCS-Unity-Project/Assets/SCS/Runtime/Captions/CaptionView.cs` | create | World-space TMP caption, billboard, backing plate, rate-limited updates |
| `SCS-Unity-Project/Assets/SCS/Runtime/Captions/StablePanelView.cs` | create | Lazy-follow panel, label ("Unknown speaker", "Off-screen"), scrolling history |
| `SCS-Unity-Project/Assets/SCS/Runtime/Captions/CaptionDemoDriver.cs` | create | Dev builds only: scripted text at a few distances and in the panel for the readability check |
| `SCS-Unity-Project/Assets/TextMesh Pro/**` | create (owner import) | TMP Essential Resources, committed with `.meta` files |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Captions/CaptionLayoutRulesTests.cs` | create | Angles → sizes, avoidance, line limits |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Captions/CaptionTextComposerTests.cs` | create | Stable/tail composition, revisions, window |
| `SCS-Unity-Project/Assets/SCS/Tests/PlayMode/Captions/CaptionViewPlayModeTests.cs` | create | Test camera: caption beside, not over, a face rect; panel lazy-follow; wrapping |
| `RESEARCH.md` | modify | Font/TMP resources license row |

### Do NOT Modify

- `SCS-Unity-Project/Assets/SCS/Core/Geometry/**`, `Assets/SCS/XREAL/Runtime/Camera/**` — task-01
- `SCS-Unity-Project/Assets/SCS/Core/Anchoring/**`, `Assets/SCS/Runtime/Anchoring/**` — task-02
- `SCS-Unity-Project/Assets/SCS/Core/Association/**` — task-04
- `SCS-Unity-Project/Assets/SCS/Runtime/Pipeline/**`, `Assets/Scenes/**` — task-05
- `SCS-Unity-Project/Assets/SCS/Core/Speech/**` — `asr-integration` (read-only)

## Implementation Steps

### Step 1: What the wearer should see
The agent sketches (text mock-ups) the anchored caption beside a face, the same caption while the tail revises, and the panel with "Unknown speaker". It explains the defaults it proposes in degrees (caption text height, offset from the face, panel position) and why they are starting points to tune with the owner, not targets. Alternatives rejected: head-locked captions (uncomfortable, block the view); captions on top of the face (cover lip and facial cues that hard-of-hearing users rely on).

### Step 2: TMP resources (owner) and license record
The owner imports TMP Essential Resources in the Editor; the agent verifies the import (assets plus `.meta` files present, compile clean in batchmode afterwards) and records the font license in RESEARCH.md. Stage the folder's files by name, never the directory.

### Step 3: Engine-free layout rules with tests first
`CaptionLayoutRules`: given the anchor point, face size and head position, place the caption offset below or beside the face by an angle, never overlapping the projected face box, scaled so its text keeps a constant visual angle, clamped to a max chars-per-line and line count. Tests: double distance → double world size; caption box never intersects the face box across positions; long text wraps and keeps only the latest lines.

### Step 4: `CaptionTextComposer`
Compose stable words + tail into display text with TMP rich-text markers for the tail style, keep a rolling window of the last lines, and apply updates at most at an owner-set rate (named constant) so the text does not flicker on every partial. Tests use scripted `TranscriptSegment` sequences (growing, revising the tail, final). Explain how it avoids garbage per update.

### Step 5: Views
`CaptionView` (world-space TMP with a backing plate and outline, billboarded with yaw-only rotation toward the head; explain why yaw-only reads better than full facing) and `StablePanelView` (lazy-follow: stays put until its centre leaves an owner-set cone around the gaze direction, then eases back; shows a label and a short history). `CaptionDemoDriver` (dev builds only) shows sample text: built-in lorem-style or a licensed public-domain passage, never real speech. PlayMode tests with a test camera assert placement and wrapping.

### Step 6: Owner readability check on device (rung 5)
Deploy a dev build with the demo driver. The owner reads captions at a few distances and against bright and dark backgrounds, checks the panel follow behaviour while turning, and comments on size, contrast, line length and update calmness. Tune the constants together; record final values and the owner's judgement (qualitative, no invented numbers) in the KB doc and `status.md`.

## Testing

- [ ] EditMode: layout and composer tests via `tools/unity/run-tests.sh EditMode` (XML parsed, `total > 0`, `failed = 0`)
- [ ] PlayMode: `CaptionViewPlayModeTests` via `tools/unity/run-tests.sh PlayMode` (rung 3) → overview "Caption/panel layout rules"
- [ ] Device: owner readability check with the demo driver (rung 5) → overview "readability"
- [ ] Release-config build shows no demo driver (compile symbol check)
- [ ] Existing tests still pass; `pre-commit-check` passes
- Test data: synthetic or public-domain text only

## Documentation / KB Updates

- [ ] New KB doc `docs/ai-knowledge/ui-patterns/caption-rendering.md`: layout rules, defaults and why, panel behaviour, tuning results; link it from the existing "Caption presentation" UI Patterns row
- [ ] RESEARCH.md license row for the TMP font
- [ ] `check-kb-index`

## Owner Review Checklist

- [ ] Every default is a named constant with a rationale comment; none claims to be a measured requirement
- [ ] Captions never overlap the face box in the tests
- [ ] Stable text never visibly changes; only the tail does
- [ ] The demo driver cannot ship in release builds
- [ ] No transcript text is written to logs
- Questions you should be able to answer:
  - Why are caption sizes defined in degrees rather than world units or points?
  - When does the panel move, and why not lock it to the head?
  - Why are captions placed beside or below the face rather than on it?
  - Why does SDF text stay sharp when scaled?

## Completion Criteria

- [ ] Layout rules, composer and views exist with passing EditMode and PlayMode tests
- [ ] TMP resources imported and committed with `.meta` files; font license recorded
- [ ] Owner's readability check done and tuned values recorded
- [ ] Documentation / KB updates done
- [ ] Changes committed on `task/captions-anchoring/task-03-caption-and-panel-rendering` with the owner's OK
- [ ] `status.md` updated

## Kill Criteria

- After tuning, the owner cannot comfortably read captions of the planned length at the anchored distances in the M1 room conditions. Stop: decide with the owner between larger panel-first presentation for M1 and deeper optics/legibility research before task-05.

## Risks, Open Questions, Decisions Needed

- Stereo depth of anchored captions may feel wrong at very near or far distances — provisional: rely on task-02's depth clamp; panel distance fixed in the display's comfortable range (owner tunes).
- Backing plate vs outline only — provisional: subtle dark plate; owner decides in step 6.
- Tail styling (dimmed vs italic vs underline) — provisional: dimmed; owner decides.
- Rendering cost of TMP updates in stereo — measured indirectly in task-05's frame timing; if costly, lower the update rate.
