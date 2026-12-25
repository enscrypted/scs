# Plan: Focus mode: caption the one person the wearer is looking at

**Status**: not-started
**Type**: product
**Created**: 2026-12-24
**Target Date**: none
**Issue**: none
**Base branch**: master
**Plan branch**: plan/focus-mode
**Unattended**: not checked
**Roadmap**: [ROADMAP](../ROADMAP.md) — milestone M3 (focus/demo mode, loud hall)
**Detail level**: outline — no task files yet; detail with create-plan when the dependencies below have finished (see ROADMAP section 9).

## Outcome

**Before**: Room mode (M2) treats every visible speaker as equally important. In a crowded hall it would anchor or panel everyone's speech, and the wearer has no way to say "this is the person I am talking to".
**After**: The wearer looks at one person roughly two feet away; SCS locks onto that face track, captions that person's speech beside them, keeps other speech out of the anchored caption (speech confidently classified as non-target may be suppressed, per setting; anything uncertain goes to the stable panel), and says clearly when the target is lost.
**Measure**: On replayed and live focus sessions: target-selection accuracy (locked track = the person the wearer intends, from labels), false-lock and lock-switch counts, lost-target recovery time distribution, and wrong placements caused by non-target speech, reported per AGENTS.md constraint 2 by the `m2-evaluation` tooling extended in this plan.
**Hypothesis**: Head aim plus face size (proximity) plus track stability selects the intended speaker reliably at conversational distance, and an explicit focus prior lets association keep bystander speech out of the target's caption without claiming the target spoke when vision disagrees.

## Objective

Add an explicit focus mode on top of M2's multi-speaker tracking and association: target selection with hysteresis, a focus prior in association, lock/lost-target UX, and an evaluation of selection and leakage. Head aim is a **selection cue**, never proof that the aimed-at person produced the audio (TECHNICAL_DESIGN, convention mode).

## Scope

### In Scope
- Engine-free target selection from tracks and camera geometry (the aim axis is the Eye camera's optical axis expressed in head space via the camera extrinsics), with dwell/hysteresis
- A focus prior in the M2 association scorer (target favoured, abstain kept)
- Lock indicator, lock/unlock interaction, lost-target and reacquire behaviour, near-field caption placement (about two feet)
- Room ↔ focus mode switch in the M2 settings model
- Evaluation of selection accuracy, false locks, recovery and non-target leakage, in quiet rooms first and then on the `noisy-audio` rig, including the head-aim hall runs (which `noisy-audio` does not do)

### Out of Scope
- Acoustic enhancement or denoising — `noisy-audio` owns it; focus mode only consumes whatever audio path that plan selects
- Identifying people (names, re-identification across sessions) — not a product goal; biometric terms (D11)
- Eye tracking — the One Pro + Eye exposes no eye tracking (RESEARCH); head aim only
- Targets outside the camera view — they belong in the stable panel (TECHNICAL_DESIGN)

## Kill Criteria (provisional)

- If target-selection accuracy on labelled focus sessions stays below an owner-set threshold (recorded before measuring) after the hysteresis and proximity tuning in `task-01-target-selection`, head-aim selection is not good enough: stop and choose with the owner between an explicit manual lock (controller tap on the face) and dropping automatic selection.
- If the focus prior raises the wrong-placement rate (non-target words anchored to the target) above room mode's rate on the same sessions, the prior is harmful: revert to room-mode association and keep only the visual lock indicator.
- If the M2 tracker cannot hold one track ID on a face at about two feet for the owner-set dwell time (ID switches measured in `m2-evaluation`), focus mode waits for tracker fixes in `multi-speaker-tracking`.

## Verification Strategy (provisional)

- Target selection logic → EditMode tests with synthetic tracks and poses (rung 2); replay of labelled focus sessions through `M1ReplayRunner`-style runs extended in `m2-evaluation` (rung 3)
- Focus prior in association → EditMode scoring tests and replay outcome counts (rung 2–3)
- Lock/lost-target UX and near-field placement → PlayMode layout tests (rung 3), device run (rung 4), owner readability and comfort check at about two feet (rung 5)
- Selection accuracy, false locks, recovery time, leakage → `scs_eval` metrics (pytest reported separately, convention 15) on replayed sessions; live sessions in pipeline mode (convention 13)
- Risk areas (speaker attribution, frame budget) → both reviews plus re-review; real device pass
- Outline reviewed 2026-12-24 (fresh-context Claude reviewer and Codex); findings applied. Full fresh-reviewer pass when this plan is detailed with create-plan

## Outline blocks

| Proposed task path | Title | Scope | Depends on | Likely to change because… |
|---|---|---|---|---|
| `task-01-target-selection` | Target selection with hysteresis | An engine-free `FocusTargetSelector` in `SCS.Core` scores each confirmed face track by angular distance from the aim axis, apparent face size as a proximity proxy, and track confidence, then locks with a dwell time and releases with hysteresis so the lock does not flicker. The Eye camera is fixed to the head, so the aim axis comes from the camera intrinsics and extrinsics through `ICameraGeometryProvider` (`captions-anchoring` `task-01-camera-geometry`), and the angle of a face from that axis follows directly from its image position; head pose adds nothing to the axis itself and is used only to keep the lock steady across fast head turns (world-space track positions from `captions-anchoring` `task-02-face-to-world-anchoring`). Ends with EditMode tests on synthetic tracks (crossing faces, a nearer face entering, head sweeps) and a HUD line showing the locked track. Concept: head-gaze selection, camera extrinsics, and hysteresis. | `multi-speaker-tracking` (tracker v2, merged); `captions-anchoring` `task-01-camera-geometry`, `task-02-face-to-world-anchoring` | Tracker v2's ID stability and confidence model; whether proximity from face size is usable at two feet (depth prior from `captions-anchoring` `task-02-face-to-world-anchoring`) |
| `task-02-focus-association-prior` | Focus prior in association | Extends the M2 association scorer (`association-v2`) with a focus prior: speech whose timing and visual activity agree with the locked track is anchored to it; speech confidently attributed to a non-target (another visible track's activity agrees and the target's does not) goes to the panel or, if the owner setting says so, is suppressed; ambiguous or uncertain speech is never suppressed and always goes to the stable panel (product rule: abstain rather than mis-attribute or silently drop); the wearer-voice rule and abstain are unchanged. Emits `association/decision` with an additive reason value (for example `focus_target`, via the `pipeline-events` contract change protocol). Ends with EditMode scoring tests and replayed outcome counts showing leakage. Concept: priors in evidence fusion and why a prior must never override contradicting evidence. | `task-01-target-selection`; `association-v2` (merged) | The shape of association v2's scorer (D10) |
| `task-03-focus-ux-and-lost-target` | Lock indicator, lost target and near-field placement | A subtle lock indicator on the target, lock/unlock (dwell or a controller tap, chosen with the owner), lost-target behaviour (target leaves the view or is occluded → panel with an honest "target lost" state, reacquire rules), and caption placement tuned for about two feet (vergence and comfort at near distance). Ends with PlayMode layout tests, a device run and an owner comfort check. Concept: near-field rendering comfort in optical see-through displays. | `task-01-target-selection`; `caption-ux-room` (merged) | Caption-ux-room's layout and settings model; owner comfort findings |
| `task-04-mode-switch-and-settings` | Room ↔ focus switch | A focus-mode setting in the M2 settings model, a quick switch reachable while wearing the glasses, persistence, an `app/mode` event (additive) and HUD state; mode changes never drop the transcript. Ends with EditMode tests for the settings model and a device run switching modes mid-conversation. Concept: mode design for wearable UIs. | `task-02-focus-association-prior`, `task-03-focus-ux-and-lost-target` | Which input methods caption-ux-room settles on |
| `task-05-focus-evaluation` | Focus evaluation | Labelled focus sessions (consenting speakers; the wearer looks at one person while others talk), metrics for selection accuracy, false locks, lock switches, recovery time distribution and non-target leakage, first in a quiet room and then with the `noisy-audio` rig's playback, including the head-aim hall runs (head aim plus the forward-pickup result from `noisy-audio` `phase-2/task-04-forward-pickup-measurement`); results in `docs/measurements/focus-mode-{date}.md`. The intended target is an additive `labels.csv` column under the additive-column rule that `multi-speaker-tracking` `task-02` defines (readers ignore unknown columns, `labels-v1` unchanged). Ends with a report whose metadata satisfies constraint 2. Concept: evaluating a selection system (precision of the lock vs coverage). | `task-04-mode-switch-and-settings`; `m2-evaluation` (merged); `noisy-audio` (merged: rig protocol, chosen input path, hall evidence) | m2-evaluation's metric code; noisy-audio's chosen input path |

## Concepts the owner will learn

- Head-gaze targeting and dwell selection — [Microsoft mixed reality: gaze and commit](https://learn.microsoft.com/en-us/windows/mixed-reality/design/gaze-and-commit)
- Hysteresis for stable switching — [Hysteresis (Wikipedia)](https://en.wikipedia.org/wiki/Hysteresis)
- Priors versus evidence in fusion — revisit the association v1/v2 KB docs (`docs/ai-knowledge/architecture/association-v1.md` from `captions-anchoring` `task-04-association-v1`)

## Key decisions

- **D10** (roadmap): association approach for M2 — focus mode builds on whatever it settles.
- **D-focus-mode-1**: what happens to speech confidently classified as non-target in focus mode — options: stable panel with "other speaker", suppressed, owner toggle. Uncertain speech always goes to the panel whatever the choice. Decided in `task-02-focus-association-prior` with the owner, provisional: panel, with suppression as an owner toggle.
- **D-focus-mode-2**: lock interaction — automatic dwell only, controller tap to lock, or both. Decided in `task-03-focus-ux-and-lost-target`, provisional: automatic dwell with tap override.
- **D-focus-mode-3**: "intended target" ground truth — provisional: an additive `labels.csv` column (for example `intended_target`), following the additive-column rule defined by `multi-speaker-tracking` `task-02` through the `session-format` change protocol; a separate annotation file only if that rule is rejected.

## Dependencies

- Merged before detailing: `multi-speaker-tracking`, `association-v2`, `caption-ux-room`, `m2-evaluation` (the whole M2 set)
- M1 interfaces used: `ICameraGeometryProvider` and the pinhole model (`captions-anchoring` `task-01-camera-geometry`), `FaceAnchorEstimator` (`captions-anchoring` `task-02-face-to-world-anchoring`), `FaceTracker` and `IFaceResultSource` (`vision-face-tracking` `task-04-face-tracker`, `task-02-face-landmarker-bridge`), `AssociationDecision` (`captions-anchoring` `task-04-association-v1`), `SourceModeGate`/`AppStateHost` (conventions 13, 8)
- `noisy-audio` must be merged before `task-05-focus-evaluation` runs its hall runs (rig protocol, chosen input path, hall evidence); `noisy-audio` does not depend on this plan, so there is no cycle. Blocks 01–04 can be built while `noisy-audio` is still running

## Contracts

- Consumes: `timebase-replay/contracts/pipeline-events.md` (adds a reason value and possibly `app/mode` through the change protocol), `timebase-replay/contracts/session-format.md` (labels; additive `intended_target` column under the additive-column rule from `multi-speaker-tracking` `task-02`), `vision-face-tracking/contracts/face-observations.md`
- Produces: none new expected

## Key Files (expected)

| File/Directory | Relevance |
|----------------|-----------|
| `SCS-Unity-Project/Assets/SCS/Core/Focus/` | Target selector, focus prior (engine-free) |
| `SCS-Unity-Project/Assets/SCS/Runtime/Focus/` | Lock indicator, lost-target view, mode switch hookup |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Focus/`, `Tests/PlayMode/Focus/` | Tests |
| `tools/eval/scs_eval/` | Focus metrics (extending m2-evaluation's code) |
| `docs/ai-knowledge/architecture/focus-mode.md` | KB doc (one per block when detailed, convention 10) |
| `docs/measurements/focus-mode-{date}.md` | Evaluation record |

## Defects

| Defect Task | Title | Severity | Found During | Blocks |
|-------------|-------|----------|--------------|--------|

## Open Questions

- Is apparent face size a usable proximity cue at about two feet with the Eye's field of view? — provisional: yes as a tie-breaker only; angular distance dominates.
- Should focus mode raise the abstain threshold for the target (fewer, surer captions) or lower it (more coverage for the one person who matters)? — provisional: keep room-mode thresholds; revisit with `task-05-focus-evaluation` data.
- Does a two-foot target fit the Eye frame with room for caption placement beside the face? — provisional: check with `captions-anchoring` geometry records before detailing.

## Decisions

| Date | Decision | Reason |
|------|----------|--------|
| 2026-12-24 | Focus mode is a selection layer on M2, not a separate pipeline | Reuses tracking, association and caption code; keeps one code path to test |
| 2026-12-24 | Head aim is a selection cue only; association still needs timing and visual activity agreement | TECHNICAL_DESIGN product rule: abstain rather than mis-attribute |
| 2026-12-24 | Only speech confidently classified as non-target may be suppressed; uncertain speech goes to the panel | Product rule (outline review) |
| 2026-12-24 | Aim axis from camera extrinsics, not head pose | The Eye is head-fixed (outline review) |
| 2026-12-24 | Head-aim hall runs live here and consume `noisy-audio`'s merged evidence | Removes the focus-mode ↔ noisy-audio cycle (outline review) |

## Risks

- Tracker ID switches at close range (large face, partial crops at frame edges) — measure in `m2-evaluation`; edge handling in tracker v2
- Wearer looks away briefly (checking surroundings) and loses the lock — dwell and grace period in `task-01-target-selection`
- Non-target speech louder than the target in a hall leaks into the target caption — focus prior plus visual-activity agreement; measured as leakage in `task-05-focus-evaluation`
- Near-field captions uncomfortable (vergence) — owner comfort check; placement offset rules in `task-03-focus-ux-and-lost-target`

## Success Criteria

- [ ] A face track about two feet ahead is locked within the owner-set dwell and stays locked through the owner-set short look-aways (measured)
- [ ] Non-target speech does not appear in the target's anchored caption beyond the owner-set leakage threshold (measured on labelled sessions)
- [ ] Lost target is shown honestly and reacquired per the rules (device run, owner check)
- [ ] Results recorded with constraint-2 metadata
- [ ] All tests pass; KB docs written per block; no regressions in room mode

## References

- **Related plans**: `multi-speaker-tracking`, `association-v2`, `caption-ux-room`, `m2-evaluation`, `noisy-audio`, `demo-readiness`
- **Design / spec docs**: [TECHNICAL_DESIGN](../../TECHNICAL_DESIGN.md) (product behaviour, convention mode), [TODO](../../TODO.md) section 4, [ROADMAP](../ROADMAP.md) sections 1, 3, 9
- Links checked 2026-12-24
