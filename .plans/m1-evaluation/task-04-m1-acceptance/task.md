# Task: M1 acceptance protocol and run

**Plan**: M1 evaluation (m1-evaluation)
**Phase**: —
**Task ID (phase-local)**: task-04
**Task Path**: task-04-m1-acceptance
**Depends On**: task-01-pipeline-event-log, task-02-metrics-scripts, task-03-perf-thermal-capture; `captions-anchoring` plan merged (end-to-end M1 pipeline, task-05 wiring)
**Issue**: none
**Milestone**: [M1 One speaker, quiet room](../../ROADMAP.md#1-product-goal-and-milestones)
**Verification rung required**: 5 (human on device: the owner judges caption readability and anchoring; measurements recorded per constraint 2)
**Revisit before executing**: ⚠ depends on every M1 plan's actual results: the ASR engine chosen (`asr-benchmark` task-06), the vision throughput (`vision-face-tracking` task-02), the association behaviour (`captions-anchoring` task-04), the event volume and the metric definitions (tasks 01–02), and the soak procedure (task-03).
What may change: protocol conditions (distances, angles, lighting), session length, the sample counts that are feasible, which metrics have enough data to report.

## Objective

Write the M1 test protocol, with "done" thresholds the owner sets *before* any measurement. Run recorded and live sessions under it, compute the results with the task-02 scripts, record the owner's on-device judgement, and decide with the owner whether M1 is done.

## Why it matters

This block closes M1 (ROADMAP section 1): captions anchored to one visible speaker, with a panel fallback, backed by measured distributions. TECHNICAL_DESIGN says there is no validated fixed-millisecond target yet and that a human-perception-oriented target should come from observed conversational use. The protocol is where that target gets written down, before the numbers can bias it.

## Concepts you will learn

- **Setting thresholds before you measure.** Deciding the pass criteria and analysis before seeing the data (pre-registration) stops you from moving the goalposts to fit the results. Here the owner records each M1 threshold and the analysis rules in the protocol file, and that version is committed before the first measured session. Links: [Preregistration (science)](https://en.wikipedia.org/wiki/Preregistration_(science)), [Center for Open Science: preregistration](https://www.cos.io/initiatives/prereg).
- **Test protocol design for live systems.** A protocol fixes the conditions (room, distance, angles, lighting, script, who speaks when, session length), so runs are comparable and the results name their conditions. Varying one factor at a time, and recording everything else, is what turns a demo into a measurement. Link: [TECHNICAL_DESIGN — Performance and acceptance](../../../TECHNICAL_DESIGN.md#performance-and-acceptance).
- **Caption readability as a human judgement.** Contrast, size, line length, timing and motion decide whether captions can be read in practice. Accessibility guidance describes good captions, but only a person wearing the glasses can judge them, which is why rung 5 is the owner's. Link: [W3C WAI: Captions/Subtitles](https://www.w3.org/WAI/media/av/captions/).
- **Small-sample honesty.** With few sessions and few participants, results describe *these* conditions, not the product in general. Reporting n, conditions and failure cases is more useful than one headline number. Link: [Nielsen Norman Group: how many test users](https://www.nngroup.com/articles/how-many-test-users/) (on what small-n testing can and cannot tell you).

## Context

- Metrics, definitions and report generator: task-02 (`tools/eval/scs_eval/`, `m1-report`). Event log: task-01. Perf capture and soak procedure: task-03.
- The pipeline under test: `captions-anchoring` task-05 (end-to-end wiring), with association v1 (`captions-anchoring` task-04) including the own-voice heuristic.
- Ground truth (owner choice, 2026-12-24): scripted speech plus hand-labelled short clips. One consenting speaker reads scripts, and the wearer reads some turns too (own-voice cases).
- Recording: the dev-build recorder from `timebase-replay` task-07 (with the audio track from `audio-capture` task-05), consenting participants only, stored outside git (dev-drive `recordings/`). Agents open captured media only with the owner's per-case permission (AGENTS.md constraint 3); metrics come from text (event logs) by default.
- Offline check (AGENTS.md constraint 1): at least one session in airplane mode with the glasses attached.
- Results files: `docs/measurements/m1-protocol.md` (protocol and thresholds), `docs/measurements/m1-results-{date}.md` (date from `date`). They contain metrics only, never transcript text.
- Execution gates: ROADMAP section 7. Measurement honesty (constraint 2) is this block's risk area: the owner reviews the results file before commit.

## Before You Start

- [ ] Every task in `Depends On` is `complete` or `adapted` with review `passed` or `waived` on the plan branch (merged), and `captions-anchoring` is merged to master
- [ ] This task's `status.md` is not already `in-progress` or `complete`
- [ ] Read: TECHNICAL_DESIGN Performance and acceptance, RESEARCH gate 5, task-02 KB doc (`evaluation-metrics.md`), `docs/measurements/soak-procedure.md`, the M1 plans' measurement files in `docs/measurements/`
- [ ] Do the ⚠ revisit: list what each M1 plan actually delivered and measured; adjust protocol conditions and feasible sample counts; record adaptations
- [ ] Participants have given explicit consent for recording (constraint 3); the consent record lives with the recordings outside git
- [ ] Device versions recorded (fingerprint, glasses firmware, SDK, Control Glasses, editor, model) per DEV_SETUP section 11

## Scope

### In
- `docs/measurements/m1-protocol.md`: conditions, scripts, wearer turns, face-leaving-frame segments, session length, sample counts, thresholds, analysis rules
- Recorded sessions (for replay and labelling) and live sessions on device
- Labelling of short clips per the task-02 sheet format
- Running `m1-report`, the soak run (task-03 procedure), and the airplane-mode check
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
| `docs/measurements/m1-soak-{date}.md` | create | Soak run per task-03 procedure |
| `tools/eval/scripts/m1/` (script texts) | create | Synthetic or public-domain reading scripts (no personal content); the labelling templates for this protocol |
| `TODO.md` | modify | Check off M1-related items that the results support; add findings for M2 |
| `README.md` | modify (if warranted) | Status line, only claims the results support |
| `RESEARCH.md` | modify (if warranted) | Gate 5 progress (room-level single-speaker feasibility), with measured rows |

### Do NOT Modify

- `Assets/**` (no tuning here: defects go to the owning plan)
- `tools/eval/scs_eval/**` (task-02; if a metric bug is found, `add-defect` against task-02)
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
- **Recorded sessions** for labelling and replay vs **live sessions** for on-device judgement.
- **Airplane-mode** session.

Show the draft and discuss the alternatives the owner rejects, for example a TV or speaker as the "speaker": no face, and the wrong signal for visual activity.

### Step 2: Owner sets the thresholds
The owner fills the thresholds table:
- first-useful-text latency (median and tail limits);
- stable-text latency;
- WER ceiling for the quiet room;
- maximum wrong placements (including wearer-speech misplacement);
- minimum anchored share when the speaker is visible and speaking;
- frame-stability limit (anchor jitter);
- thermal condition at the end of the session;
- the readability judgement criteria.

The agent explains each metric's definition (task-02) and suggests how the owner might choose, for example from observing a normal conversation, but proposes no numbers of its own. Commit the protocol with the owner's OK before any measured session.

### Step 3: Scripts and labelling templates
Prepare reading scripts from public-domain or synthetic text, with marked turns (speaker vs wearer) and markers for the segment changes. Prepare the labelling sheet templates (task-02 format). Show them.

### Step 4: Recorded sessions and labelling
With consenting participants, record the protocol sessions with the dev recorder and event log, placing `app/marker` events at script markers. Pull them (owner OK) to the dev drive. Label onsets, offsets and speakers for the short-clip subset. The owner does the labelling, or the agent helps with the owner's per-case permission for media access (constraint 3). Show the label counts per condition and check the kill criterion 2 minimum.

### Step 5: Live sessions and the owner's judgement
Run the live sessions on device under the protocol. The owner records structured notes per session: readability, anchoring stability, panel behaviour, failures seen (the caption landing on the wrong place, flicker, lag). Agents receive only the notes and the event logs.

### Step 6: Soak and airplane-mode runs
Run the soak procedure (task-03) for at least the protocol session length with the full pipeline, and one airplane-mode session (constraint 1). Record both with metadata.

### Step 7: Compute and compare
Run `m1-report` on the recorded and live sessions. Fill in the results file: distributions per condition, drop/gap counts, the comparison against each pre-set threshold (pass/fail per row, n shown), the owner's judgement, and an honest "not measured" for anything missing. Show it to the owner. Explain any failing row in terms of the events, for example where the latency tail comes from (which stage, or thermal state).

### Step 8: Decision and follow-ups
With the owner: is M1 done? If yes, update TODO.md and the README status, using only claims the results support. If no, file defects against the owning plans (`add-defect`) or record the open gaps for re-runs. Either way, list the findings that feed M2 planning (decision D10: association approach) in the results file.

## Testing

- [ ] Protocol committed before measurement (git history shows its commit precedes the results commit)
- [ ] `m1-report` runs on every session; reports refuse incomplete metadata
- [ ] Kill criterion 2 checked: labelled utterance count ≥ the owner-set minimum
- [ ] Airplane-mode session completes with the glasses attached (constraint 1)
- [ ] Rung 5: owner judgement recorded for every live session
- [ ] `pre-commit-check` passes (results contain no transcript text)

## Documentation / KB Updates

- [ ] `docs/measurements/m1-protocol.md`, `m1-results-{date}.md`, `m1-soak-{date}.md`
- [ ] TODO.md, README status, RESEARCH gate 5 rows as warranted
- [ ] If a reusable evaluation pattern emerged (labelling workflow), update `docs/ai-knowledge/development/evaluation-metrics.md` and run `check-kb-index`

## Owner Review Checklist

- [ ] The thresholds were written and committed before the first measured session
- [ ] Every number in the results file has n, conditions and the constraint-2 metadata
- [ ] Wrong placements (especially wearer speech) are reported separately from WER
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
- [ ] Changes committed on `task/m1-evaluation/task-04-m1-acceptance`
- [ ] `status.md` updated

## Kill Criteria

- Plan kill criterion 2: fewer labelled scripted utterances than the owner-set minimum → stop, fix the data path, re-run before judging.
- If the pipeline cannot complete one protocol-length session on device (crash, thermal shutdown, recorder or log failure), stop the acceptance and file a defect against the owning plan. Do not measure partial sessions as if complete.

## Risks, Open Questions, Decisions Needed

- **Risk**: thresholds set after a glance at early numbers. Mitigation: the protocol commit precedes all measured sessions; any later change is recorded as a protocol amendment with a reason.
- **Risk**: one speaker and one room overfit the results. Mitigation: the results state their conditions; generalization is explicitly not claimed.
- **Risk**: consent gaps for recordings. Mitigation: consent recorded before recording; no bystanders in frame.
- **Open**: protocol session length. Provisional: owner-chosen from observed conversation.
- **Decisions needed from owner**: all thresholds (Step 2), the M1 done decision (Step 8).
