# Plan: Audio for a loud hall: noise rig, input paths, pickup and denoising

**Status**: not-started
**Type**: technical
**Created**: 2026-12-24
**Target Date**: none
**Issue**: none
**Base branch**: master
**Plan branch**: plan/noisy-audio
**Unattended**: not checked
**Roadmap**: [ROADMAP](../ROADMAP.md) — milestone M3 (focus/demo mode, loud hall)
**Detail level**: outline — no task files yet; detail with create-plan when the dependencies below have finished (see ROADMAP section 9).

## Outcome

**Before**: SCS's audio path (from `audio-capture`) has only been characterised in quiet rooms. The glasses' two channels carry one processed signal (no direction cues, RESEARCH gate 4); a possible 10–16 dB forward-directional pickup is an untested hypothesis; nothing is known about WER in hall noise; and there is no rule for recording in public.
**After**: A reproducible hall-noise rig exists; the best input path (Android preset and platform effects on the glasses input, optionally the phone's own microphones) and denoiser (or none) are chosen from measurements; the forward-pickup hypothesis is confirmed or rejected; a written public-recording policy (D12) exists before any hall recording; and the owner can decide with evidence whether glasses audio is enough for M3 or an external microphone is needed.
**Measure**: WER and first-partial latency of the chosen ASR at owner-set SNRs and angles on the rig, with each input path and denoiser; level-versus-head-yaw curves for the pickup test; reported per AGENTS.md constraint 2 in `docs/measurements/`.
**Hypothesis**: Most of the hall-noise problem is solvable on device by choosing the right capture preset, using the glasses' forward pickup through head aim, and (if it measurably helps the chosen ASR) a lightweight denoiser — without directional audio from the glasses.

## Objective

Build the noise test rig and the public-recording policy, characterise input paths and the forward-pickup hypothesis, probe the phone's microphones, benchmark and (if justified) integrate a denoiser, and produce the hall-audio evidence for the external-microphone decision.

## Scope

### In Scope
- Public-recording policy (D12) and an allowlisted, consent-gated metrics-only output for pipeline-mode runs in public spaces (no media)
- A reproducible playback rig with licensed noise and competing speech at controlled angles and SNRs
- Android input presets and platform effects on the glasses USB input
- Forward-pickup measurement with a controlled source and logged head pose
- S25 built-in microphone path probe (channel availability, independence) as a body-worn array candidate
- Optional, time-boxed exploration of undocumented XREAL audio modes, never relied on without a fallback
- Denoiser benchmark (GTCRN, DPDFNet, RNNoise) on the single processed glasses signal, and integration only if it measurably helps. TODO.md section 4 says to evaluate enhancement "only after stereo independence is validated"; gate 4 found the channels identical, so this plan does single-channel enhancement only, justified by measured ASR performance as TECHNICAL_DESIGN allows ("only if captured channels and measured performance justify it"). The TODO line is updated when this plan is detailed
- Hall-audio evaluation and the evidence for the external-microphone decision

### Out of Scope
- Beamforming or source separation from the glasses' channels — gate 4 showed no independent channels; revisit only if the phone probe finds usable channels (then a new plan)
- Integrating an external microphone into the product — the product stays glasses-only (D-noisy-audio-1). A demo-only peripheral, if the evidence shows it is necessary, is set up in `demo-readiness`, not here
- Target selection — `focus-mode`
- Cloud enhancement of any kind — constraint 1

## Kill Criteria (provisional)

- If no input path and denoiser combination brings WER on the rig at the owner-set hall SNR below the owner-set M3 threshold (both recorded before measuring), on-device glasses audio is insufficient for the hall: stop the integration blocks and hand the measurements to `demo-readiness`, which may use a demo-only external microphone under D-noisy-audio-1 (the product stays glasses-only).
- If the best denoiser cannot run in real time on the S25 CPU alongside the full pipeline (input queue grows without bound, as measured by `asr/queue`), do not integrate it on the CPU; record the result and consider the NPU track (`npu-acceleration`).
- If the public-recording policy (D12) is not signed off, no block that records in a public space may run; rig work uses consenting participants and licensed playback only.

## Verification Strategy (provisional)

- Metrics-only output (pipeline mode, allowlisted events only, no media) → EditMode tests that only allowlisted event types and keys are persisted and that face- or voice-derived values and text are dropped outside consented eval sessions (rung 2); device check after a pipeline-mode run that the session directory holds no PCM, frames, text or non-allowlisted events (rung 4)
- Rig mixing and protocol tooling → pytest (reported separately, convention 15); rig calibration recorded
- Input-path characterisation, forward pickup (with a level-linearity check first), phone-mic probe → device runs with logs and pulled metrics (rung 4); measurements with constraint-2 metadata
- Denoiser benchmark → Mac-side runs with the chosen ASR (pytest/Python), then on-device RTF and thermal runs (rung 4)
- Denoiser integration → EditMode tests for timestamps and group delay through the enhancer (rung 2), PlayMode replay (rung 3), device run under full load (rung 4)
- Risk areas (audio capture, native interop, privacy and recordings, licensing) → both reviews plus re-review; real device passes
- Outline reviewed 2026-12-24 (fresh-context Claude reviewer and Codex); findings applied. Full fresh-reviewer pass when this plan is detailed with create-plan

## Outline blocks

| Proposed task path | Title | Scope | Depends on | Likely to change because… |
|---|---|---|---|---|
| `phase-1/task-01-public-recording-policy` | Public-recording policy and metrics-only output | Writes the public-space policy (D12): what may be persisted (default: no media; only an allowlist of derived metrics), consent and signage for any saved recording, retention and deletion, never published, never sent to remote models, and a note to check local recording law (California's all-party consent rule for confidential communications is relevant to Open Sauce; not legal advice). **Split point** after the policy doc is signed. Then adds a metrics-only output profile for pipeline-mode runs (the caption pipeline owns the sources through `SourceModeGate`; the recorder is not involved): the event log persists only allowlisted event types and keys (for example audio levels and SNR estimates, ASR latency and word counts without text, perf samples); text and anything derived from faces or voices are dropped unless the session is a consented eval session (same gate as transcript text); no PCM or frames are written. The allowlist profile is an additive change to `timebase-replay/contracts/pipeline-events.md` through its change protocol. Ends with EditMode tests that nothing outside the allowlist persists, an owner-signed policy doc, and any proposed AGENTS.md wording for owner approval. Concept: privacy by design for bystanders. | `timebase-replay` `phase-4/task-08-pipeline-event-log` and `phase-4/task-07-session-recorder` (`SourceModeGate`) (merged) | Owner's policy choices |
| `phase-1/task-02-noise-test-rig` | Hall-noise test rig | A reproducible playback setup: licensed noise (MUSAN, CC BY 4.0; DEMAND, CC BY-SA 3.0 — share-alike matters only if mixed data is redistributed, and all data stays outside git), competing speech from LibriSpeech, loudspeaker positions at owner-chosen angles and distances, level calibration (method chosen with the owner: a calibrated meter or a relative reference), and `scs_eval` mixing tools for offline SNR sweeps. Phase 1's `RESEARCH.md` owner: records the dataset rows before fetching. Ends with pytest-checked mixing code, a rig protocol doc and one calibrated pilot recording of consenting speakers in a private room. Concept: signal-to-noise ratio and why level calibration matters. | `asr-benchmark` `phase-1/task-01-corpus-and-metrics` (scs_eval); `audio-capture` `task-05-audio-recording-and-av-sync` (recording path) | Owner's equipment choices |
| `phase-2/task-03-input-path-characterization` | Android input presets and effects on the glasses input | Extends the `audio-capture` `task-01-android-audio-capture` capture module to switch input presets (MIC, VOICE_RECOGNITION, UNPROCESSED where supported, VOICE_COMMUNICATION, CAMCORDER) and platform effects (NoiseSuppressor, AutomaticGainControl, AcousticEchoCanceler availability) on the glasses USB input; records each on the rig and compares level, noise floor, spectrum and WER. Phase 2's `RESEARCH.md` owner: records the denoiser license rows (GTCRN, DPDFNet, RNNoise) up front so `phase-2/task-07-denoiser-benchmark` can fetch them (convention 9); the phase's evidence rows go to each block's measurement doc and are folded into `RESEARCH.md` by `phase-4/task-09-hall-audio-evaluation`. Ends with a device measurement report and decision D-noisy-audio-3. Concept: what Android input presets and effects do to the signal. | `phase-1/task-02-noise-test-rig`; `audio-capture` (merged) | Whether the USB input honours presets at all (the field test saw a processed signal) |
| `phase-2/task-04-forward-pickup-measurement` | Is the glasses mic directional forward? | First a level-linearity check: steady pink noise from the loudspeaker at several source levels with the head fixed, to see whether on-glasses automatic gain control or noise reduction compresses or gates the level (if it does, a level-versus-angle curve can be hidden or faked). Then a controlled source (loudspeaker at a fixed distance and height) while the wearer sweeps head yaw, logging pose from the XREAL pose source; level-versus-angle curves compared against the linearity result, repeatability across runs, and comparison with the 10–16 dB field observation (TV speech, single run, uncontrolled). Ends with a measured curve and a yes/no on whether head aim gives an acoustic advantage usable by `focus-mode`. Concept: directional microphone polar patterns, and why device-side processing confounds level measurements. | `phase-1/task-02-noise-test-rig`; `timebase-replay` `phase-3/task-05-xreal-device-sources` | Whether the glasses apply AGC or noise gating |
| `phase-2/task-05-phone-mic-array-probe` | S25 built-in microphones as a body-worn array | Spike: query `AudioManager.getMicrophones()` (`MicrophoneInfo` positions), try multi-channel capture from the built-in mics with channel index masks, check inter-channel independence and time-difference feasibility with the phone worn on the body, and whether built-in and glasses capture can run together. Ends with a probe report; kill if fewer than two independent channels are available. Concept: microphone arrays and time difference of arrival. | `phase-1/task-02-noise-test-rig`; `audio-capture` (merged) | Android 17 / One UI 9 capture policy for concurrent inputs |
| `phase-2/task-06-xreal-audio-modes-exploration` | Undocumented XREAL audio modes (optional) | Time-boxed exploration of the native runtime's undocumented audio algorithm/mode setters noted in RESEARCH, only after the XREAL terms reading (D13) allows calling them; measures any mode that changes the signal on the rig with the default input preset; never relied on without the documented path as fallback. May be dropped by the owner at detail time. Concept: working safely with undocumented vendor behaviour. | `phase-1/task-02-noise-test-rig`; `release-licensing` D13 reading (merged to `master`) | XREAL SDK updates; terms |
| `phase-2/task-07-denoiser-benchmark` | Denoiser benchmark | GTCRN (MIT) and DPDFNet (Apache-2.0) through sherpa-onnx 2.0.4's speech-enhancement API, RNNoise (BSD-3-Clause) standalone; offline on the Mac first with the chosen ASR on rig recordings made with the default input preset (WER raw vs enhanced at each SNR, added latency), then on-device real-time factor and thermals for the best candidates. Licenses already recorded by `phase-2/task-03-input-path-characterization` (convention 9). Ends with a comparison report and decision D-noisy-audio-2; the result is re-checked with the chosen preset (D-noisy-audio-3) in `phase-4/task-09-hall-audio-evaluation`. Concept: speech enhancement models and why lower noise does not always mean lower WER. | `phase-1/task-02-noise-test-rig`; `asr-integration` (merged) | The chosen ASR engine (D6) and its robustness; the chosen preset |
| `phase-3/task-08-denoiser-integration` | Denoiser in the pipeline (if adopted) | Only if D-noisy-audio-2 adopts one: an `IAudioEnhancer` stage in `SCS.Core` between the resampler and the recognizer (convention 12's pump), timestamps preserved with the enhancer's delay applied exactly once (like the resampler's group delay), events through `IEventSink`, a bypass switch; otherwise this block records "not adopted" and closes. Ends with EditMode timestamp tests, PlayMode replay and a full-load device run. Concept: latency accounting through a processing chain. | `phase-2/task-07-denoiser-benchmark` | Benchmark outcome |
| `phase-4/task-09-hall-audio-evaluation` | Hall-audio evaluation and the external-mic evidence | Consolidated measurements with the chosen input path (D-noisy-audio-3) and enhancer at hall SNRs and angles, including the re-check of the denoiser result with the chosen preset; full-load thermals; phase 4's `RESEARCH.md` owner, folding in the evidence rows from phases 2–3; a written evidence summary for D-noisy-audio-1 (external microphone or not), which the owner decides. Head-aim hall runs are not part of this block: `focus-mode` `task-05` runs them after this plan has merged. Ends with `docs/measurements/hall-audio-{date}.md`. Concept: deciding from distributions rather than best cases. | `phase-3/task-08-denoiser-integration`; `phase-2/task-03-input-path-characterization`, `phase-2/task-04-forward-pickup-measurement`, `phase-2/task-05-phone-mic-array-probe` | Everything earlier in this plan |

## Concepts the owner will learn

- Signal-to-noise ratio — [Signal-to-noise ratio (Wikipedia)](https://en.wikipedia.org/wiki/Signal-to-noise_ratio)
- Android input presets — [MediaRecorder.AudioSource](https://developer.android.com/reference/android/media/MediaRecorder.AudioSource)
- Platform noise suppression — [NoiseSuppressor](https://developer.android.com/reference/android/media/audiofx/NoiseSuppressor)
- USB audio on Android — [AOSP USB digital audio](https://source.android.com/docs/core/audio/usb)
- Directional pickup — [Directional microphone (Wikipedia)](https://en.wikipedia.org/wiki/Directional_microphone)
- Microphone arrays — [Microphone array (Wikipedia)](https://en.wikipedia.org/wiki/Microphone_array), [MicrophoneInfo](https://developer.android.com/reference/android/media/MicrophoneInfo), [pyroomacoustics](https://pyroomacoustics.readthedocs.io/en/pypi-release/) (Mac-side prototyping)
- Speech enhancement models — [sherpa-onnx speech enhancement](https://k2-fsa.github.io/sherpa/onnx/speech-enhancement/index.html)

## Key decisions

- **D12** (roadmap): public-space recording policy — decided in `phase-1/task-01-public-recording-policy` with the owner, before any hall recording.
- **D13** (roadmap): XREAL terms — gates `phase-2/task-06-xreal-audio-modes-exploration`.
- **D-noisy-audio-1**: external microphone — decided by the owner on 2026-12-24: the product stays glasses-only; for the demo only, an external peripheral may be added if `phase-4/task-09-hall-audio-evaluation` shows the glasses audio cannot serve the hall segment, and the demo description says openly that crowded spaces are not yet solved glasses-only. This plan supplies the evidence; `demo-readiness` applies it.
- **D-noisy-audio-2**: denoiser — none, GTCRN, DPDFNet or RNNoise — decided in `phase-2/task-07-denoiser-benchmark` from measured WER gain, latency and real-time factor.
- **D-noisy-audio-3**: default input preset and effects on the glasses input — decided in `phase-2/task-03-input-path-characterization`.

## Dependencies

- Merged before detailing: `audio-capture`, `asr-integration`, `timebase-replay`, `asr-benchmark` (scs_eval), M2 plans (for room-mode baseline numbers)
- `release-licensing`'s D13 reading must be merged to `master` before `phase-2/task-06-xreal-audio-modes-exploration` (that block may be dropped if it is not)
- No dependency on `focus-mode`: `focus-mode` `task-05` consumes this plan's merged hall evidence and rig protocol, so this plan completes first
- M1 interfaces used: `ScsAudio.androidlib` capture module and `IAudioSource` (`audio-capture` `task-01-android-audio-capture`, `task-02-audio-source-bridge`), resampler and `EnergyVad` (`task-03-resampler`, `task-04-levels-and-vad`), `AudioToRecognizerPump` (`asr-integration` `phase-1/task-01-recognizer-interface`), recorder and `SourceModeGate` (`timebase-replay` `phase-4/task-07-session-recorder`), `IEventSink`

## Contracts

- Consumes: `timebase-replay/contracts/sensor-samples.md`, `session-format.md`, `pipeline-events.md` (the metrics-only allowlist profile and any enhancer events are additive changes through its change protocol), `asr-integration/contracts/recognizer-events.md`
- Produces: possibly an `audio-enhancer` contract if the denoiser is integrated (decided at detail time)

## Key Files (expected)

| File/Directory | Relevance |
|----------------|-----------|
| `docs/privacy/public-recording-policy.md` (location decided at detail time) | D12 policy |
| `SCS-Unity-Project/Assets/Plugins/Android/ScsAudio.androidlib/` | Preset and effect switching (extends audio-capture) |
| `SCS-Unity-Project/Assets/SCS/Core/Audio/` | `IAudioEnhancer` and pipeline stage (if adopted) |
| `tools/eval/scs_eval/` | Noise mixing, SNR sweeps, pickup analysis |
| `tools/audio/rig/` | Rig protocol and calibration notes |
| `docs/measurements/input-paths-{date}.md`, `forward-pickup-{date}.md`, `phone-mics-{date}.md`, `denoisers-{date}.md`, `hall-audio-{date}.md` | Measurement records |
| `RESEARCH.md` | One owner per phase: `phase-1/task-02-noise-test-rig` (dataset licenses), `phase-2/task-03-input-path-characterization` (denoiser licenses), `phase-4/task-09-hall-audio-evaluation` (evidence rows); phase 3 adds no rows |

## Defects

| Defect Task | Title | Severity | Found During | Blocks |
|-------------|-------|----------|--------------|--------|

## Open Questions

- Does the glasses USB input honour Android input presets, or is the signal already processed on the glasses regardless? — provisional: assume partly; `phase-2/task-03-input-path-characterization` measures it.
- Can the phone's built-in mics and the glasses input be captured at the same time on Android 17? — provisional: unknown; the probe checks it.
- Calibrated SPL measurement or relative levels for the rig? — provisional: relative levels against a reference tone unless the owner buys a meter.
- Should denoising run before VAD as well as before ASR? — provisional: before ASR only; VAD bias re-measured if it moves.
- Does on-glasses processing (AGC, noise reduction) compress levels? — provisional: unknown; `phase-2/task-04-forward-pickup-measurement` checks linearity before measuring pickup.

## Decisions

| Date | Decision | Reason |
|------|----------|--------|
| 2026-12-24 | External microphone (D-noisy-audio-1): product glasses-only; demo-only peripheral if the hall evidence shows it is needed, stated openly | Owner answer 2026-12-24 |
| 2026-12-24 | No directional processing of the glasses channels | Gate 4: the two channels are identical for speech |
| 2026-12-24 | Public recording waits for a signed policy (D12) | AGENTS.md constraint 3; bystander privacy |
| 2026-12-24 | Phases restructured so no block depends on a sibling in its own phase (outline review): denoiser benchmark and XREAL-mode exploration depend only on the rig; preset re-check moves to the evaluation | Harness phase rule and the 4-phase cap |
| 2026-12-24 | Metrics-only output is a pipeline-mode allowlist profile, not a recorder mode | The recorder and pipeline are mutually exclusive (ROADMAP convention 13); bystander-derived data stays out of persisted events |
| 2026-12-24 | No focus-mode dependency; head-aim hall runs belong to `focus-mode` `task-05` | Removes a plan-level cycle (outline review) |

## Risks

- Hall noise at Open Sauce may differ from the rig's licensed noise — use several noise types and SNRs; validate at a real public event only under D12
- Denoisers can increase WER for a robust ASR model — decide from WER, not from perceived quality
- Concurrent capture conflicts (glasses and phone mics, or the XREAL SDK's own capture) — single source owner via `SourceModeGate`; probe first
- Undocumented XREAL behaviour changes with any SDK or firmware update — exploration only, documented fallback
- DEMAND's share-alike terms — keep mixed data private and outside git

## Licensing candidates (checked 2026-12-24; re-verify when detailed)

| Candidate | License as published | Note |
|---|---|---|
| GTCRN | MIT ([repo](https://github.com/Xiaobin-Rong/gtcrn)) | Compatible with GPL-3.0 |
| DPDFNet | Apache-2.0 ([repo](https://github.com/ceva-ip/DPDFNet)) | Compatible with GPL-3.0 (v3) |
| RNNoise | BSD-3-Clause ([repo](https://github.com/xiph/rnnoise)) | Compatible |
| sherpa-onnx (enhancement API) | Apache-2.0 | Already a candidate for ASR |
| MUSAN | CC BY 4.0 ([OpenSLR 17](https://www.openslr.org/17/)) | Evaluation data, attribution, outside git |
| DEMAND | CC BY-SA 3.0 ([Zenodo](https://zenodo.org/records/1227121)) | Evaluation data, outside git; share-alike if redistributed |
| LibriSpeech | CC BY 4.0 | Competing speech |

## Success Criteria

- [ ] Public-recording policy signed by the owner before any public recording
- [ ] Rig reproducible from its protocol; calibration recorded
- [ ] Input path, pickup and phone-mic results recorded with constraint-2 metadata
- [ ] Denoiser decision made from measured WER, latency and real-time factor; integrated only if adopted
- [ ] Hall-audio evidence summary delivered for the owner's external-microphone decision
- [ ] All tests pass; KB docs per block; no regressions in room mode

## References

- **Related plans**: `audio-capture`, `asr-integration`, `focus-mode` (consumes this plan's evidence), `demo-readiness`, `release-licensing` (D13), `npu-acceleration`
- **Design / spec docs**: [TECHNICAL_DESIGN](../../TECHNICAL_DESIGN.md) (audio and speech), [RESEARCH](../../RESEARCH.md) (gate 4, audio evidence, stack table), [TODO](../../TODO.md) section 4, [ROADMAP](../ROADMAP.md) sections 5–6, 9
- Links checked 2026-12-24 (California Penal Code section 632 is referenced by name only; its official page could not be fetched by the checker)
