# Task: Association v1: anchor or abstain for one speaker

**Plan**: Captions anchored to one speaker, with a stable panel and abstain (captions-anchoring)
**Phase**: —
**Task ID (phase-local)**: task-04
**Task Path**: task-04-association-v1
**Depends On**: None within the plan (plan dependencies: `asr-integration`, `vision-face-tracking` and `audio-capture` merged)
**Issue**: none
**Milestone**: [M1](../../ROADMAP.md#1-product-goal-and-milestones)
**Verification rung required**: 2 (EditMode tests on scripted timelines and file-based replay of annotated, labelled sessions; the end-to-end PlayMode replay, rung 3, is task-05)
**Revisit before executing**: ⚠ depends on (a) the A/V offset distribution measured in `audio-capture` `task-05-audio-recording-and-av-sync` (sets the time tolerance when comparing audio and visual activity), (b) the visual activity operating point and unknown-state rules from `vision-face-tracking` `task-05-visual-speech-activity`. What may change: thresholds, tolerance window. Labels are read with `LabelsFile` (`SCS.Core`, from `timebase-replay` `phase-3/task-04-session-format`), the only C# label reader.

**Risk area**: speaker attribution. Both reviews (fresh-context reviewer and cross-agent) plus a re-review are mandatory (AGENTS.md); no waiver.

## Objective

Decide, for every ASR segment, whether its text is anchored to the visible face or goes to the stable panel, with an explicit confidence, an abstain state, hysteresis against flicker and a safeguard against captioning the wearer's own voice onto the visible person; and count placement outcomes against labelled sessions so `m1-evaluation` can report them.

## Why it matters

The product rule is to abstain rather than mis-attribute (AGENTS.md constraint 5): a wrong caption above a person does more harm than a correct line in the panel (TECHNICAL_DESIGN). The glasses microphones carry no direction cues (RESEARCH, gate 4), so attribution in M1 rests on timing plus visual speech activity. The wearer's own voice is picked up loudly by the glasses and is a top risk (ROADMAP section 6).

## Concepts you will learn

- **Sensor fusion with an abstain option.** Combine independent cues (audio speech activity, face presence and track confidence, visual mouth activity) into one decision. Instead of always choosing the "most likely" answer, a selective system may say "I don't know" when evidence is weak; you trade coverage (how often you anchor) for precision (how often anchors are right). Links: [Sensor fusion](https://en.wikipedia.org/wiki/Sensor_fusion), [Geifman & El-Yaniv, "Selective Classification for Deep Neural Networks"](https://arxiv.org/abs/1705.08500).
- **Precision vs coverage.** Raising a threshold makes anchors rarer but more often correct. Plotting both across thresholds shows the trade-off and lets the owner pick an operating point deliberately rather than by accident. Link: [Precision-recall curves (scikit-learn example)](https://scikit-learn.org/stable/auto_examples/model_selection/plot_precision_recall.html).
- **Hysteresis.** Use a higher threshold to switch into a state than to stay in it, so a noisy score near one threshold does not make captions jump between the face and the panel. The electronic analogue is the Schmitt trigger. Links: [Hysteresis](https://en.wikipedia.org/wiki/Hysteresis), [Schmitt trigger](https://en.wikipedia.org/wiki/Schmitt_trigger).
- **Matching evidence in capture time.** A segment covers a capture-time span; visual activity samples and VAD intervals are compared within that same span, widened by the measured A/V offset tolerance, never against "the latest frame".

## Context

- Inputs, all on `CLOCK_BOOTTIME` capture time:
  - `RecognizerResult` / `TranscriptSegment` spans (`asr-integration/contracts/recognizer-events.md`, `asr-integration` `phase-2/task-04-transcript-model`): `segmentStartCaptureNs`, `segmentEndCaptureNs`, partial vs final, word times when available.
  - VAD speech intervals and levels from `audio-capture` `task-04-levels-and-vad` (`EnergyVad`).
  - Face tracks with IDs, presence/confidence and state (tentative/confirmed/lost) from `vision-face-tracking` `task-04-face-tracker`; per-track visual activity score 0..1 with confidence and an explicit unknown state from `task-05-visual-speech-activity`.
- Output: an `AssociationDecision` per segment revision: `Anchored(trackId, confidence)`, `Panel(reason, confidence)` or `Hidden(reason, confidence)` with reasons from the pipeline-events contract (`timebase-replay/contracts/pipeline-events.md`, `association/decision`): `no_face`, `face_inactive`, `own_voice_suspected`, `wearer`, `low_confidence`, `multiple_faces`, `ok`. `Hidden` (placement `hidden`, reason `wearer`) is an additive enum value in that contract (owner decision 2026-12-24, roadmap D17); if the contract does not list it yet when this block runs, add it through the change protocol first. Each decision carries the segment id, its `revision`, a `decision_seq` and whether the segment is `final`, so evaluation scores the final placement while interim panel display stays visible in the log. Definitions (pipeline-events contract): `revision` is the **transcript segment revision** (from the transcript model) the decision was made for; `decision_seq` counts re-emitted decisions within that same revision (starting at 0), for example when a face appears or is lost while the text has not changed. Task-03's `CaptionPlacementInput` carries the same three fields with the same meaning; task-05's mapping copies them, so every `caption/shown` event joins to exactly one `association/decision` event.
- Pipeline events (ROADMAP section 3, convention 1): this block builds the association stage, so it emits one `association/decision` event per decision (fields `placement`, `confidence`, `reason`, `final`, `revision`, `track_id` when anchored; `capture_ns` = the segment's first audio sample) through the `IEventSink` interface in `SCS.Core` (`timebase-replay` `phase-4/task-08-pipeline-event-log`); the event also carries `decision_seq` (envelope: `segment_id`, `track_id`). The engine itself stays pure; a small emitter receives the sink by constructor.
- M1 rule (plan decision): more than one confirmed face visible → abstain to the panel.
- Wearer's own speech (owner decision 2026-12-24, roadmap D17): the design target is self-speaker recognition and hiding, tuned so real speech from others is not dropped. M1 uses heuristic cues only (M2's `voice-continuity` adds an opt-in enrollment of the wearer's voice): (a) speech level relative to the non-wearer baseline (the wearer's mouth is centimetres from the microphones), and (b) the visible face(s) showing no speech activity (not `unknown`). The forward-pickup signature (RESEARCH: 10–16 dB more level facing a source than with it at the side, single-run evidence) is **not** used in M1: it stays a hypothesis that `noisy-audio` measures. When no face is in view, the wearer classification uses the audio cue alone (confident → `Hidden`/`wearer`; otherwise `Panel`/`own_voice_suspected`), and this wearer row takes precedence over the plain `no_face` row. The non-wearer baseline must not lock in errors: it is updated from every segment that was not hidden and decays toward a long-term median, so a real speaker who was wrongly hidden cannot keep the baseline wrong. A later `hidden` decision for a segment retracts any earlier displayed partial of that segment (task-03 removes it), and scoring uses only the final decision. Confident wearer speech → `Hidden` (reason `wearer`): not captioned at all. Doubtful cases (some cues, not all, or below the confidence threshold) → `Panel` (reason `own_voice_suspected`), shown in the panel labelled as possibly the wearer. Both thresholds are owner-set before measuring. Hiding is the riskiest decision in the engine, because a wrong hide drops a real speaker's words, so it is measured as its own error class (`real_speech_hidden`).
- Partial vs final policy (provisional, overview Open Questions): a segment starts in the panel; it moves to the anchor once evidence passes the "enter" threshold; once final, its placement never changes.
- Ground truth: scripted sessions with consenting speakers, hand-labelled speaking intervals (owner decision 2026-12-24) in the canonical `labels.csv` speaking-interval schema (ROADMAP section 3, convention 3; defined in `timebase-replay/contracts/session-format.md`): one row per interval with `speaker` (`p1`, `p2`, …, `wearer`, `offscreen`), `start_ns`, `end_ns` on the capture timebase, optional `script_ref`/`text`, `speaker_static`, `notes`. No plan-local label format. Agents read labels and `faces.jsonl` as text; they do not open the clips without the owner's per-case permission (AGENTS.md constraint 3).
- Engine-free `SCS.Core`; deterministic, allocation-free per update; all thresholds in one settings object with named defaults.

## Before You Start

- [ ] `asr-integration`, `vision-face-tracking` and `audio-capture` plans merged to `master`; this task's `status.md` is not already `in-progress` or `complete`
- [ ] Read: the recognizer-events, pipeline-events and session-format (labels) contracts (or merged KB docs), `vision-face-tracking` `task-05-visual-speech-activity` results (`docs/measurements/visual-activity-*.md`), `audio-capture` `task-05-audio-recording-and-av-sync` results, TECHNICAL_DESIGN "Vision and speaker association"
- [ ] At least one annotated, labelled scripted session exists (recorder + `tools/vision/` annotation + canonical `labels.csv`), including `wearer` intervals; otherwise start with synthetic timelines and mark the replay step pending with the owner's agreement
- [ ] **Before measuring (step 6)** the owner records in `status.md`: the maximum acceptable wrong-placement rate and the minimum acceptable anchored coverage on the scripted sessions (plan kill criterion 2), and the wearer-speech policy (step 4)
- [ ] Execution gates: [ROADMAP section 7](../../ROADMAP.md#7-how-blocks-are-executed-learning-mode)

## Scope

**In:** association engine and settings, decision and reason types, `association/decision` event emission, wearer-voice heuristic, hysteresis and partial/final policy, placement outcome accounting against the canonical labels, EditMode tests on scripted timelines, file-based replay evaluation over labelled sessions, a precision/coverage sweep report (text).

**Out:** multi-speaker attribution and overlap (M2 `association-v2`), voice continuity (M2), rendering (task-03), wiring the real session sink and pipeline at runtime (task-05), metric reports (`m1-evaluation` `task-01-metrics-scripts`), updating `TECHNICAL_DESIGN.md` (task-05 folds this task's KB doc into it).

## File Ownership

| File | Action | Notes |
|------|--------|-------|
| `SCS-Unity-Project/Assets/SCS/Core/Association/AssociationEngine.cs` | create | Per-segment decision from the evidence in its capture-time window |
| `SCS-Unity-Project/Assets/SCS/Core/Association/AssociationSettings.cs` | create | Thresholds (enter/stay), tolerance window, minimum track confidence, wearer hide and suspect thresholds, non-wearer baseline window; named defaults with comments |
| `SCS-Unity-Project/Assets/SCS/Core/Association/AssociationDecision.cs` | create | `segment_id`, `revision` (transcript segment revision), `decision_seq`, `final`, placement kind, track id, confidence, reason |
| `SCS-Unity-Project/Assets/SCS/Core/Association/EvidenceWindow.cs` | create | Collects VAD, track and activity samples for a span; overlap measures |
| `SCS-Unity-Project/Assets/SCS/Core/Association/PlacementOutcome.cs` | create | Seven outcome categories and a tally (correct anchor, wrong anchor, wearer anchored, correct abstain, missed anchor, wearer_hidden, real_speech_hidden), plus the M1 `pN` → track mapping rule (below) |
| `SCS-Unity-Project/Assets/SCS/Core/Association/AssociationEventEmitter.cs` | create | Maps each `AssociationDecision` to an `association/decision` event on an injected `IEventSink` |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Association/AssociationEngineTests.cs` | create | Scripted timeline cases |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Association/PlacementOutcomeTests.cs` | create | Tally against synthetic canonical labels |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Association/AssociationEventEmitterTests.cs` | create | Event fields incl. `final`, `revision`, `decision_seq`, `multiple_faces`; `decision_seq` increments on a re-emit within one revision and restarts at 0 on a new revision; uses `MemoryEventSink` (from `timebase-replay` `phase-4/task-08-pipeline-event-log`) |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Association/LabelledSessionReplayTests.cs` | create | File-based replay of annotated, labelled sessions from a path in an environment variable; skipped with a clear message when absent |
| `docs/ai-knowledge/architecture/association-v1.md` | create | Decision table, thresholds, operating point, wearer policy, known failure modes (task-05 folds the summary into TECHNICAL_DESIGN) |
| `docs/ai-knowledge/README.md` | modify | Index row via `check-kb-index` (mechanical bookkeeping) |

### Do NOT Modify

- `SCS-Unity-Project/Assets/SCS/Core/Geometry/**`, `SCS-Unity-Project/Assets/SCS/XREAL/Runtime/Camera/**` — task-01
- `SCS-Unity-Project/Assets/SCS/Core/Anchoring/**`, `SCS-Unity-Project/Assets/SCS/Runtime/Anchoring/**` — task-02
- `SCS-Unity-Project/Assets/SCS/Core/Captions/**`, `SCS-Unity-Project/Assets/SCS/Runtime/Captions/**` — task-03
- `SCS-Unity-Project/Assets/SCS/Runtime/Pipeline/**`, `SCS-Unity-Project/Assets/SCS/Core/Pipeline/**`, `SCS-Unity-Project/Assets/SCS/Editor/Build/Contributors/M1PipelineContributor.cs` — task-05
- Generated scenes (`SCS-Unity-Project/Assets/Scenes/Generated/`) — gitignored build artifacts (ROADMAP convention 7)
- `TECHNICAL_DESIGN.md` — task-05 (single owner in this plan); `RESEARCH.md` — task-01
- `SCS-Unity-Project/Assets/SCS/Core/Speech/**`, `SCS-Unity-Project/Assets/SCS/Core/Vision/**`, `SCS-Unity-Project/Assets/SCS/Core/Audio/**`, `SCS-Unity-Project/Assets/SCS/Core/Sessions/**` — earlier plans (read-only; request changes through an adaptation)

## Implementation Steps

### Step 1: The decision table
Before code, the agent writes the v1 rules as a table: evidence situation → placement and reason (wearer cues first, including the no-face case: audio cue confident → `Hidden`/`wearer`, partial → `Panel`/`own_voice_suspected`; then no face → `Panel`/`no_face`; one confirmed face active within the window; face present but activity unknown → `low_confidence`; more than one face → abstain). It explains why each row abstains or anchors, and why the asymmetry (abstain by default) follows the product rule. Alternatives rejected: a learned classifier now (no labelled data at scale yet; M2 decision D10); "anchor to whatever face is visible" (anchors the wearer's own speech).

### Step 2: `EvidenceWindow` with tests
Collect, for a span widened by the A/V tolerance, the fraction of VAD-speech time during which the track's activity is above the operating point, the track's confidence and presence fraction, the speech level relative to the non-wearer baseline (a running estimate updated from every segment that was not hidden, decaying toward a long-term median so one wrong hide cannot lock it in; no forward-pickup measure in M1). Tests: perfect overlap → high fraction; activity shifted by more than the tolerance → low; unknown activity samples excluded and counted separately.

### Step 3: `AssociationEngine` with hysteresis and the partial/final policy
Implement the table with enter/stay thresholds, partial segments starting in the panel, finals frozen. Show the scripted-timeline tests first: steady speaker → anchored after enough evidence; a brief activity dropout → stays anchored (hysteresis); speaker leaves frame mid-segment → partial falls back to panel but a final never jumps; two faces → panel `multiple_faces`.

### Step 4: Wearer's own speech: hide when confident, panel when doubtful
Implement the wearer classifier from the step-2 cues with two owner-set thresholds in `AssociationSettings` (recorded in `status.md` before step 6): a hide threshold (all cues confident → `Hidden`, reason `wearer`) and a suspect threshold (partial evidence → `Panel`, reason `own_voice_suspected`, rendered by task-03 with the possibly-wearer label). Explain why hiding needs the stricter threshold: a wrong hide silently drops a real speaker, while a wrong panel placement is still readable. Tests: all cues present → hidden; level cue present but the visible face active → never hidden (panel or anchored by the normal rules); level cue absent → never hidden; suspected wearer speech is never anchored, regardless of other thresholds; a scripted case where the visible speaker talks loudly and close stays visible (anchored or panel), never hidden; the wearer speaking with no face in view is hidden when the level cue is confident and goes to the panel (`own_voice_suspected`) otherwise; after one wrong hide, the baseline recovers within the decay window (no lock-in); a partial shown in the panel and then decided `hidden` is retracted, and only the final decision is scored.

### Step 4b: `AssociationEventEmitter`
Map every decision (including interim panel decisions of a partial) to an `association/decision` event with `final`, `revision` and `decision_seq`. Show the EditMode test against `MemoryEventSink`: a segment that starts in the panel and is anchored at its final emits two decisions, and only the `final: true` one with the highest (`revision`, `decision_seq`) counts as its placement; a face lost and regained without a text change re-emits with the same `revision` and an incremented `decision_seq`.

### Step 5: Outcome accounting
`PlacementOutcome` tallies each final segment against the canonical `labels.csv` intervals (a segment is attributed to the labelled `speaker` whose interval overlaps it most within the A/V tolerance) into **seven** categories: correct anchor, wrong anchor (labelled other or no speaker), wearer anchored (a severe class, reported separately), correct abstain (label `wearer` not hidden, or `offscreen`, placed in the panel), missed anchor (labelled visible speaker, placed in the panel), `wearer_hidden` (labelled `wearer`, hidden: the design target working) and `real_speech_hidden` (labelled anyone other than `wearer`, hidden: the headline error of the hiding policy). Correct abstain and missed anchor stay separate because they mean opposite things (the safeguard working vs coverage lost). `m1-evaluation` `task-01-metrics-scripts` reports the same seven categories from the `association/decision` events.

`pN` labels name people, `track_id` names tracker tracks; they are joined with the M1 rule from the `session-format` contract (`timebase-replay/contracts/session-format.md`), implemented once in `timebase-replay` `phase-3/task-04-session-format` as `LabelsFile.MapSpeakersToTracks(...)` (C#; Python twin `scs_eval.sessions.labels.map_speakers_to_tracks(...)`). This task calls that function and does not re-implement it: within a segment's window, `p1` maps to the confirmed track with the greatest temporal overlap, using the contract's named margin constant (its default is set by the owner in that block); an ambiguous window or one with no confirmed track yields `unmapped`, and such segments are excluded from the tally and counted as `unmapped`. Tests cover a clean mapping, an ambiguous window and a segment with no confirmed track, all through the shared function.

### Step 6: Replay evaluation and the operating point
With the owner's thresholds recorded first, run `LabelledSessionReplayTests` over the labelled sessions, sweep the enter threshold and the wearer hide threshold, and write text tables of wrong-placement rate vs anchored coverage and of `wearer_hidden` vs `real_speech_hidden` (sample counts included; no rounding up). Report whether the forward-pickup cue separated wearer speech at all; if it did not, drop it from the classifier and say so. The owner picks the operating point; record it in `AssociationSettings` defaults, the KB doc and `status.md`. If no threshold meets both owner limits, report plan kill criterion 2.

### Step 7: KB doc
Write `docs/ai-knowledge/architecture/association-v1.md` (decision table, thresholds, operating point with its sweep reference, wearer policy, known failure modes) and run `check-kb-index`. TECHNICAL_DESIGN is updated from this doc by task-05, the plan's single owner of that file.

## Testing

- [ ] EditMode: `AssociationEngineTests`, `PlacementOutcomeTests`, `AssociationEventEmitterTests` via `tools/unity/run-tests.sh EditMode`, XML parsed (`total > 0`, `failed = 0`) → overview "Association rules and abstain"
- [ ] File-based replay (EditMode, rung 2): `LabelledSessionReplayTests` over at least the owner-set minimum number of labelled scripted segments; report the sweep table with sample counts
- [ ] Both reviews plus a re-review (risk area)
- [ ] Existing tests still pass; `pre-commit-check` passes
- Test data: synthetic timelines; consenting scripted recordings with hand labels (kept outside git; tests locate them through an environment variable and skip with a message when absent)

## Documentation / KB Updates

- [ ] `docs/ai-knowledge/architecture/association-v1.md` (rules, thresholds, operating point, known failure modes); TECHNICAL_DESIGN is updated by task-05
- [ ] `check-kb-index`

## Owner Review Checklist

- [ ] Every path that is not clearly "one active confirmed face" ends in the panel
- [ ] Suspected wearer speech can never be anchored, and speech with an active visible face can never be hidden (tests prove both)
- [ ] `real_speech_hidden` is reported with its sample count, and the hide threshold was set before measuring
- [ ] A final segment never changes placement
- [ ] Thresholds and limits were recorded before the replay measurement, and the sweep table reports sample counts
- [ ] No transcript text in logs or committed outputs
- Questions you should be able to answer:
  - Why does the engine prefer the panel when evidence is mixed?
  - How does hysteresis stop captions flickering between face and panel?
  - What evidence distinguishes the wearer speaking from the visible person speaking, and how could it fail?
  - Why does hiding use a stricter threshold than the possibly-wearer panel label?
  - What did you trade when you picked the operating point?

## Completion Criteria

- [ ] Association v1 implemented with passing EditMode tests covering every row of the decision table
- [ ] Replay sweep run on labelled sessions; operating point chosen by the owner and recorded
- [ ] Wearer speech: confident cases hidden, doubtful cases in the panel labelled possibly-wearer; both thresholds owner-set and recorded; `wearer_hidden` and `real_speech_hidden` measured
- [ ] Outcome categories ready for `m1-evaluation`; `association/decision` events emitted through `IEventSink` and covered by tests
- [ ] Documentation / KB updates done
- [ ] Changes committed on `task/captions-anchoring/task-04-association-v1` with the owner's OK
- [ ] `status.md` updated

## Kill Criteria

- Plan kill criterion 2: no enter threshold keeps the wrong-placement rate at or below the owner's maximum while keeping anchored coverage at or above the owner's minimum on the labelled sessions. Stop: M1 wiring proceeds panel-only; association returns to planning (D10).
- No hide threshold keeps `real_speech_hidden` at or below the owner's maximum (recorded before measuring) while hiding a meaningful share of wearer speech, i.e. the heuristic cues cannot separate wearer from speaker. Stop: M1 disables hiding (wearer-suspected speech goes to the panel with the possibly-wearer label) and self-recognition moves to M2's opt-in enrollment (`voice-continuity`).

## Risks, Open Questions, Decisions Needed

- A/V offset unknown until `audio-capture` `task-05-audio-recording-and-av-sync` — provisional: tolerance window from that measurement's tail, recorded with its source.
- Visual activity "unknown" too often (profile faces, low light) — provisional: unknown → `low_confidence` → panel; count how often.
- Labels themselves may be imprecise at turn boundaries — provisional: ignore outcomes within a small boundary margin (owner-set), reported separately.
- Decisions needed from the owner: the wearer hide and suspect thresholds and the maximum acceptable `real_speech_hidden` rate (before step 6); wrong-placement maximum and coverage minimum (before step 6); operating point (step 6). The wearer policy itself is decided (roadmap D17, 2026-12-24).

## Conflict Avoidance Notes

- Every file in the File Ownership table is owned only by this task within the plan (ROADMAP convention 10, strict). Association rules are documented in this task's own `association-v1.md`; task-05, the plan's single `TECHNICAL_DESIGN.md` owner, folds a summary into it.
- `AssociationDecision` and `CaptionPlacementInput` (task-03) carry the same `segment_id`/`revision`/`decision_seq`/`final` fields without referencing each other; task-05 owns the mapping between them.
- KB index rows added by `check-kb-index` are mechanical bookkeeping.
