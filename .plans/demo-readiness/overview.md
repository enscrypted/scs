# Plan: Demo readiness for Open Sauce 2027

**Status**: not-started
**Type**: product
**Created**: 2026-12-24
**Target Date**: before the Open Sauce demo, 2027-07-17
**Issue**: none
**Base branch**: master
**Plan branch**: plan/demo-readiness
**Unattended**: not checked
**Roadmap**: [ROADMAP](../ROADMAP.md) — milestone M3 (focus/demo mode, loud hall), final plan
**Detail level**: outline — no task files yet; detail with create-plan when the dependencies below have finished (see ROADMAP section 9).

## Outcome

**Before**: Room mode and focus mode work and are measured, but nobody has run them as a continuous public demo: there is no script, failure states may be inconsistent across features, battery and heat over an event day are unknown, and there is no honest public description of what SCS does.
**After**: The owner can run a rehearsed, fully offline live demo on the event hardware — a normal-room 2–3 speaker segment and a focused loud-hall segment — with visible, truthful failure behaviour, a power and thermal plan for the day, and a written description whose claims are backed by recorded measurements.
**Measure**: Rehearsal log (completed runs, issues found, issues closed); airplane-mode and per-UID network evidence for the demo build; measured runtime from full charge and thermal behaviour under the demo load; the demo description cross-checked claim by claim against `docs/measurements/`.
**Hypothesis**: Rehearsing the exact demo, auditing failure states end to end and measuring power and heat in advance turns working features into a reliable, honest demo.

## Objective

Prepare the demo script and failure behaviour, the offline demo build and its evidence, the battery and thermal plan, rehearsals, and the truthful demo description, all before 2027-07-17.

## Scope

### In Scope
- Demo script with both segments and explicit failure states
- An audit and completion of honest failure UI across M1–M3 features
- Two builds, owner decision D18 (2026-12-24): the live demo runs a development build (event log on, dev tools available) installed and verified on the demo phone (device check list, offline run, version recorded); the distributable is the release APK (event log, recorder and dev tools compiled out). After the freeze, both are built from the same final reviewed, tagged commit, and the release APK is verified with `release-licensing`'s scripts
- Battery runtime and thermal measurements under the demo load; a power and cooldown plan
- A release-profile performance check (PerfSampler-only or frame timing on a release-like profile), so the distributable APK's performance is known and never inferred from the development build; every measurement records `build_type` and the script-debugging state (constraint 2 metadata)
- The development build's own cost at the demo: whether the Development Build overlay is visible in the glasses and what the debug/profiler overhead does to frame timing, checked on the glasses
- A demo-only external microphone if, and only if, `noisy-audio` measures that the glasses microphone cannot serve the hall segment (D-noisy-audio-1). The product stays glasses-only; the demo description says openly that crowded spaces are not yet solved glasses-only
- Rehearsals in realistic conditions, with defects filed in the owning plans
- The written demo description (poster, README section or handout)

### Out of Scope
- New features — anything missing becomes a defect in the owning plan, or is cut from the demo
- Licensing terms, NOTICE, the GPL section 7 text, the release build configuration and the verification scripts — `release-licensing` (a dependency of this plan; it does not depend on this plan)
- Recording visitors — only under the D12 policy from `noisy-audio`; default is no recording at the demo
- Accessories beyond what is measured to work (for example a charge-through hub is used only if verified to pass glasses data; RESEARCH accessories)

## Kill Criteria (provisional)

- If measured runtime from full charge under the demo load is shorter than the owner-set demo slot length (recorded before measuring) and no verified power option exists, shorten the demo slots or segments; do not claim longer operation.
- If a rehearsal shows a wrong-person caption pattern the owner judges unacceptable in public and it cannot be fixed in the owning plan before the freeze, remove that segment (for example run focus mode only) rather than demo it.
- If the airplane-mode run of the demo build fails (captions stop or degrade without a network), the build is not demo-ready: block until fixed; never fall back to any online path (constraint 1).

## Verification Strategy (provisional)

- Failure-state UI → PlayMode tests for each state (rung 3) and a device walk-through of every scripted failure (rung 4–5)
- Offline proof → `release-licensing`'s verification scripts (airplane-mode run, per-UID `dumpsys netstats`, `aapt2 dump permissions`, APK-versus-tag check) re-run on the exact final APK built from the tagged final commit (rung 4)
- Battery and thermal plan → measured distributions over owner-set repeats (`m1-evaluation` `task-02-perf-thermal-capture` tooling), recorded per constraint 2
- Rehearsals → rehearsal log with issues linked to defects; owner judgement (rung 5)
- Demo description → claim-by-claim check against measurement records by a fresh reviewer
- Risk areas (privacy, signing, frame budget, speaker attribution) → both reviews plus re-review
- Outline reviewed 2026-12-24 (fresh-context Claude reviewer and Codex); findings applied. Full fresh-reviewer pass when this plan is detailed with create-plan

## Outline blocks

| Proposed task path | Title | Scope | Depends on | Likely to change because… |
|---|---|---|---|---|
| `task-01-demo-script-and-failure-states` | Demo script and honest failure states | Writes the demo script (normal-room segment with 2–3 consenting speakers, focused hall segment, transitions, what the audience sees), lists every failure state (target lost, low confidence → panel, speaker unknown, audio unusable, thermal or overload degradation, glasses disconnected) and audits that each is shown truthfully in the app; adds a small `DemoStatusIndicator` for any state that has no visible signal. Ends with PlayMode tests per state and a device walk-through. Concept: designing failure behaviour users can trust. | `focus-mode`, `noisy-audio`, `caption-ux-room` (merged) | Which features survive M2/M3 |
| `task-02-demo-build-and-offline-proof` | Candidate demo builds and offline evidence | Builds two candidates from the current reviewed commit (D18): the development build used for the live demo and a release-configuration APK (`release-licensing`'s configuration: recorder, event log and dev tools compiled out). Installs them from a clean state on the demo phone with the documented Android 17 workarounds (the patched Control Glasses stays local and is never distributed), runs `release-licensing`'s verification scripts on both (airplane-mode run, per-UID netstats, permission dump), and checks on the glasses whether the Development Build overlay is visible and how much the development build's debug/profiler overhead changes frame timing versus the release candidate. Candidates are not tagged; the final tagged builds are `task-05-final-build-tag-and-description`. Ends with a demo-build checklist and an evidence record (with `build_type` and script-debugging state) for the candidates used in rehearsals. Concept: reproducible builds, development vs release builds, and what "offline" means in evidence. | `release-licensing` (merged: configuration and scripts); `foundations` `phase-2/task-03-first-device-run` check list | XREAL Android 17 support status (D15) |
| `task-03-battery-thermal-event-plan` | Battery and thermal plan for the event | Measures runtime from full charge and thermal behaviour under the demo load with the development build actually used at the demo (repeats set by the owner, warm-room condition noted), plus a release-profile performance check (PerfSampler-only or frame timing on the release candidate) so the distributable's performance is recorded separately and never inferred from the development build; every record states `build_type` and the script-debugging state, evaluates power options only if verified to keep glasses data working, and writes the event-day plan (slot length, cooldown and recharge rotation, what to do when thermal status rises). Ends with `docs/measurements/demo-power-thermal-{date}.md` and the plan doc. Concept: thermal throttling and power budgeting on phones. | `task-02-demo-build-and-offline-proof`; `m1-evaluation` `task-02-perf-thermal-capture` | Measured headroom; NPU adoption (D14) |
| `task-04-rehearsals` | Rehearsals | Owner-set number of full rehearsals in realistic conditions (the `noisy-audio` rig for hall noise, consenting volunteers for the room segment), a rehearsal log, defects filed in the owning plans with `add-defect`, and a build freeze date chosen by the owner. Ends with a rehearsal log showing the final runs completed without open blocking defects. Concept: rehearsal as testing. | `task-01-demo-script-and-failure-states`, `task-03-battery-thermal-event-plan`; `noisy-audio` `phase-1/task-02-noise-test-rig` | Defects found |
| `task-05-final-build-tag-and-description` | Final release build, tag and truthful description | After the freeze (D-demo-readiness-2) and the last rehearsal fixes: builds the release APK from the final reviewed commit (so failure-state UI and fixes made in this plan are included), tags that commit, re-runs `release-licensing`'s verification scripts against that APK and tag (APK-versus-tag check, airplane-mode run, per-UID netstats, permission dump) and publishes the corresponding source per `release-licensing`'s procedure. **Split point** after the verified tag. Builds the development demo build from the same tagged commit. Then writes the public text (poster, handout or README section): what SCS does, measured results with full constraint-2 metadata (including which build each number came from), limits and failure modes (including, if a demo-only external microphone was used, that crowded spaces are not yet solved glasses-only and the product remains glasses-only), the offline claim with its evidence, the privacy statement (no recording of visitors unless D12 applies), licenses and attributions and supported devices (D15) taken from `release-licensing`'s statements, and the GPL-3.0 status with the linking exception. Ends with a verified tag and the description reviewed claim by claim against `docs/measurements/`, and README's status line updated. Concept: release reproducibility and honest technical communication. | `task-04-rehearsals`; `release-licensing` (merged: scripts, statements, procedure) | Final measurements; defects found in rehearsals |

## Concepts the owner will learn

- Battery and charging state on Android — [BatteryManager](https://developer.android.com/reference/android/os/BatteryManager)
- Thermal status and headroom — [PowerManager](https://developer.android.com/reference/android/os/PowerManager)
- System tracing for performance evidence — [Perfetto documentation](https://perfetto.dev/docs/)

## Key decisions

- **D12** (roadmap): public recording policy — applies if anything is recorded at the event.
- **D15** (roadmap): Android-version support statement for the public APK — used in the description.
- **D-demo-readiness-1**: which segments to run if one is not reliable — options: both, room only, focus only. Owner decides after rehearsals.
- **D-demo-readiness-2**: build freeze date — owner decides at detail time; the final tagged build in `task-05-final-build-tag-and-description` happens after it.

## Dependencies

- Merged before detailing: `focus-mode`, `noisy-audio`, `m2-evaluation` (and the M2 set), `release-licensing`
- M1/M2 interfaces used: everything in the shipped pipeline; `M1ReplayRunner` for pre-event replay checks (`captions-anchoring` `task-05-m1-pipeline-wiring`); perf tooling (`m1-evaluation` `task-02-perf-thermal-capture`); device check list (`foundations` `phase-2/task-03-first-device-run`)

## Contracts

- Consumes: `timebase-replay/contracts/pipeline-events.md` (status and perf events)
- Produces: none

## Key Files (expected)

| File/Directory | Relevance |
|----------------|-----------|
| `docs/demo/script.md`, `docs/demo/event-plan.md`, `docs/demo/rehearsal-log.md` (location decided at detail time) | Demo documents |
| `SCS-Unity-Project/Assets/SCS/Runtime/Status/` | `DemoStatusIndicator` (if needed) |
| `docs/measurements/demo-power-thermal-{date}.md` | Power and thermal evidence |
| `README.md` | Status line and demo description pointer |

## Defects

| Defect Task | Title | Severity | Found During | Blocks |
|-------------|-------|----------|--------------|--------|

## Open Questions

- Is a charge-through hub usable with glasses data, the Eye and microphones? — provisional: unverified (RESEARCH); plan for battery-only operation.
- Will XREAL support Android 17 by July 2027? — provisional: assume not; demo on the owner's phone with local workarounds; public APK statement per D15.
- How long are demo slots at the event? — provisional: owner decides from the event format.

## Decisions

| Date | Decision | Reason |
|------|----------|--------|
| 2026-12-24 | No new features in this plan; gaps become defects in the owning plans | Keeps the demo honest and the plan small |
| 2026-12-24 | Fully offline demo, never an online fallback | AGENTS.md constraint 1; README target experience |
| 2026-12-24 | External microphone (D-noisy-audio-1, owner answer): the product stays glasses-only; a peripheral may be used for the demo only if `noisy-audio` measures that it is necessary, and the description says so openly | Honest demo without changing the product's design target |
| 2026-12-24 | Performance of the distributable is measured on a release profile; demo-day numbers come from the development build actually used, each labelled with `build_type` and script-debugging state | D18 splits demo (dev build) from distribution (release build); constraint 2 forbids standing one in for the other |
| 2026-12-24 | The final release APK is built and tagged here, from the final reviewed commit, and verified with `release-licensing`'s scripts; `release-licensing` has no dependency on this plan | Removes the release ↔ demo cycle and keeps demo fixes in the shipped build (outline review) |

## Risks

- Venue Wi-Fi or Bluetooth interference with the glasses link or wireless adb — the demo does not need adb; airplane-mode evidence
- Heat at a crowded venue — thermal plan and cooldown rotation
- A visitor expects lip reading or speaker identification — the description states what SCS does and does not do (captions are anonymous; no names)
- The Development Build overlay or debug overhead degrades the live demo — checked in `task-02-demo-build-and-offline-proof`; mitigate within development-build options or record it as a known limit
- A demo-only external microphone is read as the product — the description states it and the product stays glasses-only
- Last-minute vendor updates (Control Glasses, firmware) break the setup — freeze versions; no updates in the final weeks; device check list after any forced change

## Success Criteria

- [ ] Demo script and failure states implemented and walked through on device
- [ ] Final demo APK built from the tagged final reviewed commit and verified with `release-licensing`'s scripts (APK matches tag; offline evidence recorded)
- [ ] Battery and thermal plan backed by measurements from the demo's development build, plus a separate release-profile performance record
- [ ] Development Build overlay/overhead checked on the glasses
- [ ] Final rehearsals completed without open blocking defects
- [ ] Demo description reviewed claim by claim against measurements
- [ ] All done before 2027-07-17

## References

- **Related plans**: `focus-mode`, `noisy-audio`, `release-licensing`, `m2-evaluation`, `m1-evaluation`
- **Design / spec docs**: [README](../../README.md) (target experience), [TODO](../../TODO.md) section 4 and release threshold, [ROADMAP](../ROADMAP.md) sections 1, 5–6, 9, [Open Sauce overview](https://www.opensauce.com/overview)
- Links checked 2026-12-24
