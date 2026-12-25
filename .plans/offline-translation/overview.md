# Plan: Offline translation of captions (after the demo)

**Status**: not-started
**Type**: product
**Created**: 2026-12-24
**Target Date**: none (after the Open Sauce demo; ROADMAP "Later")
**Issue**: none
**Base branch**: master
**Plan branch**: plan/offline-translation
**Unattended**: not checked
**Roadmap**: [ROADMAP](../ROADMAP.md) — Later (after M3 and the demo)
**Detail level**: outline — no task files yet; detail with create-plan when the dependencies below have finished (see ROADMAP section 9).

## Outcome

**Before**: SCS captions English speech, attributed to visible speakers or shown in the panel. A wearer who reads another language better gets nothing extra.
**After**: For one owner-chosen language pair, final English caption segments are translated on the phone with no network, and shown with the original or instead of it, following the same attribution and abstain rules. Added latency and thermal cost are measured, and translation turns itself off when there is not enough headroom.
**Measure**: Translation quality on scripted reference transcripts and on real ASR output (BLEU/chrF, optionally COMET, on the Mac), added latency per final segment and thermal status on the S25 under the full room-mode load, recorded per AGENTS.md constraint 2. Plus the owner's rung-5 readability check.
**Hypothesis**: A small offline neural MT model, run on final (stable) segments only, adds a bounded delay that is acceptable for captions. That holds only if measured headroom after M2/M3 allows it, which is why this plan comes after the demo.

## Objective

Add offline translation of final caption segments for one language pair, chosen and gated by measured quality, latency, thermal headroom and licensing.

## Scope

### In Scope
- A survey of offline MT candidates with licenses checked against GPL-3.0 and constraint 4, and the choice of a first language pair (owner decision)
- A Mac-side quality benchmark on scripted reference transcripts and on real ASR output
- A device latency, thermal and memory benchmark under the full pipeline load
- An `ITranslator` interface in `SCS.Core`, integration on final segments, a headroom-based off switch, and additive pipeline events
- Translation display (original plus translation, or translation only) with the existing caption layout and settings, and an owner/wearer check

### Out of Scope
- Anything before the demo — English captions and placement come first (README, TODO "Later")
- Speech-to-speech or audio output — captions only
- Cloud or remote translation of any kind — constraint 1
- Non-English source speech — needs a different ASR model (separate plan)
- Many language pairs at once — one pair first; more only after it is measured

## Kill Criteria (provisional)

- No candidate both fits the measured headroom after M2/M3 load (thermal status stays below the owner-set level and added latency per final segment stays below the owner-set limit, both recorded before measuring) and has acceptable quality on the chosen pair → stop; record the measurements.
- The chosen pair's only adequate models have licenses that forbid distribution in a GPL-3.0 app (for example non-commercial terms) → choose another pair or stop.
- Translation degrades attribution or caption stability in the owner's rung-5 check (captions jump, or late translations attach to the wrong speaker) → keep translation panel-only or stop.

## Verification Strategy (provisional)

- Candidate licensing → `RESEARCH.md` rows before any download (convention 9)
- Quality → Mac-side scripts reporting BLEU/chrF (and COMET if used) on reference transcripts and ASR output (pytest-checked tooling; not a Unity rung, ROADMAP convention 15)
- Device cost → on-device benchmark under full load (rung 4 for the app, or rung-4-equivalent for a standalone harness), results per constraint 2
- Integration → EditMode tests of the translator interface, queueing and off switch (rung 2); PlayMode replay test with a fake translator (rung 3); device run (rung 4)
- Readability → owner rung-5 check
- Risk areas (licensing of new models; frame budget; native interop for the MT runtime) → both reviews plus a re-review when detailed

## Outline blocks

| Proposed task path | Title | Scope (one paragraph) | Depends on | Likely to change because… |
|---|---|---|---|---|
| task-01-mt-candidates-and-licenses | MT candidates, licenses and language pair | Survey offline MT models and runtimes (candidates below), check each license live against GPL-3.0 and constraint 4, record them in `RESEARCH.md`, and get the owner's choice of the first language pair. Ends in a decision record and license rows. Main concept: how neural MT models are packaged and licensed. | M3 done; `release-licensing` (notices and linking-exception pattern) | New releases by the time this starts |
| task-02-mac-quality-benchmark | Mac-side quality benchmark | Translate English reference transcripts from the scripted sessions, and the ASR output for the same sessions, with each candidate. Score BLEU/chrF with sacrebleu, and optionally COMET on the Mac (model files local, never user media sent anywhere). Ends in a comparison table regenerated by one command, with pytest checks. Main concept: MT evaluation metrics, and how ASR errors cascade into translation. | task-01; `m1-evaluation`/`m2-evaluation` labelled sessions (consenting) | Which candidates survive task-01 |
| task-03-device-cost-benchmark | Device latency, thermal and memory benchmark | Run the top candidates on the S25 (CTranslate2, Bergamot/Marian native or ONNX Runtime, whichever has a workable Android build) under the full room-mode pipeline load, measuring added latency per final segment, memory and thermal status over the owner-set session length. Ends in a results file per constraint 2 and decision D-offline-translation-2. Main concept: running a second model on a phone that is already under load. | task-02; `m2-evaluation` `task-04-live-room-sessions` (load baseline); `npu-acceleration` results if available | NPU adoption (D14) changing the available headroom |
| task-04-translator-integration | Translator integration | An `ITranslator` interface in `SCS.Core`, a native bridge for the chosen runtime (C# interface, Editor stub, Android implementation per the native bridge pattern), translation of final segments on a worker thread with a bounded queue, a headroom-based off switch driven by thermal status, model files fetched at build time into StreamingAssets through `tools/models/fetch-models.sh` and copied to app storage by `ModelProvisioner` (ROADMAP convention 6; nothing is downloaded at runtime, constraint 1), and events `mt/translated` and `mt/skipped` through `IEventSink`. **Split point** (ROADMAP convention 16) after the bridge runs one segment on device: the queue, off switch and events can continue in a new session on the same task branch. Ends in EditMode/PlayMode tests and a device run. Main concept: cascaded pipelines and backpressure. | task-03; `asr-integration` transcript model (final segments) | The chosen runtime's Android packaging (libc++_shared, ROADMAP convention 11) |
| task-05-translation-ux-and-acceptance | Translation display and acceptance | Show the translation with or instead of the original, using `caption-ux-room`'s layout and settings, following the same anchor/panel decision, and with clear marking of translated text. Then an owner/wearer check and an acceptance run against owner-set thresholds. Ends in a results file and the owner's rung-5 judgement. Main concept: presenting machine translation honestly. | task-04; `caption-ux-room` merged | Wearer feedback |

## Candidate dependencies (licenses as published on 2026-12-24; re-check when detailing)

| Candidate | What | License as published | GPL-3.0 note |
|---|---|---|---|
| OPUS-MT models (Helsinki-NLP, Marian format, e.g. `opus-mt-en-es`) | Per-pair MT models | Apache-2.0 on the Hugging Face model card checked (per-pair cards vary; check each) | Apache-2.0 is compatible with GPLv3 |
| Marian NMT | C++ MT toolkit | MIT (`LICENSE.md`; GitHub's API reports NOASSERTION) | Compatible |
| Mozilla translations (successor to the archived `firefox-translations-models`) and bergamot-translator | Small distilled models and native/WASM runtime | MPL-2.0 for the repositories; per-model licenses unverified | MPL-2.0 allows combination with GPL (section 3.3); verify per model |
| CTranslate2 4.9.5 | Fast inference runtime for Marian/OPUS-MT/M2M models | MIT | Compatible; Android build feasibility unverified |
| ONNX Runtime 1.32.0 | Alternative runtime | MIT | Compatible |
| M2M-100 418M (Meta) | Many-to-many MT model | MIT (Hugging Face card) | Compatible; size and device cost to measure |
| NLLB-200 (Meta) | Many-to-many MT model | CC-BY-NC-4.0 | **Excluded**: non-commercial terms conflict with constraint 4 |
| sacrebleu 2.6.0 (Mac) | BLEU/chrF | Apache-2.0 | Dev-only |
| unbabel-comet 2.2.7 (Mac, optional) | COMET metric; `wmt22-comet-da` model | Apache-2.0 (code and model card) | Dev-only; large model, Mac only |

## Concepts the owner will learn

- Neural machine translation — [Neural machine translation](https://en.wikipedia.org/wiki/Neural_machine_translation)
- Efficient MT toolkits — [Marian: Fast Neural Machine Translation in C++ (ACL 2018)](https://aclanthology.org/P18-4020/)
- On-device MT runtimes — [CTranslate2 documentation](https://opennmt.net/CTranslate2/)
- Small distilled MT models for local use — [Bergamot project](https://browser.mt/)
- MT evaluation — [BLEU](https://en.wikipedia.org/wiki/BLEU), [sacrebleu](https://github.com/mjpost/sacrebleu)

## Key decisions

| ID | Decision | Options | When / how decided |
|---|---|---|---|
| D-offline-translation-1 | First language pair | Owner's choice | task-01 |
| D-offline-translation-2 | Model and runtime | OPUS-MT via CTranslate2 or Marian; Bergamot models via bergamot-translator; M2M-100 via ONNX Runtime | task-03, from measured quality, device cost and license |
| D-offline-translation-3 | Display mode | Original plus translation; translation only; per-setting | task-05, from the owner/wearer check |
| D14 (roadmap) | NPU adoption | — | `npu-acceleration`; affects headroom |
| D13 (roadmap) | Linking exception and notices | — | `release-licensing`; new models need notices before any distribution |

## Dependencies

- M3 complete and the demo done (ROADMAP "Later": translation only after English captions and placement are reliable)
- `caption-ux-room` merged (layout and settings), `asr-integration` merged (final segments), `m2-evaluation` merged (load baseline, labelled sessions)
- `release-licensing` decisions applied to any new shipped model

## Contracts

- Consumes `asr-integration/contracts/recognizer-events.md` (final segments) and `timebase-replay/contracts/pipeline-events.md`
- Adds the new `mt` stage and the `mt/translated` and `mt/skipped` types through the pipeline-events change protocol (a table row plus a Change Log entry), as the first plan to emit them

## Key Files (expected)

| File/Directory | Relevance |
|---|---|
| `SCS-Unity-Project/Assets/SCS/Core/Translation/` | `ITranslator`, queue and off switch (task-04) |
| `SCS-Unity-Project/Assets/Plugins/Android/` | Translator runtime bridge (task-04) |
| `tools/eval/scs_eval/` | MT quality scripts (task-02) |
| `tools/models/models.manifest.json` | Model fetch entries, fetched at build time into StreamingAssets (ROADMAP convention 6; never at runtime) |
| `RESEARCH.md` | License rows (task-01) |

## Open Questions

- Translate partial text or only final segments? — provisional: final segments only (partials change, and translating them would multiply work and flicker).
- Show translation on anchored captions or only in the panel? — provisional: follow the same placement decision, with a panel-only fallback (kill criterion 3).
- Is quality on noisy ASR output acceptable? — provisional: unknown; task-02 measures reference vs ASR input separately.

## Risks

- Thermal headroom after M2/M3 too small for a second model — gated by measurement (kill criterion 1); runs only on final segments with an off switch
- License uncertainty for per-pair models — check each model card live; exclude non-commercial models
- Translation latency makes captions late or mismatched with speakers — translated text is keyed to the segment's attribution, never re-attributed
- APK size growth from MT runtime and models — measure; models are fetched at build time into StreamingAssets and copied on first run by `ModelProvisioner` (convention 6), never downloaded at runtime (constraint 1)

## Success Criteria

- [ ] One language pair translated offline on the S25, with measured quality, added latency and thermal cost
- [ ] Translation follows attribution and abstain rules and can switch itself off when headroom runs out
- [ ] All new models and runtimes recorded with licenses and notices
- [ ] All tests pass; KB docs written

## References

- `README.md` target experience; `TODO.md` "Later"; `RESEARCH.md` licensing
- Links checked 2026-12-24 (all returned 200)
