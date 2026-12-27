# Plan: Association v2: attributing turns among two or three speakers, with abstain

**Status**: not-started
**Type**: product
**Created**: 2026-12-24
**Target Date**: none
**Issue**: none
**Base branch**: master
**Plan branch**: plan/association-v2
**Unattended**: not checked
**Roadmap**: [ROADMAP](../ROADMAP.md) — milestone M2 (room mode, 2–3 speakers)
**Detail level**: outline — no task files yet; detail with create-plan when the dependencies below have finished (see ROADMAP section 9).

<!-- Outline plan. Per-task status will live in status.md files once create-plan
     details this plan; the tables below carry no status. -->

## Outcome

**Before**: Association v1 (`captions-anchoring` `task-04-association-v1`) decides anchor-or-panel for one visible speaker and abstains whenever more than one confirmed face is visible (`multiple_faces`). Room conversation with two or three people therefore lands almost entirely in the panel.
**After**: Each ASR segment is attributed to one of several visible tracks, or to the panel with a reason (unknown, off-screen, wearer, overlap, low confidence), using timing, per-track visual activity, track confidence and the voice-continuity cue, with wrong-person attributions measured separately from transcription errors.
**Measure**: The placement outcomes per final segment (correct anchor, wrong anchor, wearer anchored, correct abstain, missed anchor, plus `wearer_hidden` (correct) and `real_speech_hidden` (error) from owner decision D17; same categories as M1) on scripted 2–3 speaker sessions, the wrong-person rate at the owner's chosen coverage, and a precision/coverage curve; overlap handling outcomes. Read in `docs/measurements/association-v2-{date}.md` and in `m2-evaluation`.
**Hypothesis**: Comparing evidence across candidates (who is visibly speaking, whether the voice changed) and abstaining when the best candidate is not clearly ahead keeps wrong-person captions rare while anchoring most clear turns.

## Objective

Use M1's measured error patterns to choose the M2 association approach (D10), build multi-candidate evidence and a calibrated fusion with explicit abstain, define the overlap policy, and add safeguards against switching captions to the wrong person.

## Scope

### In Scope
- Error analysis of M1 placement outcomes (what went wrong and why)
- Multi-candidate evidence per segment: per-track visual activity overlap, track confidence and visibility, voice-continuity cue, wearer-voice indicators
- Fusion model (D10) with calibrated confidence and abstain thresholds chosen on a precision/coverage curve
- Overlapping speech policy
- Safeguards: hysteresis across speakers, minimum dwell, rules for partial-to-final changes
- The correction hook (a dev-mode tuning and evaluation tool, owner decision D19): `ICorrectionSink` interface and the `caption/correction` and `caption/dismiss` event schema (added through the pipeline-events change protocol, owned by this plan), tested with injected corrections; `caption-ux-room` implements the UI side and calls the hook
- Additive `association/decision` reason values and keys

### Out of Scope
- Speaker names or identities — captions stay anonymous (owner decision 2026-12-24): tracks are positional (p1, p2, …), never named; the wearer's own opt-in voice profile (D17, `voice-continuity`) is the only stored profile
- Head-aim target selection — `focus-mode` (M3)
- Source separation — later research
- Rendering several captions — `caption-ux-room`
- Learning from corrections online — later. Corrections are a dev-mode tuning and evaluation tool (owner decision D19), not a user feature; they are logged for offline analysis only

## Kill Criteria (provisional)

- If, on the scripted 2–3 speaker sessions, the wrong-person rate stays above the owner-set maximum at every coverage the owner accepts (both recorded before measuring), M2 ships panel-heavy (anchoring only very clear turns) and the owner decides whether M2 is met.
- If the chosen fusion does not beat extended v1 rules on the same sessions and metric (relative comparison), keep the rules (D10 resolved as rule-based).
- If labelled multi-speaker sessions cannot be mapped to tracks for at least an owner-set share of intervals (too many `unmapped`), evaluation is not trustworthy: stop and fix the data (tracking or labels) first.

## Verification Strategy (provisional)

- Engine logic → EditMode tests on scripted multi-candidate timelines (rung 2)
- Fusion and thresholds → replay of labelled sessions through `M1ReplayRunner`-style runs (rung 3) and Python scoring (pytest reported separately, convention 15)
- Overlap and safeguards → targeted scripted sessions with overlapping speech and crossings
- Live behaviour → device room sessions with consenting participants (rung 4) and the owner's judgement (rung 5); speaker attribution is a risk area: both reviews plus re-review, no waiver
- Fresh reviewer: pending (this plan is reviewed when create-plan details it)

## Outline blocks

| Proposed task path | Title | Scope | Depends on | Likely to change because… |
|---|---|---|---|---|
| `task-01-m1-error-analysis` | What went wrong in M1 | Replay M1's labelled sessions and the new multi-speaker suite through the M1 pipeline, break placement outcomes down by cause (wearer speech, face inactive while speaking, track loss, timing offset, multiple faces), and write the analysis that drives D10. Ends with a script that regenerates the breakdown from events and labels (pytest) and a short report. Concept: error analysis before modelling. | `m1-evaluation` `task-03-m1-acceptance`; `multi-speaker-tracking` `task-02-multi-speaker-replay-suite` | Whatever M1 actually measured |
| `task-02-multi-candidate-evidence` | Evidence for every candidate | Engine-free `CandidateEvidence` per segment and visible track: activity overlap within the segment's capture-time window (A/V tolerance from `audio-capture` `task-05-audio-recording-and-av-sync`), track state and confidence, visibility share, voice-cue agreement through `IVoiceCueSource` (turn change always; cluster continuity only when the embedding cue exists), wearer indicators. Ends with EditMode tests on scripted timelines with 2–3 candidates, including the heuristics-only cue and a missing cue. Concept: feature design for a selective decision. | task-01; `multi-speaker-tracking` `task-05-per-track-activity-at-scale`; `voice-continuity` `task-01-voice-cue-contract-and-baseline` and `task-05-voice-cue-integration` (works with the heuristics-only cue) | Which cues exist and are reliable; D11 decides whether cluster continuity exists |
| `task-03-fusion-and-abstain` | Fusion model and abstain (D10) | Choose between extended rules and a probabilistic model (for example logistic regression or naive Bayes over the evidence, fitted offline on labelled sessions, coefficients as versioned settings), calibrate confidence, and pick enter/stay thresholds on a precision/coverage curve with the owner. Ends with tests, a fitted-settings file with provenance, and a replay comparison against extended rules. Concept: calibration and selective prediction. | task-02 | D10 outcome; size of the labelled set |
| `task-04-overlap-policy` | Overlapping speech | Define what is shown when labelled or detected speech overlaps (both visible speakers active, or activity on several tracks within one segment): panel with an "overlapping" reason, or attribution only when one candidate clearly dominates. Ends with scripted overlap sessions, tests and replay outcomes. Concept: honest uncertainty display. | task-03 | How often overlap occurs in real room sessions |
| `task-05-switch-safeguards` | Wrong-person safeguards and the correction hook | Cross-speaker hysteresis, minimum dwell before a caption moves to another person, rules for when a partial's placement may change and when a final's never does; define `ICorrectionSink` (dismiss, reassign to a track or the panel) in `SCS.Core` and the `caption/correction` / `caption/dismiss` event schema through the pipeline-events change protocol (table rows plus Change Log), with the association-side handling and EditMode tests driven by injected corrections; plan contract `contracts/correction-hook.md`. Ends with tests, a device room session (rung 4) and the owner's rung-5 check. Concept: stability vs responsiveness in decision systems. | task-03, task-04 | Live behaviour on device |

## Concepts the owner will learn

- Selective prediction (abstaining) — [Selective classification for deep neural networks (arXiv 1705.08500)](https://arxiv.org/abs/1705.08500)
- Probability calibration — [scikit-learn: probability calibration](https://scikit-learn.org/stable/modules/calibration.html)
- Combining evidence with Bayes' rule and logistic models — [Bayes' theorem](https://en.wikipedia.org/wiki/Bayes%27_theorem), [Logistic regression](https://en.wikipedia.org/wiki/Logistic_regression)
- Active speaker detection as a research field (for context; no model adopted by default) — [AVA-ActiveSpeaker (arXiv 1901.01342)](https://arxiv.org/abs/1901.01342), [Light-ASD](https://github.com/Junhua-Liao/Light-ASD)
- Hysteresis for stable decisions — [Hysteresis](https://en.wikipedia.org/wiki/Hysteresis)

## Key decisions

- **D10** (roadmap): association approach for M2 — decided in task-03 from task-01's analysis
- **D-association-v2-1: overlap display policy** — task-04, with the owner
- **D-association-v2-2: learned active-speaker model** (for example Light-ASD or LR-ASD, both MIT code per their GitHub repositories, checked 2026-12-24) — not adopted by default; consider only if per-track activity is the bottleneck and a mobile export plus phone timing exist (none published per RESEARCH); would need its own benchmark block and license record

## Dependencies

- M1 done (`captions-anchoring` `task-04-association-v1`, `task-05-m1-pipeline-wiring`; `m1-evaluation`)
- `multi-speaker-tracking` (tracks, per-track activity, the M2 mapping rule from `task-02-multi-speaker-replay-suite`), `voice-continuity` (the voice-cue contract and heuristics-only cue; the embedding cue is optional and D11-dependent)
- Not dependent on `caption-ux-room`: that plan consumes the decisions and implements the UI side of the correction hook defined here

## Contracts

- Consumes: `timebase-replay/contracts/pipeline-events.md` (by then the merged KB doc), recognizer events, face observations, the voice cue interface
- Produces: additive `association/decision` reasons (for example `overlap`, `voice_mismatch`, `ambiguous_candidates`) and keys (for example `candidate_count`, `runner_up_margin`) via the change protocol; the `ICorrectionSink` hook and `caption/correction` / `caption/dismiss` event schema (pipeline-events change protocol, owned here; plan contract `contracts/correction-hook.md`), consumed by `caption-ux-room`

## Key Files (expected)

| File/Directory | Relevance |
|---|---|
| `SCS-Unity-Project/Assets/SCS/Core/Association/` | v2 engine alongside v1 (v1 kept for the single-speaker path and regression) |
| `tools/eval/scs_eval/` | Error analysis, fitting and scoring scripts |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Association/` | Scripted multi-candidate tests |
| `docs/measurements/` | Replay and live results |

## Open Questions

- Is the labelled set large enough to fit a model without overfitting? — provisional: keep the model tiny (few coefficients), hold out sessions, and prefer rules if the gain is not clear
- Should off-screen speech (labelled `offscreen`) ever be attributed? — provisional: never; panel with "off-screen" only when there is evidence nobody visible is speaking
- How should the wearer's own speech be shown? — decided (D17, 2026-12-24): hide confident wearer speech (placement `hidden`, reason `wearer`) and send doubtful cases to the panel labelled as possibly the wearer. Multi-speaker fusion carries this forward: the M1 heuristic cues plus, when available, the enrolled-wearer cue from `voice-continuity` `task-06-wearer-voice-enrollment`; thresholds tuned so `real_speech_hidden` stays under an owner-set rate

## Risks

- Overfitting to scripted sessions — held-out sessions and live room sessions in `m2-evaluation`
- Flicker between speakers — safeguards block, measured jitter
- Missing cues on device (thermal throttling drops vision results) — evidence includes visibility share; abstain when cues are missing

## Success Criteria

- [ ] D10 decided from a written M1 error analysis
- [ ] Wrong-person rate at or below the owner-set maximum at an accepted coverage on scripted 2–3 speaker sessions
- [ ] Overlap policy implemented and measured
- [ ] Safeguards in place; correction hook and event schema defined and tested with injected corrections; live room session judged by the owner
- [ ] All tests pass; KB docs updated

## References

- **Related plans**: [captions-anchoring](../captions-anchoring/overview.md), [multi-speaker-tracking](../multi-speaker-tracking/overview.md), [voice-continuity](../voice-continuity/overview.md), [m1-evaluation](../m1-evaluation/overview.md)
- **Design**: [TECHNICAL_DESIGN](../../TECHNICAL_DESIGN.md#vision-and-speaker-association), [ROADMAP](../ROADMAP.md)
- Links checked 2026-12-24
