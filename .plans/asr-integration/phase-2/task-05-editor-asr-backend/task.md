# Task: Editor ASR backend for replay tests

**Plan**: Streaming ASR in the app on the capture timebase (asr-integration)
**Phase**: 2
**Task ID (phase-local)**: task-05
**Task Path**: phase-2/task-05-editor-asr-backend
**Depends On**: phase-1/task-01-recognizer-interface, phase-1/task-02-model-provisioning
**Issue**: none
**Milestone**: [M1 One speaker, quiet room](../../../ROADMAP.md#1-product-goal-and-milestones)
**Verification rung required**: 3 (PlayMode replay test in the Editor, results XML parsed)
**Revisit before executing**: ⚠ after `asr-benchmark` `phase-4/task-06-engine-decision` (D6) — which engine, and whether it publishes a macOS arm64 library

What may change after D6:
- **sherpa-onnx branch**: the C API (`c-api` docs) with prebuilt macOS libraries. First candidates: the v2.0.4 release assets `sherpa-onnx-v2.0.4-osx-arm64-shared-lib.tar.bz2` and `sherpa-onnx-v2.0.4-osx-arm64-shared.tar.bz2` (GitHub releases API, checked 2026-12-24); second: the NuGet runtime package `org.k2fsa.sherpa.onnx.runtime.osx-arm64` (2.0.4 on nuget.org). Either library can be loaded from the Editor via P/Invoke. The release asset `sherpa-onnx-native-lib-osx-aarch64-2.0.4.jar` is the Java/JNI natives bundle; whether it exports the C API is **unverified**. phase-1/task-02-model-provisioning checks the exported symbols and records which artifact provides the C API (manifest, `RESEARCH.md`, `tools/models/README.md`); use that one. Fallback script uses the `sherpa-onnx` Python package (2.0.4 on PyPI).
- **Moonshine branch**: its C API library for macOS (the README lists macOS; API reference documents the C API), loaded via P/Invoke. Fallback script uses the `moonshine-voice` Python package (0.1.6 on PyPI, MIT, checked 2026-12-24).
- Whether the Editor path is viable at all (decision D9).

## Objective

Make real speech recognition available to Editor replay tests, so PlayMode tests can push a recorded or synthetic session through the same `IStreamingRecognizer` the device uses, fed by the same `AudioToRecognizerPump` (task-01). Either run the chosen engine natively in the Editor (macOS arm64, P/Invoke, Editor-only plugin registered in `RecognizerRegistry`), or, if that is not viable, use the fallback: a Mac script precomputes recognizer events into the session's optional `asr_events` track and a `PrecomputedRecognizer` replays them. Record which one as decision D9.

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
- Models come from task-02's install location (`SCS-Unity-Project/Assets/StreamingAssets/Models/{model-id}/`), read directly in the Editor.
- Binaries: native desktop libraries are third-party binaries. task-02 already put the desktop library in `tools/models/models.manifest.json` (kind `editor-native-lib`, destination `SCS-Unity-Project/Assets/Plugins/Editor/AsrNative/`) and added the ignore rules for the binaries and their `.meta` files, so this task runs `tools/models/fetch-models.sh --kind editor-native-lib` and never commits a binary (AGENTS.md constraints 6 and 11). If D6's engine publishes no desktop library, task-02 left no entry and this task goes straight to the fallback.
- Licensing: task-02 recorded the desktop library's license in `RESEARCH.md` before fetching it (ROADMAP convention 9). This task does not edit `RESEARCH.md`; if the artifact you load differs from that row, stop and escalate.
- Assembly direction (ROADMAP section 2): `EditorNativeRecognizer` lives in `SCS.Editor` and registers itself in task-01's `RecognizerRegistry` from an `[InitializeOnLoad]` class; the PlayMode composition (`SCS.Runtime`, tests) asks the registry for `"editor-native"`. `SCS.Runtime` never references `SCS.Editor`. `PrecomputedRecognizer` lives in `SCS.Replay` (references `SCS.Core` only) and registers as `"precomputed"`.
- Session track: the session-format contract (`timebase-replay/contracts/session-format.md`) already lists the optional track `asr_events` (file `asr_events.jsonl`, format `asr-events-jsonl-v1`, rows shaped like `RecognizerResult` in `contracts/recognizer-events.md`). The Mac script registers it in the session manifest with `tools/sessions/session_tracks.py add` (timebase-replay `phase-3/task-04-session-format`); readers that do not know the track skip it (that contract's extension rule).
- Test data: licensed audio (e.g. LibriSpeech, CC BY 4.0, attributed, kept outside git) or a synthetic session from `timebase-replay` with consenting speech. Never bystander recordings.

## Before You Start

- [ ] Every task in `Depends On` is `complete` or `adapted` with review `passed` or `waived` on the plan branch (merged)
- [ ] This task's `status.md` is not already `in-progress` or `complete`
- [ ] D6 recorded; delete the non-chosen branch in this file (plan edit)
- [ ] Check at execution time that task-02's manifest has a macOS arm64 library entry for the chosen engine version and that `RESEARCH.md` has its license row; if not, use the fallback path
- [ ] Read ROADMAP section 7 and the `timebase-replay` replay KB doc

## Scope

### In
- Spike: load the engine's macOS arm64 library in the Editor via P/Invoke and decode a few seconds of 16 kHz audio (time-boxed, with kill criteria below)
- If viable: `EditorNativeRecognizer : IStreamingRecognizer` in `SCS.Editor` with the same threading, polling, input-index-space and anchor semantics (`CaptureTimeAnchors`, segment-base rebasing, drop-as-gap; contract rules 2, 7, 8) and `GetStats` as the device bridge, registered in `RecognizerRegistry`; its queue capacity is documented in `editor-asr-backend.md`; the library comes from `tools/models/fetch-models.sh --kind editor-native-lib` (task-02)
- If not viable (fallback): `tools/asr/transcribe_session.py` (venv `tools/eval/.venv`; engine's Python package added to `tools/eval/requirements.txt` with its version looked up at execution) writing `asr_events.jsonl` (format `asr-events-jsonl-v1`) into the session and registering it with `tools/sessions/session_tracks.py`, and `PrecomputedRecognizer : IStreamingRecognizer` that releases those events when the replay clock passes their `emitted_capture_ns` (its `GetStats` reports zero queue and drops, since nothing is decoded)
- A PlayMode replay test asserting text appears with plausible capture times
- Decision D9 recorded (roadmap decision table row updated in this plan's Decisions; the roadmap itself is edited only by the owner)

### Out
- Any performance claims from the Editor (constraint 2: Editor numbers never stand in for device numbers)
- Device bridge (task-03), transcript model (task-04)

## File Ownership

| File | Action | Notes |
|------|--------|-------|
| `tools/asr/transcribe_session.py` | create (fallback path, and useful either way for offline comparison) | Writes `asr_events.jsonl` per contract; registers the track via `session_tracks.py` Standalone script that imports `scs_eval` (from `tools/eval/`) for session reading, `labels.csv` (`scs_eval.sessions.labels`) and track registration (`scs_eval.sessions.tracks`); no private copies. |
| `tools/eval/requirements.txt` | modify (fallback path) | Engine Python package (version looked up at execution; license already in RESEARCH.md via task-02, or escalate) |
| `tools/asr/README.md` | create | Usage, licenses, which path D9 chose |
| `SCS-Unity-Project/Assets/SCS/Editor/Asr/EditorNativeRecognizer.cs` | create (viable path) | P/Invoke backend, Editor-only |
| `SCS-Unity-Project/Assets/SCS/Editor/Asr/EditorNativeLibImporter.cs` | create (viable path) | `AssetPostprocessor` forcing the fetched desktop library's `PluginImporter` to Editor-only / macOS / ARM64 (its `.meta` is gitignored, so Inspector settings would not persist) |
| `SCS-Unity-Project/Assets/SCS/Editor/Asr/EditorRecognizerRegistration.cs` | create (viable path) | `[InitializeOnLoad]` registration in `RecognizerRegistry` |
| `SCS-Unity-Project/Assets/SCS/Sensors/Replay/PrecomputedRecognizer.cs` | create (fallback path) | Reads the `asr_events` track; replays events on the replay clock; registers as `"precomputed"` |
| `SCS-Unity-Project/Assets/SCS/Editor/SCS.Editor.asmdef` | modify (viable path, only if `SCS.Core` is not referenced yet) | `EditorNativeRecognizer` implements a `SCS.Core` interface; this task is the only phase-2 owner of this file |
| `SCS-Unity-Project/Assets/SCS/Tests/PlayMode/SCS.Tests.PlayMode.asmdef` | modify (only if `SCS.Replay` is not referenced yet; `timebase-replay` `phase-4/task-06-replay-sources` may have added it) | The replay test uses replay sources; this task is the only phase-2 owner of this file |
| `SCS-Unity-Project/Assets/SCS/Tests/PlayMode/Speech/ReplayAsrTests.cs` | create | PlayMode replay test |
| `docs/ai-knowledge/development/editor-asr-backend.md` | create | KB doc incl. D9 and the desktop library license |

### Do NOT Modify

- The engine wrapper (`SCS-Unity-Project/Assets/Plugins/Android/ScsAsr*/**`), `SCS-Unity-Project/Assets/SCS/Android/Speech/**`, `SCS-Unity-Project/Assets/SCS/Runtime/Speech/SpeechHudFeed.cs`, `SCS-Unity-Project/AGENTS.md`, `docs/ai-knowledge/development/asr-bridge.md` — owned by phase-2/task-03-native-engine-bridge
- `SCS-Unity-Project/Assets/SCS/Core/Speech/Transcript*.cs`, `TranscriptEventEmitter.cs`, `StabilityPolicy.cs`, `docs/ai-knowledge/development/transcript-timing.md` — owned by phase-2/task-04-transcript-model
- Everything task-01 created in `SCS-Unity-Project/Assets/SCS/Core/Speech/` and the contract (change protocol only)
- `RESEARCH.md`, `.gitignore`, `tools/models/**` — task-02 (merged); escalate if they need a change
- `timebase-replay` session reader/writer and `tools/sessions/**` (read only; the `asr_events` track is already defined in the session-format contract)

## Implementation Steps

### Step 1: Why the Editor needs its own backend
Explain the platform split (AAR is Android-only) and the two options. Alternatives rejected: running the Android build in an emulator for tests (no glasses, slow, and emulator numbers are not evidence anyway); mocking ASR with `FakeRecognizer` only (no real revisions or timing patterns to test against).

### Step 2: Spike the native path
Fetch the macOS arm64 library for the pinned engine version, import it as an Editor-only plug-in (Editor checked, all players unchecked; explain the settings). Because the library and its `.meta` are gitignored (task-02), settings made in the Plugin Inspector would not survive a fresh clone, so set them in code: an `AssetPostprocessor` (`EditorNativeLibImporter`, owned here) that, for files under the fetched library folder, sets the `PluginImporter` to Editor-only, macOS, ARM64 on every import. After the next Android build, prove the dylib is not packaged: `unzip -l <apk> | grep -i -E 'dylib|sherpa.*osx'` prints nothing (record the command and result), declare the handful of C functions needed with `[DllImport]`, and decode a short licensed clip in an Editor test. Show the binding code and explain marshalling of float arrays and strings. Time-box: if it does not load or decode after the kill-criteria checks below, switch to Step 4.

### Step 3 (viable path): EditorNativeRecognizer
Implement it with a worker thread, polling queue and `CaptureTimeAnchors` matching the device bridge's semantics (contract rules 1–2, 7–8): offsets reported in the pump-assigned input index space with the engine's segment-relative offsets rebased on the segment base, a dropped chunk handled as a gap, and `GetStats` filled. Register it from `EditorRecognizerRegistration` (`[InitializeOnLoad]`) in `RecognizerRegistry`. Show how the Editor picks this implementation: the composition asks the registry by name, so no player assembly references `SCS.Editor`, and Editor assemblies never ship in a player build.

### Step 4 (fallback or complementary): transcribe_session.py + PrecomputedRecognizer
Write the script: read the session's audio track (via `scs_eval.sessions.reader`, run with `tools/eval/.venv/bin/python`), resample consistently with the app's resampler settings (document any difference), run the engine's Python streaming API chunk by chunk, emit contract-shaped events (`snake_case`, integer ns) with capture times derived per chunk from the session's audio index timestamps (the same anchor rule as `CaptureTimeAnchors`, finalizing at every `discontinuity`), write `asr_events.jsonl`, and register it with `tools/sessions/session_tracks.py add <session> asr_events asr_events.jsonl asr-events-jsonl-v1`. Implement `PrecomputedRecognizer` to release events when the replay clock reaches their `emitted_capture_ns`, and register it as `"precomputed"`. Explain why emit times must also be replayed (latency behaviour in tests).

### Step 5: PlayMode replay test
Replay a licensed or synthetic session through replay audio source → resampler → VAD → `AudioToRecognizerPump` → recognizer (D9 path, obtained from `RecognizerRegistry`) → transcript model; assert that at least one final segment appears, that its capture span overlaps a speaking interval in the session's `labels.csv` (canonical label format, ROADMAP convention 3), and that emit time ≥ segment end. Run `tools/unity/run-tests.sh PlayMode`, report counts.

### Step 6: Record D9 and write the KB doc
Write `editor-asr-backend.md` (paths, licenses, how to refresh, limits: Editor timing is not evidence). Record D9 in this plan's Decisions table.

## Testing

- [ ] PlayMode `ReplayAsrTests` pass; XML parsed (`total > 0`) → overview Verification Strategy line 5
- [ ] Conformance check of the Editor producer against the contract (rules 1–3, 6–8, including a forced drop followed by a word whose capture time must not shift), as an EditMode or PlayMode test in the Editor
- [ ] Python side (fallback path): `transcribe_session.py --selftest` on a synthetic session; reported as its own result (`selftest: N passed`), not as a Unity rung (ROADMAP convention 15)
- [ ] Fallback path: `asr_events.jsonl` written by the Python script is read back by `PrecomputedRecognizer` with identical values (round-trip test; the C# half counts toward rung 3, the Python half is reported separately), and the session inspector accepts the session
- [ ] `git status` shows no desktop binaries or their `.meta` staged
- [ ] Viable path: after a fresh re-import the library's importer is Editor-only (checked by a small EditMode test or log line from `EditorNativeLibImporter`), and `unzip -l` on the next Android APK shows no desktop library
- [ ] Existing EditMode/PlayMode tests still pass
- [ ] `pre-commit-check` passes
- Test data: licensed audio (attributed, outside git) or synthetic/consenting sessions

## Documentation / KB Updates

- [ ] `docs/ai-knowledge/development/editor-asr-backend.md` created; `check-kb-index`
- [ ] `tools/asr/README.md`

## Owner Review Checklist

- [ ] The Editor backend can never end up in an Android build (import settings, assembly placement)
- [ ] No binaries (or their `.meta`) committed; the shared fetch tool verified checksums
- [ ] `SCS.Runtime` has no reference to `SCS.Editor`; the Editor backend arrives through the registry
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
- Risk: macOS Gatekeeper quarantine on downloaded libraries → the shared fetch tool clears the quarantine attribute on the files it verified (task-02); document it here if the Editor still refuses to load.
- Resolved: the `asr_events` track is an optional track already defined in the `timebase-replay` session-format contract (format `asr-events-jsonl-v1`); registered with `session_tracks.py`.
- Decision needed first: D6. Decision produced: D9.

## Conflict Avoidance Notes

- Same phase as task-03 and task-04. This task never edits `RESEARCH.md` or `.gitignore` (task-02, phase 1) or the KB docs of its siblings. `docs/ai-knowledge/README.md` index rows added by `check-kb-index` from several tasks merge mechanically; if a merge conflicts there, keep every row.
