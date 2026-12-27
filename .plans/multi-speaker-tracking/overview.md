# Plan: Multi-speaker tracking: two or three faces, stable IDs, per-person activity

**Status**: not-started
**Type**: technical
**Created**: 2026-12-24
**Target Date**: none
**Issue**: none
**Base branch**: master
**Plan branch**: plan/multi-speaker-tracking
**Unattended**: not checked
**Roadmap**: [ROADMAP](../ROADMAP.md) — milestone M2 (room mode, 2–3 speakers)
**Detail level**: outline — no task files yet; detail with create-plan when the dependencies below have finished (see ROADMAP section 9).

<!-- Outline plan. Per-task status will live in status.md files once create-plan
     details this plan; the tables below carry no status. -->

## Outcome

**Before**: M1 tracks faces with a multi-face-capable tracker but is tuned and measured for one speaker. With two or three people in view, nobody has measured whether Face Landmarker keeps up, whether track IDs survive people crossing, turning away or briefly leaving, or whether per-person visual activity stays separate. Association v1 simply abstains when more than one confirmed face is visible.
**After**: The app keeps a stable, session-local track per visible person (two or three), survives crossings and short exits without identifying anyone, produces a separate visual-activity signal per track, and its tracking quality on scripted multi-speaker sessions is measured.
**Measure**: ID switches, track fragmentations and re-entry outcomes per scripted session (from `vision/track` events joined with `labels.csv` through the M2 speaker-to-track mapping), per-face result rate with 2 and 3 faces under the full M1 load on the S25, and per-track visual activity separation (speaking vs silent windows per labelled person). Read in `docs/measurements/multi-speaker-tracking-{date}.md`.
**Hypothesis**: The M1 tracker plus a motion-and-geometry re-entry stage, without any face recognition, keeps IDs stable enough in turn-taking conversation for association to work per person, because conversation partners move slowly and rarely swap places.

## Objective

Extend the M1 vision pipeline from one speaker to two or three: measure multi-face throughput, harden the tracker against crossings and short exits, define the multi-speaker label-to-track mapping used for scoring, and deliver per-track visual activity that association v2 can compare across people.

## Scope

### In Scope
- Multi-face throughput measurement (Face Landmarker `numFaces` > 1) alongside the stereo render and the M1 pipeline
- Tracker v2: assignment with crossing handling, lifecycle tuned for several tracks, re-entry within a short window using position, size and motion continuity only
- The M2 speaker-to-track mapping rule and the consented person-to-face annotation it needs, as session-format amendments owned by this plan (task-02) and implemented once in the shared mapping function; `m2-evaluation` consumes them
- The `labels.csv` additive-columns rule (session-format amendment, task-02), referenced by `m2-evaluation` (condition tags) and `focus-mode` (intended target)
- Per-track visual activity at scale (cost and separation with several faces)
- A replay suite of scripted multi-speaker sessions (consenting participants) with canonical labels

### Out of Scope
- Face recognition, face embeddings or any identity across sessions — product rule and privacy (constraint 3); SCS never identifies people (ROADMAP section 1) and captions stay anonymous: no names and no profiles of other people (owner decision 2026-12-24)
- Fusion and attribution decisions — `association-v2`
- Voice-based continuity — `voice-continuity`
- More than three simultaneous speakers — beyond the M2 target; revisit after the demo
- Caption layout for several speakers — `caption-ux-room`

## Kill Criteria (provisional)

- If, with three faces, the landmarker plus tracker cannot sustain the per-face result rate the owner sets before measuring (recorded in the throughput block) on the S25 under the full M1 load, the plan limits full landmarks to two faces and runs detection-only for others; if two faces also fail, stop and revisit (NPU track or a lighter model, D8).
- If, after tracker v2, ID switches per scripted crossing session stay above the owner-set threshold recorded before measuring, M2 association treats crossings as abstain windows and the re-entry stage is cut.
- If per-track visual activity cannot separate the labelled speaker from silent visible people better than the M1 single-face operating point (relative comparison on the same metric), association v2 cannot rely on it per person: stop and decide with the owner.

## Verification Strategy (provisional)

- Throughput with 2 and 3 faces → device run under the full M1 pipeline (rung 4), recorded per constraint 2; vision risk area gets the owner's on-device check (rung 5)
- Tracker v2 behaviour → EditMode tests on synthetic trajectories (crossings, exits, re-entries) and PlayMode replay of annotated multi-speaker sessions (rung 3)
- M2 mapping rule → EditMode tests (C#) and pytest (Python, reported separately per convention 15) on the same synthetic cases
- Per-track activity separation → replay evaluation against labelled sessions (rung 3) plus Python scoring (pytest reported separately)
- Fresh reviewer: pending (this plan is reviewed when create-plan details it)

## Outline blocks

| Proposed task path | Title | Scope | Depends on | Likely to change because… |
|---|---|---|---|---|
| `task-01-multi-face-throughput` | Multi-face throughput on the S25 | Raise Face Landmarker's face count, run 1, 2 and 3 real or monitor-displayed faces (consenting) through the device pipeline with the full M1 load, and measure per-face result rate, latency from capture and frame-time impact. Ends with a measurement record and an owner-set per-face rate target for the rest of the plan. Concept: how per-face cost scales and where the CPU/GPU time goes. | `vision-face-tracking` `task-02-face-landmarker-bridge`; `captions-anchoring` `task-05-m1-pipeline-wiring`; `m1-evaluation` `task-02-perf-thermal-capture` | M1 vision throughput and D8 may already force detection-only fallback or downscaling |
| `task-02-multi-speaker-replay-suite` | Scripted multi-speaker sessions, visual ground truth and the M2 mapping rule | Write scripts for 2–3 consenting speakers (turn taking, interruptions, crossings, one person leaving and returning), record them, and label them in `labels.csv`. Overlap alone cannot tell which of two continuously visible faces is `p1`, so this block adds a consented person-to-face annotation, `person_faces.csv` (`speaker` pN ↔ face track ids per interval, produced by an annotation tool over the `faces` track and reviewed by the owner), and amends the shared mapping (`scs_eval.sessions.labels.map_speakers_to_tracks` / `LabelsFile.MapSpeakersToTracks`) to use it, keeping `unmapped` for ambiguous parts. It also defines the additive-columns rule for `labels.csv` (optional extra columns stay within `labels-v1`, readers ignore unknown columns, known columns never change meaning). Both changes go through the session-format change protocol (the contract is owned by `timebase-replay`; after merge, its KB doc). Ends with replayable sessions and passing C# and Python mapping tests on synthetic and annotated cases. Concept: ground truth for multi-target tracking. | `timebase-replay` `phase-3/task-04-session-format`, `phase-4/task-07-session-recorder`; `vision-face-tracking` `task-03-session-face-annotation` | The M1 mapping implementation and margin constant may already cover parts of this |
| `task-03-tracker-v2-crossings` | Tracker v2: assignment through crossings | Replace or extend greedy assignment with global assignment (Hungarian) on a cost that combines IoU, centre distance and predicted motion; add gating so two crossing faces do not swap IDs; tune lifecycle for several tracks. Ends with EditMode tests on synthetic crossings and PlayMode replay counts of ID switches. Concept: data association and the assignment problem. | task-02; `vision-face-tracking` `task-04-face-tracker` | M1 tracker results (ID switches, coasting defaults) decide how much must change |
| `task-04-re-entry-without-identity` | Re-entry within a short window, without identity | When a confirmed track is lost and a new face appears soon after near the predicted exit or entry region with compatible size and motion, resume the old session-local ID; otherwise start a new one. No face recognition, no embeddings, nothing kept after the session. Ends with tests on synthetic exits and replayed sessions where a person leaves and returns. Concept: track re-identification using geometry and time only, and its limits. | task-03 | Real exit/return patterns in the replay suite may show the window is useless or harmful |
| `task-05-per-track-activity-at-scale` | Per-track visual activity with several faces | Run the M1 visual-activity estimator per track for 2–3 faces, check cost and that activity stays per person (no bleed when faces are close or small), emit `vision/activity` per track, and measure separation against labels. Ends with a replay evaluation and a device run; feeds `association-v2`. Concept: per-target feature extraction and its failure modes (profile faces, occlusion). | task-01, task-03; `vision-face-tracking` `task-05-visual-speech-activity` | The M1 activity operating point and the unknown-state rules |

## Concepts the owner will learn

- Multiple object tracking: keeping identities of several targets over time — [Multiple object tracking](https://en.wikipedia.org/wiki/Multiple_object_tracking), [SORT (arXiv 1602.00763)](https://arxiv.org/abs/1602.00763)
- Assignment with the Hungarian algorithm — [Hungarian algorithm](https://en.wikipedia.org/wiki/Hungarian_algorithm)
- Motion models and gating with a Kalman filter — [Kalman filter](https://en.wikipedia.org/wiki/Kalman_filter)
- Association by low-score detections and overlap (ByteTrack) — [ByteTrack (arXiv 2110.06864)](https://arxiv.org/abs/2110.06864)
- Overlap measures for boxes — [Jaccard index (IoU)](https://en.wikipedia.org/wiki/Jaccard_index)

## Key decisions

- D8 (face pipeline) — inherited; task-01 may force detection-only for non-primary faces
- **D-multi-speaker-tracking-1: M2 speaker-to-track mapping rule.** The M1 rule maps each labelled interval to the confirmed track with the greatest confirmed share, with a margin, else `unmapped`; it cannot separate two continuously visible faces. Options for M2: person-to-face annotation (`person_faces.csv`) as the primary source with the M1 rule as fallback vs annotation only. Decided in task-02 with the owner, implemented once in the shared mapping function (convention 3); `m2-evaluation` `task-02` consumes it and does not define its own rule.
- **D-multi-speaker-tracking-4: `labels.csv` additive columns.** Optional additive columns within `labels-v1` (readers ignore unknown columns) vs a `labels-v2` version bump. Provisional: additive within v1. Decided in task-02; `m2-evaluation` and `focus-mode` reference it.
- **D-multi-speaker-tracking-2: re-entry policy.** Options: no re-entry (new ID on every return) vs geometry-and-time re-entry within a short window. Decided in task-04 from replay results; face recognition is not an option.
- **D-multi-speaker-tracking-3: face budget.** Full landmarks for up to N faces, detection-only beyond — set in task-01 from measurements.

## Dependencies

- `foundations`, `timebase-replay`, `vision-face-tracking`, `captions-anchoring`, `m1-evaluation` merged (M1 done), in particular `vision-face-tracking` `task-04-face-tracker` and `task-05-visual-speech-activity`, `captions-anchoring` `task-05-m1-pipeline-wiring`, `m1-evaluation` `task-03-m1-acceptance` results
- Runs before or beside `voice-continuity`; both feed `association-v2`

## Contracts

- Consumes `vision-face-tracking/contracts/face-observations.md` (by then the merged KB doc and code), `timebase-replay/contracts/session-format.md` (labels, mapping), `timebase-replay/contracts/pipeline-events.md` (`vision/track`, `vision/activity`)
- Produces (via the session-format change protocol; the contract is owned by `timebase-replay`, after merge its KB doc `docs/ai-knowledge/architecture/session-format.md`): the M2 speaker-to-track mapping rule, the consented `person_faces.csv` annotation track, and the `labels.csv` additive-columns rule; possibly additive `vision/track` keys (for example `reentered_from`) via the pipeline-events change protocol
- Consumed by: `association-v2` (mapping for evaluation), `m2-evaluation` `task-02` (mapping, annotation, additive columns), `focus-mode` (additive columns)

## Key Files (expected)

| File/Directory | Relevance |
|---|---|
| `SCS-Unity-Project/Assets/SCS/Core/Vision/FaceTracker.cs` and siblings | Tracker v2 (assignment, gating, re-entry) |
| `SCS-Unity-Project/Assets/SCS/Core/Vision/VisualActivityEstimator.cs` | Per-track activity at scale |
| `SCS-Unity-Project/Assets/SCS/Core/Sessions/LabelsFile.cs`, `tools/eval/scs_eval/sessions/labels.py` | Shared mapping function (M2 rule) |
| `SCS-Unity-Project/Assets/Plugins/Android/ScsVision.androidlib/` | Face count setting |
| `docs/measurements/` | Throughput and tracking-quality records |

## Open Questions

- Do conversation partners at room distances give faces large enough for useful landmarks with 3 faces? — provisional: measure in task-01; fall back to detection-only for small faces
- Should crossings be abstain windows by design rather than tracked through? — provisional: track through, and let `association-v2` abstain while two tracks overlap
- Is a non-identity appearance cue (for example colour below the face) acceptable for re-entry? — provisional: no; geometry and time only unless the owner decides otherwise after a privacy review

## Risks

- Throughput collapses with several faces under thermal load — task-01 measures early; face budget decision
- Re-entry causes wrong-person continuity (worse than a new ID) — re-entry is optional and measured; default to new IDs when unsure
- Recording several people needs everyone's consent — recorder consent step; no public recording (D12 applies to M3); the person-to-face annotation is session-local labels (pN), never names, and lives with the recording outside git

## Success Criteria

- [ ] Measured per-face result rate with 2 and 3 faces under full M1 load (constraint 2)
- [ ] ID switches and fragmentations on the scripted suite at or below the owner-set threshold
- [ ] M2 mapping rule and `person_faces.csv` annotation defined through the session-format change protocol, implemented once, tested in C# and Python
- [ ] `labels.csv` additive-columns rule recorded in the session-format contract/KB doc
- [ ] Per-track visual activity separates speaking from silent visible people on labelled sessions
- [ ] All tests pass; KB docs updated

## References

- **Related plans**: [vision-face-tracking](../vision-face-tracking/overview.md), [captions-anchoring](../captions-anchoring/overview.md), [voice-continuity](../voice-continuity/overview.md), [association-v2](../association-v2/overview.md)
- **Design**: [TECHNICAL_DESIGN](../../TECHNICAL_DESIGN.md#vision-and-speaker-association), [ROADMAP](../ROADMAP.md)
- Links checked 2026-12-24
