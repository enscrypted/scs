# Plan: Audio pipeline: glasses capture on the capture timebase, resampling, levels and VAD

**Status**: not-started
**Type**: technical
**Created**: 2026-12-24
**Target Date**: none
**Issue**: none
**Base branch**: master
**Plan branch**: plan/audio-capture
**Unattended**: not checked
**Roadmap**: [ROADMAP](../ROADMAP.md) — milestone M1 (one speaker, quiet room)

## Outcome

**Before**: SCS has no audio path. The only glasses-audio evidence comes from a throwaway probe that used `XREALAudioCapture`, which delivers PCM on a native thread with **no timestamp** (RESEARCH.md platform evidence, 2026-12-24). Nothing in SCS can say *when* a sample was captured, so audio cannot be matched to Eye frames or head pose.
**After**: SCS captures the glasses microphone with its own Android `AudioRecord` path. Every chunk carries a first-sample timestamp on the shared `CLOCK_BOOTTIME` timebase. Chunks are downmixed and resampled to 16 kHz mono with the filter delay accounted for, then metered and segmented by an energy VAD. Recordings and replay include the audio track, and the audio-vs-video offset has been **measured** as a distribution.
**Measure**: (1) Device logs (`SCS.Audio`) show the glasses USB input selected, the negotiated format, timestamps that advance consistently with the frame count, and zero overruns over a sustained run. (2) EditMode tests prove the resampler's measured passband/stopband behaviour and the timestamp shift. (3) `docs/measurements/av-sync-{date}.md` holds the A/V offset distribution with full constraint-2 metadata.
**Hypothesis**: Android's `AudioRecord` can open the glasses' USB input directly and report frame positions against `CLOCK_BOOTTIME`. That turns audio timing into a measured mapping instead of a guess from callback arrival times, and a clean 16 kHz stream is what every candidate ASR engine and VAD expects.

## Objective

Deliver the audio half of the M1 pipeline up to (not including) speech recognition: timestamped capture on the device, a device `IAudioSource`, resampling, levels and VAD in `SCS.Core`, an audio track in recorded sessions, and a measured A/V sync offset.

## Scope

### In Scope
- `ScsAudio.androidlib`: Java `AudioRecord` capture on the glasses USB input, preset/format choice, `AudioTimestamp` (BOOTTIME) mapping, a reader thread with a ring buffer, routing-change handling, full logging (task-01)
- C# device `IAudioSource` over that module, pulling blocks from C#, with gap/overrun detection and an Editor stub (task-02)
- Downmix + 48 kHz → 16 kHz polyphase FIR decimation with group-delay-corrected timestamps (task-03)
- Level meter, clipping counter, noise-floor tracker and energy VAD with hysteresis/hangover (task-04)
- Audio track in the dev-build recorder and replay; clap-protocol A/V sync measurement (task-05)
- Decisions D4 (capture path) and the first pass of D7 (VAD) from the [roadmap](../ROADMAP.md#5-decision-points)

### Out of Scope
- Speech recognition and Silero VAD integration — `asr-benchmark` / `asr-integration` (D7 is revisited after the engine decision)
- Denoisers, input-preset tuning for hall noise, the forward-pickup hypothesis, the S25 built-in 4-channel microphone probe, undocumented XREAL audio modes — roadmap M3 `noisy-audio`
- Direction-of-arrival / GCC-PHAT — the glasses channels are identical for speech (RESEARCH.md gate 4 failed)
- Voice continuity / speaker embeddings — roadmap M2 `voice-continuity`
- Any upload or off-device processing of audio (AGENTS.md constraint 1)

## Kill Criteria

<!-- If one becomes true, stop and decide with the owner whether to cancel or re-plan. -->
- If no `AudioRecord` configuration on the glasses USB input yields `getTimestamp(…, TIMEBASE_BOOTTIME)` results whose mapping residual stays bounded over a sustained run (the bound is set by the owner in task-01 **before** measuring, and recorded there), the own-capture path is wrong: fall back to `XREALAudioCapture` with arrival-time stamping and an offset measured in task-05, and amend D4.
- If sustained capture under the full app load (XREAL session + Eye capture + render) shows overruns or gaps that buffer sizing and reader-thread priority cannot remove, the pull design is wrong: stop and re-plan the bridge (for example a native AAudio path) before ASR integration builds on it.
- If the glasses input cannot be opened by the app at all while the XREAL session runs (route claimed by the SDK or refused by Android 17), stop: D4 falls back to `XREALAudioCapture` and the plan is re-scoped.

## Verification Strategy

- Capture opens the glasses USB input with a known format and advancing BOOTTIME timestamps → task-01 device run, `adb logcat -s SCS.Audio Unity` evidence copied (text only) into `status.md` Artifacts; rung 4
- Device `IAudioSource` delivers continuous chunks at the expected effective rate with no gaps under load → task-02 EditMode tests with a fake backend + device long run with HUD/log stats; rung 4
- Resampler meets its own design specification (passband ripple, stopband attenuation, aliasing, chunk continuity, timestamp shift equal to group delay) → task-03 EditMode tests measuring the filter, not eyeballing; rung 2
- Levels and VAD produce correct segments on synthetic signals and labeled replayed sessions → task-04 EditMode + PlayMode replay tests; live HUD check rung 4
- Audio track records and replays bit-exact; A/V offset measured → task-05 PlayMode replay test + device recording + `tools/sessions/av_sync.py` output into `docs/measurements/`; rung 4, owner clap protocol rung 5
- Risk areas (audio capture, native interop, timebase, privacy): every task touching them gets both reviewers and a re-review (AGENTS.md); device evidence is required, no waiver
- Fresh reviewer: pending (planning PR review)

## Task Summary

| Task Path | Title | Phase | Depends On | Blocks |
|-----------|-------|-------|------------|--------|
| task-01-android-audio-capture | Android `AudioRecord` capture on the glasses input with BOOTTIME timestamps | — | — (needs `foundations`, `timebase-replay` merged) | task-02-audio-source-bridge |
| task-02-audio-source-bridge | Device `IAudioSource` over the capture module | — | task-01-android-audio-capture | task-05-audio-recording-and-av-sync |
| task-03-resampler | Downmix and 48 → 16 kHz polyphase decimation | — | — (needs `timebase-replay` merged) | task-04-levels-and-vad |
| task-04-levels-and-vad | Levels, clipping, noise floor and energy VAD | — | task-03-resampler | task-05-audio-recording-and-av-sync |
| task-05-audio-recording-and-av-sync | Audio track in sessions and A/V sync measurement | — | task-02-audio-source-bridge, task-04-levels-and-vad | — |

Suggested owner order: 01 → 02 → 03 → 04 → 05 (03 has no dependency on 01/02 and can be taken earlier if the device is unavailable).

## Branch Convention

Plan branch: `plan/audio-capture`, cut from `origin/master` (roadmap section 7 delivery mechanics: the plan files reach `master` through the planning PR first); holds every merged task. Task branches: `task/audio-capture/{task-path}`, cut from the plan branch tip and merged back (`--no-ff`) after review and the owner's OK. One PR, plan branch → `master`, at completion (plan-lifecycle.md sections 6 and 8).

## Contract References

This plan defines no contract of its own. It consumes:

| Contract | Purpose | Status | Consumed By |
|----------|---------|--------|-------------|
| `../timebase-replay/contracts/sensor-samples.md` | `ITimeSource`, `AudioChunk`, `IAudioSource` shapes | defined by `timebase-replay` | task-02, task-03, task-04, task-05 |
| `../timebase-replay/contracts/session-format.md` | Session manifest and track layout (audio track added here) | defined by `timebase-replay` | task-05 |

After `timebase-replay` merges, its code and KB doc are the source of truth; if a name differs from this plan, follow the code and record the adaptation.

## Key Files

| File/Directory | Relevance |
|----------------|-----------|
| `SCS-Unity-Project/Assets/Plugins/Android/ScsGlassesNet.androidlib/` | Pattern for an `.androidlib` with its own manifest and `build.gradle` |
| `SCS-Unity-Project/Assets/Plugins/Android/ScsAudio.androidlib/` | New: Java capture module (task-01) |
| `SCS-Unity-Project/Assets/SCS/Android/Audio/` | New: C# bridge and Editor stub (task-02) |
| `SCS-Unity-Project/Assets/SCS/Core/Audio/` | New: resampler, level meter, VAD (tasks 03–04) |
| `SCS-Unity-Project/Assets/SCS/Runtime/Recording/` | Recorder from `timebase-replay` task-07 (audio track, task-05) |
| `SCS-Unity-Project/Assets/SCS/Sensors/Replay/` | Replay sources from `timebase-replay` task-06 (audio verification, task-05) |
| `tools/audio/design_fir.py` | New: documented filter design check (task-03) |
| `tools/sessions/av_sync.py` | New: A/V offset analysis (task-05) |
| `docs/ai-knowledge/` | New KB doc `features/audio-pipeline.md` (task-02 creates, later tasks extend) |
| `RESEARCH.md`, `TECHNICAL_DESIGN.md` | Updated with measured capture facts and D4 |

## Defects

| Defect Task | Title | Severity | Found During | Blocks |
|-------------|-------|----------|--------------|--------|

## Open Questions

- Can the app open the glasses USB input with `AudioRecord` while the XREAL session (which may itself hold an audio route) runs? — provisional: yes; Android allows concurrent capture in many cases since Android 10, and the probe saw the SDK's capture using a normal `AudioRecord`; task-01 verifies and the third kill criterion covers "no".
- PCM16 or float? — provisional: request `ENCODING_PCM_FLOAT` (the device reports float/32-bit, avoiding a conversion and clipping at 16-bit), fall back to PCM16; task-01 records what was granted.
- Which input preset? — provisional: try `UNPROCESSED` first (if `AudioManager` reports support) then `VOICE_RECOGNITION`, then `MIC`; record which effects Android attaches with each; keep the one with the least platform processing for M1. Tuning for noise is M3.
- Does `getTimestamp` work on a USB input on this phone? — provisional: unknown; it is the crux of the first kill criterion.
- Do the two channels ever diverge? — provisional: no for speech (field test); task-03 checks per chunk and logs divergence instead of assuming.

## Decisions

| Date | Decision | Reason |
|------|----------|--------|
| 2026-12-24 | Default capture path for D4 is an own `AudioRecord` in `ScsAudio.androidlib`; `XREALAudioCapture` is the fallback | `XREALAudioCapture` gives no timestamp, calls back on a native thread and is started via the render thread (scratch probe notes; RESEARCH.md); `AudioRecord.getTimestamp` can report positions on `CLOCK_BOOTTIME` |
| 2026-12-24 | Resample to 16 kHz mono in `SCS.Core` rather than in Java | Engine-free, unit-testable, and the owner wants to learn the DSP deeply (roadmap interview) |

## Risks

- Android 17 / One UI 9 audio policy changes behaviour for USB inputs — mitigation: log everything task-01 sees (`getActiveRecordingConfigurations`, attached effects, routing) so a change is visible; re-run task-01's check list after OS updates.
- JNI cost per chunk in the hot path — mitigation: pull a block per frame into a reused array (task-02), measure; no per-sample JNI.
- Silero VAD may make the energy VAD redundant — mitigation: task-04 is marked ⚠ revisit after `asr-benchmark` task-06; the energy VAD still teaches the concepts and serves as a cheap gate.
- A/V sync measurement depends on recognising a visual event — mitigation: owner-labelled frame indices as the default; agents open frames only with the owner's per-case permission.
- Privacy: live audio of bystanders — mitigation: no audio content in logs, recordings only through the dev-build recorder with consent (timebase-replay task-07 rules).

## Success Criteria

- [ ] Glasses USB input captured by `ScsAudio.androidlib` with logged device, preset, format and attached effects (task-01)
- [ ] Every audio chunk has a BOOTTIME first-sample timestamp derived from `AudioTimestamp`, with the mapping residual reported (task-01/02)
- [ ] Sustained device run under full app load shows no gaps or overruns, and the effective sample rate is reported (task-02)
- [ ] Resampler EditMode tests pass and prove passband, stopband, aliasing, continuity and timestamp shift (task-03)
- [ ] Levels and VAD segment synthetic and labelled replay audio correctly within tolerances set in task-04 (task-04)
- [ ] Recorded sessions contain the audio track and replay it bit-exact (task-05)
- [ ] A/V offset distribution recorded in `docs/measurements/` with full constraint-2 metadata (task-05)
- [ ] D4 recorded in RESEARCH.md/TECHNICAL_DESIGN.md; D7 first pass recorded
- [ ] All tests pass (`tools/unity/run-tests.sh EditMode` and `PlayMode`, XML parsed, total > 0)
- [ ] Required KB / documentation updates are complete or explicitly marked not needed
- [ ] No regressions in existing functionality (network binding, lens reset, foundations checks)

## References

- **Related plans**: [foundations](../foundations/overview.md), [timebase-replay](../timebase-replay/overview.md), [asr-benchmark](../asr-benchmark/overview.md), [asr-integration](../asr-integration/overview.md), [m1-evaluation](../m1-evaluation/overview.md)
- **Design / spec docs**: [TECHNICAL_DESIGN — Audio and speech](../../TECHNICAL_DESIGN.md#audio-and-speech), [RESEARCH — hardware validation gates](../../RESEARCH.md#hardware-validation-gates), [DEV_SETUP section 8a](../../DEV_SETUP.md#8a-android-17-and-xreal), [device-debugging](../../docs/ai-knowledge/development/device-debugging.md)
- Links in the task files checked 2026-12-24.
