# Task: Caption and stable-panel rendering

**Plan**: Captions anchored to one speaker, with a stable panel and abstain (captions-anchoring)
**Phase**: —
**Task ID (phase-local)**: task-03
**Task Path**: task-03-caption-and-panel-rendering
**Depends On**: None within the plan (plan dependencies: `asr-integration` merged, for `TranscriptModel`/`TranscriptSegment`; `foundations` merged, for the TMP Essential Resources and the debug HUD)
**Issue**: none
**Milestone**: [M1](../../ROADMAP.md#1-product-goal-and-milestones)
**Verification rung required**: 3 (PlayMode layout tests) and 5 (owner readability check on device)
**Revisit before executing**: ⚠ depends on the transcript model's stable-prefix/tail API as merged by `asr-integration` `phase-2/task-04-transcript-model`. What may change: the view's input type and how revisions are applied.

## Objective

Render captions in the glasses: a world-space caption placed beside or below an anchored face without covering it and turned to face the wearer, and a stable panel for unknown or off-screen speech. Show stable text and the still-changing tail differently, limit line length and update rate, and pick readable defaults by visual angle. No settings UI yet.

## Why it matters

Captions are the product. Readable, calm text beside the right person is what makes SCS better than a detached transcript, and the panel is how the system stays honest when it is unsure (AGENTS.md constraint 5). M1 is "anchored and measured"; this block makes the anchored half visible.

## Concepts you will learn

- **Text legibility on an optical see-through stereo display.** The One Pro shows the image to both eyes at a fixed focal distance while the room shows through. Thin fonts, low contrast and small sizes fail first; text needs an outline or backing plate to stay readable against bright backgrounds, and rendering at a depth far from the display's comfortable range strains the eyes. Links: [Microsoft mixed-reality typography guidance](https://learn.microsoft.com/en-us/windows/mixed-reality/design/typography), [Unity single-pass stereo rendering](https://docs.unity3d.com/6000.0/Documentation/Manual/SinglePassStereoRendering.html).
- **Sizing by visual angle.** In a headset, "font size" in points means nothing; what matters is the angle the text subtends at the eye, which depends on its world height and distance. A caption at twice the distance needs twice the world size to look the same. Defaults are set in degrees and converted to world units at the anchor's distance. Link: [Visual angle](https://en.wikipedia.org/wiki/Visual_angle).
- **World-locked, head-locked and lazy-follow UI.** World-locked content stays in the room (captions beside a person); head-locked content moves rigidly with the head (uncomfortable for reading and occludes the view); lazy-follow content stays still until it drifts too far out of view, then glides back. The stable panel uses lazy-follow; anchored captions are world-locked and billboarded to face the wearer. Links: [Billboarding and tag-along](https://learn.microsoft.com/en-us/windows/mixed-reality/design/billboarding-and-tag-along), [Comfort](https://learn.microsoft.com/en-us/windows/mixed-reality/design/comfort).
- **TextMeshPro in Unity 6.** TMP ships inside `com.unity.ugui` 2.0 and renders text with signed-distance-field font atlases, which stay sharp at any scale; it needs a font asset (the TMP Essential Resources provide one; `foundations` `phase-2/task-04-logging-and-session-info` already imported them for the debug HUD). Links: [TextMeshPro in uGUI 2.0](https://docs.unity3d.com/Packages/com.unity.ugui@2.0/manual/TextMeshPro/index.html), [TMP font assets](https://docs.unity3d.com/Packages/com.unity.ugui@2.0/manual/TextMeshPro/FontAssets.html).

## Context

- Input text comes from `TranscriptModel`/`TranscriptSegment` in `SCS-Unity-Project/Assets/SCS/Core/Speech/` (`asr-integration` `phase-2/task-04-transcript-model`): stable words never change; the tail may change; the final may only append to the stable prefix. Render stable and tail differently (for example tail dimmed or italic) so revisions do not look like the whole caption jumping (TECHNICAL_DESIGN, caption presentation).
- Placement inputs: an anchor (point + track id + quality flags, task-02) and a placement decision (anchored, panel with a label, or hidden, task-04). This task must not depend on task-02/04 code: define the engine-free `CaptionPlacementInput` in `SCS-Unity-Project/Assets/SCS/Core/Captions/` that task-05 fills from the real anchor and association outputs. It carries the identity of what it renders, so `caption/shown` joins exactly to `association/decision`: `segment_id`, `revision` (the transcript segment revision, as defined in `timebase-replay/contracts/pipeline-events.md`), `decision_seq` (the association re-emit counter within that revision), `final`, placement kind (`anchored` / `panel` / `hidden`), label, the anchor point and face size. Wearer handling (owner decision 2026-12-24, roadmap D17): a `hidden` placement (confident wearer speech) renders nothing and emits **no** `caption/shown` event (the `association/decision` event already records the hide); if an earlier partial of the same segment is already displayed (panel or anchored), a later `hidden` decision retracts it (the text is removed, with a test), and evaluation scores only the final decision; a panel placement with reason `own_voice_suspected` is shown in the stable panel with a distinct possibly-wearer label. Task-04's `AssociationDecision` carries the same `segment_id`/`revision`/`decision_seq`/`final` with the same meaning; task-05's mapping copies them and tests the copy.
- **Anchor space.** Anchor points arrive in **XR tracking space** (task-02). `CaptionView` converts them to Unity world space through the XR Origin's transform at render time (task-05 hands the views the `XROrigin` reference); `CaptionLayoutRules` works in tracking space so it stays engine-free.
- **Installation (ROADMAP convention 7).** The views are permanent pipeline components: task-05's `M1PipelineContributor` instantiates them. For this block's own readability check, `CaptionDemoDriver` installs itself in development builds only through a `[RuntimeInitializeOnLoadMethod]` installer and runs only while `CaptionDemoGate.Enabled` is true (engine-free flag in `SCS.Core`, created here, default true in development builds); task-05 turns it off through that API, never by editing this block's files.
- `com.unity.ugui` 2.0.0 is already in `Packages/manifest.json`. TMP Essential Resources (and the LiberationSans font, SIL OFL) were imported and their license recorded by `foundations` `phase-2/task-04-logging-and-session-info` (ROADMAP convention 8). This task checks they are present (`SCS-Unity-Project/Assets/TextMesh Pro/` with `.meta` files) and reuses them; it does not import them again or add a second license record. If they are missing, stop and record a blocker: the foundations block owns the import.
- Pipeline events (ROADMAP section 3, convention 1): this block builds the caption views, so it emits `caption/shown` events (`placement`, `words`, `final`, `revision` and `decision_seq` taken from the `CaptionPlacementInput` it renders, as defined in `timebase-replay/contracts/pipeline-events.md`; `segment_id` and `track_id` in the event envelope; `capture_ns` = the segment's first audio sample) through the `IEventSink` interface in `SCS.Core` (`timebase-replay` `phase-4/task-08-pipeline-event-log`). Text fields follow the event log's privacy gate; the views never log text themselves.
- Debug HUD lines (if any) go through the `HudLines` registry in `SCS.Core` (ROADMAP convention 8).
- The XR rig and Bootstrap scene come from `foundations` `phase-1/task-02-build-and-deploy` (`XROrigin` with a tracked camera, built only by `BootstrapSceneBuilder`). This task does not change the scene; the demo driver installs itself at runtime in dev builds. Move the XR Origin, never the tracked camera (SCS-Unity-Project/AGENTS.md).
- Privacy: caption text is shown, not logged. No transcript text in logs above debug level (`foundations` `phase-2/task-04-logging-and-session-info` log policy).
- C# 9, `[SerializeField] private` fields, cache references in `Awake`, no allocations in `Update` (string building for TMP: reuse a `StringBuilder`/char buffer and `SetText` overloads that avoid garbage).

## Before You Start

- [ ] `asr-integration` and `foundations` plans merged to `master`; this task's `status.md` is not already `in-progress` or `complete`
- [ ] TMP Essential Resources present under `SCS-Unity-Project/Assets/TextMesh Pro/` (imported by `foundations` `phase-2/task-04-logging-and-session-info`)
- [ ] Read: `asr-integration` transcript model KB doc, TECHNICAL_DESIGN "Caption presentation", foundations Bootstrap scene/rig notes and the debug HUD (`DebugHud.cs`) for reuse ideas
- [ ] Hardware for step 6: S25 + glasses
- [ ] Execution gates: [ROADMAP section 7](../../ROADMAP.md#7-how-blocks-are-executed-learning-mode)

## Scope

**In:** engine-free layout rules (offset from the face, avoid the face box, distance-based sizing, line breaking limits, update-rate limits), `CaptionPlacementInput` with segment identity (`segment_id`, `revision`, `decision_seq`, `final`), caption view (tracking space → XR Origin transform), stable panel view with labels, partial/stable styling, readable defaults as named constants, `caption/shown` event emission, a dev-build demo driver with its installer and gate for the readability check, PlayMode tests.

**Out (also):** importing TMP Essential Resources or recording their license (done by `foundations`).

**Out:** placement decisions (task-04), anchor math (task-02), scene wiring (task-05), settings UI, multiple simultaneous captions and correction gestures (M2 `caption-ux-room`).

## File Ownership

| File | Action | Notes |
|------|--------|-------|
| `SCS-Unity-Project/Assets/SCS/Core/Captions/CaptionPlacementInput.cs` | create | Engine-free: `segment_id`, `revision`, `decision_seq`, `final`, placement kind (anchored/panel/hidden) and label, anchor point (tracking space), face size, head position |
| `SCS-Unity-Project/Assets/SCS/Core/Captions/CaptionLayoutRules.cs` | create | Offset beside/below the face in angles, face-box avoidance, size from visual angle, max chars per line and lines |
| `SCS-Unity-Project/Assets/SCS/Core/Captions/CaptionDefaults.cs` | create | Named constants for every default (angles, contrast, rates) with rationale comments |
| `SCS-Unity-Project/Assets/SCS/Core/Captions/CaptionTextComposer.cs` | create | Stable + tail → display text with style markers, last-N-lines window, no allocations per update |
| `SCS-Unity-Project/Assets/SCS/Core/Captions/CaptionShownEmitter.cs` | create | Engine-free: maps a displayed `CaptionPlacementInput` (segment id, revision, decision_seq, final, placement, word count) to a `caption/shown` event on an injected `IEventSink`; emits once per (revision, decision_seq) actually displayed; never for `hidden` placements |
| `SCS-Unity-Project/Assets/SCS/Core/Captions/CaptionDemoGate.cs` | create | Engine-free flag `Enabled` (default true in development builds) that task-05 turns off when the real pipeline runs |
| `SCS-Unity-Project/Assets/SCS/Runtime/Captions/CaptionView.cs` | create | World-space TMP caption placed from a tracking-space anchor through the XR Origin transform, billboard, backing plate, rate-limited updates |
| `SCS-Unity-Project/Assets/SCS/Runtime/Captions/StablePanelView.cs` | create | Lazy-follow panel, labels ("Unknown speaker", "Off-screen", a possibly-wearer label for `own_voice_suspected`), scrolling history |
| `SCS-Unity-Project/Assets/SCS/Runtime/Captions/CaptionDemoDriver.cs` | create | Dev builds only (`#if DEVELOPMENT_BUILD`): scripted text at a few distances and in the panel for the readability check; installs itself with `[RuntimeInitializeOnLoadMethod]` (ROADMAP convention 7) and runs only while `CaptionDemoGate.Enabled` |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Captions/CaptionLayoutRulesTests.cs` | create | Angles → sizes, avoidance, line limits |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Captions/CaptionTextComposerTests.cs` | create | Stable/tail composition, revisions, window |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Captions/CaptionShownEmitterTests.cs` | create | Event fields incl. `revision`, `decision_seq`, `final`; one event per displayed (revision, decision_seq), none for updates the rate limit skipped; uses `MemoryEventSink` (from `timebase-replay` `phase-4/task-08-pipeline-event-log`) |
| `SCS-Unity-Project/Assets/SCS/Tests/PlayMode/Captions/CaptionViewPlayModeTests.cs` | create | Test camera: caption beside, not over, a face rect; panel lazy-follow; wrapping |

### Do NOT Modify

- `SCS-Unity-Project/Assets/SCS/Core/Geometry/**`, `SCS-Unity-Project/Assets/SCS/XREAL/Runtime/Camera/**` — task-01
- `SCS-Unity-Project/Assets/SCS/Core/Anchoring/**`, `SCS-Unity-Project/Assets/SCS/Runtime/Anchoring/**` — task-02
- `SCS-Unity-Project/Assets/SCS/Core/Association/**` — task-04
- `SCS-Unity-Project/Assets/SCS/Runtime/Pipeline/**`, `SCS-Unity-Project/Assets/SCS/Core/Pipeline/**`, `SCS-Unity-Project/Assets/SCS/Editor/Build/Contributors/M1PipelineContributor.cs` — task-05
- Test assembly definitions (`SCS-Unity-Project/Assets/SCS/Tests/**/*.asmdef`) — this plan's only editor of them is task-05; the PlayMode tests here rely on the existing `SCS.Runtime` reference from `foundations` (if it is missing, record a blocker rather than editing the asmdef)
- Generated scenes (`SCS-Unity-Project/Assets/Scenes/Generated/`) — gitignored build artifacts (ROADMAP convention 7)
- `SCS-Unity-Project/Assets/SCS/Core/Speech/**` — `asr-integration` (read-only)
- `SCS-Unity-Project/Assets/TextMesh Pro/**` — imported by `foundations` (read-only here)
- `TECHNICAL_DESIGN.md` (task-05), `RESEARCH.md` (task-01) — single owners in this plan

## Implementation Steps

### Step 1: What the wearer should see
The agent sketches (text mock-ups) the anchored caption beside a face, the same caption while the tail revises, and the panel with "Unknown speaker". It explains the defaults it proposes in degrees (caption text height, offset from the face, panel position) and why they are starting points to tune with the owner, not targets. Alternatives rejected: head-locked captions (uncomfortable, block the view); captions on top of the face (cover lip and facial cues that hard-of-hearing users rely on).

### Step 2: Check the TMP resources and plan the event
Confirm the TMP Essential Resources imported by `foundations` are present with their `.meta` files and that the license record exists (RESEARCH.md / foundations KB doc); reuse the bundled font asset. Then walk through the `caption/shown` event in the pipeline-events contract (fields, when it fires, the privacy gate on text) so the owner sees what evaluation will later measure from it.

### Step 3: Engine-free layout rules with tests first
`CaptionLayoutRules`: given the anchor point, face size and head position, place the caption offset below or beside the face by an angle, never overlapping the projected face box, scaled so its text keeps a constant visual angle, clamped to a max chars-per-line and line count. Tests: double distance → double world size; caption box never intersects the face box across positions; long text wraps and keeps only the latest lines.

### Step 4: `CaptionTextComposer`
Compose stable words + tail into display text with TMP rich-text markers for the tail style, keep a rolling window of the last lines, and apply updates at most at an owner-set rate (named constant) so the text does not flicker on every partial. Tests use scripted `TranscriptSegment` sequences (growing, revising the tail, final). Explain how it avoids garbage per update.

### Step 5: Views
`CaptionView` (world-space TMP with a backing plate and outline, positioned from the tracking-space anchor through the XR Origin transform, billboarded with yaw-only rotation toward the head; explain why yaw-only reads better than full facing and why the space conversion happens here, at render time) and `StablePanelView` (lazy-follow: stays put until its centre leaves an owner-set cone around the gaze direction, then eases back; shows a label and a short history). `CaptionDemoDriver` (dev builds only; installs itself with `[RuntimeInitializeOnLoadMethod]` and checks `CaptionDemoGate.Enabled`) shows sample text: built-in lorem-style or a licensed public-domain passage, never real speech. PlayMode tests with a test camera assert placement and wrapping.

### Step 5b: `CaptionShownEmitter`
The views call the engine-free emitter whenever a (revision, decision_seq) of a segment is actually displayed (not on every partial that the update-rate limit skipped). Show the emitter and its EditMode test with `MemoryEventSink` (including: a `hidden` input renders nothing and emits nothing; an `own_voice_suspected` panel input emits `caption/shown` with placement `panel`); explain how `revision`, `decision_seq` and `final` let evaluation join each shown caption to the exact association decision it rendered and score the final placement separately from interim panel display.

### Step 6: Owner readability check on device (rung 5)
Deploy a dev build with the demo driver. The owner reads captions at a few distances and against bright and dark backgrounds, checks the panel follow behaviour while turning, and comments on size, contrast, line length and update calmness. Tune the constants together; record final values and the owner's judgement (qualitative, no invented numbers) in the KB doc and `status.md`.

## Testing

- [ ] EditMode: layout, composer and `CaptionShownEmitterTests` via `tools/unity/run-tests.sh EditMode` (XML parsed, `total > 0`, `failed = 0`)
- [ ] PlayMode: `CaptionViewPlayModeTests` via `tools/unity/run-tests.sh PlayMode` (rung 3) → overview "Caption/panel layout rules"
- [ ] Device: owner readability check with the demo driver (rung 5) → overview "readability"
- [ ] Release-config build shows no demo driver or installer (compile symbol check)
- [ ] Existing tests still pass; `pre-commit-check` passes
- Test data: synthetic or public-domain text only

## Documentation / KB Updates

- [ ] New KB doc `docs/ai-knowledge/ui-patterns/caption-rendering.md`: layout rules, defaults and why, panel behaviour, tuning results; link it from the existing "Caption presentation" UI Patterns row
- [ ] `check-kb-index`

## Owner Review Checklist

- [ ] Every default is a named constant with a rationale comment; none claims to be a measured requirement
- [ ] Captions never overlap the face box in the tests
- [ ] Stable text never visibly changes; only the tail does
- [ ] The demo driver cannot ship in release builds, and turning `CaptionDemoGate.Enabled` off stops it
- [ ] `caption/shown` carries the `segment_id`, `revision` and `decision_seq` of the input it renders
- [ ] No transcript text is written to logs
- Questions you should be able to answer:
  - Why are caption sizes defined in degrees rather than world units or points?
  - When does the panel move, and why not lock it to the head?
  - Why are captions placed beside or below the face rather than on it?
  - Why does SDF text stay sharp when scaled?

## Completion Criteria

- [ ] Layout rules, composer and views exist with passing EditMode and PlayMode tests
- [ ] TMP resources from `foundations` reused (no second import, no second license record)
- [ ] `caption/shown` events emitted through `IEventSink` and covered by tests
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

## Conflict Avoidance Notes

- Every file in the table above is owned only by this task within the plan (ROADMAP convention 10, strict). This task shares no file with tasks 01, 02, 04 or 05.
- Task-05 integrates through this block's public API (`CaptionPlacementInput`, the views, `CaptionShownEmitter`, `CaptionDemoGate`) and does not modify `CaptionDemoDriver.cs` or any other file here.
- KB index rows added by `check-kb-index` are mechanical bookkeeping.
