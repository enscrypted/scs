# Task: Visual speech activity per track

**Plan**: Vision: faces in Eye frames, tracking, and visual speech activity (vision-face-tracking)
**Phase**: —
**Task ID (phase-local)**: task-05
**Task Path**: task-05-visual-speech-activity
**Depends On**: task-02-face-landmarker-bridge, task-04-face-tracker
**Issue**: none
**Milestone**: [M1 one speaker, quiet room](../../ROADMAP.md#1-product-goal-and-milestones)
**Verification rung required**: 3 (replay evaluation against hand-labelled clips); 4 for the optional HUD check on device
**Revisit before executing**: ⚠ task-02 measurements (which signals — `jawOpen` and other mouth blendshapes, lip landmarks — are available, and at what result rate); task-04 replay counts (track stability); the canonical `labels.csv` schema as frozen in `timebase-replay` `phase-3/task-04-session-format`

What may change: which mouth signal is primary; window lengths (they must span several results at the measured rate); whether blendshapes are enabled at all on device.

## Objective

Compute, for each face track, a visual speech activity score in 0..1 with a confidence and an explicit **unknown** state, from mouth motion over a short window of capture time; evaluate it against hand-labelled scripted clips and choose an operating point.

## Why it matters

Association v1 (`captions-anchoring` `task-04-association-v1`) anchors a caption to a face only when audio speech and that face's visual activity agree; when the audio is active but the visible face is silent (for example the **wearer** speaking — their voice is loudest at the glasses mic), it must abstain. This score is the visual half of that decision and the main defence against the most likely M1 mis-attribution (ROADMAP risk register).

## Concepts you will learn

- **Visual speech activity vs lip reading.** Speaking makes the mouth open and close repeatedly at syllable-like rates; a silent listener's mouth is mostly still (smiles, chewing and nodding are confounders). We detect *whether* a person's mouth is moving like speech, never *what* they say. This is a cue with known failure modes (masks, profile views, distance, low light), not proof.
  Links: [AVA-ActiveSpeaker dataset paper](https://arxiv.org/abs/1901.01342), [Light-ASD (lightweight active speaker detection, paper)](https://arxiv.org/abs/2303.04439)
- **Normalised mouth aperture and blendshapes.** The distance between inner upper and lower lip landmarks, divided by a face-size measure (inter-ocular distance or box height), gives an aperture that does not change when the person walks closer. MediaPipe's `jawOpen` blendshape is a ready-made, model-estimated alternative. We compare both.
  Links: [Face Landmarker overview (blendshapes)](https://ai.google.dev/edge/mediapipe/solutions/vision/face_landmarker)
- **Temporal features on irregular samples.** A single frame says little; speech shows up as variation over a window (standard deviation or energy of the aperture's change, counts of open-close cycles). Because results arrive at uneven times, windows are defined in capture time and features weight samples by time, not by count.
- **ROC curves and operating points.** Sweeping a threshold on the score trades true positives (speaking detected) against false positives (silent marked speaking). The ROC curve shows all trade-offs; the area under it summarises separability. For SCS, false positives cause mis-attribution, so the operating point favours low false positives (abstain is cheaper than a wrong caption).
  Links: [Receiver operating characteristic](https://en.wikipedia.org/wiki/Receiver_operating_characteristic), [NumPy `cumsum` (the building block of a hand-written ROC)](https://numpy.org/doc/stable/reference/generated/numpy.cumsum.html)

## Context

- Inputs: `FaceTrack` (task-04) with its latest observations (landmarks/blendshapes per the frozen `face-observations` contract), fed from an `IFaceResultSource` (live or replay).
- Dependencies: none new. The ROC is computed with NumPy (already in the shared requirements from `timebase-replay` `phase-2/task-03-clock-domain-probe`), so this task does not touch `tools/eval/requirements.txt` or `RESEARCH.md` (both owned by other tasks of this plan; ROADMAP convention 10).
- Debug overlay: the activity bar is drawn by a new `ActivityOverlayLayer` registered with task-02's `FaceOverlayLayers` registry from a dev-only `[RuntimeInitializeOnLoadMethod]` driver; `FaceDebugOverlay.cs` is not edited (conventions 7 and 10).
- Output, consumed by `captions-anchoring` `task-04-association-v1`: per track at a query time t — `activity` 0..1, `confidence` 0..1, `state` (active / inactive / unknown), plus the window it was computed over. Define it in `SCS.Core` and document it in the vision KB doc.
- Unknown conditions (explicit, testable): face box smaller than a minimum normalised height, head yaw beyond a limit (if `head_yaw_deg` is enabled; else eye-corner asymmetry), track coasting or tentative, too few samples in the window.
- Ground truth: scripted sessions with consenting speakers (owner decision: scripted speech plus hand-labelled short clips). Labels use the **one canonical speaking-interval schema** (ROADMAP section 3, convention 3), `labels.csv` in the session directory (outside git), defined in `.plans/timebase-replay/contracts/session-format.md` by `timebase-replay` `phase-3/task-04-session-format`: one row per speaking interval with `speaker` (`p1`, `p2`, … for visible people, `wearer`, `offscreen`), `start_ns`, `end_ns` on the capture timebase, plus optional columns. This task defines no label format of its own. Visible-speaker rows (`p1`, …) are the positives for the person they name; `wearer` and `offscreen` rows are speech that the visible face did **not** produce, so they count as silent (negative) time for every visible track — exactly the case association must abstain on. The mapping from a label's `p1`/`p2` to a track is **not** defined here: this task calls the single M1 mapping rule implemented by `timebase-replay` `phase-3/task-04-session-format` (`scs_eval.sessions.labels.map_speakers_to_tracks(...)` in Python, `LabelsFile.MapSpeakersToTracks(...)` in C#; `p1` = the confirmed track with the greatest overlap with the interval, beyond the named margin constant whose default the owner sets in that task) and is listed as one of its consumers in `.plans/timebase-replay/contracts/session-format.md`. Intervals the rule cannot map are counted as `unmapped` and excluded from the ROC, never guessed by position. Agents never view the clips without the owner's per-case permission; the evaluation script reads `labels.csv` and `faces.jsonl` (text). Labels are read only through the shared readers from `timebase-replay` `phase-3/task-04-session-format`: `LabelsFile` (C#, `SCS.Core`) in replay tests and `scs_eval.sessions.labels` in Python.
- Pipeline events: emit `vision/activity` events through `IEventSink` (data keys `score`, `confidence` per `.plans/timebase-replay/contracts/pipeline-events.md`; one per track per estimator update. A `state` key is **not** emitted by this task: if association needs it in logs, the executor asks the lead/owner to add it to the `pipeline-events` contract (owned by `timebase-replay`) through its change protocol first; this plan never edits that contract.
- Patent note (RESEARCH.md licensing): US 12,266,361 (Netflix, "correlating speech and lip movement"). Per the claim summaries, its independent claims combine model training on media files, lip-movement detection, cross-correlation, and recording a dubbing-sync importance indicator as metadata; live captioning without such metadata appears outside them. That is an unverified reading of summaries, not legal advice; the release decision is D16.
- Execution gates: [ROADMAP section 7](../../ROADMAP.md#7-how-blocks-are-executed-learning-mode). Risk area: speaker attribution — both reviews plus a re-review.

## Before You Start

- [ ] task-02 and task-04 are `complete`/`adapted` with review `passed`/`waived` on the plan branch (merged)
- [ ] This task's `status.md` is not already `in-progress` or `complete`
- [ ] Read task-02's measurement record and task-04's replay counts (⚠ revisit: window lengths must cover several results)
- [ ] At least one scripted session with a hand-labelled clip exists (recorded with `timebase-replay` `phase-4/task-07-session-recorder`, annotated by this plan's task-03, labelled in the canonical `labels.csv`), or the owner agrees to evaluate on synthetic data first and on real labels later
- [ ] Owner records the **minimum separability** for the plan's kill criterion 2 (e.g. a minimum ROC AUC on the labelled clips) and the false-positive ceiling for the operating point in `status.md` **before** step 5

## Scope

**In**: mouth-signal extraction (aperture from landmarks, `jawOpen` and other mouth blendshapes), temporal features over capture-time windows, a simple score (weighted combination or logistic function with hand-set or fitted weights), unknown-state rules, Python evaluation script (ROC, AUC, operating point) against labels, C# tests with synthetic signals, dev overlay layer with an activity bar per track.
**Out**: learned active-speaker models (M2 candidates); audio-visual correlation (association, `captions-anchoring` `task-04-association-v1`); lip reading; multi-speaker overlap handling (M2).

## File Ownership

| File | Action | Notes |
|------|--------|-------|
| `SCS-Unity-Project/Assets/SCS/Core/Vision/MouthSignal.cs` | create | Per-observation aperture/blendshape extraction, normalisation |
| `SCS-Unity-Project/Assets/SCS/Core/Vision/VisualActivityEstimator.cs` | create | Per-track windows, features, score, confidence, state |
| `SCS-Unity-Project/Assets/SCS/Core/Vision/VisualActivitySettings.cs` | create | Window lengths (ns), unknown thresholds, weights, operating point |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Vision/VisualActivityTests.cs` | create | Synthetic open-close cycles, still mouth, smile step, small face → unknown, uneven sampling; `vision/activity` events via `MemoryEventSink` |
| `SCS-Unity-Project/Assets/SCS/Tests/PlayMode/Vision/VisualActivityReplayTests.cs` | create | Replay of an annotated, labelled session; asserts the operating point behaviour |
| `tools/vision/eval_activity.py` | create | Reads `faces.jsonl` + the canonical `labels.csv` (+ exported scores), outputs ROC/AUC/operating-point text report; Standalone script that imports `scs_eval` (from `tools/eval/`) for session reading, `labels.csv` (`scs_eval.sessions.labels`) and track registration (`scs_eval.sessions.tracks`); no private copies. |
| `SCS-Unity-Project/Assets/SCS/Editor/Vision/ActivityScoreExport.cs` | create | Editor batch entry (`-executeMethod SCS.Editor.Vision.ActivityScoreExport.Run -session <dir> -out <file>`): replays `faces.jsonl` through `ReplayFaceObservationSource` → `FaceTracker` → `VisualActivityEstimator` (the real C# code) and writes per-track scores plus track presence intervals as JSONL to a gitignored `artifacts/vision/` path. `SCS.Editor` already references `SCS.Core` (`foundations` `phase-2/task-04-logging-and-session-info`) and `SCS.Replay` (`timebase-replay` `phase-4/task-06-replay-sources`); no asmdef change here |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Vision/ActivityScoreExportTests.cs` | create | Export of a tiny synthetic annotated session produces the expected JSONL rows (schema and values) |
| `SCS-Unity-Project/Assets/SCS/Runtime/Vision/ActivityOverlayLayer.cs` | create | `IFaceOverlayLayer` drawing the activity bar and state per track; registers with `FaceOverlayLayers` from a dev-only `[RuntimeInitializeOnLoadMethod]` driver |
| `docs/ai-knowledge/architecture/visual-speech-activity.md` | create | This task's KB doc: signals, features, unknown rules, output type for association, evaluation procedure, chosen operating point; links to the earlier vision docs |
| `docs/measurements/visual-activity-{YYYY-MM-DD}.md` | create | Evaluation record |
| `TECHNICAL_DESIGN.md` | modify (only if behaviour differs) | "Vision and speaker association" section; this plan's only TECHNICAL_DESIGN owner |

### Do NOT Modify

- `FaceTracker.cs` and its settings (task-04) — read only; a needed tracker change is recorded as an adaptation with the owner's OK
- Contract types — frozen
- `FaceDebugOverlay.cs`, `IFaceOverlayLayer.cs` (task-02), `tools/eval/requirements.txt` (task-03), `RESEARCH.md` (task-02) and the KB docs of tasks 01–04 — consume or link only

## Implementation Steps

### Step 1: Explain the signal and its limits
Show (with a hand-drawn style plot from synthetic data, no real faces) what aperture looks like for speech, silence, a smile and a laugh. State clearly that this is not lip reading, list the failure conditions, and explain why "unknown" is a first-class output. Rejected: thresholding a single frame's aperture (a smile or open-mouth pause looks like speech); a learned ASD model now (no mobile export, adds a dependency before the simple cue is measured).

### Step 2: Mouth signal extraction
Implement `MouthSignal`: inner-lip aperture normalised by inter-ocular distance (from the landmark subset), and `jawOpen` (+ other mouth blendshapes if present). Tests with synthetic landmarks: scaling the face does not change the aperture; missing blendshapes are handled.

### Step 3: Windows, features and unknown rules
Implement capture-time windows per track (ring of recent samples, no allocations), `vision/activity` emission through the injected `IEventSink`, features (time-weighted standard deviation of the signal, mean absolute rate of change, open-close cycle count above a hysteresis band), and the unknown rules. Tests: synthetic open-close at speech-like rates scores high; a still mouth scores low; a step change (smile) does not stay high; a small or coasting face is unknown; uneven sample times give the same result as even ones.

### Step 4: Evaluation pipeline
Scores reach Python through the **Editor batch export** (decided in planning review round 3): `ActivityScoreExport` runs the real C# tracker and estimator over a session's `faces.jsonl` and writes scores and track presence intervals. Explain why the rejected alternative, a Python mirror of the features, is worse here: `faces.jsonl` carries observations but no track ids, so a mirror would also need a Python copy of the tracker, and two implementations drift. Write `eval_activity.py`: read the export and the canonical `labels.csv`, map labels to tracks with `scs_eval.sessions.labels.map_speakers_to_tracks(...)` (the shared M1 rule; `unmapped` intervals counted and excluded; `wearer`/`offscreen` intervals count as silent time for visible tracks), compute ROC and AUC per signal (aperture, `jawOpen`, combined) with NumPy (sort scores, cumulative true/false positive counts; no new dependency), and the operating point meeting the owner's false-positive ceiling.

### Step 5: Evaluate and choose
Run on the labelled clips (text in, text out; no media opened by the agent without permission). Write `docs/measurements/visual-activity-{date}.md`: sessions, conditions (distance, lighting, head angles), sample counts, per-signal AUC, chosen operating point with its true/false positive rates, unknown fraction, model id, all constraint-2 metadata. Compare with the owner's pre-recorded minimum (kill criterion). Set `VisualActivitySettings` defaults from the chosen point.

### Step 6: Replay test and HUD
PlayMode replay test on the labelled session asserting the documented behaviour (e.g. active during most labelled speaking intervals at the chosen point; inactive in labelled silence; unknown when the face is too small). Add `ActivityOverlayLayer` (the activity bar); optional rung-4 check where the owner watches a consenting speaker.

## Testing

- [ ] `VisualActivityTests` (EditMode) and `VisualActivityReplayTests` (PlayMode) pass via `tools/unity/run-tests.sh`, total > 0, failed = 0 (serves "visual activity separation")
- [ ] `eval_activity.py` report produced (`pytest: N passed` for its tests, reported separately from the Unity rungs per ROADMAP convention 15); measurement file complete
- [ ] `ActivityScoreExportTests` pass; `eval_activity.py` reports the count of `unmapped` intervals
- [ ] Test data: synthetic signals; scripted consenting sessions with owner-written labels
- [ ] Existing tests still pass; `pre-commit-check` passes

## Documentation / KB Updates

- [ ] Create `docs/ai-knowledge/architecture/visual-speech-activity.md` (frontmatter `last_updated` from `date`, Context keywords): signals, features, unknown rules, output type for association, evaluation procedure and the chosen operating point; link to the earlier vision docs instead of editing them
- [ ] Update TECHNICAL_DESIGN.md only if the behaviour differs from its "Vision and speaker association" section (it should not)
- [ ] Run `check-kb-index`

## Owner Review Checklist

Check:
- [ ] "Unknown" is produced and tested for small, coasting and profile faces
- [ ] Labels come from the canonical `labels.csv`; wearer speech counts as silence for the visible face
- [ ] Windows are in capture time and span several results at the measured rate
- [ ] The operating point respects your false-positive ceiling
- [ ] The measurement record names conditions and sample counts, no rounded numbers

Questions you should be able to answer:
1. Why can't one frame's mouth opening tell us someone is speaking?
2. Why is a false positive worse than a missed detection for SCS?
3. What does the ROC AUC tell you, and what does it not tell you about the operating point?
4. Which situations should make the estimator say "unknown", and what does association do then?
5. Why is this not lip reading, and why does that distinction matter for privacy and claims?

## Completion Criteria

- [ ] Tests pass (rung 3); evaluation recorded; defaults set from the chosen operating point
- [ ] Output type documented for `captions-anchoring`
- [ ] Documentation / KB updates done
- [ ] Changes committed on `task/vision-face-tracking/task-05-visual-speech-activity`
- [ ] `status.md` updated

## Kill Criteria

- Separability on the labelled clips below the owner's pre-recorded minimum for every signal and combination → plan kill criterion 2: association v1 relies on face presence plus audio only with more abstention; record and raise learned ASD models for M2 planning.

## Risks, Open Questions, Decisions Needed

- Too little labelled data for a reliable ROC — report sample counts and confidence honestly; treat the operating point as provisional until M1 evaluation adds sessions.
- Smiling, laughing, chewing and nodding confound mouth motion — include them in scripted sessions where possible and in synthetic tests.
- Blendshapes may be disabled on device for cost (task-02) — the landmark aperture path must work alone.
- Decision needed: minimum separability and false-positive ceiling (owner, before step 5); feature export approach (step 4).

## Conflict Avoidance Notes

- Strict ownership within this flat plan (convention 10): no file in this table is modified by another task of the plan. The overlay is extended by adding `ActivityOverlayLayer` through task-02's registry; no shared requirements or RESEARCH.md edit is needed because the ROC uses NumPy.
- `captions-anchoring` `task-04-association-v1` consumes this task's output type and the same `labels.csv`; it runs after this plan has merged.
