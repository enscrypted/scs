# SCS Roadmap

**Created**: 2026-12-24
**Last updated**: 2026-12-24
**Owner**: maintainer
**Scope**: Top-level roadmap for the Spatial Captioning System up to the Open Sauce demo (July 17–18, 2027): milestones, architecture, the component plans and their order, cross-cutting concerns, decision points, risks, and how blocks are executed in learning mode.

This is not a harness plan. The harness has no roadmap plan type, so this file sits beside the plan directories in `.plans/` and survives when a finished plan's directory is archived. Component plans live in `.plans/{slug}/` and follow the harness lifecycle (`.agent-harness/skills/create-plan/references/plan-lifecycle.md`). Source-of-truth documents are unchanged: [README](../README.md), [TECHNICAL_DESIGN](../TECHNICAL_DESIGN.md), [RESEARCH](../RESEARCH.md), [TODO](../TODO.md), [DEV_SETUP](../DEV_SETUP.md). The roadmap links to them instead of copying them.

The roadmap is ordered by **sequence, dependencies and gates**. It contains no hour estimates or calendar schedule. The only fixed date is the demo.

---

## 1. Product goal and milestones

**Goal.** An offline, wearable captioning app: readable English captions near the person speaking, in XREAL One Pro glasses driven by a Galaxy S25, with a stable panel whenever the speaker is off camera or the evidence is weak. Everything runs on the phone; no cloud processing. Abstain rather than attribute words to the wrong person.

Milestones are cumulative. Each one demonstrates something a person can see in the glasses, and each "done" is checked by measurements recorded per AGENTS.md constraint 2 (device, Android build, firmware, SDK, Control Glasses, editor, model, conditions, sample count, median and tail).

| Milestone | Demonstrates | Done when |
|---|---|---|
| **M0 Foundations** | SCS's own APK runs on the S25 + glasses: XREAL session, Android 17 workarounds, lens reset, permissions, logging, test infrastructure, build-and-deploy over wireless adb, record/replay on one clock | The TODO.md gate "SCS's own APK with the Android 17 workarounds…" is closed with logs; EditMode and PlayMode tests run headlessly with parsed results; a recorded session replays in the Editor |
| **M1 One speaker, quiet room** | Live, offline captions anchored to **one** visible speaker's face, falling back to the stable panel when the face is lost or the evidence is weak; all pipeline stages exist in a simple form | Live run on device with the anchored caption and panel fallback (owner check, rung 5), and measured distributions from recorded and live scripted sessions: first useful text latency, stable text latency, WER, placement outcomes (anchored correctly, panel/abstain, wrong placement), frame stability, thermals over the protocol's session length |
| **M2 Room mode, 2–3 speakers** | Separate, stable captions for two or three visible speakers in turn-taking conversation; unknown/off-screen turns in the panel; correction/dismiss of a wrong assignment | Measured attribution accuracy and wrong-person rate (separately from WER) on scripted multi-speaker sessions, plus live room sessions with interruptions, occlusion, head movement and people leaving the frame |
| **M3 Focus (demo) mode, loud hall** | The wearer looks at one speaker about two feet away in a loud hall; that speaker is prioritized and captioned, with honest failure behavior when the target is lost or inaudible | Measured results with recorded hall noise or a real hall at several angles; rehearsed live demo with a normal-room segment and the focused hall segment; truthful demo description with measured conditions and limits |
| **R Demo release** | A distributable APK at the demo, GPL-3.0 with the licensing questions resolved | Release plan complete: linking exception decided and written, XREAL terms read, model and dependency licenses recorded with notices, corresponding source tagged, Android-version support stated honestly (section 6) |

[TODO.md](../TODO.md) keeps the acceptance checks; its sections map onto these milestones as: section 0 (hardware gates) and the first two bullets of section 1 (sensor interfaces, recorder and replay) → M0; the rest of section 1 (Android capture probe, ASR benchmark) and the single-speaker parts of section 2 → M1; the multi-speaker parts of section 2 and section 3 → M2; section 4 → M3.

Tracks beside the milestones:

- **N NPU track** (after M1, parallel to M2, off the critical path): learn and measure NPU acceleration (ONNX Runtime + Qualcomm QNN execution provider, compiled on the phone). The demo uses whichever backend measures better on power, thermals and latency.
- **Later** (after the demo): offline translation, wider device support (S24/S26 as benchmark candidates, never assumed tiers), Unity line follow-ups.

**Out of scope until after the demo:** translation; non-English captions; lip reading (visual speech *activity* only); stereo depth, depth mesh or spatial anchors (not available on this hardware); a phone-only product mode (phone sensors are allowed only as a debug source behind the same interfaces); external microphones or hubs unless measured glasses audio fails M3 (decided in the M3 plan); cloud services of any kind in the runtime path; speaker *identification* (naming people); production-grade accessibility claims (README release threshold).

---

## 2. Architecture overview

Proposed in [TECHNICAL_DESIGN](../TECHNICAL_DESIGN.md#proposed-pipeline); this section maps it onto code and plans.

### Data flow

```text
                         every sample stamped on one MonotonicClock (CLOCK_BOOTTIME ns)
XREAL Eye frames (YUV + native ts) ─> IFrameSource ─> preprocess (downscale→RGB) ─> face landmarker (worker) ─> face tracker ─> visual speech activity ─┐
XREAL head pose ───────────────────> IPoseSource ──> pose buffer (interpolate at t) ──────────────────────────────┬─────────────────────────────────────┤
glasses mic (USB audio, 48 kHz) ───> IAudioSource ─> resample 16 kHz ─> levels / VAD ─> streaming ASR (worker) ─> transcript model ───────────────────┤
                                                                                    └─> (M2) voice continuity ──────────────────────────────────────┤
                                                                                                                                                    v
                                                      camera geometry + pose at frame time ─> anchoring ─> association (confidence, abstain) ─> caption layout ─> glasses render
Taps: dev-build recorder (frames, PCM, pose, manifest) · pipeline event log (every stage, for evaluation) · replay sources replace device sources in the Editor and tests
```

Rules that shape every plan:

1. **One timebase.** Every sample and every derived event carries a capture timestamp in nanoseconds on `CLOCK_BOOTTIME` (the same clock as `SystemClock.elapsedRealtimeNanos()`; chosen because it keeps counting through deep sleep and `AudioTimestamp` can report it directly; the throwaway audio probe of 2026-12-24 also used it). Vendor clocks (XREAL frame and pose timestamps, `AudioTimestamp`) are mapped onto it with a measured mapping. Audio and video are matched by capture time, never by "latest frame".
2. **Sensors only through interfaces.** Device implementations wrap the XREAL SDK and Android capture; replay implementations read recorded sessions. Logic code never knows which one it has.
3. **Heavy work off the main thread.** Capture (Java `AudioRecord` thread), ASR (engine worker thread) and face landmarks (MediaPipe async) run off Unity's main thread; results come back through queues drained on the main thread. Unity APIs stay main-thread only; no allocations, LINQ or closures in `Update`-family methods (AGENTS.md constraint 10).
4. **Engine-free core.** Timebase, ring buffers, DSP, tracking, association scoring and the caption text model live in `SCS.Core` (`noEngineReferences: true`, `System.Numerics` for vectors), so they are unit-testable in EditMode and fast to iterate.

### Mapping to assemblies and plug-ins

Follows the planned layout in [SCS-Unity-Project/AGENTS.md](../SCS-Unity-Project/AGENTS.md#planned-assembly-layout); folders are created by the first block that needs them.

| Code | Assembly / module | Contents | First created by |
|---|---|---|---|
| `Assets/SCS/Core/` | `SCS.Core` (engine-free) | Logging facade, clock abstraction, sample types, ring buffers, session format, resampler, VAD, tracker, visual activity, association, caption text model, event log | `foundations` |
| `Assets/SCS/Runtime/` | `SCS.Runtime` | Bootstrap, app state, debug HUD, recorder, caption renderers, pipeline wiring | `foundations` |
| `Assets/SCS/Android/` | `SCS.Android` (Android + Editor) | JNI/`AndroidJavaObject` bridges with Editor stubs: permissions, device info, audio, ASR, vision, thermals | `foundations` |
| `Assets/SCS/XREAL/Runtime/` | `SCS.XREAL` (`SCS_XREAL` gated, exists) | Lens reset (exists), XREAL pose and frame sources, camera geometry provider | exists |
| `Assets/SCS/Sensors/Replay/` | `SCS.Replay` | File-backed frame/audio/pose sources, replay clock | `timebase-replay` |
| `Assets/SCS/Editor/` | `SCS.Editor` (exists) | Settings (exists), build entry points, scene builders | exists |
| `Assets/SCS/Tests/EditMode/`, `Tests/PlayMode/` | one test asmdef each | Unit tests; replay and scene tests | `foundations` |
| `Assets/Plugins/Android/ScsGlassesNet.androidlib` | Android library (exists) | Glasses network binding (Android 17) | exists |
| `Assets/Plugins/Android/ScsAudio.androidlib` | Android library | `AudioRecord` capture on the glasses USB input with timestamps | `audio-capture` |
| `Assets/Plugins/Android/ScsAsr.androidlib` | Android library | Wrapper around the chosen ASR engine on a worker thread | `asr-integration` |
| `Assets/Plugins/Android/ScsVision.androidlib` | Android library | MediaPipe Face Landmarker wrapper | `vision-face-tracking` |
| `tools/` | Shell and Python (venv) | Build, deploy, session pull/inspect, ASR benchmark, evaluation | `foundations` onward |

**Assembly reference direction** (prevents cycles; checked by every block that adds an asmdef reference):

- `SCS.Core` references nothing (engine-free). Cross-assembly hooks that lower layers need, such as debug-HUD lines (`HudLines` registry) and the pipeline event sink (`IEventSink`), are interfaces or registries in `SCS.Core`.
- `SCS.Android`, `SCS.XREAL` and `SCS.Replay` reference `SCS.Core` only (plus their vendor/Unity packages).
- `SCS.Runtime` references `SCS.Core`, `SCS.Android`, `SCS.Replay` and, gated by `SCS_XREAL`, `SCS.XREAL`. It is the composition root (bootstrap, pipeline wiring).
- `SCS.Editor` may reference the runtime assemblies (`SCS.Core`, `SCS.Runtime`, `SCS.Android`, `SCS.Replay`, gated `SCS.XREAL`); vendor editor assemblies such as `SCS.XREAL.Editor` reference `SCS.Editor`, never the reverse. Editor-only implementations (for example an Editor ASR backend) register themselves with `SCS.Runtime` through a registry in `SCS.Core` or `SCS.Runtime`, never by `SCS.Runtime` referencing `SCS.Editor`.
- Every block that adds a reference to an existing `.asmdef` lists that `.asmdef` in its File Ownership (a gated reference to `SCS.XREAL` also needs a `versionDefines` entry producing `SCS_XREAL` in the referencing assembly). Tests of `SCS_XREAL`-gated code live in a test assembly gated the same way.
- Test assemblies reference what they test. A clone without the XREAL SDK must still compile (`foundations` `phase-1/task-02-build-and-deploy` adds that check).

---

## 3. Component plans

Blocks are the plans' tasks: medium sized, one coherent capability each, always ending in something the owner can run or test. Harness limits apply (15 tasks / 4 phases per plan), so components are split into several plans.

### M1 plans (fully detailed now)

Blocks that depend on an earlier result carry **⚠ Revisit before executing** with the result they wait for; re-read and adjust those blocks (a plan edit, not a defect) before running them.

| # | Plan | Milestone | Blocks | Depends on | Delivers |
|---|---|---|---|---|---|
| 1 | [`foundations`](foundations/overview.md) | M0 | 6 | — | Test infrastructure, build and deploy scripts, first SCS device run (closes the TODO gate), logging and session info, permissions and lifecycle, Unity line decision |
| 2 | [`timebase-replay`](timebase-replay/overview.md) | M0 | 8 | foundations | Monotonic clock, sample types and ring buffers, clock-domain probe on device, session format and the canonical label format, replay sources, XREAL pose and frame sources, dev-build recorder, pipeline event log (`IEventSink`) |
| 3 | [`audio-capture`](audio-capture/overview.md) | M1 | 5 | timebase-replay | `AudioRecord` capture on the glasses input with timestamps, audio source bridge, resampler, levels and VAD, audio recording and A/V sync measurement |
| 4 | [`asr-benchmark`](asr-benchmark/overview.md) | M1 | 6 | foundations, timebase-replay (`scs_eval` package, labels reader); audio-capture for glasses recordings (LibriSpeech-first fallback) | Corpus and metrics, a standalone Android benchmark app, sherpa-onnx and Moonshine on the S25 CPU, sustained thermal runs, the engine decision |
| 5 | [`asr-integration`](asr-integration/overview.md) | M1 | 6 | asr-benchmark, audio-capture | Recognizer interface with the audio-to-recognizer pump and capture-time anchors, model provisioning, native engine bridge, transcript model on the capture timebase, Editor ASR backend for replay, on-device load test |
| 6 | [`vision-face-tracking`](vision-face-tracking/overview.md) | M1 | 5 | timebase-replay | Frame preprocessing, MediaPipe Face Landmarker bridge, Mac-side session annotation for replay, face tracker, visual speech activity |
| 7 | [`captions-anchoring`](captions-anchoring/overview.md) | M1 | 5 | vision-face-tracking, asr-integration | Camera geometry, face-to-world anchoring, caption and panel rendering, association v1 with abstain, end-to-end M1 pipeline wiring |
| 8 | [`m1-evaluation`](m1-evaluation/overview.md) | M1 | 3 | foundations, timebase-replay, asr-benchmark (its `tools/eval/scs_eval/` package must be merged to `master` before `task-01-metrics-scripts`); captions-anchoring (acceptance) | Metrics scripts, performance/thermal/battery capture, M1 acceptance protocol and run |

### Later plans (outline, section 9)

| Plan (proposed slug) | Milestone | Depends on |
|---|---|---|
| `multi-speaker-tracking` | M2 | M1 |
| `voice-continuity` | M2 | M1, asr-integration |
| `association-v2` | M2 | multi-speaker-tracking, voice-continuity |
| `caption-ux-room` | M2 | captions-anchoring |
| `m2-evaluation` | M2 | the M2 plans above |
| `npu-acceleration` | N | M1 measured (asr-integration load test, m1-evaluation) |
| `focus-mode` | M3 | M2 |
| `noisy-audio` | M3 | audio-capture, M2 |
| `demo-readiness` | M3 | focus-mode, noisy-audio |
| `release-licensing` | R | can start any time; must finish before the demo APK |

### Order and dependencies

```text
foundations ─> timebase-replay ─┬─> audio-capture ─> asr-benchmark ─┬─> asr-integration ─┐
                                │                                   └─> m1-evaluation task-01-metrics-scripts, task-02-perf-thermal-capture ─┐
                                └─> vision-face-tracking ───────────────────────────────┼─> captions-anchoring ─> m1-evaluation task-03-m1-acceptance ══ M1
M1 ═> multi-speaker-tracking ─┐
      voice-continuity ───────┼─> association-v2 ─> caption-ux-room ─> m2-evaluation ══ M2 ═> focus-mode + noisy-audio ─> demo-readiness ══ M3
M1 ═> npu-acceleration (parallel track)          release-licensing (any time, before the demo APK) ══ R
```

**Parallelism.** In learning mode the owner reviews one block at a time, so plans run in the order above. Where the owner wants two plans open at once (AGENTS.md caps parallel tasks at 2), these pairs share no *code* files: `vision-face-tracking` with `audio-capture`/`asr-*`; `release-licensing` with anything. They do share root docs (`RESEARCH.md`, `TECHNICAL_DESIGN.md`, `.gitignore`, `Assets/link.xml`, the KB index), so their plan PRs merge one after the other and the second merges `master` into its plan branch first. A task that needs something another plan builds (for example `m1-evaluation` `task-01-metrics-scripts` needs `asr-benchmark`'s `scs_eval` package; the recorder gaining an audio track) starts only after that plan's PR has merged to `master` and `master` has been merged into its own plan branch: work merged only into another plan branch is not visible.

**Cross-plan interfaces.** Shapes shared between plans are defined as a contract in the plan that produces them (`.plans/{slug}/contracts/`): `timebase-replay` owns `sensor-samples`, `session-format` (including the label format) and `pipeline-events`; `asr-integration` owns `recognizer-events`; `vision-face-tracking` owns `face-observations`. Once that plan merges, the code and its KB doc are the source of truth; consuming plans reference them by path.

### Cross-plan conventions

Settled during the planning review (2026-12-24); every plan follows them.

1. **Pipeline events.** `timebase-replay` `phase-4/task-08-pipeline-event-log` builds the event log early: an `IEventSink` interface in `SCS.Core` (with an in-memory sink for tests), a background JSONL writer and the `pipeline-events` contract, whose producer table names the exact emitting block per event type. Tests use `MemoryEventSink`. Recorder tracks register through `RecorderTracks.Register` (`timebase-replay` `phase-4/task-07-session-recorder`). Each stage plan emits its own events through `IEventSink` in the block that builds the stage (audio chunk gaps and VAD in `audio-capture`; partial/final and queue state in `asr-integration`; frame results, tracks and activity in `vision-face-tracking`; caption anchors, shown captions and association decisions in `captions-anchoring`). `m1-evaluation` only consumes them.
2. **One session directory.** Each app run has a `session_id` (from `SCS.Core`). Everything for that run lives under one app-specific directory `scs/{session_id}/` (external app-specific storage, `Android/data/<package>/files`, readable with `adb pull`): recorder tracks when recording, and the pipeline event log under `events/` always. A recorded session therefore already contains its events; replay runs over it add theirs under `events/replay-NNN/`.
3. **One label format.** Ground truth (owner choice: scripted speech plus hand-labelled short clips) uses one speaking-interval schema, `labels.csv`, defined in the `session-format` contract by `timebase-replay` `phase-3/task-04-session-format`: one row per speaking interval with `speaker` (`p1`, `p2`, … for visible people, `wearer`, `offscreen`), `start_ns`, `end_ns`, optional `script_ref`/`text`, optional `speaker_static`, `notes`. Times are capture-timebase nanoseconds for sessions, or nanoseconds from file start for benchmark corpus files (declared in the file header). ASR onsets, VAD labels, visual-activity labels and placement scoring all derive from it. The only readers are `LabelsFile` (C#, `SCS.Core`) and `scs_eval.sessions.labels` (Python), which also hold the single speaker-to-track mapping (`MapSpeakersToTracks` / `map_speakers_to_tracks`, a named margin constant the owner sets, outcome `unmapped`).
4. **JSON conventions.** JSON files use `snake_case` keys; nanosecond times are JSON integers (values stay below 2^53); C# types use PascalCase.
5. **Python.** One venv, `tools/eval/.venv` (gitignored), and one package, `tools/eval/scs_eval/`, installed editable into that venv (`tools/eval/pyproject.toml`, `pip install -e tools/eval`, pytest configured there) so every script and test imports it the same way; every command uses the venv interpreter (`tools/eval/.venv/bin/python`). Both are created with `tools/eval/requirements.txt` by the first block that needs Python (`timebase-replay` `phase-2/task-03-clock-domain-probe`) and extended by later blocks (`scs_eval.sessions`: labels, tracks, reader, synthetic sessions, in `timebase-replay` `phase-3/task-04-session-format`; metrics in `asr-benchmark` `phase-1/task-01-corpus-and-metrics`; M1 metrics in `m1-evaluation` `task-01-metrics-scripts`), with versions looked up at execution time. Command-line tools under `tools/<area>/` are thin wrappers or standalone scripts that import `scs_eval`.
6. **Models and prebuilt native libraries.** One fetch tool, `tools/models/fetch-models.sh` with `tools/models/models.manifest.json` (URL, SHA-256, license, destination), plus a runtime `ModelProvisioner` that copies files from StreamingAssets to `persistentDataPath`. Created by `asr-integration` `phase-1/task-02-model-provisioning`; if `vision-face-tracking` runs first, its `task-02-face-landmarker-bridge` creates them to the same spec and the other plan extends them. Prebuilt AARs that are not on a Maven repository (for example the sherpa-onnx release AAR) are fetched the same way into a gitignored location. The standalone ASR benchmark app keeps its own `tools/asr-bench/fetch-bench-models.sh`.
7. **Bootstrap scene and runtime installation.** The bootstrap scene is a generated build artifact: `BootstrapSceneBuilder` (`foundations` `phase-1/task-02-build-and-deploy`) writes it to `SCS-Unity-Project/Assets/Scenes/Generated/` (the whole `Assets/Scenes/` folder and `Assets/Scenes.meta` are gitignored, so no empty committed folder remains), the build script regenerates it before every build and passes it to the build explicitly, and it is never committed, edited or merged. Every runtime component a block needs on device gets into the app one of two ways, and the block owns that file: an `IBootstrapSceneContributor` class (permanent components; discovered by the builder) or, for dev-only probes and tools, a `[RuntimeInitializeOnLoadMethod]` driver compiled only into development builds. Blocks never edit the builder.
8. **Debug HUD, permissions, build info.** HUD lines come from any assembly through the `HudLines` registry (`IHudLineSource`) in `SCS.Core` (`foundations` `phase-2/task-04-logging-and-session-info`); the HUD in `SCS.Runtime` renders them. TextMeshPro Essential Resources are imported once by that block; later blocks reuse them. Runtime permissions are registered with `PermissionRequirements.Register(...)` in `SCS.Core` and declared through `XrealSettingsSetup.ManifestPermissions` (`foundations` `phase-3/task-05-permissions-and-lifecycle`); CAMERA is registered first, later plans add theirs (for example RECORD_AUDIO in `audio-capture`). The public API table in the `foundations` overview lists these names.
9. **Licenses before dependencies.** A block that adds a package, AAR, library, model, dataset or Python tool package (dev-time tools included, marked as such) records it in `RESEARCH.md` (name, version, license, source, check date, GPL-3.0 compatibility, shipped or dev-only) before adding it (AGENTS.md constraint 4). `RESEARCH.md` has one owning task per phase (convention 10); that task records every dependency the phase adds.
10. **File ownership.** The harness rule holds strictly: no two tasks of the same phase modify one file, and a flat plan is one phase. Shared needs use extension points instead of shared files: HUD lines through `HudLines`, debug overlays through one overlay host plus one layer class per block, KB content in one doc per block (a later block links to an earlier block's doc instead of editing it), and root docs (`RESEARCH.md`, `TECHNICAL_DESIGN.md`, `tools/eval/requirements.txt`, `.gitignore`, `Assets/link.xml`) owned by exactly one task per phase, which makes every edit that phase needs. Index rows added by `check-kb-index` to `docs/ai-knowledge/README.md` are mechanical bookkeeping, like plan bookkeeping.
11. **Native packaging.** Exactly one `libc++_shared.so` ships. Whether packaging rules in an `.androidlib`'s `build.gradle` apply to the app's native-library merge is unverified; the first block that adds a second copy (`asr-integration` `phase-2/task-03-native-engine-bridge` or `vision-face-tracking` `task-02-face-landmarker-bridge`) verifies it on the built APK, and if a custom launcher Gradle template is needed, that is a `ProjectSettings` change the owner approves.
12. **Shared speech plumbing.** `asr-integration` `phase-1/task-01-recognizer-interface` provides `AudioToRecognizerPump` (16 kHz chunks plus VAD into recognizer input), `CaptureTimeAnchors` (per-chunk capture-time anchors, rebased at gaps) `RecognizerRegistry` (how Editor or replay recognizers are registered) and `RecognizerStats` (queue depth, drops, lag, read through `GetStats`); `phase-2/task-04-transcript-model` provides `TranscriptEventEmitter`. `captions-anchoring` `task-05-m1-pipeline-wiring` reuses them.
13. **Record mode and pipeline mode.** Sensor sources are single-consumer. In M1 the app runs either in record mode (the recorder drains the sources) or in pipeline mode (the caption pipeline drains them), never both, enforced by one `SourceModeGate` in `SCS.Core` (`timebase-replay` `phase-4/task-07-session-recorder`); dev drivers and taps stand down unless the mode is idle. Lower-layer code reads app state through `AppStateHost` in `SCS.Core` (`foundations` `phase-3/task-05-permissions-and-lifecycle`). Recorded sessions feed replay metrics (WER, placement, jitter) by running the pipeline over them with `M1ReplayRunner` (`captions-anchoring` `task-05-m1-pipeline-wiring`); `SessionContext.BeginReplay` (`timebase-replay` `phase-4/task-06-replay-sources`) writes those events to `events/replay-NNN/` inside the recorded session and carries its consent and eval flags, and the events header records `session_kind`, `replay_of` and the `models` in use (constraint 2 metadata); live latency and thermal distributions come from pipeline-mode runs.
14. **Live latency reference.** Pipeline-mode runs have no recording, so live runs report a named proxy, first-partial latency from the pipeline's own `audio/vad_start` event, and the VAD's onset bias is measured separately on labelled recorded sessions in replay; every report states that bias. Reference-checked first useful text, WER and placement come only from labelled replay. Markers for live runs come from a concrete dev input delivered by `timebase-replay` `phase-4/task-08-pipeline-event-log`.
15. **Verification of non-Unity work.** The verification ladder (AGENTS.md) is about the Unity app. Mac-side Python and the standalone Android benchmark app report their own results (`pytest: N passed, M failed`; device runs as rung-4-equivalent evidence for that app) and never claim a Unity rung they did not reach.
16. **Oversized blocks.** Where a block is large, its task file marks a **Split point** after a step: the owner may stop there, commit on the same task branch and continue in a new session. The block still ends in something runnable.

### Spikes

The owner's default for risky choices is a time-boxed spike with measurable stop conditions and a fallback (no durations; the box is the block's scope). These blocks are spikes; each names its kill criteria and fallback in its task file:

| Spike block | Question | Fallback if it fails |
|---|---|---|
| `foundations` `phase-3/task-06-unity-line-decision` | Does 6000.3 LTS build and run the XREAL bootstrap? | Stay on 6000.0.85f2 |
| `timebase-replay` `phase-2/task-03-clock-domain-probe` | Can XREAL frame/pose timestamps be mapped to `CLOCK_BOOTTIME` with bounded residuals? | Stamp frames on arrival with a measured latency |
| `audio-capture` `task-01-android-audio-capture` | Does our own `AudioRecord` on the glasses input give mapped timestamps? | `XREALAudioCapture` with arrival-time stamps and a measured offset |
| `asr-benchmark` `phase-2/task-03-sherpa-onnx-zipformer`, `phase-2/task-04-moonshine-streaming`, `phase-3/task-05-sustained-thermal-runs` | Which streaming engine keeps up on the S25 CPU, sustained? | Smaller models; pull the NPU track forward |
| `asr-integration` `phase-2/task-05-editor-asr-backend` | Can the chosen engine run in the Editor on macOS arm64? | Precomputed transcripts stored in sessions |
| `vision-face-tracking` `task-02-face-landmarker-bridge` | Does Face Landmarker keep up alongside the stereo render? | Detection-only fallback (D8) |

---

## 4. Cross-cutting concerns

Each concern has an owning block; later blocks follow what that block establishes.

| Concern | Established by | Carried by |
|---|---|---|
| **Timebase and synchronization** | `timebase-replay` `phase-1/task-01-monotonic-clock`, `phase-2/task-03-clock-domain-probe`, `phase-3/task-05-xreal-device-sources` | `audio-capture` `task-02-audio-source-bridge` (audio timestamps), `task-03-resampler` (applies the group-delay correction once), `task-05-audio-recording-and-av-sync` (A/V offset); `asr-integration` `phase-2/task-04-transcript-model` (maps word times to capture time and verifies, without re-applying, the resampler correction); `captions-anchoring` `task-02-face-to-world-anchoring` (pose at frame time) |
| **Record/replay data and consent** | `timebase-replay` `phase-3/task-04-session-format` (format, manifest, label format), `phase-4/task-07-session-recorder` (recorder, consent step, indicator); `vision-face-tracking` `task-03-session-face-annotation` (Mac-side annotation) | Every plan that adds a sensor adds a track; recordings live outside git (the dev drive's `recordings/`, or the gitignored repo-root `/recordings/`); participants consent; public-space recording waits for the M3 policy (decision D12) |
| **Pipeline events (evaluation)** | `timebase-replay` `phase-4/task-08-pipeline-event-log` | Stage blocks emit through `IEventSink` (section 3 conventions); `m1-evaluation` `task-01-metrics-scripts` consumes them |
| **Verification ladder** | `foundations` `phase-1/task-01-test-infrastructure` (test runner with XML parsing), `phase-1/task-02-build-and-deploy`, `phase-2/task-03-first-device-run` | Every block names its required rung; device rungs list the logcat lines that prove them; rung 5 is always the owner |
| **Performance and thermal measurement** | `m1-evaluation` `task-02-perf-thermal-capture` (sampler, Perfetto, frame timing) and `task-03-m1-acceptance` (full-pipeline logging and sampler overhead A/B, soak); `asr-benchmark` `phase-3/task-05-sustained-thermal-runs` | `asr-integration` `phase-3/task-06-device-load-test`, `vision-face-tracking` `task-02-face-landmarker-bridge`, M2/M3 evaluation plans; numbers recorded per constraint 2 in `docs/measurements/` |
| **Privacy** | `foundations` `phase-2/task-04-logging-and-session-info` (log levels: no transcript text above debug in non-dev builds, no bystander transcripts in logs), `timebase-replay` `phase-4/task-07-session-recorder` (dev builds only, explicit start, consent step, indicator, app-specific storage that is never synced or shared), `phase-4/task-08-pipeline-event-log` (transcript text only in consenting eval sessions) | Every block that touches media; agents open media only with the owner's per-case permission (constraint 3, amended 2026-12-24, pending owner sign-off) |
| **Licensing of every dependency and model** | Each block that adds a dependency records name, version, license, source URL, check date and GPL-3.0 compatibility in `RESEARCH.md` before adding it (convention 9) | `release-licensing` gathers them into notices and the linking-exception decision; known candidates below |
| **Device workflow** | `foundations` `phase-1/task-02-build-and-deploy`, `phase-2/task-03-first-device-run` (deploy script, launch, Android 17 check list), `docs/ai-knowledge/development/device-debugging.md` | Re-run the `foundations` `phase-2/task-03-first-device-run` check list after any SDK, Control Glasses, firmware or Android update and record versions |
| **Documentation and KB** | Every block owns its KB/doc updates (harness rule); new subsystems get a KB doc via `document-solution` | `check-kb-index` after KB changes; root docs (TECHNICAL_DESIGN, RESEARCH, TODO) updated when a block changes what they state |

**Known dependency and model candidates** (licenses as recorded in `RESEARCH.md` and the 2026-12-23 research digest; each is re-checked live by the block that adds it):

| Candidate | Added by | License (to re-verify) |
|---|---|---|
| `com.unity.xr.legacyinputhelpers`, `com.unity.xr.core-utils` (declared directly so SDK-less clones compile) | `foundations` `phase-1/task-02-build-and-deploy` | Unity Companion License |
| `com.unity.xr.management` (declared directly) | `foundations` `phase-1/task-02-build-and-deploy` | Unity Companion License |
| TextMeshPro Essential Resources font (LiberationSans) | `foundations` `phase-2/task-04-logging-and-session-info` | SIL OFL 1.1 |
| sherpa-onnx 2.0.4 and English streaming Zipformer models | `asr-benchmark` `phase-1/task-02-bench-app-skeleton` (record), `asr-integration` (app) | Apache-2.0 (models per model card) |
| Moonshine 0.1.6 (English models) | same | MIT (non-English models non-commercial: excluded) |
| Silero VAD v6.3 | `audio-capture` `task-04-levels-and-vad` or after D6/D7 | MIT |
| MediaPipe Tasks Vision 1.5.0, Face Landmarker model | `vision-face-tracking` `task-02-face-landmarker-bridge` | Apache-2.0 |
| MediaPipe Python 1.5.0 (Mac-side annotation) | `vision-face-tracking` `task-03-session-face-annotation` | Apache-2.0 |
| Python evaluation packages (numpy, scipy, soundfile, pytest; dev-only; WER is hand-built, no jiwer) | `timebase-replay` `phase-2/task-03-clock-domain-probe` onward | BSD / MIT (soundfile bundles libsndfile, LGPL) |
| LibriSpeech, MUSAN (evaluation data, outside git) | `asr-benchmark` `phase-1/task-01-corpus-and-metrics` | CC BY 4.0 (attribution) |
| ONNX Runtime + QNN EP, Qualcomm runtime | `npu-acceleration` (outline) | MIT; Qualcomm runtime proprietary, revocable |
| 3D-Speaker CAM++/ERes2Net | `voice-continuity` (outline) | Apache-2.0 (model licenses to verify; D11) |


---

## 5. Decision points

| ID | Decision | Options | Decided when / by | How | Status |
|---|---|---|---|---|---|
| D1 | Unity line | Stay on 6000.0.85f2 or move to 6000.3 LTS (6000.7 LTS excluded: newest line, least tested with XREAL) | `foundations` `phase-3/task-06-unity-line-decision`, after the first SCS device run | Build and run the bootstrap on both; compare build, run and warnings; owner approves any `ProjectVersion.txt` change | open |
| D2 | Offline rule wording | INTERNET permission allowed; no cloud/off-device processing; app traffic only on the glasses link | Owner, 2026-12-24 interview; written into AGENTS.md constraint 1 in this planning PR | Owner sign-off on the wording | amended, pending owner sign-off |
| D3 | Agents and captured media | Agents may open or process media with the owner's per-case permission | Owner, 2026-12-24 interview; written into AGENTS.md constraint 3 in this planning PR | Owner sign-off on the wording | amended, pending owner sign-off |
| D4 | Audio capture path | Own `AudioRecord` on the glasses USB input vs `XREALAudioCapture` (no timestamp, native thread) | `audio-capture` `task-01-android-audio-capture`, `task-02-audio-source-bridge` | Timestamps available, route/format logs, continuity | open (default: own `AudioRecord`) |
| D5 | Frame storage in sessions | Raw YUV, per-frame JPEG, or Y plane only; full or reduced resolution/rate | `timebase-replay` `phase-3/task-04-session-format`, after `phase-2/task-03-clock-domain-probe` measures resolution | Recorder cost on device vs replay needs | open |
| D6 | ASR engine and model | sherpa-onnx streaming Zipformer, Moonshine streaming, (Vosk baseline) | `asr-benchmark` `phase-4/task-06-engine-decision` | Measured WER, first-partial and final latency, RTF, sustained thermals, memory, license | open |
| D7 | VAD | Own energy VAD vs Silero VAD (via the ASR engine) | `audio-capture` `task-04-levels-and-vad`, revisited after D6 | Measured against labeled sessions | open |
| D8 | Face pipeline | MediaPipe Face Landmarker (default) vs detection-only fallback (e.g. BlazeFace through ONNX Runtime) | `vision-face-tracking` `task-02-face-landmarker-bridge` | Throughput alongside render, latency, kill criteria | open |
| D9 | Editor ASR for replay tests | Desktop native library of the chosen engine in the Editor vs precomputed transcripts | `asr-integration` `phase-2/task-05-editor-asr-backend` | Feasibility on macOS arm64 | open |
| D10 | Association approach for M2 | Rule-based v1 extended vs probabilistic fusion | M2 planning, from M1 results | Wrong-placement data from M1 | open |
| D11 | Voice-continuity model and its legal reading | Speaker embeddings (e.g. 3D-Speaker CAM++) vs turn heuristics only | `voice-continuity` planning | License, biometric-use terms, measured benefit | open |
| D12 | Public-space recording policy | Local-only, never published, never sent to remote models, deletion window, metrics-only | `noisy-audio` / `demo-readiness` planning, before any hall recording | Owner, with a check of local recording law (not legal advice) | open |
| D13 | GPL linking exception and XREAL redistribution | Section 7 additional permission for XREAL/Unity/Qualcomm components; XREAL terms permit redistribution in an APK? | `release-licensing`, before the demo APK | Read the XREAL APIs Terms; owner writes the exception | open |
| D14 | NPU adoption | Keep CPU vs adopt QNN for ASR and/or vision | `npu-acceleration`, after its measurements | Power, thermals, latency, APK size (~123 MB runtime), Qualcomm license terms | open |
| D15 | Android-version support statement for the public APK | Android 15/16 only; Android 17 needs XREAL support or a patch we cannot distribute | `release-licensing` | XREAL release status at that time | open |
| D16 | Patent freedom-to-operate (US 12,266,361) before distribution | Owner's call: seek a review or record the risk | `release-licensing` | RESEARCH.md licensing notes | open |

---

## 6. Risk register

Qualitative ratings (High/Medium/Low); no invented probabilities.

| Risk | Impact | Likelihood | Mitigation | Trigger / tripwire |
|---|---|---|---|---|
| XREAL SDK or Control Glasses update breaks the Android 17 workarounds | High | Medium | Pin an SDK + Control Glasses pair; re-run the `foundations` `phase-2/task-03-first-device-run` check list after any update; never update glasses firmware mid-series without recording it | Session fails to start after an update |
| Public demo APK unusable on Android 17 phones (needs a patched Control Glasses we cannot distribute) | Medium | High | D15: state supported Android versions honestly; demo on the owner's phone | XREAL has not shipped Android 17 support by release time |
| Streaming ASR on CPU too slow or too hot alongside camera, vision and stereo render | High | Medium | Benchmark first, then load test with the full pipeline; NPU track; smaller model | `asr-benchmark`/`asr-integration` kill criteria |
| Face landmarks too slow alongside render | High | Medium | Downscale, frame skipping with timestamps, detection-only fallback (D8) | `vision-face-tracking` `task-02-face-landmarker-bridge` kill criteria |
| Clock domains cannot be mapped reliably (unknown XREAL timestamp units, audio callback timing) | High | Low–Medium | Clock-domain probe early (`timebase-replay` `phase-2/task-03-clock-domain-probe`); own `AudioRecord` with `AudioTimestamp` (D4); A/V sync measurement (`audio-capture` `task-05-audio-recording-and-av-sync`) | Mapping residuals do not stay bounded in the probe |
| Wearer's own voice captioned onto the visible person | High | High | Association v1 abstains when audio is active but the visible face shows no speech activity; measured as a placement outcome | Wrong placements from wearer speech in M1 evaluation |
| Thermal throttling over a realistic session | High | Medium | Sustained runs and thermal sampling from the start; frame-rate and model-size levers | Thermal status reaches the level the M1 protocol marks as failure |
| Loud-hall audio unusable from the glasses mic (processed, no direction cues) | High | Medium | M3 `noisy-audio`: denoisers, input presets, forward-pickup measurement, phone 4-channel probe; vision-led focus | M3 measured WER at hall noise |
| Licensing blocks distribution (XREAL terms, model weights, Qualcomm) | High | Medium | Record every license at add time; D13–D16 in `release-licensing` early enough to change course | A component's terms forbid redistribution |
| Unity 6.0 out of standard support | Medium | Medium | D1 at the first device build | Security fix needed that only ships in 6.3 |
| Recording consent and bystander privacy | Medium | Medium | Recorder only in dev builds with an indicator; consenting participants; D12 before any public recording | Any recording without a basis under the current rules |
| Owner review load (learning mode) | Medium | Medium | Medium blocks, small reviewable steps, explicit owner checklist per block | A block cannot be reviewed in one sitting: split it |

---

## 7. How blocks are executed (learning mode)

The working agreement is in [AGENTS.md](../AGENTS.md#working-agreement-learning-project). Harness mechanics follow the lifecycle spec, with the adjustments below, which take precedence over skill defaults because AGENTS.md is the owner's rule.

**Running a block.** One block at a time, attended, with `/execute-task {slug}/{task-path}` in a fresh agent session. `execute-plan` is not used (it runs delegated, parallel, unattended implementers, the opposite of learning mode). The agent stops at these gates:

1. **Before code**: explain the block's concepts (the task's "Concepts you will learn"), the approach and the alternatives rejected. Owner confirms.
2. **Each implementation step**: show the code for that step with a plain-language explanation of what it does and why. Owner reviews before the next step.
3. **Before commit**: tests run (required rung reached, results parsed), then the owner reviews the whole diff. The agent asks before committing.
4. **Review loop**: after the commit, the fresh-context `reviewer` plus a cross-agent reviewer (Codex, read-only) run in parallel, at most 3 rounds (`execute-task/references/review-loop.md`). Each fix round is shown to the owner and committed only with the owner's OK. Risk-area blocks (AGENTS.md list) always get both reviews and a re-review.
5. **Before the local merge** into `plan/{slug}`: the agent asks (AGENTS.md requires asking for every merge, which overrides the skill's "no confirmation needed").
6. **Never** start the next block without the owner's go-ahead. Push, PR and merge to `master` are always the owner's.

**Definition of done for any block.**

- [ ] The block's completion criteria are met and its required verification rung is reached; commands and results are reported (AGENTS.md constraint 14)
- [ ] Tests named in the block exist and pass, with results XML parsed (`total > 0`, `failed = 0`) where Unity tests are involved
- [ ] Measurements, if any, are recorded with full metadata (constraint 2), never estimated
- [ ] Docs/KB updates done (or "none needed" stated), `check-kb-index` run if KB files changed
- [ ] New dependencies/models have their license recorded in `RESEARCH.md` before they were added
- [ ] `pre-commit-check` passed; owner reviewed the diff before each commit
- [ ] Review loop `passed` (or `waived` by the owner with a reason in `status.md`)
- [ ] The owner can answer the block's review questions
- [ ] `status.md` updated by `execute-task`; merged into `plan/{slug}` with the owner's OK

**Delivery mechanics (owner decision, 2026-12-24).** The roadmap, the AGENTS.md amendments and every M1 plan directory reach `master` together through one planning PR (branch `docs/roadmap-m1-plans`), reviewed before any execution. This deviates from `create-plan` step 8 (plan files only on `plan/{slug}`). To start a plan, cut `plan/{slug}` from `master` (`git switch -c plan/{slug} --no-track origin/master`); from there the lifecycle applies unchanged: task branches from the plan branch, local merges after review, and one plan PR at completion that also archives `.plans/{slug}/`. Detailing an outline plan later uses `create-plan` on its own `plan/{slug}` branch as normal.

---

## 8. Block template

Every block's `task.md` uses the harness task template (`.agent-harness/skills/create-plan/references/plan-task.md`) extended with these sections, so a fresh agent can teach while it builds:

| Section | Content |
|---|---|
| Header extras | **Milestone** (link to section 1), **Verification rung required** (1–5), **Revisit before executing** (`none` or `⚠` plus the result it waits for) |
| Objective / Why it matters | The capability, and how it serves the milestone |
| Concepts you will learn | Each concept: a short plain-language primer and 1–3 authoritative links (checked on the date the plan was written) |
| Context | Files, docs, contracts, decisions and evidence the agent needs |
| Before You Start | Harness checklist plus prerequisites: blocks, hardware, decisions |
| Scope | In and out |
| File Ownership / Do NOT Modify | Harness rules |
| Implementation Steps | Each step one reviewable chunk: what to build, what to explain and show, alternatives rejected |
| Testing | EditMode/PlayMode/device checks, required rung, test data (synthetic or consenting recordings only) |
| Documentation / KB Updates | Harness rules |
| Owner Review Checklist | What to check, and the questions the owner should be able to answer afterwards |
| Completion Criteria / Kill Criteria | Measurable exit; tripwires where relevant (no invented fixed-millisecond targets: physical limits, owner-set thresholds, or relative comparisons) |
| Risks, Open Questions, Decisions Needed | With provisional answers |

---

## 9. Outline plans (detailed when reached)

Each becomes a harness plan through `create-plan` when its predecessors finish; the block lists below are starting points and will change with M1 results.

### M2 Room mode

- **`multi-speaker-tracking`**: tracker robustness for 2–3 faces (crossing paths, occlusion, re-entry within a short window without face recognition), track confidence, per-track visual activity at scale, throughput with several faces. Blocks: multi-face throughput measurement; tracker v2 (association, lifecycle, re-entry); per-track activity; replay suite of scripted multi-speaker sessions. Key decision: re-entry by position/appearance cues without identifying people.
- **`voice-continuity`**: is the same voice still speaking? Turn-change detection and short-term speaker embeddings (candidate: 3D-Speaker CAM++/ERes2Net, Apache-2.0 models per the research digest; re-verify), used only within a session, never stored. Blocks: license and biometric-terms check (D11); embedding extraction benchmark on the S25; turn-change detector; integration as an association cue. Key decision: D11.
- **`association-v2`**: fuse timing, per-track visual activity, voice continuity and track confidence for several candidates; explicit abstain; overlap handling (show only reliable text, signal uncertainty). Blocks: scoring model and thresholds from M1 data (D10); overlap policy; wrong-person safeguards; replay evaluation. Key decision: D10.
- **`caption-ux-room`**: several simultaneous captions without clutter, avoiding faces, motion limits; correction/dismiss of a wrong assignment; readability settings (size, contrast, colour, density); wearer testing with a range of vision needs. Blocks: multi-caption layout; settings model and UI; correction gesture; wearer test protocol.
- **`m2-evaluation`**: attribution accuracy and wrong-person rate separate from WER; live room sessions with interruptions, occlusion and people leaving the frame; full-load thermals.

### N NPU track

- **`npu-acceleration`**: the concepts (NPU/HTP, quantization, QDQ models, fixed shapes, context caches), ONNX Runtime with the QNN execution provider compiled on the phone, an own decoder loop for the chosen ASR model (sherpa-onnx has no QNN provider; no English streaming QNN model is published per the research digest), optionally vision via LiteRT NPU. Blocks: QNN EP hello-world with a small model; quantize the chosen ASR model; own streaming decode loop on QNN; power/thermal/latency comparison against the CPU baseline; decision D14 including the Qualcomm runtime license (revocable; biometric and education restrictions per the research digest) and APK size.

### M3 Focus mode and demo

- **`focus-mode`**: choose one visible target from head aim and the central camera region; prioritize that track; lost-target behaviour. Head aim is a selection cue, not proof of who spoke.
- **`noisy-audio`**: hall-noise test rig (recorded hall noise and competing speech at several angles, MUSAN/licensed noise), denoiser evaluation (GTCRN, DPDFNet, RNNoise; licenses re-verified), Android input presets and effects on the glasses input, the forward-pickup hypothesis (10–16 dB facing vs side, untested) with a controlled source, the S25's built-in 4-channel microphone path as a body-worn array, undocumented XREAL audio modes (explore, never rely on undocumented behaviour without a fallback), and the public-recording policy (D12).
- **`demo-readiness`**: demo script with a normal-room segment and the focused hall segment, visible failure behaviour, rehearsals on the demo hardware, battery and thermal plan for the event, and a truthful written description with measured conditions and limits.

### R Demo release

- **`release-licensing`**: read the XREAL APIs Terms and any SDK redistribution terms (D13); write the GPLv3 section 7 additional permission for the proprietary components the APK links (owner as copyright holder; third-party GPL code cannot be relicensed); collect licenses and attributions for every dependency and model into a NOTICE file; release build configuration (signing, no debug features, recorder compiled out, pipeline event log off by default and never carrying transcript text); corresponding source tag for the exact build; supported-Android statement (D15); patent note (D16). Can start at any time; must be complete before the demo APK.

### Later

Offline translation (after English captions and placement are reliable, within measured headroom); wider device support; re-evaluating Unity lines.

---

## 10. Proposed AGENTS.md amendments in this PR

Written into AGENTS.md in this planning PR (its own commit, easy to drop) for the owner's sign-off (decisions D2 and D3); `docs/ai-knowledge/development/headless-verification.md` and `device-debugging.md` were aligned with them:

1. **Constraint 1 (offline runtime)**: the INTERNET permission is acceptable (the XREAL SDK reaches the glasses over a USB-Ethernet socket); the rule is no cloud or off-device processing, no analytics or telemetry, and no app traffic except the glasses link, checked by an airplane-mode run.
2. **Constraint 3 (privacy)**: agents may open or process captured media only with the owner's explicit permission for that case; opening media in a hosted agent sends it to that model provider, so never for recordings that include non-consenting bystanders; prefer scripts that output text.
3. **Working agreement**: points to this roadmap.
