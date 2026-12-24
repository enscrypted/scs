# Task: Levels, clipping, noise floor and energy VAD

**Plan**: Audio pipeline (audio-capture)
**Phase**: —
**Task ID (phase-local)**: task-04
**Task Path**: task-04-levels-and-vad
**Depends On**: task-03-resampler
**Issue**: none
**Milestone**: M1 — one speaker, quiet room ([roadmap section 1](../../ROADMAP.md#1-product-goal-and-milestones))
**Verification rung required**: 3 (PlayMode replay test), plus a rung-4 live HUD check
**Revisit before executing**: ⚠ decision D7 depends on `asr-benchmark` `phase-4/task-06-engine-decision`. If the chosen engine ships Silero VAD (sherpa-onnx does) and the benchmark shows it is clearly better, this block still builds the energy VAD as a cheap gate and teaching baseline, but its role becomes "pre-gate / diagnostics" rather than "the" VAD. Re-read D7 before starting; the steps barely change.

## Objective

Build the audio analysis stage on the 16 kHz mono stream:
- an RMS/peak level meter in dBFS;
- a clipping counter;
- a slowly adapting noise-floor tracker;
- an energy-based voice activity detector with hysteresis and hangover that emits speech segments with capture timestamps.

All in `SCS.Core`, tested on synthetic signals and on labelled replayed sessions, emitted as `audio/vad_start`/`audio/vad_end` pipeline events, and shown live on the debug HUD.

## Why it matters

VAD segments are the first "someone is speaking now" signal on the timebase. Association v1 (`captions-anchoring` `task-04-association-v1`) pairs them with visual speech activity, and the own-voice heuristic needs them. Levels and clipping are basic evidence of input quality: a clipped or near-silent input explains bad recognition before anyone blames the model. Levels also feed the M3 noise work later.

## Concepts you will learn

- **dBFS, RMS and peak.** Digital level is measured relative to full scale: 0 dBFS is the largest representable value, and everything real is negative. RMS over a short window tracks loudness; peak detects clipping. Converting with 20·log10 makes the numbers match how loudness is perceived and reported.
  Links: [dBFS](https://en.wikipedia.org/wiki/DBFS) · [DSP Guide ch. 3](https://www.dspguide.com/ch3.htm)
- **Noise-floor tracking.** Background noise changes (a fan turns on, a room fills up). A tracker follows the quieter levels slowly, for example a minimum statistic or an asymmetric smoother that falls fast and rises slowly. That lets a speech threshold be "X dB above the floor" instead of a fixed number.
  Links: [Voice activity detection](https://en.wikipedia.org/wiki/Voice_activity_detection)
- **Energy VAD with hysteresis and hangover.** The simplest VAD compares short-frame energy against the floor. *Hysteresis* uses a higher threshold to start a segment than to keep it, so it does not flicker. *Hangover* keeps the segment open briefly after energy drops, so word endings and short pauses are not chopped. Energy VADs fail on loud non-speech noise; learned VADs (Silero) do much better, which is why D7 is revisited.
  Links: [Voice activity detection](https://en.wikipedia.org/wiki/Voice_activity_detection) · [Silero VAD (MIT)](https://github.com/snakers4/silero-vad) · [sherpa-onnx VAD docs](https://k2-fsa.github.io/sherpa/onnx/vad/index.html)

## Context

- Input: 16 kHz mono chunks from task-03 with corrected capture timestamps. Output: `LevelFrame` values (per analysis frame: RMS dBFS, peak dBFS, clipped sample count, floor estimate) and `SpeechSegment` events (start/end capture time in BOOTTIME ns, mean level, confidence = margin above floor). Define these small types here in `SCS.Core/Audio/`. If `timebase-replay` already defined a segment type in the sensor-samples contract, reuse it.
- Replay: `timebase-replay` provides replay sources and a synthetic session generator. Labelled sessions for this block are (a) synthetic: generated speech-like bursts and silence with exact labels, and (b) up to a few consenting scripted recordings whose speaking intervals the owner hand-labels (roadmap interview: scripted speech plus hand-labelled short clips). Labels use the **canonical `labels.csv`** speaking-interval schema in the session-format contract (`../../timebase-replay/contracts/session-format.md`; ROADMAP section 3, convention 3): one row per interval with `speaker` (`p1`…, `wearer`, `offscreen`), `start_ns`, `end_ns` on the capture timebase. For VAD, *speech* is the union of all intervals regardless of speaker; no VAD-specific label file exists. Recorded sessions and their labels stay outside git.
- Tunables (frame length, thresholds above floor, hangover, floor time constants) are fields of a settings object, not literals scattered in code (no magic numbers). Their initial values are design choices explained in Step 1, then tuned on labelled data. Record the final values with the data they were tuned on.
- Silero VAD v6.3 (MIT) exists and comes bundled with sherpa-onnx 2.0.4 (both verified 2026-12-24). This block does **not** add it.
- HUD lines through the `HudLines` registry in `SCS.Core` (`foundations` `phase-2/task-04-logging-and-session-info`; convention 8).
- Pipeline events: `IEventSink` from `timebase-replay` `phase-4/task-08-pipeline-event-log`. This block emits `audio/vad_start` and `audio/vad_end` (`capture_ns` = first/last sample of the speech region, `level_dbfs`) per `../../timebase-replay/contracts/pipeline-events.md`.

## Before You Start

- [ ] Every task in `Depends On` is `complete` or `adapted` with review `passed` or `waived` on the plan branch (merged)
- [ ] This task's `status.md` is not already `in-progress` or `complete` (if it is, investigate first)
- [ ] Re-read the ⚠ note: is D7 decided? If `asr-benchmark` `phase-4/task-06-engine-decision` has run, read its decision record
- [ ] Read the referenced docs and contracts:
  - `../../timebase-replay/contracts/sensor-samples.md`, replay source docs
  - `docs/ai-knowledge/features/audio-dsp.md` (task-03) and `../../timebase-replay/contracts/pipeline-events.md`
- [ ] Labelled test sessions available (synthetic generated in Step 2; consenting recordings optional)

## Scope

### In
- `LevelMeter`, `ClipDetector` (may be part of `LevelMeter`), `NoiseFloorTracker`, `EnergyVad`, settings type
- Labelled-session evaluation helper in tests: frame-level precision/recall of speech, segment onset/offset errors
- HUD display of level, floor, clipping and VAD state (via a `Runtime` diagnostics component registering `HudLines`)
- `audio/vad_start` / `audio/vad_end` events through `IEventSink`

### Out
- Silero VAD or any model (D7, later)
- Denoising, AGC, presets for loud halls (M3 `noisy-audio`)
- Wearer own-voice detection (association, `captions-anchoring` `task-04-association-v1`; it consumes these levels)

## File Ownership

| File | Action | Notes |
|------|--------|-------|
| `SCS-Unity-Project/Assets/SCS/Core/Audio/LevelMeter.cs` | create | RMS/peak/clipping per frame |
| `SCS-Unity-Project/Assets/SCS/Core/Audio/NoiseFloorTracker.cs` | create | |
| `SCS-Unity-Project/Assets/SCS/Core/Audio/EnergyVad.cs` | create | Hysteresis + hangover → segments |
| `SCS-Unity-Project/Assets/SCS/Core/Audio/AudioAnalysisSettings.cs` | create | All tunables, documented defaults |
| `SCS-Unity-Project/Assets/SCS/Core/Audio/SpeechSegment.cs` | create | Unless the contract already has one |
| `SCS-Unity-Project/Assets/SCS/Runtime/Diagnostics/AudioLevelDiagnostics.cs` | create | HUD feed via `HudLines`; wires VAD segments to `IEventSink` |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Audio/LevelAndVadTests.cs` | create | |
| `SCS-Unity-Project/Assets/SCS/Tests/PlayMode/Audio/VadReplayTests.cs` | create | Replays sessions labelled with the canonical `labels.csv` |
| `docs/ai-knowledge/features/audio-dsp.md` | modify | Levels and VAD section (created by task-03, which this task depends on) |

### Do NOT Modify

- Resampler files from task-03 (bug found → `add-defect`)
- `SCS-Unity-Project/Assets/SCS/Android/Audio/AudioDiagnostics.cs` — task-02 (add a separate component)
- `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Audio/SignalGenerators.cs` — task-03 (read only)
- `docs/ai-knowledge/features/audio-pipeline.md` — tasks 02 and 05
- The `labels.csv` schema — `timebase-replay` contract; propose changes through `manage-contracts`
- Replay sources (`timebase-replay`)

## Implementation Steps

Execution gates: [ROADMAP section 7](../../ROADMAP.md#7-how-blocks-are-executed-learning-mode).

### Step 1: Concepts and design
Explain the three concepts. Propose the frame length, threshold structure (start/stay margins above floor), hangover and floor tracker behaviour, with reasons. Rejected alternatives:
- fixed absolute threshold: breaks as soon as the room changes;
- spectral-entropy/zero-crossing features: more to learn, little gain over energy in a quiet room; Silero is the real upgrade (D7).

### Step 2: Labelled synthetic sessions
Use the `timebase-replay` synthetic generator, or a small test helper, to create audio plus a canonical `labels.csv` with known speech-like bursts (band-limited noise or tone clusters with speech-like envelopes) over a noise floor at several levels. Include a step change in the noise floor. The labels are exact. Explain why synthetic labels are exact but optimistic.

### Step 3: `LevelMeter` and clipping
Per-frame RMS and peak in dBFS (guard against log of zero) and the count of samples at or near full scale. Test with known sines: a full-scale sine's RMS is about −3.01 dBFS (that is mathematics, not a measurement); silence gives the defined floor value; clipping counts are exact.

### Step 4: `NoiseFloorTracker`
Implement and test: converges to a constant noise level, follows a step change down quickly and up slowly, and is not pulled up by short speech bursts.

### Step 5: `EnergyVad`
Build the state machine (silence → maybe-speech → speech → hangover → silence) with timestamps from the input chunks. Emit segments with start/end in BOOTTIME ns. Test on synthetic sessions:
- frame-level precision/recall;
- onset and offset errors (distribution);
- no flicker on a sustained burst;
- the hangover bridges short gaps.

Write the acceptance tolerances into the test as named constants, with the reasoning. Then wire segments to `IEventSink`: a test with `MemoryEventSink` checks exactly one `audio/vad_start` and one `audio/vad_end` per segment, with `capture_ns` equal to the segment's start/end.

### Step 6: Replay tests and tuning
PlayMode test: replay a labelled synthetic session through replay source → resampler → analysis and compare the segments with the labels. If consenting hand-labelled recordings exist, run the same evaluation via a local script or a PlayMode test reading from the gitignored location. That test is skipped when data is absent; use `Assert.Ignore` with a clear message, never a silent pass. Record the results in `status.md` as single-dataset evidence, not general accuracy.

### Step 7: Live HUD
`AudioLevelDiagnostics` shows RMS, floor, clip count and a VAD indicator on the HUD. Owner device check (rung 4): speak, stay silent, clap; the indicator behaves. Owner notes the observations, with no recording needed.

### Step 8: D7 note and docs
Add the levels and VAD section to `audio-dsp.md` and the D7 status line (energy VAD in place; Silero comparison pending, or done if task-06 has run).

## Testing

- [ ] EditMode `LevelAndVadTests` (meter math, clipping, floor tracker behaviour, VAD state machine, synthetic precision/recall/onset-offset tolerances, `vad_start`/`vad_end` events with correct `capture_ns`) — XML parsed, total > 0 (rung 2)
- [ ] PlayMode `VadReplayTests` on synthetic labelled sessions (rung 3); optional consenting-recording run, explicitly skipped when absent
- [ ] Live HUD check on device (rung 4, owner observes)
- [ ] Test data: synthetic; consenting recordings only, outside git
- [ ] Existing tests still pass
- [ ] `pre-commit-check` passes

## Documentation / KB Updates

- [ ] Levels and VAD section in `docs/ai-knowledge/features/audio-dsp.md`: tunables, how speech labels derive from the canonical `labels.csv`, how to evaluate, events emitted; run `check-kb-index`

## Owner Review Checklist

- [ ] Every tunable lives in the settings type with a reason; no magic numbers
- [ ] Tests assert measured precision/recall/timing against named tolerances
- [ ] Segment timestamps are capture times (from chunk timestamps), not processing times
- [ ] A missing dataset causes an explicit "ignored", never a pass
- Questions you should be able to answer:
  - Why is a threshold relative to the noise floor better than a fixed one?
  - What do hysteresis and hangover each fix?
  - Where will an energy VAD fail, and what would Silero do differently?
  - What does −3 dBFS RMS for a full-scale sine tell you?

## Completion Criteria

- [ ] Level meter, floor tracker and VAD implemented and tested; tolerances met on synthetic labelled data
- [ ] Replay test passes; results on any consenting labelled data recorded as evidence
- [ ] HUD shows live levels and VAD on device
- [ ] D7 first-pass status recorded
- [ ] Changes committed on `task/audio-capture/task-04-levels-and-vad` with the owner's OK
- [ ] `status.md` updated

## Kill Criteria

- None for the plan. If the energy VAD cannot meet its tolerances even on synthetic quiet-room data, treat that as a bug in this block, not a reason to drop VAD.

## Risks, Open Questions, Decisions Needed

- **Decision needed**: acceptance tolerances (Step 5), set with the owner before tuning.
- Open: frame length shared with the ASR engine's chunking? Provisional: independent; association uses timestamps, not frame alignment.
- Risk: the wearer's own voice is much louder than the visible speaker and will dominate the floor and segments. Mitigation: out of scope here; levels are exposed so association can use them.

## Conflict Avoidance Notes

- Flat plan (ROADMAP section 3, convention 10): this task extends `audio-dsp.md` created by task-03, which it depends on. It does not touch `audio-pipeline.md` (tasks 02 and 05) or task-02's diagnostics, so it can run in parallel with tasks 01–02.
