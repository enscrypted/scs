# Plan: Room-mode caption UX: several captions, settings, correction and wearer testing

**Status**: not-started
**Type**: product
**Created**: 2026-12-24
**Target Date**: none
**Issue**: none
**Base branch**: master
**Plan branch**: plan/caption-ux-room
**Unattended**: not checked
**Roadmap**: [ROADMAP](../ROADMAP.md) — milestone M2 (room mode, 2–3 speakers)
**Detail level**: outline — no task files yet; detail with create-plan when the dependencies below have finished (see ROADMAP section 9).

## Outcome

**Before**: After M1 the glasses show one anchored caption plus a stable panel, with fixed readability defaults that the owner tuned for themself. There is no way to change text size, contrast or density. Two or three captions at once could overlap each other or cover faces. A wrong assignment cannot be corrected or dismissed from the glasses.
**After**: With two or three visible speakers, each attributed speaker's caption sits near them without covering a face or another caption, and moves calmly. The wearer can change size, contrast, colour and density, and the settings persist. The wearer can mark a caption as "wrong person", which moves that text to the panel, or dismiss it, without taking the glasses off. Defaults have been checked with wearers who have a range of vision needs, not only the owner.
**Measure**: (1) Owner rung-5 checks on device with 2–3 scripted speakers: no caption covers a face or another caption, and motion is acceptable, both judged against a checklist written before the check. (2) Layout outcomes on replayed multi-speaker sessions: caption–face overlap and caption–caption overlap counts and caption motion per second, computed from `caption/anchor` and `caption/shown` events by `m2-evaluation`. (3) A wearer test (consenting participants) with structured ratings and observed reading problems, recorded per AGENTS.md constraint 2 in `docs/measurements/`.
**Hypothesis**: A small engine-free layout solver can keep captions legible and calm by giving each tracked speaker a stable slot, avoiding face boxes and other captions, and limiting how fast slots may move. Wearer-adjustable settings measured in visual angle, plus a one-action correction, then make room mode usable for people other than the owner.

## Objective

Turn M1's single-caption presentation into a room-mode presentation: a multi-caption layout, a readability settings model and UI, correction and dismiss actions, and a wearer test that sets defensible defaults.

## Scope

### In Scope
- An engine-free multi-caption layout: slot assignment per track, face-box and caption-box avoidance, priority when space is short (most recent or active speaker first), stable slots with hysteresis, and rate limits on caption motion
- A readability settings model (text size as visual angle, background plate opacity and contrast, colour scheme, maximum lines and caption density, caption distance) with local persistence and live application
- A settings UI with one chosen input method (decision D-caption-ux-room-1)
- The dev-mode UI side of correction (owner decision D19: a tuning and evaluation tool in development builds only, not a user feature; input is the phone as the XREAL virtual controller) ("wrong person": the text moves to the panel and the track is suppressed for that segment) and dismiss: input, views and the event emitters, built on the correction hook interface and event schema that `association-v2` defines and tests
- A wearer test protocol and run with consenting participants, and default values tuned from it

### Out of Scope
- Name labels or identity tags on captions — captions stay anonymous (owner decision 2026-12-24)
- Deciding who spoke — `association-v2` (this plan renders its decisions)
- Defining the correction hook interface and the `caption/correction` / `caption/dismiss` event schema — `association-v2` owns both (it tests them with injected corrections); this plan consumes them
- Tracking several faces — `multi-speaker-tracking`
- Head-aim target selection — M3 `focus-mode`
- Translation display — `offline-translation` (later)
- Prescription or optical fit solutions — hardware question, not app scope (TECHNICAL_DESIGN "Caption presentation")
- Voice commands for correction — would need a second recognizer path; can be revisited after the demo

## Kill Criteria (provisional)

- With three simultaneous anchored captions, the owner's rung-5 legibility checklist (written before the check) fails at the default distances after layout tuning → fall back to anchoring only the active speaker's caption and send the others to the panel; record the decision.
- The correction action cannot be done without taking the glasses off or looking down at the phone for longer than the owner-set limit recorded before testing → defer correction to after the demo and keep only dismiss.
- In the wearer test, fewer participants than an owner-set share rate the defaults as readable → stop M3 presentation work until the defaults are revised and re-tested.

## Verification Strategy (provisional)

- Layout rules (no overlaps, stable slots, motion limits) → EditMode tests with synthetic multi-face scenes (rung 2); PlayMode layout tests with a test camera (rung 3)
- Legibility and motion comfort → owner rung-5 check on device with scripted 2–3 speakers, against a checklist written first
- Settings persistence and live application → EditMode tests of the settings model (rung 2); device check that settings survive an app restart (rung 4)
- Correction and dismiss (dev builds only, D19) → EditMode tests of the state changes and emitted events (rung 2); device run in a dev build with the phone as XREAL virtual controller (rung 4); check that a release build contains none of it; owner check (rung 5)
- Wearer acceptability → wearer test with consenting participants (rung 5), results in `docs/measurements/`
- Layout outcomes on replayed sessions → computed by `m2-evaluation` (Python, reported as pytest results, not a Unity rung; ROADMAP convention 15)
- Risk areas (frame budget for several captions; privacy for wearer-test participants) → frame timing captured with the `m1-evaluation` `task-02-perf-thermal-capture` sampler during the device runs; consent procedure reviewed before the wearer test

## Outline blocks

| Proposed task path | Title | Scope (one paragraph) | Depends on | Likely to change because… |
|---|---|---|---|---|
| task-01-multi-caption-layout | Multi-caption layout solver | Extend the engine-free caption layout rules from `captions-anchoring` `task-03-caption-and-panel-rendering` into a solver for 2–3 anchored captions plus the panel. Each track gets a stable slot (below, beside or above the face); slots avoid face boxes and other captions, the most recent speaker wins when space is short, and slot changes are rate-limited with hysteresis. Ends in EditMode tests on synthetic scenes (crossing faces, faces close together, a face at the frame edge) and a dev driver that shows scripted captions for three fake tracks on device. Main concept: automatic label placement and motion comfort. | `captions-anchoring` `task-02-face-to-world-anchoring` and `task-03-caption-and-panel-rendering`; synthetic tracks only, so it does not wait for `multi-speaker-tracking` | M1's readability check, and how stable multi-face tracks turn out in `multi-speaker-tracking` |
| task-02-readability-settings-model | Readability settings model | An engine-free settings model in `SCS.Core`: text size as visual angle, background plate opacity and contrast target, colour scheme, maximum lines and caption density, caption distance. Validated ranges, local persistence (a small JSON file in app-specific storage, never synced) and change notification applied live by the caption views. Ends in EditMode tests and a device check that settings persist across restarts. Main concept: visual angle and contrast for optical see-through text. | `captions-anchoring` `task-03-caption-and-panel-rendering` | Which values the wearer test (task-05) shows matter |
| task-03-settings-ui-and-input | Settings UI and input method | Decide D-caption-ux-room-1 (phone touchscreen UI, XREAL virtual-controller ray, or head-gaze dwell), then build the settings UI with it. Ends in a device run where the owner changes every setting while wearing the glasses. Main concept: input on a tethered optical see-through device (the phone is both host and controller). | task-02; the provisional input decision and fallback recorded in `timebase-replay` `phase-4/task-08-pipeline-event-log` (dev marker input) | Whether the XREAL virtual controller works without XR Interaction Toolkit (unverified; foundations chose no XRI) |
| task-04-correction-and-dismiss | Correction and dismiss (dev-mode UI side) | A dev-build tuning and evaluation tool, not a user feature (D19), compiled out of release. "Wrong person" moves the caption's text to the panel and suppresses that track for that segment. "Dismiss" hides a caption. Both are driven by the phone as XREAL virtual controller in dev mode; the views call `association-v2`'s correction hook interface and emit `caption/correction` and `caption/dismiss` through `IEventSink`, using the event schema `association-v2` added to the pipeline-events contract. `m2-evaluation` counts them. Ends in EditMode tests of the UI state changes and emitted events (against the hook's test double), and a device run. Main concept: human correction as a feedback signal and as an evaluation measure. | task-01, task-03; `association-v2` merged (correction hook interface and event schema from its `task-05-switch-safeguards`, or whichever block the detailed plan assigns) | `association-v2`'s hook design (which segment and track a correction applies to) |
| task-05-wearer-test-and-defaults | Wearer test and defaults | A protocol for consenting participants with a range of vision needs: reading tasks with 1–3 scripted speakers at a few distances and lighting levels, structured ratings, observed misreads, comfort over the owner-set session length. Run it, record results per constraint 2, and update the default settings. Participants are identified only by number. Vision needs are health-adjacent data: record only the coarse category the analysis needs (for example "uses reading glasses"), self-reported, kept outside git with the raw ratings; committed results are aggregated by participant number and contain no health detail. No media is stored without consent (constraint 3). Ends in `docs/measurements/wearer-test-{date}.md` and committed default values. Main concept: usability testing for accessibility. | task-01 to task-04; `association-v2` merged for realistic multi-speaker sessions | Who can be recruited; what M2 attribution quality looks like at that point |

## Concepts the owner will learn

- Label placement and collision avoidance — [Automatic label placement](https://en.wikipedia.org/wiki/Automatic_label_placement)
- Visual angle sizing — [Visual angle](https://en.wikipedia.org/wiki/Visual_angle)
- Text contrast requirements — [WCAG 2.2 Understanding contrast (minimum)](https://www.w3.org/WAI/WCAG22/Understanding/contrast-minimum.html)
- Accessibility needs in XR — [W3C XR Accessibility User Requirements](https://www.w3.org/TR/xaur/)
- Captioning practice (line length, timing, speaker identification) — [DCMP Captioning Key](https://dcmp.org/learn/captioningkey)
- Text rendering in Unity — [TextMeshPro (uGUI 2.0)](https://docs.unity3d.com/Packages/com.unity.ugui@2.0/manual/TextMeshPro/index.html)

## Key decisions

| ID | Decision | Options | When / how decided |
|---|---|---|---|
| D-caption-ux-room-1 | Input method for the wearer-facing settings UI (correction input is decided: the phone as XREAL virtual controller in dev mode, D19) | Phone touchscreen UI (screen-space uGUI on the phone display); XREAL virtual-controller ray; head-gaze dwell | task-03, after a short spike of the cheapest working option; adding XR Interaction Toolkit or the Input System needs the owner's approval (foundations chose neither) |
| D-caption-ux-room-2 | How many anchored captions at once | All attributed visible speakers; active speaker plus most recent one; active speaker only | task-01, from the owner's rung-5 check (kill criterion 1 sets the fallback) |
| D-caption-ux-room-3 | Default readability values | From the wearer test | task-05 |
| D10 (roadmap) | Association approach for M2 | — | Decided in `association-v2`; this plan renders its output |

## Dependencies

- `captions-anchoring` merged (caption and panel views, layout rules, anchoring, `M1PipelineContributor`)
- `multi-speaker-tracking` merged before the device runs of task-01 and task-04 use real multi-face tracks (synthetic tracks before that)
- `association-v2` merged before task-04 (it defines the correction hook interface and the `caption/correction` / `caption/dismiss` schema) and before task-05
- `m1-evaluation` `task-02-perf-thermal-capture` (frame-timing sampler) for the frame-budget checks
- `timebase-replay` `phase-4/task-08-pipeline-event-log` (`IEventSink`, the pipeline-events contract and its additive-types rule)

## Contracts

- Consumes `timebase-replay/contracts/pipeline-events.md` (`caption/anchor`, `caption/shown`, `association/decision`)
- Consumes the `caption/correction` and `caption/dismiss` event types and the correction hook interface that `association-v2` adds (this plan emits those events; it does not define them)
- Adds the new `ui` stage and the `ui/settings_changed` type through the pipeline-events change protocol (a table row plus a Change Log entry; by then the contract is code plus its KB doc), as the first plan to emit it

## Key Files (expected)

| File/Directory | Relevance |
|---|---|
| `SCS-Unity-Project/Assets/SCS/Core/Captions/` | Layout solver and settings model (tasks 01, 02) |
| `SCS-Unity-Project/Assets/SCS/Runtime/Captions/` | Caption views from `captions-anchoring`; settings UI and correction views (tasks 03, 04) |
| `SCS-Unity-Project/Assets/SCS/Editor/Build/Contributors/` | Contributors that install the settings UI (ROADMAP convention 7) |
| `docs/ai-knowledge/ui-patterns/` | One KB doc per block (convention 10) |
| `docs/measurements/wearer-test-{date}.md` | Wearer test results (task-05) |

## Open Questions

- Does the XREAL virtual controller give usable UI hit-testing without XR Interaction Toolkit? — provisional: unknown; start with the phone touchscreen UI as the fallback.
- Should a correction also feed back into association for the rest of the turn? — provisional: only as a logged event in M2; feedback into association is a later `association-v2` extension.
- How are wearer-test participants recruited and consented? — provisional: friends and family who consent in writing; no recordings by default (constraint 3); vision-needs answers stay outside git, by participant number.
- Do several world-space TextMeshPro captions fit the frame budget alongside the full pipeline? — provisional: measure in task-01's device run.

## Risks

- Several captions clutter a small field of view — rate limits, priority rules and the active-speaker fallback (kill criterion 1)
- The input method is awkward while wearing the glasses — spike first (D-caption-ux-room-1), with the phone touchscreen as a fallback
- Wearer-test results reflect a small, non-representative group — report n and the conditions honestly (constraint 2); defaults stay adjustable
- Settings that move or resize captions hurt anchoring stability — settings are applied through the layout solver, never directly to views

## Success Criteria

- [ ] With 2–3 scripted speakers, no caption covers a face or another caption in the owner's rung-5 check
- [ ] Settings change live and persist across restarts
- [ ] Correction and dismiss work in development builds with the phone as virtual controller, are compiled out of release builds, and are logged as events
- [ ] Wearer test run and recorded; defaults updated
- [ ] All tests pass; KB docs written (one per block)

## References

- `TECHNICAL_DESIGN.md` "Caption presentation"; `captions-anchoring/overview.md`; `m1-evaluation/overview.md`
- Links checked 2026-12-24 (all returned 200)
