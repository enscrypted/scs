# Task: M1 acceptance protocol and run

**Plan**: M1 evaluation (m1-evaluation)
**Phase**: —
**Task ID (phase-local)**: task-03
**Task Path**: task-03-m1-acceptance
**Depends On**: task-01-metrics-scripts, task-02-perf-thermal-capture; `captions-anchoring` plan merged to master (end-to-end M1 pipeline, `task-05-m1-pipeline-wiring`)
**Issue**: none
**Milestone**: [M1 One speaker, quiet room](../../ROADMAP.md#1-product-goal-and-milestones)
**Verification rung required**: 5 (human on device: the owner judges caption readability and anchoring; measurements recorded per constraint 2)
**Revisit before executing**: ⚠ depends on every M1 plan's actual results: the ASR engine chosen (`asr-benchmark` `phase-4/task-06-engine-decision`), the vision throughput (`vision-face-tracking` `task-02-face-landmarker-bridge`), the association behaviour (`captions-anchoring` `task-04-association-v1`), the event volume (`timebase-replay` `phase-4/task-08-pipeline-event-log`), the metric definitions (task-01) and the soak procedure (task-02).
What may change: protocol conditions (distances, angles, lighting), session length, the sample counts that are feasible, which metrics have enough data to report.

## Objective

Write the M1 test protocol, with "done" thresholds the owner sets *before* any measurement. Run recorded and live sessions under it, compute the results with the task-01 scripts, record the owner's on-device judgement, and decide with the owner whether M1 is done.

## Why it matters

This block closes M1 (ROADMAP section 1): captions anchored to one visible speaker, with a panel fallback, backed by measured distributions. TECHNICAL_DESIGN says there is no validated fixed-millisecond target yet and that a human-perception-oriented target should come from observed conversational use. The protocol is where that target gets written down, before the numbers can bias it.

## Concepts you will learn

- **Setting thresholds before you measure.** Deciding the pass criteria and analysis before seeing the data (pre-registration) stops you from moving the goalposts to fit the results. Here the owner records each M1 threshold and the analysis rules in the protocol file, and that version is committed before the first measured session. Links: [Preregistration (science)](https://en.wikipedia.org/wiki/Preregistration_(science)), [Center for Open Science: preregistration](https://www.cos.io/initiatives/prereg).
- **Test protocol design for live systems.** A protocol fixes the conditions (room, distance, angles, lighting, script, who speaks when, session length), so runs are comparable and the results name their conditions. Varying one factor at a time, and recording everything else, is what turns a demo into a measurement. Link: [TECHNICAL_DESIGN — Performance and acceptance](../../../TECHNICAL_DESIGN.md#performance-and-acceptance).
- **Caption readability as a human judgement.** Contrast, size, line length, timing and motion decide whether captions can be read in practice. Accessibility guidance describes good captions, but only a person wearing the glasses can judge them, which is why rung 5 is the owner's. Link: [W3C WAI: Captions/Subtitles](https://www.w3.org/WAI/media/av/captions/).
- **Small-sample honesty.** With few sessions and few participants, results describe *these* conditions, not the product in general. Reporting n, conditions and failure cases is more useful than one headline number. Link: [Nielsen Norman Group: how many test users](https://www.nngroup.com/articles/how-many-test-users/) (on what small-n testing can and cannot tell you).

## Context

- Metrics, definitions and report generator: task-01 (`tools/eval/scs_eval/`, `python -m scs_eval m1-report`). Event log: `timebase-replay` `phase-4/task-08-pipeline-event-log` (events in each session directory's `events/`, ROADMAP convention 2). Perf capture and soak procedure: task-02.
- The pipeline under test: `captions-anchoring` `task-05-m1-pipeline-wiring` (end-to-end wiring), with association v1 (`captions-anchoring` `task-04-association-v1`) including the own-voice heuristic.
- Ground-truth format: the canonical `labels.csv` (ROADMAP convention 3, defined in the [`session-format` contract](../../timebase-replay/contracts/session-format.md)): `speaker` (`p1`, `wearer`, `offscreen`), `start_ns`, `end_ns`, `script_ref`/`text`, `speaker_static`, `notes`. No other label format.
- **Record mode vs pipeline mode (ROADMAP convention 13).** Sensor sources are single-consumer, so a session is either recorded (record mode: the recorder drains the sources) or live (pipeline mode: the caption pipeline drains them), never both. The recorder also writes frames and audio, which perturbs latency and thermals. Latency and thermal distributions therefore come **only from live pipeline-mode sessions**; recorded sessions are replayed through the pipeline and feed **only replay metrics** (WER, placement outcomes, jitter, and the VAD onset bias) computed from their labels. Every results row names which kind of session it came from.
- **Live latency reference (ROADMAP convention 14).** Device latency comes only from device runs (AGENTS.md constraint 2). Ordinary live sessions have no reference text, so they report the named proxy "first-partial latency from `audio/vad_start` (+ measured VAD bias)". Consented live eval sessions of scripted speech (`eval_session` on, so text is allowed) add reference-checked first-useful-text and stable-text latency by matching partials and finals to the script's `script_ref` lines, with the onset from `audio/vad_start` plus the bias. The VAD onset bias, measured on the labelled recorded sessions in replay (task-01), is reported beside every live-latency figure. Latency computed from `M1ReplayRunner` replays is a host (Editor/Mac) diagnostic only and never counts toward pass/fail.
- **Markers.** `app/marker` events come from the dev marker input delivered by `timebase-replay` `phase-4/task-08-pipeline-event-log`.
- Ground truth (owner choice, 2026-12-24): scripted speech plus hand-labelled short clips. One consenting speaker reads scripts, and the wearer reads some turns too (own-voice cases).
- Recording: the dev-build recorder from `timebase-replay` `phase-4/task-07-session-recorder` (with the audio track from `audio-capture` `task-05-audio-recording-and-av-sync`), consenting participants only, stored outside git (dev-drive `recordings/`). Agents open captured media only with the owner's per-case permission (AGENTS.md constraint 3); metrics come from text (event logs) by default.
- Offline check (AGENTS.md constraint 1): at least one session in airplane mode with the glasses attached.
- Results files: `docs/measurements/m1-protocol.md` (protocol and thresholds), `docs/measurements/m1-results-{date}.md` (date from `date`). They contain metrics only, never transcript text.
- Execution gates: ROADMAP section 7. Measurement honesty (constraint 2) is this block's risk area: the owner reviews the results file before commit.

## Before You Start

- [ ] Every task in `Depends On` is `complete` or `adapted` with review `passed` or `waived` on the plan branch (merged), and `captions-anchoring` is merged to master
- [ ] This task's `status.md` is not already `in-progress` or `complete`
- [ ] Read: TECHNICAL_DESIGN Performance and acceptance, RESEARCH gate 5, task-01 KB doc (`evaluation-metrics.md`), `docs/measurements/soak-procedure.md`, the M1 plans' measurement files in `docs/measurements/`
- [ ] Do the ⚠ revisit: list what each M1 plan actually delivered and measured; adjust protocol conditions and feasible sample counts; record adaptations
- [ ] Participants have given explicit consent for recording (constraint 3); the consent record lives with the recordings outside git
- [ ] Device versions recorded (fingerprint, glasses firmware, SDK, Control Glasses, editor, model) per DEV_SETUP section 11

## Scope

### In
- `docs/measurements/m1-protocol.md`: conditions, scripts, wearer turns, face-leaving-frame segments, session length, sample counts, thresholds, analysis rules
- Recorded sessions (record mode; for labelling, replay metrics and the VAD onset bias) and live pipeline-mode sessions with the recorder off (for latency and thermal metrics and the on-device judgement), including consented live eval sessions of scripted speech for reference-checked latency
- Labelling of short clips in the canonical `labels.csv`
- Running `m1-report`, the soak run (task-02 procedure), and the airplane-mode check
- The owner's rung-5 judgement (readability, anchoring stability, panel behaviour), recorded as structured notes
- The M1 decision with the owner; updates to TODO.md (M1-related items) and the README status line if warranted

### Out
- Fixing pipeline problems found here. Each one becomes a defect (`add-defect`) in the plan that owns the code, or a note for M2 planning. This block measures; it does not tune.
- Several simultaneous speakers, noisy rooms (M2/M3)
- Public-space recording (decision D12; not before the M3 policy)

## File Ownership

| File | Action | Notes |
|------|--------|-------|
| `docs/measurements/m1-protocol.md` | create | Committed (with owner OK) **before** the first measured session |
| `docs/measurements/m1-results-{date}.md` | create | Generated by `m1-report`, then annotated with the owner's judgement and decision |
| `docs/measurements/m1-soak-{date}.md` | create | Soak run per task-02 procedure |
| `docs/measurements/m1-overhead-ab-{date}.md` | create | Full-pipeline A/B runs (event logging on vs off; sampler on vs off on first-partial latency), Step 6 |
| `tools/eval/scripts/m1/` (script texts) | create | Synthetic or public-domain reading scripts (no personal content) with `script_ref` ids for `labels.csv`; reuse `tools/asr-bench/scripts/*.txt` where they fit |
| `docs/measurements/README.md` | modify (if needed) | Add the M1 protocol/results naming (file created by `foundations` `phase-2/task-03-first-device-run`); only owner in this plan |
| `docs/ai-knowledge/development/m1-acceptance-workflow.md` | create | KB doc for this block: protocol structure, labelling workflow, session kinds, how to re-run; links to task-01's `evaluation-metrics.md` and task-02's `perf-capture.md` instead of editing them |
| `TODO.md` | modify | Check off M1-related items that the results support; add findings for M2; only owner in this plan |
| `README.md` | modify (if warranted) | Status line, only claims the results support; only owner in this plan |
| `RESEARCH.md` | modify (if warranted) | Gate 5 progress (room-level single-speaker feasibility), with measured rows. This plan's only owner of `RESEARCH.md` (ROADMAP convention 10); also records any dependency license the owner approved for task-01 or task-02 on the plan branch, if one was needed |

### Do NOT Modify

- `SCS-Unity-Project/Assets/**` (no tuning here: defects go to the owning plan)
- `tools/eval/scs_eval/**`, `tools/eval/requirements.txt`, `docs/ai-knowledge/development/evaluation-metrics.md` (task-01; if a metric bug is found, `add-defect` against task-01)
- `docs/ai-knowledge/development/perf-capture.md`, `docs/ai-knowledge/development/device-debugging.md`, `docs/measurements/soak-procedure.md`, `SCS-Unity-Project/Assets/link.xml` (task-02)
- Recordings and event logs: never committed

## Implementation Steps

### Step 1: Draft the protocol with the owner
Explain why thresholds come first. Draft `m1-protocol.md` covering:
- **Room**: quiet; note dimensions, furnishing and background noise as measured by the pipeline's own level meter, labelled as such.
- **Speaker**: one consenting speaker reading the scripts; distances and angles chosen by the owner (for example a few distances inside conversational range); lighting conditions noted.
- **Segments**:
  - wearer speaking turns (own-voice cases)
  - the speaker leaving and re-entering the frame
  - the wearer's head turning away
  - pauses
- **Session length**: chosen from observed conversational use; the soak run uses at least this length.
- **Sample counts**: utterances per condition, at least the plan kill criterion 2 minimum.
- **Recorded sessions** (record mode) for labelling, replay metrics (WER, placement, jitter) and the VAD onset bias vs **live pipeline-mode sessions with the recorder off** for latency (from `audio/vad_start`, with the VAD bias stated; reference-checked in consented live eval sessions) and thermal distributions and the on-device judgement. Each results row states its session kind, `build_type` and script-debugging state.
- **Minimum labelled utterances** for the VAD onset bias (owner-set in task-01), so the recorded sessions are planned to reach it.
- **Airplane-mode** session.

Show the draft and discuss the alternatives the owner rejects, for example a TV or speaker as the "speaker": no face, and the wrong signal for visual activity.

### Step 2: Owner sets the thresholds
The owner fills the thresholds table:
- reference-checked first-useful-text latency from consented live eval sessions on the device (median and tail limits), and separately a limit for the live proxy "first-partial latency from `audio/vad_start` (+ measured VAD bias)" if the owner wants one; replay latency is never thresholded (host diagnostic);
- stable-text latency (same choice);
- WER ceiling for the quiet room;
- maximum wrong placements (including wearer-speech misplacement);
- maximum `real_speech_hidden` rate (real speech wrongly hidden as wearer speech; owner decision D17: the hiding policy must not drop others' speech) and the minimum useful share of wearer speech hidden;
- minimum anchored share when the speaker is visible and speaking;
- frame-stability limit (anchor jitter);
- thermal condition at the end of the session;
- the readability judgement criteria.

The agent explains each metric's definition (task-01), including why live latency is referenced to `audio/vad_start` and what the VAD onset bias means for a threshold, and suggests how the owner might choose, for example from observing a normal conversation, but proposes no numbers of its own. Commit the protocol with the owner's OK before any measured session.

**Split point** (ROADMAP convention 16): the protocol is committed here. The owner may stop after Step 2 and continue with Step 3 in a new session on the same task branch; the committed protocol is the runnable artifact so far (`m1-report` can already be dry-run on synthetic fixtures against its thresholds).

### Step 3: Scripts and labelling templates
Prepare reading scripts from public-domain or synthetic text, with marked turns (speaker vs wearer) and markers for the segment changes. Prepare empty `labels.csv` templates (canonical schema, convention 3) with `script_ref` ids and `speaker_static` marked for the static segments used by the jitter metric. Show them.

### Step 4: Recorded sessions and labelling
With consenting participants, record the protocol sessions in record mode with the dev recorder and event log, placing `app/marker` events at script markers with the dev marker input. Pull them (owner OK) to the dev drive. Label speaking intervals (`speaker`, `start_ns`, `end_ns`, `script_ref`, `speaker_static`) in `labels.csv` for the short-clip subset. The owner does the labelling, or the agent helps with the owner's per-case permission for media access (constraint 3). Show the label counts per condition and check the kill criterion 2 minimum and the VAD-bias minimum. Then produce each recorded session's pipeline events, in this order:
1. `tools/eval/.venv/bin/python tools/vision/annotate_session.py <session>` (face observations into `faces.jsonl`, `vision-face-tracking` `task-03-session-face-annotation`);
2. `tools/eval/.venv/bin/python tools/asr/transcribe_session.py <session>`, only if decision D9 (`asr-integration` `phase-2/task-05-editor-asr-backend`) chose precomputed transcripts (`asr_events` track);
3. the replay runner from `captions-anchoring` `task-05-m1-pipeline-wiring`: `"$UNITY" -batchmode -nographics -projectPath "$P" -executeMethod SCS.Editor.Replay.M1ReplayRunner.Run -session <session> -logFile artifacts/replay-<id>.log` (Editor closed first), which writes the events to `events/replay-NNN/` inside the session with header `session_kind: replay`, `replay_of` and `models`.
Check each run's exit code and log, then compute the VAD onset bias with task-01's scripts and show it. Agents run these scripts on recordings only with the owner's per-case permission (constraint 3).

**Split point** (ROADMAP convention 16): recorded sessions are labelled and replayed, and the replay metrics and VAD bias can be computed. The owner may stop here and continue with the live sessions in a new session on the same task branch.

### Step 5: Live sessions and the owner's judgement
Run the live sessions on device under the protocol in pipeline mode, with the recorder **off** and the event log on, placing `app/marker` events at script markers with the dev marker input. The owner records structured notes per session: readability, anchoring stability, panel behaviour, failures seen (the caption landing on the wrong place, flicker, lag). Agents receive only the notes and the event logs.

### Step 6: Full-pipeline overhead A/B, soak and airplane-mode runs
First, the two overhead A/B runs that need the full M1 pipeline (moved here from `task-02-perf-thermal-capture`, plan kill criterion 3), each on the same live scripted session in pipeline mode, repeated the owner-set number of times:
- **full pipeline event logging on vs off** (the owner sets the logging tolerance first; `timebase-replay` `phase-4/task-08-pipeline-event-log` measured only the writer's own cost under synthetic load);
- **perf sampler on vs off**, compared on ASR first-partial latency from `audio/vad_start` as well as frame time (task-02 checked frame time only).
Compare frame-time median and tail and first-partial latency; a difference above a tolerance means lowering event volume (for example the `vision/frame` rate) or sampler rate before the soak and before any result counts. Record both in `docs/measurements/m1-overhead-ab-{date}.md` with constraint-2 metadata.

Then run the soak procedure (task-02) for at least the protocol session length with the full pipeline, and one airplane-mode session (constraint 1). Record both with metadata.

### Step 7: Compute and compare
Run `tools/eval/.venv/bin/python -m scs_eval m1-report` on the replayed recorded sessions (replay metrics and VAD onset bias) and the live sessions (the named live proxy "first-partial latency from `audio/vad_start` (+ measured VAD bias)", reference-checked latency from the consented live eval sessions, and thermal metrics), writing `docs/measurements/m1-results-{date}.md`. Fill in the results file: distributions per condition and session kind, the VAD onset bias beside every live-latency figure, the seven placement outcomes (including `wearer_hidden` and `real_speech_hidden`), any replay latency marked as a host diagnostic, drop/gap and `unmapped` counts, the comparison against each pre-set threshold (pass/fail per row, n shown), the owner's judgement, and an honest "not measured" for anything missing. Show it to the owner. Explain any failing row in terms of the events, for example where the latency tail comes from (which stage, or thermal state).

### Step 8: Decision and follow-ups
With the owner: is M1 done? If yes, update TODO.md and the README status, using only claims the results support. If no, file defects against the owning plans (`add-defect`) or record the open gaps for re-runs. Either way, list the findings that feed M2 planning (decision D10: association approach) in the results file.

## Testing

- [ ] Protocol committed before measurement (git history shows its commit precedes the results commit)
- [ ] `m1-report` runs on every session; reports refuse incomplete metadata
- [ ] Latency and thermal rows come only from live pipeline-mode device sessions (reference-checked latency from consented live eval sessions), with the VAD onset bias stated beside every live-latency row and `build_type`/script-debugging state on every row; no replay latency in pass/fail; replay-metric rows and the VAD bias only from recorded sessions (checked against the session manifests)
- [ ] Kill criterion 2 checked: labelled utterance count ≥ the owner-set minimum
- [ ] Every recorded session has a replay `events/replay-NNN/` directory produced by `M1ReplayRunner` (exit code 0, header `session_kind: replay`, an `app/models` event present) before any replay metric is computed
- [ ] Full-pipeline overhead A/B (event logging; sampler on first-partial latency) recorded and within the owner's tolerances before the soak (plan kill criterion 3)
- [ ] Airplane-mode session completes with the glasses attached (constraint 1)
- [ ] Rung 5: owner judgement recorded for every live session
- [ ] `pre-commit-check` passes (results contain no transcript text)

## Documentation / KB Updates

- [ ] `docs/measurements/m1-protocol.md`, `m1-results-{date}.md`, `m1-soak-{date}.md`, `m1-overhead-ab-{date}.md`
- [ ] TODO.md, README status, RESEARCH gate 5 rows as warranted
- [ ] Create `docs/ai-knowledge/development/m1-acceptance-workflow.md` (protocol structure, labelling workflow, session kinds, re-run checklist; `last_updated` from `date`; links to `evaluation-metrics.md` and `perf-capture.md`), then run `check-kb-index`

## Owner Review Checklist

- [ ] The thresholds were written and committed before the first measured session
- [ ] Every number in the results file has n, conditions, its session kind (recorded vs live recorder-off) and the constraint-2 metadata
- [ ] Every live-latency figure has the VAD onset bias beside it
- [ ] Wrong placements (especially wearer speech) and `real_speech_hidden` are reported separately from WER, against the owner's thresholds
- [ ] Failures are described honestly, with "not measured" where data is missing
- [ ] Your on-device judgement is recorded in your own words
- [ ] Nothing in the results claims more than these conditions support

Questions you should be able to answer afterwards:
1. Which threshold was hardest to choose, and what observation did you base it on?
2. What do these results say about a noisy room or about two speakers? (Answer: nothing directly; why?)
3. Where does the latency tail come from, according to the events?
4. Which M1 finding most changes the M2 plans?
5. If you re-ran this next month after an SDK update, what would you need to record to compare?

## Completion Criteria

- [ ] Protocol with owner-set thresholds committed before measurement
- [ ] Recorded and live sessions run; results computed and recorded with full metadata
- [ ] Owner rung-5 judgement recorded; M1 decision recorded (done, or defects/gaps listed)
- [ ] TODO/README/RESEARCH updated as warranted
- [ ] Changes committed on `task/m1-evaluation/task-03-m1-acceptance`
- [ ] `status.md` updated

## Kill Criteria

- Plan kill criterion 2: fewer labelled scripted utterances than the owner-set minimum → stop, fix the data path, re-run before judging.
- Plan kill criterion 3 (measurement overhead): either full-pipeline A/B in Step 6 exceeds its owner-set tolerance → lower event volume or sampler rate and repeat the A/B before the soak and before any result counts.
- If the pipeline cannot complete one protocol-length session on device (crash, thermal shutdown, recorder or log failure), stop the acceptance and file a defect against the owning plan. Do not measure partial sessions as if complete.

## Risks, Open Questions, Decisions Needed

- **Risk**: thresholds set after a glance at early numbers. Mitigation: the protocol commit precedes all measured sessions; any later change is recorded as a protocol amendment with a reason.
- **Risk**: the recorder perturbs latency and thermals. Mitigation: latency/thermal figures only from recorder-off live sessions (Context).
- **Risk**: one speaker and one room overfit the results. Mitigation: the results state their conditions; generalization is explicitly not claimed.
- **Risk**: consent gaps for recordings. Mitigation: consent recorded before recording; no bystanders in frame.
- **Open**: protocol session length. Provisional: owner-chosen from observed conversation.
- **Decisions needed from owner**: all thresholds (Step 2), the M1 done decision (Step 8).

## Conflict Avoidance Notes

- Within this plan, this task is the only owner of `RESEARCH.md`, `TODO.md`, `README.md` and `docs/measurements/README.md`; it does not edit any file owned by task-01 or task-02 (ROADMAP convention 10, strict), and its KB content lives in its own `m1-acceptance-workflow.md`.
- `TODO.md`, `README.md` and `RESEARCH.md` are shared root docs across plans: if another plan is open at the same time, merge sequentially (ROADMAP section 3).
