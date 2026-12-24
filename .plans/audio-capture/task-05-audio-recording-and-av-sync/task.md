# Task: Audio track in sessions and A/V sync measurement

**Plan**: Audio pipeline (audio-capture)
**Phase**: —
**Task ID (phase-local)**: task-05
**Task Path**: task-05-audio-recording-and-av-sync
**Depends On**: task-02-audio-source-bridge, task-04-levels-and-vad
**Issue**: none
**Milestone**: M1 — one speaker, quiet room ([roadmap section 1](../../ROADMAP.md#1-product-goal-and-milestones))
**Verification rung required**: 4 (device recording, pulled and analysed), plus rung 5 (owner performs the clap protocol)
**Revisit before executing**: ⚠ depends on `timebase-replay` `phase-3/task-04-session-format` (D5 frame encoding) and `phase-4/task-07-session-recorder` (recorder structure), and on task-01/02 here (D4: whether audio timestamps come from `AudioTimestamp` or from arrival time)

What may change: the frame-side analysis method depends on how frames are stored (Y plane, JPEG, …). If D4 fell back to `XREALAudioCapture`, this block's offset measurement *becomes* the timestamp correction (a measured constant with its spread), not just a validation.

## Objective

Make recorded sessions complete for audio:
- the dev-build recorder writes the audio track (`audio/pcm.f32` + `audio/index.csv`, format `audio-pcm-f32le-v1` per the session-format contract) through a thin `IRecorderTrack` adapter around the Core `AudioTrack` writer that `timebase-replay` already built;
- the replay audio source reads it back bit-exact.

Then **measure** the audio-vs-video timing offset on the capture timebase with a clap protocol and `tools/sessions/av_sync.py`. Record the distribution in `docs/measurements/av-sync-{date}.md` with full constraint-2 metadata.

## Why it matters

Speaker association compares the timing of speech with the timing of mouth movement. If audio and frames are offset on our timebase (capture latency, filter delay, a clock mapping error), association systematically lines up the wrong moments. This block is the end-to-end check that the timebase work (`timebase-replay` `phase-1/task-01-monotonic-clock`, `phase-2/task-03-clock-domain-probe`, `phase-3/task-05-xreal-device-sources`; tasks 01–03 here) holds together, and it gives the number later blocks correct for (roadmap cross-cutting concern "Timebase and synchronization").

## Concepts you will learn

- **A/V synchronization and how it is measured.** Broadcasters specify how far sound may lead or lag picture before viewers notice. The classic measurement is an event with a sharp signature in both streams at once: a clap, a clapperboard, a flash with a beep. The offset between the detected audio onset and the detected visual event, repeated many times, gives a distribution (median, spread). One clap is an anecdote.
  Links: [ITU-R BT.1359 (relative timing of sound and vision)](https://www.itu.int/rec/R-REC-BT.1359)
- **Onset detection.** A clap is a sudden energy rise. Detect it by comparing short-window energy with the preceding window, then refine to the sample where the rise starts. The visual side is a frame-to-frame change: hands meeting, or a phone flash. Frame timing quantizes it to the frame interval, which bounds the precision you can claim.
  Links: [scipy.signal.find_peaks](https://docs.scipy.org/doc/scipy/reference/generated/scipy.signal.find_peaks.html) · [DSP Guide ch. 3 (sampling, quantization)](https://www.dspguide.com/ch3.htm)
- **Bit-exact record/replay.** A recording is useful for tests only if replay produces exactly the samples and timestamps that were captured. Verify it with checksums and a round-trip test, not by listening.
  Links: [Circular buffer](https://en.wikipedia.org/wiki/Circular_buffer) (the recorder drains the same pooled chunks)

## Context

- Contract `../../timebase-replay/contracts/session-format.md`: audio track layout (`audio/pcm.f32` interleaved little-endian float32 + `audio/index.csv` with the columns the contract defines, including `discontinuity`), manifest `TrackInfo`. Follow the contract's column list exactly; do not restate it here.
- Writer: `timebase-replay` `phase-3/task-04-session-format` built the format, reader **and writer** in `SCS-Unity-Project/Assets/SCS/Core/Sessions/AudioTrack.cs` for this task's use. Reuse it. This task adds only `AudioRecorderTrack` (an `IRecorderTrack` adapter in `SCS.Runtime/Recording/`) that feeds chunks to that writer through the recorder's background writer. This task is the named producer of the audio track. Record the **raw** device chunks (48 kHz, 2 ch, as captured), not the resampled stream, so replay exercises task-03 too.
- Recorder: `timebase-replay` `phase-4/task-07-session-recorder` (`SCS-Unity-Project/Assets/SCS/Runtime/Recording/`): dev builds only, explicit start, consent step, visible indicator, storage under the run's session directory `scs/{session_id}/` (ROADMAP section 3, convention 2), pull script. Register the audio track through `RecorderTracks.Register(Func<IRecorderTrack>)` (Core) from a static `[RuntimeInitializeOnLoadMethod]` in this task's own `AudioRecorderTrack.cs`, compiled into development builds only (convention 7); no recorder file is edited, and its consent and indicator rules stay intact.
- Source: the track finds the device source through task-02's `AudioSourceRegistry` (`SCS.Core`). **Record mode only** (convention 13): the recorder enters `Record` through `SourceModeGate` (`timebase-replay` `phase-4/task-07-session-recorder`); while the mode is `Record` the track is the mode owner's consumer and itself ticks and drains `IAudioSource`. Task-02's `AudioDevDriver` and task-04's tap stand down outside `Idle`, so the single-consumer rule holds; the track refuses to tick when the mode is not `Record` (EditMode test with a fake gate).
- Replay: `timebase-replay` `phase-4/task-06-replay-sources` (`SCS-Unity-Project/Assets/SCS/Sensors/Replay/`). If it already has `ReplayAudioSource` reading this format, verify it; otherwise add it.
- Media access: frames and audio are captured media. Agents run scripts that output text (offsets, statistics). An agent opens frames or listens only with the owner's per-case permission (AGENTS.md constraint 3). The default visual-event method is **owner-labelled frame indices** or a frame-difference script; an agent never views frames by default.
- Participants: the owner (and optionally consenting helpers) only; pulled recordings stay on the dev drive `recordings/` (or the gitignored repo-root `/recordings/`), never committed, never sent to remote models.
- Python: `tools/eval/.venv` (editable `scs_eval`, convention 5; always `tools/eval/.venv/bin/python`). numpy and soundfile were added to `tools/eval/requirements.txt` by task-03 and recorded in `RESEARCH.md` by task-01 (strict ownership); this task edits neither. pytest results are reported separately from the Unity rungs (convention 15).
- Root docs: this task is the plan's only editor of `TECHNICAL_DESIGN.md` (convention 10). It writes the audio section's facts for the whole plan: D4 outcome (from task-01's `RESEARCH.md` row), the resampler's group-delay correction (task-03), the VAD and its onset bias (task-04), and the measured A/V offset.

## Before You Start

- [ ] Every task in `Depends On` is `complete` or `adapted` with review `passed` or `waived` on the plan branch (merged); `timebase-replay` merged into `master`
- [ ] This task's `status.md` is not already `in-progress` or `complete` (if it is, investigate first)
- [ ] Re-read the ⚠ note; read D4 (task-01/02 status) and D5 (`timebase-replay` `phase-3/task-04-session-format`)
- [ ] Read the referenced docs and contracts:
  - `../../timebase-replay/contracts/session-format.md` and the merged recorder/replay code + KB docs
  - `docs/ai-knowledge/features/audio-pipeline.md`
- [ ] Owner agrees the clap protocol (number of claps, distances, lighting) **before** recording; written into `status.md`

## Scope

### In
- `IRecorderTrack` adapter for audio over the Core writer; manifest entry; dropped-chunk counting
- Replay audio source verification (or implementation) with a round-trip test
- `tools/sessions/av_sync.py` plus a protocol doc
- A device recording session (owner), the analysis, and a measurement record

### Out
- Correcting the pipeline by the measured offset. If a correction is needed, record the number; the consumer that applies it (association) decides how, in `captions-anchoring`
- Hall noise, multi-speaker sessions (later milestones)

## File Ownership

| File | Action | Notes |
|------|--------|-------|
| `SCS-Unity-Project/Assets/SCS/Runtime/Recording/AudioRecorderTrack.cs` | create | `IRecorderTrack` adapter over the Core `AudioTrack` writer; static `[RuntimeInitializeOnLoadMethod]` (dev builds) calls `RecorderTracks.Register`; gets the source from `AudioSourceRegistry` |
| `SCS-Unity-Project/Assets/SCS/Core/Sessions/AudioTrack.cs` | modify (only if a gap is found) | Only to fix a missing writer capability; record it as an adaptation (`timebase-replay` has merged) |
| `SCS-Unity-Project/Assets/SCS/Sensors/Replay/ReplayAudioSource.cs` | create or modify | Reads the audio track (exists if `timebase-replay` `phase-4/task-06-replay-sources` built it); the only task in this plan that touches it |
| `SCS-Unity-Project/Assets/SCS/Tests/PlayMode/Audio/AudioRecordReplayTests.cs` | create | Round-trip test |
| `tools/sessions/av_sync.py` | create | Thin CLI wrapper (text output only) over `tools/eval/scs_eval/av_sync.py` |
| `tools/eval/scs_eval/av_sync.py` | create | Offset analysis logic in the single Python package; reads sessions with `scs_eval.sessions.reader` |
| `tools/eval/tests/test_av_sync.py` | create | pytest version of the selftest |
| `tools/sessions/AV_SYNC_PROTOCOL.md` | create | The clap protocol |
| `docs/measurements/av-sync-{YYYY-MM-DD}.md` | create | Date from `date`; measurement record |
| `docs/ai-knowledge/features/audio-recording-and-av-sync.md` | create | KB doc for the audio track, replay and A/V sync; links to `audio-pipeline.md` (task-02) instead of editing it |
| `TECHNICAL_DESIGN.md` | modify | Plan-level owner: audio-section facts (D4, group delay, VAD/onset bias, A/V offset) |
| `.meta` files for the above | created by import | Never hand-written (constraint 6) |

### Do NOT Modify

- Capture/bridge code from tasks 01–02 and DSP from tasks 03–04 (bugs → `add-defect`), including `AudioDevDriver.cs`, `AudioTaps.cs`, `AudioSourceRegistry.cs`
- `RESEARCH.md` (task-01), `tools/eval/requirements.txt` (task-03), `docs/ai-knowledge/features/audio-pipeline.md` (task-02), `SCS.Tests.PlayMode.asmdef` (task-04 if needed)
- Recorder files from `timebase-replay` (`Runtime/Recording/*` other than the new adapter, `Core/Recording/*`): register through `RecorderTracks` only
- The session-format contract's existing fields (adding audio fields not already defined goes through `manage-contracts`/an adaptation)

## Implementation Steps

Execution gates: [ROADMAP section 7](../../ROADMAP.md#7-how-blocks-are-executed-learning-mode).

### Step 1: Explain the measurement
Explain what an A/V offset is on *our* timebase. Both streams carry capture times, so a perfect system shows a zero median offset with a spread bounded by frame interval and onset precision. List the error sources:
- capture latency not fully captured by the mapping;
- resampler group delay (corrected in task-03);
- frame timestamp domain mapping (`timebase-replay` `phase-2/task-03-clock-domain-probe`, `phase-3/task-05-xreal-device-sources`).

Rejected alternatives:
- eyeballing waveforms against video: not repeatable;
- a dedicated sync generator device: extra hardware; a clap gives enough precision to start.

### Step 2: Audio recorder track (adapter over the Core writer)
`AudioRecorderTrack` implements the recorder's `IRecorderTrack` and is registered with `RecorderTracks.Register(...)` (from `timebase-replay` `phase-4/task-07-session-recorder`) by its own static installer in dev builds: while `SourceModeGate.Mode == Record` (the recorder owns the mode) it ticks the source and drains the raw chunks from the `IAudioSource` in `AudioSourceRegistry` and hands them to the Core `AudioTrack` writer on the recorder's background writer, which appends the PCM and one index row per chunk with every column the contract defines (including `time_quality` and `discontinuity`). Count dropped chunks if the writer falls behind (it must never block the main thread). Add the track to the manifest. Explain why the format code stays in `SCS.Core` (one writer, shared with tests and Mac tools) and the adapter in `SCS.Runtime`.

### Step 3: Replay and round trip
`ReplayAudioSource` reads the track and serves `AudioChunk`s with the recorded timestamps. PlayMode test: generate synthetic chunks with known content and timestamps, record them through the writer to a temp session, replay, and compare. Samples, timestamps, quality flags, `discontinuity` flags and gaps must be identical. Explain why the test uses synthetic data (deterministic, committed-free).

### Step 4: Protocol
Write `AV_SYNC_PROTOCOL.md`:
- the wearer and a helper (or the wearer's own hands in view of the Eye);
- claps at a fixed rate with pauses, at a few distances, in normal room light;
- a minimum number of claps per condition, set with the owner;
- the recorder start/stop procedure.

Record the conditions in the session notes.

### Step 5: `av_sync.py`
Steps:
- read the session;
- find audio clap onsets (short-window energy ratio plus refinement) in capture time;
- read visual events, either from (a) an owner-provided CSV of frame indices where the hands meet, or (b) a frame-difference detector over the stored frames, whose output is the *list of candidate frame indices and capture times*, never images;
- pair events (nearest within a window);
- report the offset distribution (median, spread, min/max, count), plus the frame-interval quantization as the precision bound.

Text output only, plus `--selftest` on synthetic data with a known injected offset.

### Step 6: Record on device
Owner runs the protocol (rung 5). The agent builds and installs (ask first), and pulls the session with the `timebase-replay` pull script (ask first: `adb pull` is in the list of commands to confirm). Then `av_sync.py` runs on it, with the owner labelling frames if method (a) is used.

### Step 7: Measurement record
Write `docs/measurements/av-sync-{date}.md` with:
- device and Android build (`ro.build.fingerprint`);
- glasses firmware, SDK, Control Glasses, Unity editor and app commit;
- D4/D5 state, conditions, sample count;
- median and spread, the precision bound, and caveats.

Write the audio-section facts into TECHNICAL_DESIGN.md (D4 from task-01's `RESEARCH.md` row, the group-delay correction, VAD and onset bias, the A/V offset with a pointer to the measurement record) and create the KB doc. If the median offset is clearly non-zero beyond the precision bound, record it as a finding for `captions-anchoring` `task-04-association-v1` and do not patch it here.

## Testing

- [ ] PlayMode `AudioRecordReplayTests` round trip bit-exact, including gaps and quality flags (rung 3); results XML parsed, total > 0
- [ ] `av_sync.py --selftest` and `tools/eval/tests/test_av_sync.py` recover the injected offset within the stated precision (reported as `pytest: N passed`, not as a rung)
- [ ] Device: recorded session includes `audio/` track; manifest lists it with `droppedCount` (rung 4)
- [ ] Owner-performed protocol analysed; measurement record written (rung 5)
- [ ] Test data: synthetic for tests; owner/consenting recording only, outside git
- [ ] Existing tests still pass
- [ ] `pre-commit-check` passes

## Documentation / KB Updates

- [ ] Create `docs/ai-knowledge/features/audio-recording-and-av-sync.md`: recording and replay of audio, record vs pipeline mode, A/V sync procedure and result pointer; run `check-kb-index`
- [ ] TECHNICAL_DESIGN.md audio section (plan-level owner)
- [ ] `docs/measurements/av-sync-{date}.md`

## Owner Review Checklist

- [ ] The recorder still shows its indicator and runs only in dev builds; audio adds no new path that records silently
- [ ] While recording, only the recorder track drains the audio source (no pipeline consumer gets chunks)
- [ ] Raw (48 kHz stereo) chunks are recorded, not processed ones
- [ ] `av_sync.py` outputs only text; no agent opened frames without your permission
- [ ] The measurement record has every constraint-2 field and states the precision bound
- Questions you should be able to answer:
  - What does a median offset of zero mean, and what does the spread tell you?
  - Why can't the result be more precise than the frame interval with this method?
  - Which earlier blocks would you suspect first if the offset were large, and why?
  - Why record raw chunks instead of the 16 kHz stream?

## Completion Criteria

- [ ] Audio track recorded and replayed bit-exact
- [ ] A/V offset distribution measured and recorded with full metadata
- [ ] KB/doc updates done
- [ ] Changes committed on `task/audio-capture/task-05-audio-recording-and-av-sync` with the owner's OK
- [ ] `status.md` updated

## Kill Criteria

- If the offset spread is much larger than the frame-interval precision bound and does not shrink with better onset detection, the timebase mapping (audio or frames) is unreliable. Stop and re-open `timebase-replay` `phase-2/task-03-clock-domain-probe`/`phase-3/task-05-xreal-device-sources` (a bug plan, since that plan has merged) or task-01 here (`add-defect`), and do not build association on it. The threshold for "much larger" is set with the owner before the analysis and recorded in `status.md`.

## Risks, Open Questions, Decisions Needed

- **Decision needed first**: protocol parameters and the kill threshold (Steps 4 and kill criterion).
- Open: is the Eye frame timestamp the exposure start, middle or readout time? Provisional: unknown (XREAL docs silent). The measured offset absorbs it; note it as a caveat.
- Risk: frame-difference detection is unreliable with motion. Mitigation: owner-labelled indices are the default; the detector only proposes candidates.
- Risk: storage bandwidth when writing frames + audio. Mitigation: the recorder's background writer and `droppedCount`; audio is tiny compared with frames.

## Conflict Avoidance Notes

- Flat plan, strict ownership (ROADMAP section 3, convention 10): this task edits no file another task in this plan owns; it registers through `RecorderTracks` and reads `AudioSourceRegistry` instead of editing other files, and owns `TECHNICAL_DESIGN.md` for the plan.
- Files from `timebase-replay` (`ReplayAudioSource.cs`, Core `AudioTrack.cs` if a gap is found) are modified only after that plan has merged to `master` and `master` has been merged into `plan/audio-capture` (ROADMAP section 3, "Parallelism").
