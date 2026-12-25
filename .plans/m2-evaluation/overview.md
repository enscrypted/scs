# Plan: M2 evaluation: attribution metrics, multi-speaker sessions and room acceptance

**Status**: not-started
**Type**: technical
**Created**: 2026-12-24
**Target Date**: none
**Issue**: none
**Base branch**: master
**Plan branch**: plan/m2-evaluation
**Unattended**: not checked
**Roadmap**: [ROADMAP](../ROADMAP.md) — milestone M2 (room mode, 2–3 speakers)
**Detail level**: outline — no task files yet; detail with create-plan when the dependencies below have finished (see ROADMAP section 9).

## Outcome

**Before**: M1 evaluation measures one speaker: WER, latency, and seven placement outcomes (correct anchor, wrong anchor, wearer anchored, correct abstain, missed anchor, `wearer_hidden`, `real_speech_hidden`) with a single-track mapping rule. Nothing measures who was credited with which words when two or three people take turns, interrupt, overlap, get occluded or leave the frame. Nothing compares association v1 with v2 on the same sessions.
**After**: Scripted and live multi-speaker room sessions are measured with attribution accuracy and wrong-person rate reported separately from WER, broken down by condition (turn taking, interruption, overlap, occlusion, leaving frame, wearer speech). A replay regression suite compares association versions on the same recordings. M2 has a recorded acceptance result against thresholds the owner set before measuring.
**Measure**: The M2 results file in `docs/measurements/` with full constraint-2 metadata (including `build_type` and script-debugging state, per roadmap). It reports distributions (median and tail, n) for attribution metrics per condition, wrong-person rate, WER, the live first-partial latency proxy, reference-checked first-useful-text and stable-text latency from consented device eval sessions, and thermals over the owner-set session length at full load. Latency is a device result only when measured on the device; any latency from Editor replay is labelled host (Editor/Mac) latency, diagnostic, and excluded from pass/fail.
**Hypothesis**: Extending the M1 event-based metrics to N speakers (using the multi-speaker label-to-track mapping from `multi-speaker-tracking`, per-condition breakdowns and a confusion matrix), and running every association version over the same labelled replays, makes attribution errors visible and comparable before the demo work starts.

## Objective

Extend the M1 evaluation chain to room mode: multi-speaker metrics, a multi-speaker labelling and recording protocol, a replay regression suite, live room sessions with full-load thermals, and the M2 acceptance run.

## Scope

### In Scope
- Multi-speaker metrics in `tools/eval/scs_eval/`: attribution accuracy, wrong-person rate, a speaker-by-track confusion matrix, correct-abstain, missed-anchor, `wearer_hidden` and `real_speech_hidden` rates per speaker count, per-condition breakdowns, bootstrap confidence intervals, corrections and dismissals counted (from `caption-ux-room`)
- Using (not defining) the N-speaker label-to-track mapping, the consented person-to-face annotation and the additive-column rule for `labels.csv`, all owned by `multi-speaker-tracking` `task-02-multi-speaker-replay-suite`
- A scripted multi-speaker session protocol for evaluation (scripts with marked turns, interruptions, short overlaps, occlusion and leaving-frame cues), a consent template, and condition tags, labelled with the canonical `labels.csv` (`p1`–`p3`, `wearer`, `offscreen`)
- A replay regression suite: the same labelled sessions replayed through association v1 and v2 (and later versions)
- Live pipeline-mode room sessions: latency proxy, frame timing, thermals and battery at full load with 2–3 faces
- The M2 acceptance protocol, run and report

### Out of Scope
- Loud-hall and focus-mode evaluation — M3 (`noisy-audio`, `demo-readiness`)
- Building the association or tracking logic — `association-v2`, `multi-speaker-tracking`
- Defining the N-speaker mapping rule, the person-to-face annotation or the additive-column rule for `labels.csv` — `multi-speaker-tracking` `task-02-multi-speaker-replay-suite` owns them; this plan consumes them
- Public-space recordings — wait for decision D12
- NPU comparison — `npu-acceleration` (it reuses these tools)

## Kill Criteria (provisional)

- Labelled multi-speaker intervals map to a track (no `unmapped` outcome) for less than an owner-set share of labelled speech → the evaluation is not valid; stop and fix the data path (labelling, tracking or mapping) before reporting.
- Measurement overhead (event logging plus samplers) changes frame timing or ASR latency beyond the owner-set tolerance used in M1 → reduce logging before M2 numbers are taken.
- Fewer scripted multi-speaker sessions than the owner-set minimum can be recorded with consenting participants → M2 acceptance cannot be judged; record that and decide with the owner.

## Verification Strategy (provisional)

- Metric correctness → pytest with synthetic event streams and hand-computed expected values (reported as pytest results, not a Unity rung; ROADMAP convention 15)
- Consumption of the N-speaker mapping → pytest checks that this plan's metrics call the shared mapping function and count `unmapped` separately (the mapping itself is tested by `multi-speaker-tracking`)
- Replay regression suite → batch replays through `M1ReplayRunner` (or its M2 successor) in the Editor (rung 3), with outputs checked by pytest
- Live room sessions → device runs in pipeline mode with the recorder off (rung 4); thermals and battery from the `m1-evaluation` sampler
- Acceptance → owner rung-5 judgement plus the recorded results file
- Risk areas (privacy of participants and transcripts; measurement honesty) → consent procedure reviewed before recording; transcript text only in consenting eval sessions (the event-log text gate)

## Outline blocks

| Proposed task path | Title | Scope (one paragraph) | Depends on | Likely to change because… |
|---|---|---|---|---|
| task-01-multi-speaker-metrics | Multi-speaker metrics | Extend `scs_eval` with attribution accuracy, wrong-person rate, a speaker-by-track confusion matrix, correct-abstain, missed-anchor, `wearer_hidden` and `real_speech_hidden` rates per speaker count, per-condition breakdowns from label tags, bootstrap confidence intervals, and counts of corrections and dismissals. Reuse the M1 scoring rule (final event, highest `revision`, last `decision_seq`) and the seven M1 placement outcomes (correct abstain = labels `wearer` when not hidden, or `offscreen`; there is no `unknown` label value), generalised to N tracks. Optionally add pyannote.metrics diarization error for voice-continuity comparisons. Ends in pytest-covered metrics and a report generator. Main concept: evaluating attribution as classification with abstention. | `m1-evaluation` `task-01-metrics-scripts`; `timebase-replay/contracts/pipeline-events.md` | Event fields `association-v2` adds (for example candidate scores) |
| task-02-session-protocol-and-labels | Evaluation session protocol, consent and condition tags | The evaluation protocol for 2–3 speakers: scripts with marked turns, interruptions, short overlaps, occlusion and leaving-frame cues; a consent template; and condition tags (turn taking, interruption, overlap, occlusion, leaving frame, wearer speech) written as optional additive `labels.csv` columns under the additive-column rule that `multi-speaker-tracking` `task-02-multi-speaker-replay-suite` defines. Labels, person-to-face annotation and the N-speaker mapping come from that block's tooling and shared mapping function; this block does not define a mapping. Ends in recorded, labelled and tagged sessions from consenting participants (outside git) and a pytest check that the tags parse and that metrics use the shared mapping. Main concept: designing an evaluation protocol for multi-party conversation. | `multi-speaker-tracking` `task-02-multi-speaker-replay-suite` merged (mapping, annotation, additive-column rule); `timebase-replay` `phase-4/task-07-session-recorder` | How many participants the owner can recruit; which conditions M1/M2 results show matter |
| task-03-replay-regression-suite | Replay regression suite | Batch-replay every labelled session through the pipeline with association v1 and v2 (configurable), write events per run under `events/replay-NNN/`, and compare the metrics side by side. Ends in one command that regenerates the comparison table, plus a pytest check of the table generator. Main concept: regression testing for perception systems. | task-01, task-02; `captions-anchoring` `task-05-m1-pipeline-wiring` (`M1ReplayRunner`); `association-v2` | Whether `association-v2` adds its own replay entry point |
| task-04-live-room-sessions | Live room sessions and full-load thermals | Live pipeline-mode sessions (recorder off) in ordinary rooms with 2–3 consenting speakers: first-partial latency proxy from `audio/vad_start` with the measured VAD bias, plus reference-checked first-useful-text and stable-text latency in consented eval sessions (`eval_session` on, text allowed) by matching partials and finals to the scripted lines (onset still VAD-referenced plus measured bias), frame timing, thermal status and headroom, and battery over the owner-set session length, all with the sampler from `m1-evaluation` `task-02-perf-thermal-capture`. Ends in a results file per constraint 2. Main concept: sustained-load measurement. | task-01; `multi-speaker-tracking`, `association-v2`, `caption-ux-room` merged | M1 thermal results; whether `npu-acceleration` changed the backend |
| task-05-m2-acceptance | M2 acceptance | Thresholds the owner sets before measuring (TECHNICAL_DESIGN: define targets from observed conversational use), recorded and live runs, the results report, and TODO/README updates. Ends in `docs/measurements/m2-results-{date}.md` and the owner's rung-5 judgement. Main concept: acceptance testing with pre-registered thresholds. | task-01 to task-04 | Everything above |

## Concepts the owner will learn

- Precision, recall and abstention trade-offs — [Precision and recall](https://en.wikipedia.org/wiki/Precision_and_recall)
- Confusion matrices for attribution — [Confusion matrix](https://en.wikipedia.org/wiki/Confusion_matrix)
- Confidence intervals by resampling — [Bootstrapping (statistics)](https://en.wikipedia.org/wiki/Bootstrapping_(statistics))
- Diarization error metrics — [pyannote.metrics](https://pyannote.github.io/pyannote-metrics/)

## Key decisions

| ID | Decision | Options | When / how decided |
|---|---|---|---|
| D-m2-evaluation-1 | Condition tag vocabulary | The six conditions above; a finer split (for example overlap length bands) | task-02, from the M1 error analysis in `association-v2` `task-01-m1-error-analysis` |
| D-m2-evaluation-2 | M2 acceptance thresholds | Owner-set before measuring | task-05 |
| D10 (roadmap) | Association approach for M2 | — | `association-v2`; this plan measures it |
| D12 (roadmap) | Public-space recording | — | Not needed for M2 (room sessions with consenting participants only) |

## Dependencies

- `m1-evaluation` merged (`scs_eval` metrics, perf sampler, acceptance tooling)
- `multi-speaker-tracking` merged before task-02 (N-speaker mapping, person-to-face annotation, additive-column rule)
- `multi-speaker-tracking`, `association-v2` and `caption-ux-room` merged before task-03 to task-05 run on real output
- `voice-continuity` merged if its cue is to be evaluated separately (otherwise reported as "not included")

## Contracts

- Consumes `timebase-replay/contracts/pipeline-events.md` and `timebase-replay/contracts/session-format.md`
- Consumes the N-speaker mapping, the person-to-face annotation and the additive-column rule that `multi-speaker-tracking` `task-02-multi-speaker-replay-suite` adds to `session-format.md`; writes its condition tags as optional additive `labels.csv` columns under that rule (no contract change of its own)

## Key Files (expected)

| File/Directory | Relevance |
|---|---|
| `tools/eval/scs_eval/` | Metrics extensions (task-01), condition-tag parsing (task-02), regression table (task-03); the mapping function itself is owned by `multi-speaker-tracking` |
| `tools/eval/requirements.txt` | pyannote.metrics if adopted (license recorded first, convention 9) |
| `docs/measurements/m2-protocol.md`, `m2-results-{date}.md` | Protocol and results |
| `docs/ai-knowledge/development/` | One KB doc per block (convention 10) |

## Candidate dependencies (licenses as published on 2026-12-24; re-check when detailing)

| Candidate | License | GPL-3.0 note |
|---|---|---|
| pyannote.metrics 4.3.0 (PyPI) | MIT (per the project repository; PyPI shows no license field) — verify when detailing | Compatible; dev-only |
| numpy, scipy (already in `tools/eval`) | BSD | Compatible; dev-only |

## Open Questions

- Do overlaps get scored per word or per segment? — provisional: per final segment, as in M1, with an "overlap" condition tag.
- How does the M2 mapping relate to the M1 rule? — the M1 rule maps each labelled interval to the face track with the greatest confirmed share of that interval, provided it leads the next track by the named margin; otherwise the interval is `unmapped`. With several faces confirmed through a turn that rule cannot decide, which is why M2 uses the person-to-face annotation and N-speaker rule from `multi-speaker-tracking`.
- How is wearer speech in multi-speaker sessions scored? — decided with D17 (2026-12-24): as in M1 — `wearer_hidden` (hidden, correct) and correct abstain are correct; `wearer_anchored` and `real_speech_hidden` (others' speech hidden as the wearer's) are errors, reported separately.
- How many participants are needed? — provisional: as many consenting people as the owner can recruit; report n honestly.

## Risks

- Too few sessions for meaningful tails — report n, and use bootstrap intervals instead of point claims
- Labelling cost for 2–3 speakers — scripts with marked turns, plus hand labels only for short natural clips (owner's ground-truth choice)
- Mapping errors mistaken for attribution errors — `unmapped` is counted separately (kill criterion 1)

## Success Criteria

- [ ] Attribution metrics reported separately from WER, per condition
- [ ] Replay comparison of association v1 vs v2 on the same sessions
- [ ] Live room sessions with full-load thermals recorded per constraint 2
- [ ] M2 acceptance judged against pre-set thresholds
- [ ] All tests pass; KB docs written

## References

- `TECHNICAL_DESIGN.md` "Performance and acceptance"; `m1-evaluation/overview.md`; `timebase-replay/contracts/`
- Links checked 2026-12-24 (all returned 200)
