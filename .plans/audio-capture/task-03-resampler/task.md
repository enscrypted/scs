# Task: Downmix and 48 → 16 kHz polyphase decimation

**Plan**: Audio pipeline (audio-capture)
**Phase**: —
**Task ID (phase-local)**: task-03
**Task Path**: task-03-resampler
**Depends On**: task-01-android-audio-capture (granted sample rate sets the decimation factor; it records this task's Python packages in `RESEARCH.md` before they are installed); also requires `timebase-replay` merged for `AudioChunk`
**Issue**: none
**Milestone**: M1 — one speaker, quiet room ([roadmap section 1](../../ROADMAP.md#1-product-goal-and-milestones))
**Verification rung required**: 2 (EditMode tests, results XML parsed)
**Revisit before executing**: none. Read task-01's granted sample rate first: if it is not 48 kHz, the decimation factor changes; the design method does not.

## Objective

Write the audio front end that every speech model expects. Downmix the glasses' stereo to mono, then decimate 48 kHz to 16 kHz with a streaming polyphase FIR low-pass filter designed by the windowed-sinc method. Output timestamps are corrected for the filter's group delay. This block is the **only** place that correction is applied (ROADMAP section 4); `asr-integration` `phase-2/task-04-transcript-model` verifies it and never re-applies it. It lives in engine-free `SCS.Core`, allocates nothing per chunk, and is proven by EditMode tests that *measure* the filter.

## Why it matters

Candidate streaming ASR engines and VADs work on 16 kHz mono (RESEARCH.md stack table; confirmed per engine in `asr-benchmark`). A careless 3:1 drop of samples folds everything above 8 kHz back into the speech band (aliasing) and quietly hurts recognition. The filter also delays the signal by a fixed amount. If that delay is not subtracted, every word timestamp is late, and attribution matches audio against the wrong video frames (roadmap section 2, rule 1). This is one of the owner's deep-learning areas (timebase and audio DSP).

## Concepts you will learn

- **Sampling theorem and aliasing.** A signal sampled at rate *fs* can only represent frequencies below *fs/2* (the Nyquist frequency). When you reduce the rate to 16 kHz, anything between 8 and 24 kHz must be removed *first*, or it reappears mirrored into 0–8 kHz as distortion that no later stage can separate from speech.
  Links: [Nyquist–Shannon sampling theorem](https://en.wikipedia.org/wiki/Nyquist%E2%80%93Shannon_sampling_theorem) · [DSP Guide ch. 3: ADC and DAC](https://www.dspguide.com/ch3.htm)
- **FIR filters and the windowed-sinc design.** A finite impulse response filter is a weighted sum of the last *N* input samples. The ideal low-pass filter's weights form a *sinc* function. Truncating it and multiplying by a window (Kaiser, Blackman) trades transition width against stopband attenuation. More taps give a sharper filter at a higher cost.
  Links: [DSP Guide ch. 16: Windowed-Sinc Filters](https://www.dspguide.com/ch16.htm) · [scipy.signal.firwin](https://docs.scipy.org/doc/scipy/reference/generated/scipy.signal.firwin.html)
- **Polyphase decimation.** When you keep only every 3rd output, two thirds of the filter work is wasted. Polyphase decomposition splits the taps into 3 sub-filters so you only compute the outputs you keep: same result, a third of the multiplies. It is the standard efficient structure for integer-factor rate change.
  Links: [Digital Audio Resampling (J. O. Smith, CCRMA)](https://ccrma.stanford.edu/~jos/resample/) · [scipy.signal.resample_poly](https://docs.scipy.org/doc/scipy/reference/generated/scipy.signal.resample_poly.html)
- **Linear phase and group delay.** A symmetric FIR filter delays every frequency by the same amount, (N−1)/2 input samples (linear phase), so the waveform shape is preserved but shifted in time. That shift is the *group delay*. Subtract it from output timestamps so they still mean "when this sound was captured".
  Links: [Group delay (J. O. Smith)](https://ccrma.stanford.edu/~jos/filters/Group_Delay.html) · [DSP Guide ch. 14: Introduction to Digital Filters](https://www.dspguide.com/ch14.htm)

## Context

- Field test: the two glasses channels are identical for speech (correlation 1.0000; RESEARCH.md). Downmix = average of the channels. Still compute a cheap per-chunk divergence measure (e.g. the energy of L−R relative to L+R). Log a warning through the log facade if it exceeds a threshold set in this task, so a firmware change that makes the channels differ is visible rather than assumed away.
- `SCS.Core` has `noEngineReferences: true` (roadmap section 2, rule 4): plain C# arrays/`Span<T>`, no `UnityEngine` types.
- Input: `AudioChunk` per `../../timebase-replay/contracts/sensor-samples.md` (first-sample BOOTTIME timestamp, rate, channels). Output: 16 kHz mono chunks with corrected first-sample timestamps (same chunk type).
- The design-check script runs in the repo's Python venv (`tools/eval/.venv`, installed editable per ROADMAP convention 5; always invoke `tools/eval/.venv/bin/python`). This task is the **only** task in this plan that edits `tools/eval/requirements.txt` (created by `timebase-replay` `phase-2/task-03-clock-domain-probe`; strict ownership, convention 10): it adds every Python package the plan needs, scipy for itself and numpy and soundfile for task-05's `av_sync`, if absent. scipy 1.18.1 and numpy 2.5.5 were current on 2026-12-24; re-check at execution and pin the then-current versions, never install globally. Their `RESEARCH.md` rows (dev-only) are written by task-01, which this task depends on (convention 9); check they exist before installing.
- Input timestamps come from task-02's fitted `AudioTimestamp` mapping, so an input chunk's real ns-per-sample can differ slightly from 1/48 000 s. The resampler therefore derives each output chunk's first-sample time **from its own input chunk's timestamp**, never by accumulating a nominal 62 500 ns per output sample across chunks.
- Specification (owner confirms in Step 1, as *design parameters*, not measurements): passband edge, stopband edge (≤ 8 kHz, the new Nyquist), minimum stopband attenuation, maximum passband ripple. The tests check the designed filter against them.

## Before You Start

- [ ] Every task in `Depends On` is `complete` or `adapted` with review `passed` or `waived` on the plan branch (merged); read task-01's granted sample rate and check its `RESEARCH.md` rows for scipy/numpy/soundfile exist
- [ ] `timebase-replay` merged (sample types available)
- [ ] This task's `status.md` is not already `in-progress` or `complete` (if it is, investigate first)
- [ ] Read the referenced docs and contracts:
  - `../../timebase-replay/contracts/sensor-samples.md` / merged code
  - `../../ROADMAP.md` sections 2 and 7
- [ ] Python venv available at `tools/eval/.venv` (gitignored)

## Scope

### In
- `Downmixer` with divergence check
- `FirDesign` (windowed-sinc with Kaiser window, computed in C# at init) and `PolyphaseDecimator` (streaming, state across chunks)
- `Resampler48To16` composing them, with timestamp correction
- `tools/audio/design_fir.py`: designs the same filter with scipy, prints its measured response and generates a small C# test-data file with the reference coefficients; documented, not used at runtime
- Discontinuity handling: an input chunk with `discontinuity = true` resets the decimator history and sets the flag on the next output chunk
- EditMode tests

### Out
- Arbitrary-ratio resampling (not needed; if task-01 found another rate, handle that integer factor or stop and ask)
- Any Android code; VAD (task-04)

## File Ownership

| File | Action | Notes |
|------|--------|-------|
| `SCS-Unity-Project/Assets/SCS/Core/Audio/Downmixer.cs` | create | |
| `SCS-Unity-Project/Assets/SCS/Core/Audio/FirDesign.cs` | create | Windowed-sinc + Kaiser |
| `SCS-Unity-Project/Assets/SCS/Core/Audio/PolyphaseDecimator.cs` | create | Streaming, preallocated history |
| `SCS-Unity-Project/Assets/SCS/Core/Audio/Resampler48To16.cs` | create | Composition + timestamp correction |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Audio/ResamplerTests.cs` | create | |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Audio/SignalGenerators.cs` | create | Test helpers (sines, sweeps, noise); task-04 reads them without modifying |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Audio/FirReferenceCoefficients.cs` | create (generated) | Written by `design_fir.py` (C# 9 static array, a few KB of text); its `.meta` comes from the import (constraint 6). No file I/O in tests |
| `tools/audio/design_fir.py` | create | Design check script |
| `tools/audio/README.md` | create | How to run the script and regenerate the fixture |
| `tools/eval/requirements.txt` | modify | Plan-level owner: scipy, plus numpy and soundfile if absent (task-05 needs them), versions looked up at execution |
| `docs/ai-knowledge/features/audio-dsp.md` | create | KB doc for downmix and resampling; only this task edits it (task-04 writes its own doc and links here) |

### Do NOT Modify

- `SCS-Unity-Project/Assets/SCS/Android/Audio/**` — tasks 01–02
- `SCS-Unity-Project/Assets/SCS/Core/Audio/AudioChunkAssembler.cs`, `AudioSourceRegistry.cs`, `AudioTaps.cs` — task-02
- `RESEARCH.md` — task-01 owns it for this plan
- Contract types from `timebase-replay`

## Implementation Steps

Execution gates: [ROADMAP section 7](../../ROADMAP.md#7-how-blocks-are-executed-learning-mode).

### Step 1: Theory first, and the specification
Explain the four concepts with a picture. Use the spectrum of 48 kHz audio, the 8 kHz line, and what folds where. Agree the design parameters with the owner and write them in `status.md`. Rejected alternatives:
- naive "keep every 3rd sample": aliasing;
- linear interpolation: poor attenuation;
- IIR elliptic low-pass: cheaper, but nonlinear phase smears timing; we want a fixed, known delay;
- a library resampler (e.g. speexdsp): would hide what the owner wants to learn, and adds a dependency and license check.

### Step 2: Design script (Python) to see the target
`tools/audio/design_fir.py`:
- design the filter with `scipy.signal.firwin` (Kaiser window, parameters from Step 1);
- report tap count, measured passband ripple, stopband attenuation and group delay from `scipy.signal.freqz`;
- write the coefficients to `artifacts/` (gitignored) and generate `FirReferenceCoefficients.cs` for the EditMode test.

Show the owner the printed response numbers. These are *design* numbers, so they are fine to quote.

### Step 3: `FirDesign` in C#
Implement windowed-sinc + Kaiser (the Bessel I0 series), normalized to unity DC gain. Test: coefficients match the scipy output within a tolerance. The test compares against `FirReferenceCoefficients.cs`, the generated fixture (text, a few KB) that the script wrote in Step 2. Also test that the taps are symmetric (linear phase).

### Step 4: `PolyphaseDecimator`
Streaming decimation by 3 with a preallocated history buffer that holds state across chunk boundaries, for any chunk length, including lengths not divisible by 3. Show the indexing on a small worked example in the explanation.

Tests:
- (a) the output equals direct "filter then keep every 3rd" on the same signal;
- (b) splitting the input into random chunk sizes gives bit-identical output to one big chunk;
- (c) no allocation after construction: `GC.GetAllocatedBytesForCurrentThread` before/after many calls, if available in the test runtime; otherwise a code-review checklist item.

### Step 5: Measured behaviour tests
Feed generated sines (from `SignalGenerators`) through the full resampler and measure output RMS:
- passband tones keep their level within the ripple spec;
- tones above the stopband (e.g. 10, 15, 20 kHz) are attenuated by at least the spec;
- a 20 kHz tone does **not** produce its alias at 4 kHz above the attenuation limit (aliasing check).

### Step 6: Downmix and timestamps
`Downmixer` averages the channels and reports the divergence ratio. `Resampler48To16` maps output sample *k* to its capture time:

`t_out(k) = t_in(3k) − groupDelay`

where `t_in(i)` is computed from the input chunk that contains sample *i*: that chunk's first-sample timestamp plus the in-chunk offset times the chunk's ns-per-sample. Each output chunk's first timestamp is therefore anchored to its own input chunk, so a fitted (non-nominal) input slope never accumulates error. The group delay is applied here exactly once. Use integer nanoseconds and exact rational arithmetic for the offsets; never accumulate floats. Tests:
- a step or impulse input shows the output peak at the corrected time;
- **nominal-slope input** (synthetic chunks stamped at exactly 1/48 000 s per sample): chunk-to-chunk output timestamps are continuous (next first-sample time = previous first + n × 62 500 ns at 16 kHz);
- **fitted-slope input** (synthetic chunks stamped with a slope slightly off nominal): every output chunk's first timestamp matches the value computed from its own input chunk, within integer rounding, and no drift grows over a long run;
- a `discontinuity` input chunk resets the history and flags the next output chunk;
- divergence is reported for synthetic unequal channels.

### Step 7: Wrap up
Run all EditMode tests via `tools/unity/run-tests.sh EditMode`, and create the KB doc `docs/ai-knowledge/features/audio-dsp.md` (this task owns it; `features/audio-pipeline.md` belongs to task-02, so this task links to it instead of editing it).

## Testing

- [ ] EditMode `ResamplerTests`: coefficient match, symmetry, polyphase == direct, chunking invariance, passband/stopband/aliasing levels vs spec, impulse timing = group delay, timestamp continuity (nominal slope) and per-chunk anchoring (fitted slope), discontinuity reset, divergence detection — XML parsed, total > 0 (rung 2)
- [ ] `tools/audio/design_fir.py` runs in the venv and prints the design response (recorded in `status.md`); Python output is reported on its own, it is not a verification rung (convention 15)
- [ ] Test data: synthetic signals only
- [ ] Existing tests still pass
- [ ] `pre-commit-check` passes

## Documentation / KB Updates

- [ ] Create `docs/ai-knowledge/features/audio-dsp.md`: filter spec, why linear phase, group-delay correction formula (applied once, here), per-chunk timestamp anchoring, how to re-run the design script and regenerate the fixture; run `check-kb-index`
- [ ] `tools/audio/README.md`

## Owner Review Checklist

- [ ] The tests measure the filter (levels, timing), not just "it runs"
- [ ] Timestamp math is integer/rational, with no float drift over long sessions
- [ ] The hot path allocates nothing; state survives arbitrary chunk sizes
- [ ] The committed fixture is small generated C# text, no audio, with its import-created `.meta`
- Questions you should be able to answer:
  - Why must the low-pass filter come *before* dropping samples?
  - What sets the number of taps, and what do you trade if you halve it?
  - Why does a symmetric FIR delay every frequency equally, and how big is that delay here in nanoseconds?
  - How does polyphase save work without changing the output?
  - What would go wrong downstream if group delay were not subtracted?

## Completion Criteria

- [ ] Resampler meets the Step 1 specification as measured by the EditMode tests
- [ ] Output timestamps are corrected by the group delay and continuous across chunks
- [ ] Zero per-chunk allocations
- [ ] KB/doc updates done
- [ ] Changes committed on `task/audio-capture/task-03-resampler` with the owner's OK
- [ ] `status.md` updated

## Kill Criteria

- None specific; this is well-understood DSP. If the C# filter cannot match the scipy reference within tolerance, stop and debug the design before moving on. Do not loosen the tests.

## Risks, Open Questions, Decisions Needed

- **Decision needed first**: the filter specification (Step 1).
- Open: does the chosen ASR engine resample internally anyway? Provisional: some do (sherpa-onnx accepts other rates). Feeding 16 kHz still avoids hidden work and keeps timestamps under our control; revisit in `asr-integration` if the engine requires something else.
- Risk: CPU cost on device. Mitigation: polyphase plus modest tap counts; measured as part of `asr-integration` `phase-3/task-06-device-load-test`.

## Conflict Avoidance Notes

- Flat plan, strict ownership (ROADMAP section 3, convention 10): no other task in this plan edits the files above. Task-04 only *reads* `SignalGenerators.cs` and links to `audio-dsp.md`; `tools/eval/requirements.txt` is edited only here for this plan (it also adds what task-05 needs).
