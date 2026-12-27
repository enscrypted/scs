# Plan: Voice continuity: is the same voice still speaking?

**Status**: not-started
**Type**: technical
**Created**: 2026-12-24
**Target Date**: none
**Issue**: none
**Base branch**: master
**Plan branch**: plan/voice-continuity
**Unattended**: not checked
**Roadmap**: [ROADMAP](../ROADMAP.md) — milestone M2 (room mode, 2–3 speakers)
**Detail level**: outline — no task files yet; detail with create-plan when the dependencies below have finished (see ROADMAP section 9).

<!-- Outline plan. Per-task status will live in status.md files once create-plan
     details this plan; the tables below carry no status. -->

## Outcome

**Before**: The glasses microphones give no direction cues (RESEARCH, gate 4), so M1 attribution rests on timing and visual mouth activity alone. When two people talk in turn, nothing in the audio says whether the voice changed.
**After**: The pipeline produces a session-local voice-continuity cue behind one interface: turn-change points (always, from a heuristics-only baseline) and, if D11 allows, embedding-based turn changes and anonymous session voice clusters (`v1`, `v2`, …) with confidence. Everything is computed on the phone and never used to identify anyone; embedding values never leave memory; cluster labels and distances are persisted only in consented eval sessions under the same gate as transcript text (otherwise memory only). Measured on labelled multi-speaker sessions.
**Measure**: Turn-change detection precision and recall against `labels.csv` turn boundaries (with a tolerance the owner sets), cluster purity per labelled speaker, extraction real-time factor and queue behaviour under the full pipeline on the S25, and the change in association-v2 wrong-person rate with vs without the cue. Read in `docs/measurements/voice-continuity-{date}.md`.
**Hypothesis**: Short-window speaker embeddings separate two or three conversation partners well enough to mark turn changes and keep voices apart within a session, which lets association-v2 resist attaching a new speaker's words to the previous speaker's face.

## Objective

Define the voice-cue contract and a heuristics-only turn-change cue first (so `association-v2` has a dependable input whatever D11 decides), then decide (D11) whether speaker embeddings may be used at all under their licenses and a biometric-use reading, and if so benchmark extraction on the S25, add an embedding-based turn-change detector and session-local voice clustering behind the same contract.

## Scope

### In Scope
- The voice-cue contract (`IVoiceCueSource`, `contracts/voice-cue.md`) and a heuristics-only turn-change implementation (pause length, level change from VAD/levels) that needs no model
- License and biometric-use review of candidate embedding models (D11) before anything is added
- Embedding extraction on the S25 CPU (benchmark, then integration) on the existing 16 kHz audio path
- Turn-change detection and online session-local clustering
- Privacy safeguards: embedding values in memory only, never logged, never written to events or recordings; change points may be emitted always; cluster labels and distances are persisted only in consented eval sessions under the transcript-text gate (dev build + consent + `eval_session`), otherwise kept in memory only (ROADMAP privacy concern)
- `voice/*` pipeline events: a new Stage value and types added through the pipeline-events change protocol (table row plus Change Log), owned by this plan as the first emitter

### Out of Scope
- Speaker identification, enrolment of other people, or recognising other people across sessions — product rule and privacy; captions stay anonymous (owner decision 2026-12-24): SCS never names people and keeps no profiles of other people. The single exception is the wearer's own opt-in voice profile (task-06, owner decision D17), treated as biometric data
- Diarization models that need cloud services or gated downloads at runtime — offline rule (constraint 1)
- Source separation of overlapping voices — later research; overlap is handled by `association-v2` policy
- NPU execution — `npu-acceleration` (and note the Qualcomm biometric clause if ever considered)

## Kill Criteria (provisional)

- If D11 finds no candidate whose license and training-data terms the owner accepts for GPL-3.0 distribution and this use, stop embedding work: the plan completes with the heuristics-only cue (task-01) integrated in the app (task-05), tasks 03–04 are dropped and recorded in Decisions; `association-v2` is unaffected because it depends on the contract, not on embeddings.
- If embedding extraction cannot keep up with real time alongside the full M1 pipeline on the S25 (input queue grows without bound, or RTF ≥ 1 sustained) at the smallest acceptable window, stop or move it to the NPU track.
- If turn-change detection on labelled sessions does not beat a no-voice baseline (pause plus level change) on the same metric, drop the cue.

## Verification Strategy (provisional)

- D11 → written decision record with license evidence checked live, owner sign-off; licensing is a risk area (both reviews)
- Extraction benchmark → device run (rung 4 for the app; or rung-4-equivalent for a standalone bench) recorded per constraint 2
- Turn-change detector and clustering → EditMode tests on synthetic embedding streams; replay of labelled sessions (rung 3); Python scoring reported separately (convention 15)
- Privacy → tests that no embedding values reach disk or events, and that cluster labels/distances appear only in consented eval sessions (inspect the session directory after a replay with and without the eval flags), plus a code review item
- Benefit → `association-v2` A/B on the same labelled sessions (with and without the cue)
- Wearer profile (task-06) → EditMode tests for opt-in, deletion and absence from recordings/event logs/pulls, plus an owner device check of the delete flow; privacy risk area (both reviews)
- Fresh reviewer: pending (this plan is reviewed when create-plan details it)

## Outline blocks

| Proposed task path | Title | Scope | Depends on | Likely to change because… |
|---|---|---|---|---|
| `task-01-voice-cue-contract-and-baseline` | Voice-cue contract and heuristics-only turn changes | Define `IVoiceCueSource` in `SCS.Core` and the plan contract `contracts/voice-cue.md` (turn-change points with confidence, optional anonymous cluster labels, an "uncertain" result), add the `voice` Stage and `voice/turn` type through the pipeline-events change protocol, and implement a heuristics-only cue from VAD segments and level changes (pause length, level jump). Evaluate it against `labels.csv` turn boundaries on replayed sessions. Ends with EditMode tests, a replay evaluation and a contract `association-v2` can build on whatever D11 decides. Concept: change-point detection and why a baseline comes first. | `audio-capture` `task-04-levels-and-vad`; `timebase-replay` `phase-4/task-08-pipeline-event-log`, `phase-3/task-04-session-format` | M1 VAD onset/offset behaviour; multi-speaker labels from `multi-speaker-tracking` `task-02-multi-speaker-replay-suite` |
| `task-02-embedding-license-and-bench` | D11 review and embedding benchmark | Record every candidate (3D-Speaker CAM++/ERes2Net models, WeSpeaker models, NeMo TitaNet) in `RESEARCH.md` with model license and training-data provenance (VoxCeleb-trained weights raise a provenance question; see Licensing below), write the biometric-use reading (session-only, no identification, including bystander voices processed in public during M3), get the owner's D11 decision, then run the accepted candidates on the S25 CPU through sherpa-onnx's speaker-embedding extractor (or the chosen engine's equivalent) on recorded consenting audio: RTF per window length, memory, embedding similarity on same vs different speakers. Ends with a decision record and a measurement record. Concept: speaker embeddings and what they can and cannot tell. | `asr-benchmark` `phase-4/task-06-engine-decision` (which engine is already on board); `audio-capture` `task-05-audio-recording-and-av-sync` | D6 (if sherpa-onnx is not the ASR engine, a second native library is needed) |
| `task-03-embedding-turn-detector` | Embedding-based turn changes (only if D11 allows) | Engine-free detector behind `IVoiceCueSource`: embeddings over sliding windows within VAD speech, cosine distance between adjacent windows, change points with hysteresis and minimum segment length; compare against the task-01 baseline on the same labelled sessions. Ends with EditMode tests and a replay comparison. Concept: change-point detection on a distance signal. | task-01, task-02 | Window length and RTF from task-02; dropped if D11 stops embeddings |
| `task-04-session-voice-clusters` | Session-local voice clusters (only if D11 allows) | Online clustering of speech segments into anonymous `v1`, `v2`, … for the current session (centroids in memory, cleared at session end), with a confidence and an "uncertain" result; `voice/cluster` events carry labels and distances only and are persisted only in consented eval sessions; optional wearer-voice hint (the cluster whose segments are loud while visible faces are inactive), tested as a hypothesis. Ends with EditMode tests (including "nothing persists outside eval sessions") and replay purity scores. Concept: online clustering and why it drifts. | task-03 | Real sessions may show clusters merge for similar voices; dropped if D11 stops embeddings |
| `task-05-voice-cue-integration` | Voice cue in the app | Device implementation on the 16 kHz path fed by the composition root's fan-out of the resampled stream (ROADMAP convention 13), selecting the heuristics-only or embedding-based cue per D11; emits `voice/*` events through `IEventSink` under the privacy gate; installed via a contributor; device run under the full pipeline with queue and thermal measurement. Ends with a rung-4 run and an events check. Concept: adding a worker-thread stage without breaking the real-time budget. | task-01 (and task-04 if D11 allows); `asr-integration` `phase-1/task-01-recognizer-interface` (`AudioToRecognizerPump` pattern); `captions-anchoring` `task-05-m1-pipeline-wiring` (composition root) | Thermal headroom left after M1 |
| `task-06-wearer-voice-enrollment` | Opt-in wearer voice enrollment (only if D11 allows) | Owner decision D17 (2026-12-24): the wearer may enroll their own voice once (a short guided reading in a dev-build or settings flow, explicit opt-in). The resulting own-voice profile (embedding centroid plus metadata, no audio) is biometric data: stored locally in app-specific storage, deletable from the app in one step (deletion removes the file and any cached copy, tested), never exported or uploaded, never written into session recordings or the pipeline event log, never pulled by the session tools, and never used for anyone else; bystander voices are never enrolled or stored. Behind `IVoiceCueSource` it adds a `wearer_likelihood` cue that `association-v2` uses to hide confident wearer speech (the M1 heuristics remain the fallback). Ends in EditMode tests (profile save/load/delete, deletion leaves no copy, the profile never appears in a recorded session directory, the event log or a pull, never-persisted-for-others checks) and a replay/device run measuring correctly hidden wearer speech vs wrongly hidden real speech (`wearer_hidden`, `real_speech_hidden`). Concept: speaker verification (one enrolled target vs everyone else) and its thresholds. | task-02, task-05; `captions-anchoring` `task-04-association-v1` (M1 wearer heuristics) | D11 outcome; embedding quality on the processed glasses audio; how well M1 heuristics already hide wearer speech |

## Concepts the owner will learn

- Speaker recognition vs verification vs diarization — [Speaker recognition](https://en.wikipedia.org/wiki/Speaker_recognition), [Speaker diarisation](https://en.wikipedia.org/wiki/Speaker_diarisation)
- Speaker embeddings (CAM++) — [CAM++ (arXiv 2303.00332)](https://arxiv.org/abs/2303.00332)
- Cosine similarity between embeddings — [Cosine similarity](https://en.wikipedia.org/wiki/Cosine_similarity)
- Change-point detection — [Change detection](https://en.wikipedia.org/wiki/Change_detection)
- On-device extraction with sherpa-onnx — [sherpa-onnx speaker identification docs](https://k2-fsa.github.io/sherpa/onnx/speaker-identification/index.html)

## Key decisions

- **D11** (roadmap): voice-continuity model and its legal reading, including bystander voices processed in public during M3 — decided in task-02 by the owner
- **D-voice-continuity-1: window length and hop** — from task-02/03 measurements (latency vs accuracy)
- **D-voice-continuity-2: wearer voice** — decided by the owner 2026-12-24 (D17): the design target is recognising and hiding the wearer's own speech, tuned so real speech from others is not dropped. M1 uses heuristics (`captions-anchoring` `task-04-association-v1`); M2 adds the opt-in enrollment in task-06. Open part: the cue thresholds, owner-set before measuring, from replay results

## Dependencies

- M1 done: `audio-capture` (VAD, 16 kHz path), `asr-benchmark` `phase-4/task-06-engine-decision` (engine and native library), `asr-integration` (pump pattern, model provisioning `tools/models/fetch-models.sh`, `ModelProvisioner`), `timebase-replay` (labels, events), `m1-evaluation` (scoring tools)
- Labelled multi-speaker sessions from `multi-speaker-tracking` `task-02-multi-speaker-replay-suite` (or recorded here if that plan has not run)
- Feeds `association-v2`, which depends on the voice-cue contract and the heuristics-only cue (task-01, task-05), not on embeddings

## Contracts

- Produces: the `voice` Stage with `voice/turn` and `voice/cluster` types, added through the `timebase-replay/contracts/pipeline-events.md` change protocol (new Stage value: table row plus Change Log; the merged KB doc is the source of truth by then); `IVoiceCueSource` and plan contract `contracts/voice-cue.md` (task-01), consumed by `association-v2`
- Consumes: session-format labels, recognizer/pump timing

## Key Files (expected)

| File/Directory | Relevance |
|---|---|
| `SCS-Unity-Project/Assets/SCS/Core/Voice/` | Detector, clustering, cue interface (engine-free) |
| `SCS-Unity-Project/Assets/SCS/Android/Voice/`, an `.androidlib` or the ASR wrapper | Embedding extraction bridge |
| `tools/models/models.manifest.json` | Embedding model entry (license recorded first) |
| `RESEARCH.md` | Candidate licenses, training-data provenance, D11 record |
| `docs/measurements/` | Benchmark and evaluation records |

## Licensing (checked 2026-12-24; re-verify when detailed)

- 3D-Speaker toolkit: Apache-2.0 (GitHub). ModelScope model pages for `iic/speech_campplus_sv_zh_en_16k-common_advanced`, `iic/speech_campplus_sv_en_voxceleb_16k` and `iic/speech_eres2net_sv_en_voxceleb_16k` list Apache License 2.0.
- sherpa-onnx (Apache-2.0) publishes ONNX exports of 3D-Speaker, WeSpeaker and NeMo speaker models in its `speaker-recongition-models` release.
- WeSpeaker code: Apache-2.0; its English models are VoxCeleb-trained.
- VoxCeleb: the Oxford VGG pages say the metadata is CC BY-SA 4.0 and the audio is no longer distributed there; the audio itself came from YouTube. The legal status of weights trained on it is not settled by the model license alone — an open question for D11 (not legal advice).
- NeMo TitaNet: NVIDIA model license terms to check when detailed (unverified here).
- Qualcomm runtime terms reportedly restrict biometric uses (RESEARCH.md Licensing: reportedly, not independently verified) — relevant only if embeddings ever run on QNN.

## Open Questions

- Is a session-only, non-identifying speaker embedding "biometric processing" under the terms of the chosen model and any applicable law, including for bystander voices processed in public (M3 hall)? — provisional: treat it as sensitive (embedding values in memory only, derived labels only in consented eval sessions, no identification) and record the reading in D11; legal advice is the owner's call
- Does the 16 kHz path need a separate VAD-gated buffer for embeddings? — provisional: the composition root fans the resampled stream out to this stage (ROADMAP convention 13 allows fan-out of derived streams), with its own consumer queue
- Can the wearer's voice be found without enrollment? — provisional: the M1 heuristics (level, forward pickup, inactive visible faces) are the baseline; task-06 measures how much the opt-in enrollment adds

## Risks

- License or provenance blocks every model — kill criterion 1; the heuristics-only cue (task-01) keeps `association-v2` unblocked
- Similar voices merge — confidence and "uncertain" output; association abstains
- Extra CPU load pushes thermals over — measured in task-01 and task-04; NPU track option
- Privacy perception — documented safeguards and a test that nothing persists
- The wearer's own voice profile (task-06) is biometric data — privacy risk area (both reviews, then re-review): local-only, deletable, never exported, never in recordings, event logs or session pulls, consent recorded; a D11 reading covers storing it
- Identity creep — captions stay anonymous (roadmap D17/owner answer 2026-12-24): no names and no profiles of other people; the wearer's opt-in profile is the only stored voice profile

## Success Criteria

- [ ] Voice-cue contract and heuristics-only cue delivered and evaluated (independent of D11)
- [ ] D11 decided with live license evidence
- [ ] If D11 allows: extraction RTF and queue behaviour measured on the S25 under full load
- [ ] If D11 allows: the embedding turn-change detector beats the heuristics-only baseline on labelled sessions
- [ ] No embedding values on disk or in events, and cluster labels/distances only in consented eval sessions (tested)
- [ ] If task-06 runs: the wearer profile is opt-in, deletable in one step, and absent from recordings, event logs, pulls and exports (tested)
- [ ] Cue consumed by `association-v2` with a measured effect
- [ ] All tests pass; KB docs updated

## References

- **Related plans**: [multi-speaker-tracking](../multi-speaker-tracking/overview.md), [association-v2](../association-v2/overview.md), [asr-integration](../asr-integration/overview.md), [audio-capture](../audio-capture/overview.md)
- **Sources**: [3D-Speaker](https://github.com/modelscope/3D-Speaker), [sherpa-onnx speaker models](https://github.com/k2-fsa/sherpa-onnx/releases/tag/speaker-recongition-models), [VoxCeleb2 page](https://www.robots.ox.ac.uk/~vgg/data/voxceleb/vox2.html)
- Links checked 2026-12-24
