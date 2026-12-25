# Plan: Offline translation of foreign-language speech into captions

**Status**: not-started
**Type**: product
**Created**: 2026-12-24
**Target Date**: none (optional before the Open Sauce demo, not a demo priority; not hard-gated on the demo)
**Issue**: none
**Base branch**: master
**Plan branch**: plan/offline-translation
**Unattended**: not checked
**Roadmap**: [ROADMAP](../ROADMAP.md) — optional before the demo, not a priority (D22)
**Detail level**: outline — no task files yet; detail with create-plan when the dependencies below have finished (see ROADMAP section 9).

## Outcome

**Before**: SCS captions English speech only, attributed to visible speakers or shown in the panel. Speech in another language produces wrong English words or nothing useful.
**After**: When someone speaks a supported foreign language, the phone recognizes it offline, identifies the language, and shows captions translated into the wearer's primary language (set at first run; default English), following the same attribution and abstain rules. Added latency and thermal cost are measured, and translation turns itself off when there is not enough headroom.
**Measure**: On the Mac: language-identification accuracy, source-language ASR error (WER/CER), and translation quality (BLEU/chrF, optionally COMET) on scripted multilingual sessions with consenting speakers and on licensed corpora. On the S25: added latency per final segment and thermal status under the full room-mode load, recorded per AGENTS.md constraint 2 (including `build_type` and script-debugging state). Plus the owner's rung-5 readability check.
**Hypothesis**: A cascade of language identification, a multilingual offline ASR model and a small offline MT model, run on final segments only, adds a bounded delay that is acceptable for captions, if measured headroom after M2 allows a second and third model on the phone.

## Objective

Add offline captions for speech in other languages, translated into the wearer's primary language (default English), for one owner-chosen source language first, chosen and gated by measured quality, latency, thermal headroom and licensing.

## Scope

### In Scope
- A primary-language setting (first-run choice, default English) that the caption pipeline uses as the translation target
- Spoken language identification on speech segments, so English speech keeps the existing English ASR path and other languages go to the multilingual path
- A multilingual (or source-language) offline ASR model for the first chosen source language
- A survey of offline language-ID, multilingual ASR and MT candidates with licenses checked against GPL-3.0 and constraint 4, and the choice of the first source language (owner decision)
- Mac-side quality benchmarks (language ID, source ASR, translation; cascade errors) and a device latency, thermal and memory benchmark under the full pipeline load
- `ILanguageIdentifier` and `ITranslator` interfaces in `SCS.Core`, integration on final segments, a headroom-based off switch, and additive pipeline events
- Translation display (translation, optionally with the original) with the existing caption layout and settings, and an owner/wearer check

### Out of Scope
- Being a demo requirement — this plan may start once M2 is reliable and there is headroom, but it is not a demo priority (D22); English captions and placement come first
- Translating out of the primary language (for example English into Spanish) — the direction is other languages into the wearer's language
- Speech-to-speech or audio output — captions only
- Cloud or remote ASR or translation of any kind — constraint 1
- Many source languages at once — one first; more only after it is measured
- Speaker identity — captions stay anonymous (owner decision 2026-12-24)

## Kill Criteria (provisional)

- No candidate cascade both fits the measured headroom under M2 load (thermal status stays below the owner-set level and added latency per final segment stays below the owner-set limit, both recorded before measuring) and reaches acceptable source-ASR and translation quality for the chosen language → stop; record the measurements.
- The chosen language's only adequate models have licenses that forbid distribution in a GPL-3.0 app (for example non-commercial or custom restrictive terms) → choose another language or stop.
- Language identification misroutes English speech often enough to damage the existing English captions (owner-set maximum, recorded before measuring) → keep the multilingual path behind an explicit manual language setting, or stop.
- Translation degrades attribution or caption stability in the owner's rung-5 check (captions jump, or late translations attach to the wrong speaker) → keep translation panel-only or stop.

## Verification Strategy (provisional)

- Candidate licensing → `RESEARCH.md` rows before any download (convention 9)
- Quality → Mac-side scripts reporting language-ID accuracy, source WER/CER, BLEU/chrF (and COMET if used) on reference transcripts and ASR output (pytest-checked tooling; not a Unity rung, ROADMAP convention 15)
- Device cost → on-device benchmark under full load (rung 4 for the app, or rung-4-equivalent for a standalone harness), results per constraint 2; any latency from Editor replay is host latency, diagnostic only
- Integration → EditMode tests of the language router, translator interface, queueing and off switch (rung 2); PlayMode replay test with fake identifier, recognizer and translator (rung 3); device run (rung 4)
- Readability → owner rung-5 check
- Risk areas (licensing of new models; frame budget; native interop for the runtimes) → both reviews plus a re-review when detailed

## Outline blocks

| Proposed task path | Title | Scope (one paragraph) | Depends on | Likely to change because… |
|---|---|---|---|---|
| task-01-candidates-licenses-and-language | Candidates, licenses and first source language | Survey offline spoken-language-ID models, multilingual/source-language ASR models and MT models and runtimes (candidates below), check each license live against GPL-3.0 and constraint 4, record them in `RESEARCH.md`, and get the owner's choice of the first source language and the primary-language default (English). Ends in a decision record and license rows. Main concept: how speech and MT models are packaged, licensed and chained. | M2 reliable (`m2-evaluation` merged); `release-licensing` notices pattern if already merged | New releases by the time this starts |
| task-02-mac-cascade-benchmark | Mac-side cascade benchmark | On scripted multilingual sessions with consenting speakers (and licensed corpora where available), measure language-ID accuracy, source-language ASR error, and translation quality of reference transcripts versus ASR output, so ASR and language-ID errors cascading into translation are visible. Scores with sacrebleu (and optionally COMET locally). Ends in a comparison table regenerated by one command, with pytest checks. Main concept: evaluating a cascaded speech-translation pipeline. | task-01 | Which candidates survive task-01 |
| task-03-device-cost-benchmark | Device latency, thermal and memory benchmark | Run the top language-ID, ASR and MT candidates on the S25 (sherpa-onnx, CTranslate2, Bergamot/Marian native or ONNX Runtime, whichever has a workable Android build) under the full room-mode pipeline load, measuring added latency per final segment, memory and thermal status over the owner-set session length. Ends in a results file per constraint 2 and decision D-offline-translation-2. Main concept: running additional models on a phone that is already under load. | task-02; `m2-evaluation` `task-04-live-room-sessions` (load baseline); `npu-acceleration` results if available | NPU adoption (D14) changing the available headroom |
| task-04-language-routing-and-translation | Language routing and translation integration | A primary-language setting, an `ILanguageIdentifier` that routes each speech segment to the English recognizer or the multilingual recognizer, an `ITranslator` translating final segments into the primary language on a worker thread with a bounded queue, a headroom-based off switch driven by thermal status, native bridges per the native bridge pattern, model files fetched at build time into StreamingAssets through `tools/models/fetch-models.sh` and copied by `ModelProvisioner` (ROADMAP convention 6; nothing is downloaded at runtime, constraint 1), and events `mt/translated` and `mt/skipped` through `IEventSink`. **Split point** (ROADMAP convention 16) after one foreign-language segment is recognized and translated on device. Ends in EditMode/PlayMode tests and a device run. Main concept: cascaded pipelines, routing and backpressure. | task-03; `asr-integration` (recognizer interface, `AudioToRecognizerPump`, transcript model); the composition root's fan-out of the 16 kHz stream (roadmap convention 13) | The chosen runtimes' Android packaging (libc++_shared, ROADMAP convention 11) |
| task-05-translation-ux-and-acceptance | Translation display and acceptance | Show the translation (optionally with the original) using `caption-ux-room`'s layout and settings, following the same anchor/panel decision, with clear marking of translated text and of the detected source language. Then an owner/wearer check and an acceptance run against owner-set thresholds. Ends in a results file and the owner's rung-5 judgement. Main concept: presenting machine translation honestly. | task-04; `caption-ux-room` merged | Wearer feedback |

## Candidate dependencies (licenses as published on 2026-12-24; re-check when detailing)

| Candidate | What | License as published | GPL-3.0 note |
|---|---|---|---|
| Whisper (OpenAI) code and checkpoints (e.g. `openai/whisper-small` on Hugging Face) | Multilingual ASR with built-in language identification (non-streaming) | Code MIT (GitHub); `whisper-small` model card Apache-2.0 | Compatible; non-streaming, so latency and device cost need measuring |
| whisper.cpp | C/C++ Whisper runtime | MIT | Compatible; Android build feasibility to check |
| sherpa-onnx spoken language identification | Language ID (uses Whisper-family models) | Apache-2.0 (runtime) | Compatible; model license per the chosen model |
| SpeechBrain `lang-id-voxlingua107-ecapa` | Spoken language ID model | Apache-2.0 (model card); VoxLingua107 training-data terms unverified | Verify dataset terms before shipping |
| SenseVoiceSmall (FunAudioLLM) | Multilingual ASR | Hugging Face license tag "other" (custom) | **Unverified / likely excluded** until the custom terms are read |
| Moonshine non-English models | Source-language ASR | Non-commercial (RESEARCH.md) | **Excluded** (constraint 4) |
| OPUS-MT models (Helsinki-NLP, Marian format, e.g. `opus-mt-es-en`) | Per-pair MT models into English | Apache-2.0 on the model cards checked (per-pair cards vary; check each) | Apache-2.0 is compatible with GPLv3 |
| Marian NMT | C++ MT toolkit | MIT (`LICENSE.md`; GitHub's API reports NOASSERTION) | Compatible |
| Mozilla translations and bergamot-translator | Small distilled models and native/WASM runtime | MPL-2.0 for the repositories; per-model licenses unverified | MPL-2.0 allows combination with GPL (section 3.3); verify per model |
| CTranslate2 4.9.5 | Fast inference runtime for Marian/OPUS-MT/M2M/Whisper models | MIT | Compatible; Android build feasibility unverified |
| ONNX Runtime 1.32.0 | Alternative runtime | MIT | Compatible |
| M2M-100 418M (Meta) | Many-to-many MT model | MIT (Hugging Face card) | Compatible; size and device cost to measure |
| NLLB-200 (Meta) | Many-to-many MT model | CC-BY-NC-4.0 | **Excluded**: non-commercial terms conflict with constraint 4 |
| sacrebleu 2.6.0 (Mac) | BLEU/chrF | Apache-2.0 | Dev-only |
| unbabel-comet 2.2.7 (Mac, optional) | COMET metric; `wmt22-comet-da` model | Apache-2.0 (code and model card) | Dev-only; large model, Mac only |

## Concepts the owner will learn

- Spoken language identification — [Language identification](https://en.wikipedia.org/wiki/Language_identification), [sherpa-onnx spoken language identification](https://k2-fsa.github.io/sherpa/onnx/spoken-language-identification/index.html)
- Multilingual speech recognition — [Whisper](https://github.com/openai/whisper)
- Neural machine translation — [Neural machine translation](https://en.wikipedia.org/wiki/Neural_machine_translation)
- Efficient MT toolkits — [Marian: Fast Neural Machine Translation in C++ (ACL 2018)](https://aclanthology.org/P18-4020/)
- On-device MT runtimes — [CTranslate2 documentation](https://opennmt.net/CTranslate2/)
- MT evaluation — [BLEU](https://en.wikipedia.org/wiki/BLEU), [sacrebleu](https://github.com/mjpost/sacrebleu)

## Key decisions

| ID | Decision | Options | When / how decided |
|---|---|---|---|
| D22 (roadmap) | Direction and timing | Decided by the owner 2026-12-24: other languages into the wearer's primary language (default English); optional before the demo, not a priority, not hard-gated on the demo | — |
| D-offline-translation-1 | First source language | Owner's choice | task-01 |
| D-offline-translation-2 | Language-ID, ASR and MT models and runtimes | Whisper-family or source-language ASR via sherpa-onnx/whisper.cpp/CTranslate2; OPUS-MT via CTranslate2 or Marian; Bergamot models; M2M-100 via ONNX Runtime | task-03, from measured quality, device cost and license |
| D-offline-translation-3 | Display mode | Translation only; translation plus original; per-setting | task-05, from the owner/wearer check |
| D14 (roadmap) | NPU adoption | — | `npu-acceleration`; affects headroom |
| D13 (roadmap) | Linking exception and notices | — | `release-licensing`; new models need notices before any distribution |

## Dependencies

- M2 reliable: `m2-evaluation` merged (load baseline, labelled sessions); not gated on the demo (D22)
- `caption-ux-room` merged (layout and settings), `asr-integration` merged (recognizer interface, final segments)
- `release-licensing` decisions applied to any new shipped model before distribution

## Contracts

- Consumes `asr-integration/contracts/recognizer-events.md` (final segments) and `timebase-replay/contracts/pipeline-events.md`
- Adds the new `mt` stage and the `mt/translated` and `mt/skipped` types (with the detected source language) through the pipeline-events change protocol (a table row plus a Change Log entry), as the first plan to emit them

## Key Files (expected)

| File/Directory | Relevance |
|---|---|
| `SCS-Unity-Project/Assets/SCS/Core/Translation/` | `ILanguageIdentifier`, `ITranslator`, router, queue and off switch (task-04) |
| `SCS-Unity-Project/Assets/Plugins/Android/` | Language-ID, multilingual ASR and translator runtime bridges (task-04) |
| `tools/eval/scs_eval/` | Cascade quality scripts (task-02) |
| `tools/models/models.manifest.json` | Model fetch entries, fetched at build time into StreamingAssets (ROADMAP convention 6; never at runtime) |
| `RESEARCH.md` | License rows (task-01) |

## Open Questions

- Translate partial text or only final segments? — provisional: final segments only (partials change, and translating them would multiply work and flicker).
- Show translation on anchored captions or only in the panel? — provisional: follow the same placement decision, with a panel-only fallback (kill criterion 4).
- Streaming or segment-level multilingual ASR? — provisional: segment-level on VAD segments first (Whisper-family models are non-streaming); measure the added delay.
- Is quality on noisy ASR output acceptable? — provisional: unknown; task-02 measures reference vs ASR input separately.

## Risks

- Thermal headroom after M2 too small for extra models — gated by measurement (kill criterion 1); runs only on final segments with an off switch
- Language ID misroutes English — measured; manual language setting as fallback (kill criterion 3)
- License uncertainty for per-language models — check each model card live; exclude non-commercial or unreviewed custom terms
- Translation latency makes captions late or mismatched with speakers — translated text is keyed to the segment's attribution, never re-attributed
- APK size growth from runtimes and models — measure; models are fetched at build time into StreamingAssets and copied on first run by `ModelProvisioner` (convention 6), never downloaded at runtime (constraint 1)

## Success Criteria

- [ ] One foreign source language recognized and translated offline into the primary language on the S25, with measured language-ID accuracy, quality, added latency and thermal cost
- [ ] English speech keeps the existing English path (misrouting below the owner-set maximum)
- [ ] Translation follows attribution and abstain rules and can switch itself off when headroom runs out
- [ ] All new models and runtimes recorded with licenses and notices
- [ ] All tests pass; KB docs written

## References

- `README.md` target experience; `TODO.md` "Later"; `RESEARCH.md` licensing; ROADMAP D22
- Links checked 2026-12-24 (all returned 200)
