# Task: Editor ASR backend for replay tests

**Plan**: Streaming ASR in the app on the capture timebase (asr-integration)
**Phase**: 2
**Task ID (phase-local)**: task-05
**Task Path**: phase-2/task-05-editor-asr-backend
**Depends On**: phase-1/task-01-recognizer-interface, phase-1/task-02-model-provisioning
**Issue**: none
**Milestone**: [M1 One speaker, quiet room](../../../ROADMAP.md#1-product-goal-and-milestones)
**Verification rung required**: 3 (PlayMode replay test in the Editor, results XML parsed)
**Revisit before executing**: ⚠ after `asr-benchmark` task-06 (D6) — which engine, and whether it publishes a macOS arm64 library

What may change after D6:
- **sherpa-onnx branch**: the C API (`c-api` docs) with prebuilt macOS libraries, or the NuGet runtime package `org.k2fsa.sherpa.onnx.runtime.osx-arm64` (2.0.4 listed on nuget.org, checked 2026-12-24) whose native library can be loaded from the Editor via P/Invoke. Fallback script uses the `sherpa-onnx` Python package (2.0.4 on PyPI).
- **Moonshine branch**: its C API library for macOS (the README lists macOS; API reference documents the C API), loaded via P/Invoke. Fallback script uses the `moonshine-voice` Python package (0.1.6 on PyPI, MIT, checked 2026-12-24).
- Whether the Editor path is viable at all (decision D9).

## Objective

Make real speech recognition available to Editor replay tests, so PlayMode tests can push a recorded or synthetic session through the same `IStreamingRecognizer` the device uses. Either run the chosen engine natively in the Editor (macOS arm64, P/Invoke, Editor-only plugin), or, if that is not viable, use the fallback: a Mac script precomputes recognizer events into the session and a `PrecomputedRecognizer` replays them. Record which one as decision D9.

## Why it matters

The Editor has no glasses microphone, and the engine's Android AAR cannot run in the Editor. Without this, every test of speech-dependent logic (transcript model with real revisions, association, caption behaviour) needs the phone. Replay is the project's core testing strategy (AGENTS.md "Testing Approach: Record and Replay"); this extends it to ASR.

## Concepts you will learn

- **Native plug-ins and P/Invoke in the Editor.** C# can call functions in a native library with `[DllImport]`. Unity loads native plug-ins per platform according to their import settings, so a macOS library can be enabled for the Editor only and excluded from Android builds. Links: [Unity Manual: Native plug-ins](https://docs.unity3d.com/6000.0/Documentation/Manual/plug-ins-native.html), [Plug-in Inspector (platform settings)](https://docs.unity3d.com/6000.0/Documentation/Manual/plug-in-inspector.html).
- **C APIs as a portability layer.** Engines written in C++ often expose a flat C API so any language can bind to it. The same model files then work on Android (via the AAR) and macOS (via the C library), which keeps Editor results comparable to device results in *text*, though never in *performance* (constraint 2). Links: [sherpa-onnx C API](https://k2-fsa.github.io/sherpa/onnx/c-api/index.html), [Moonshine docs](https://moonshine-voice.readthedocs.io/en/latest/quickstart/).
- **Precomputed annotations as a test fixture.** If native loading is impractical, run the engine once offline over the session's audio and store its events. Tests then replay those events deterministically; the trade-off is that changing engine settings needs a re-run of the script. Link: [sherpa-onnx Python package](https://pypi.org/project/sherpa-onnx/).
- **PlayMode replay tests.** Unity PlayMode tests run frames in the Editor; with replay sources and a deterministic clock they exercise timing-dependent logic headlessly. Link: [Unity Test Framework manual](https://docs.unity3d.com/Packages/com.unity.test-framework@1.4/manual/index.html).

## Context

- Replay infrastructure from `timebase-replay` (session format, replay sources, replay clock; KB doc) and the audio track and resampler from `audio-capture`. Read their KB docs first.
- Contract `recognizer-events` (frozen). The Editor backend is a second producer; it must pass the same conformance checks as the device bridge (contract "Verification Approach").
- Models come from task-02's install location (`Assets/StreamingAssets/Models/{model-id}/`), read directly in the Editor.
- Binaries: native desktop libraries are third-party binaries. They are fetched by script into a gitignored folder, never committed (AGENTS.md constraint 11). The `.meta` files Unity generates for gitignored binaries are not committed either; the folder stays gitignored as a whole.
- Licensing: the desktop library carries the same project license as the engine (Apache-2.0 for sherpa-onnx, MIT for Moonshine, per RESEARCH.md). `RESEARCH.md` is owned by task-03 in this phase: record the desktop artifact's license in this task's KB section and status.md, and escalate if it differs from the engine row.
- Test data: licensed audio (e.g. LibriSpeech, CC BY 4.0, attributed, kept outside git) or a synthetic session from `timebase-replay` with consenting speech. Never bystander recordings.

## Before You Start

- [ ] Every task in `Depends On` is `complete` or `adapted` with review `passed` or `waived` on the plan branch (merged)
- [ ] This task's `status.md` is not already `in-progress` or `complete`
- [ ] D6 recorded; delete the non-chosen branch in this file (plan edit)
- [ ] Check at execution time that a macOS arm64 library of the chosen engine version exists and loads; record version and license
- [ ] Read ROADMAP section 7 and the `timebase-replay` replay KB doc

## Scope

### In
- Spike: load the engine's macOS arm64 library in the Editor via P/Invoke and decode a few seconds of 16 kHz audio (time-boxed, with kill criteria below)
- If viable: `tools/asr/fetch-editor-libs.sh` (pinned, SHA-256 checked, into gitignored `SCS-Unity-Project/Assets/Plugins/Editor/AsrNative/`), `EditorNativeRecognizer : IStreamingRecognizer` (Editor-only assembly) with the same threading and polling semantics as the device bridge
- If not viable (fallback): `tools/asr/transcribe_session.py` (venv; engine's Python package) writing `asr_events.jsonl` into the session, and `PrecomputedRecognizer : IStreamingRecognizer` that emits those events when the replay clock passes their `emittedCaptureNs`
- A PlayMode replay test asserting text appears with plausible capture times
- Decision D9 recorded (roadmap decision table row updated in this plan's Decisions; the roadmap itself is edited only by the owner)

### Out
- Any performance claims from the Editor (constraint 2: Editor numbers never stand in for device numbers)
- Device bridge (task-03), transcript model (task-04)

## File Ownership

| File | Action | Notes |
|------|--------|-------|
| `tools/asr/fetch-editor-libs.sh` | create (viable path) | Pinned desktop library download |
| `tools/asr/transcribe_session.py` | create (fallback path, and useful either way for offline comparison) | Writes `asr_events.jsonl` per contract |
| `tools/asr/README.md` | create | Usage, licenses, which path D9 chose |
| `SCS-Unity-Project/Assets/SCS/Editor/Asr/EditorNativeRecognizer.cs` | create (viable path) | P/Invoke backend, Editor-only |
| `SCS-Unity-Project/Assets/SCS/Sensors/Replay/PrecomputedRecognizer.cs` | create (fallback path) | Replays stored events on the replay clock |
| `SCS-Unity-Project/Assets/SCS/Tests/PlayMode/Speech/ReplayAsrTests.cs` | create | PlayMode replay test |
| `.gitignore` | modify | `SCS-Unity-Project/Assets/Plugins/Editor/AsrNative/` (and its `.meta`) |
| `docs/ai-knowledge/development/editor-asr-backend.md` | create | KB doc incl. D9 and the desktop library license |

### Do NOT Modify

- `RESEARCH.md`, `Assets/Plugins/Android/ScsAsr.androidlib/**`, `Assets/SCS/Android/Speech/**`, `Assets/SCS/Runtime/Speech/SpeechHudFeed.cs`, `docs/ai-knowledge/development/asr-bridge.md` — owned by phase-2/task-03-native-engine-bridge
- `Assets/SCS/Core/Speech/Transcript*.cs`, `StabilityPolicy.cs`, `docs/ai-knowledge/development/transcript-timing.md` — owned by phase-2/task-04-transcript-model
- Contract files from task-01 (change protocol only)
- `timebase-replay` session reader/writer (read only; if the session format needs an `asr_events.jsonl` track, follow that plan's session-format contract change protocol or escalate)

## Implementation Steps

### Step 1: Why the Editor needs its own backend
Explain the platform split (AAR is Android-only) and the two options. Alternatives rejected: running the Android build in an emulator for tests (no glasses, slow, and emulator numbers are not evidence anyway); mocking ASR with `FakeRecognizer` only (no real revisions or timing patterns to test against).

### Step 2: Spike the native path
Fetch the macOS arm64 library for the pinned engine version, import it as an Editor-only plug-in (Plugin Inspector: Editor checked, all players unchecked; explain the settings), declare the handful of C functions needed with `[DllImport]`, and decode a short licensed clip in an Editor test. Show the binding code and explain marshalling of float arrays and strings. Time-box: if it does not load or decode after the kill-criteria checks below, switch to Step 4.

### Step 3 (viable path): EditorNativeRecognizer
Implement it with a worker thread and polling queue matching the device bridge's semantics (contract rule 1). Add `fetch-editor-libs.sh` with checksum verification. Show how the Editor picks this implementation (factory in an Editor assembly, never referenced by player builds).

### Step 4 (fallback or complementary): transcribe_session.py + PrecomputedRecognizer
Write the script: read the session's audio track (via the session reader conventions), resample consistently with the app's resampler settings (document any difference), run the engine's Python streaming API chunk by chunk, emit contract-shaped events with capture times derived from the session's audio timestamps, and write `asr_events.jsonl`. Implement `PrecomputedRecognizer` to release events when the replay clock reaches their `emittedCaptureNs`. Explain why emit times must also be replayed (latency behaviour in tests).

### Step 5: PlayMode replay test
Replay a licensed or synthetic session through audio → recognizer (D9 path) → transcript model; assert that at least one final segment appears, that its capture span lies within the speech region of the session's labels, and that emit time ≥ segment end. Run `tools/unity/run-tests.sh PlayMode`, report counts.

### Step 6: Record D9 and write the KB doc
Write `editor-asr-backend.md` (paths, licenses, how to refresh, limits: Editor timing is not evidence). Record D9 in this plan's Decisions table.

## Testing

- [ ] PlayMode `ReplayAsrTests` pass; XML parsed (`total > 0`) → overview Verification Strategy line 5
- [ ] Conformance check of the Editor producer against the contract (rules 1–3, 6)
- [ ] `git status` shows no desktop binaries or their `.meta` staged
- [ ] Existing EditMode/PlayMode tests still pass
- [ ] `pre-commit-check` passes
- Test data: licensed audio (attributed, outside git) or synthetic/consenting sessions

## Documentation / KB Updates

- [ ] `docs/ai-knowledge/development/editor-asr-backend.md` created; `check-kb-index`
- [ ] `tools/asr/README.md`

## Owner Review Checklist

- [ ] The Editor backend can never end up in an Android build (import settings, assembly placement)
- [ ] No binaries committed; fetch script verifies checksums
- [ ] Test asserts on capture times, not just "some text"
- [ ] D9 recorded with the reason

Questions you should be able to answer:
1. Why can't the Android engine run in the Editor, and what are the two ways around it?
2. What does a precomputed event file lose compared with live decoding in the Editor?
3. Why are Editor timings never used as performance evidence?
4. How does the replay clock decide when a precomputed event is delivered?

## Completion Criteria

- [ ] A PlayMode replay test produces recognized text with plausible capture times through `IStreamingRecognizer`
- [ ] D9 decided and recorded
- [ ] Documentation / KB updates done
- [ ] Changes committed on `task/asr-integration/phase-2/task-05-editor-asr-backend` (owner OK before commit)
- [ ] `status.md` updated

### Kill Criteria (for the native path only)
- The pinned engine version publishes no macOS arm64 library, or the library fails to load in the Editor (architecture or dependency errors) after checking the plug-in import settings → switch to the fallback; record D9 = precomputed.
- Native decode in the Editor crashes the Editor process in the spike → switch to the fallback (an unstable Editor costs more than it saves).

## Risks, Open Questions, Decisions Needed

- Risk: Python package version differs from the device engine version → pin the Python package to the same engine version where published; record any difference in the KB doc.
- Risk: macOS Gatekeeper quarantine on downloaded libraries → fetch script clears the quarantine attribute on the files it verified; document it.
- Open: should the session format gain an `asr_events.jsonl` track? Provisional: yes, as an optional track; coordinate via the `timebase-replay` session-format contract (change protocol) if that plan's contract is still open, else follow its KB doc's extension rule.
- Decision needed first: D6. Decision produced: D9.

## Conflict Avoidance Notes

- Same phase as task-03 and task-04. This task never edits `RESEARCH.md` (task-03 owns it in this phase) or the KB docs of its siblings. `docs/ai-knowledge/README.md` index rows added by `check-kb-index` from several tasks merge mechanically; if a merge conflicts there, keep every row.
