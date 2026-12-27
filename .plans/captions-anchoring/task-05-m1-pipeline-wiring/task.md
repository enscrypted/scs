# Task: End-to-end M1 pipeline wiring

**Plan**: Captions anchored to one speaker, with a stable panel and abstain (captions-anchoring)
**Phase**: —
**Task ID (phase-local)**: task-05
**Task Path**: task-05-m1-pipeline-wiring
**Depends On**: task-01-camera-geometry, task-02-face-to-world-anchoring, task-03-caption-and-panel-rendering, task-04-association-v1
**Issue**: none
**Milestone**: [M1](../../ROADMAP.md#1-product-goal-and-milestones)
**Verification rung required**: 3 (end-to-end PlayMode replay), 4 (device run with live captions, clean logcat) and 5 (owner check in the glasses, airplane-mode run)
**Revisit before executing**: ⚠ depends on (a) decision D9 from `asr-integration` `phase-2/task-05-editor-asr-backend` (Editor ASR backend vs precomputed transcripts for replay), (b) the load levers and measurements from `asr-integration` `phase-3/task-06-device-load-test` and `vision-face-tracking` `task-02-face-landmarker-bridge`. What may change: the replay path for ASR (and so what `M1ReplayRunner` feeds the recognizer), default frame skipping. (The pipeline event log `timebase-replay` `phase-4/task-08-pipeline-event-log`, the `SourceModeGate` from `phase-4/task-07-session-recorder` and `SessionContext.BeginReplay` from `phase-4/task-06-replay-sources` are merged before this plan starts.)

**Risk areas**: frame budget, timebase, speaker attribution (end-to-end). Both reviews plus a re-review.

## Objective

Compose every M1 stage into the running app: sources → audio (resample, VAD) → ASR → transcript model → vision (preprocess, landmarker, tracker, activity) → association → anchoring → caption/panel rendering, with a switch between device sources and replay sources, model provisioning before the recognizer and landmarker start, an Editor batch replay runner that writes a recorded session's pipeline events for `m1-evaluation`, an end-to-end replay PlayMode test in the Editor, a live run on the S25 with captions in the glasses, and the offline check.

## Why it matters

This is the block where M1 becomes something you can wear: one speaker's captions anchored to their face, with the panel taking over honestly. It also gives `m1-evaluation` `task-03-m1-acceptance` a complete system to measure.

## Concepts you will learn

- **Composition root.** One place constructs every component and connects them; everything else receives its dependencies through constructors or interfaces. That is what lets the same pipeline run on device sources or replay sources without the logic knowing. Link: [Composition Root (Mark Seemann)](https://blog.ploeh.dk/2011/07/28/CompositionRoot/).
- **Main-thread pump with off-thread workers.** Capture, ASR and the landmarker work on their own threads; the main thread drains their queues once per frame in a fixed order and runs the cheap engine-free logic. Bounded queues and drop counters make overload visible instead of silent. Link: [Unity `FrameTimingManager`](https://docs.unity3d.com/6000.0/Documentation/ScriptReference/FrameTimingManager.html) (for watching the frame budget).
- **Generating scenes through code.** Scenes are serialized assets; SCS generates the Bootstrap scene from one Editor script (`BootstrapSceneBuilder`) before every build, into a gitignored folder, so the scene is a build artifact that is never committed, edited or merged (AGENTS.md constraint 7, ROADMAP convention 7). Blocks add content through `IBootstrapSceneContributor` classes the builder discovers. Link: [Unity `EditorSceneManager`](https://docs.unity3d.com/6000.0/Documentation/ScriptReference/SceneManagement.EditorSceneManager.html).
- **PlayMode tests for an end-to-end replay.** PlayMode tests run frames of a real scene, so a recorded session can be replayed through the whole pipeline and the resulting placements asserted. Link: [Unity Test Framework: EditMode vs PlayMode](https://docs.unity3d.com/Packages/com.unity.test-framework@1.4/manual/edit-mode-vs-play-mode-tests.html).

## Context

- Components to compose (names per the merged plans; check their KB docs first):
  - Sources: XREAL pose and frame sources (`timebase-replay` `phase-3/task-05-xreal-device-sources`), audio device source (`audio-capture` `task-02-audio-source-bridge`), replay sources and replay clock (`timebase-replay` `phase-4/task-06-replay-sources`), `ISampleSource<T>` drain/release rules (`sensor-samples` contract).
  - Audio: resampler (`audio-capture` `task-03-resampler`), levels and `EnergyVad` (`task-04-levels-and-vad`).
  - ASR: `AudioToRecognizerPump`, `CaptureTimeAnchors` and `RecognizerRegistry` (`asr-integration` `phase-1/task-01-recognizer-interface`; the recognizer is obtained from the registry, which holds the device bridge from `phase-2/task-03-native-engine-bridge` or the Editor/precomputed backend from `phase-2/task-05-editor-asr-backend`, D9), `TranscriptModel` and `TranscriptEventEmitter` (`phase-2/task-04-transcript-model`). Reuse them; do not re-implement any of them here.
  - Vision: preprocessing, landmarker bridge, tracker, visual activity (`vision-face-tracking` `task-01-frame-preprocessing`, `task-02-face-landmarker-bridge`, `task-04-face-tracker`, `task-05-visual-speech-activity`); in the Editor, replayed `faces.jsonl` observations (`task-03-session-face-annotation`).
  - This plan: camera geometry (task-01), anchoring and its `caption/anchor` emitter (task-02), views and the `caption/shown` emitter (task-03), association and its `association/decision` emitter (task-04).
  - Evaluation: the session's `IEventSink` and JSONL writer (`timebase-replay` `phase-4/task-08-pipeline-event-log`). Every stage already emits its own events (ROADMAP section 3, convention 1); this task only passes the session sink to each component and checks the events end to end. Events land under the session directory `scs/{session_id}/events/` (convention 2).
- Assemblies (ROADMAP section 2): the composition root lives in `SCS.Runtime`, which references `SCS.Core`, `SCS.Android`, `SCS.Replay` and, gated by `SCS_XREAL`, `SCS.XREAL`. No lower assembly references `SCS.Runtime`. Editor-only implementations (for example the Editor ASR backend, D9) reach the pipeline through the registration hook `asr-integration` defines, never by `SCS.Runtime` referencing `SCS.Editor`.
- Scene and installation (ROADMAP convention 7): the Bootstrap scene is generated by `BootstrapSceneBuilder` (`SCS-Unity-Project/Assets/SCS/Editor/Build/BootstrapSceneBuilder.cs`, from `foundations` `phase-1/task-02-build-and-deploy`) into the gitignored `SCS-Unity-Project/Assets/Scenes/Generated/` before every build; it is never committed. This task adds `M1PipelineContributor` (an `IBootstrapSceneContributor`) that adds the pipeline root, the caption and panel views (task-03) and the references they need (XR Origin, camera). The permanent `EventLogHost` is installed by `timebase-replay` `phase-4/task-08-pipeline-event-log`'s own contributor; this contributor depends on it being present (asserted in the replay test) and never adds a second one.
- Integration through public APIs only (ROADMAP convention 10): the pipeline publishes its anchors to task-02's `AnchorFeed` (which makes the task-02 probe driver stop computing and lets the dev overlay show the pipeline's anchors) and sets task-03's `CaptionDemoGate.Enabled = false`. It does not edit any file of tasks 01–04.
- Segment identity: a small engine-free `PlacementInputMapper` (created here) turns task-04's `AssociationDecision` plus task-02's anchor into task-03's `CaptionPlacementInput`, copying `segment_id`, `revision`, `decision_seq` and `final` unchanged, so each `caption/shown` event joins to exactly one `association/decision` event (definitions in `timebase-replay/contracts/pipeline-events.md`).
- Anchor space: anchors are XR tracking-space positions (task-02); the views apply the XR Origin transform (task-03). The contributor wires the `XROrigin` reference into the views.
- Record mode vs pipeline mode (ROADMAP convention 13): sources are single-consumer, and `timebase-replay` `phase-4/task-07-session-recorder` provides `SourceModeGate` in `SCS.Core/Recording/` (modes `Idle`/`Record`/`Pipeline`; `TryEnterRecord`, `TryEnterPipeline`, `Exit`, `Mode`, `Changed`). `M1Pipeline` starts only after `SourceModeGate.TryEnterPipeline()` succeeds and calls `Exit()` when it stops; if the recorder holds `Record`, the pipeline does not start and says so on the HUD. The recorder uses the same gate, so neither side needs the other's internals, and the dev drivers and taps of earlier plans (`AudioDevDriver`, `AudioAnalysisDevTap`, `XrealSensorsDevDriver`, `RecorderDevDriver`, vision dev probes) stand down when the mode is not `Idle`. `FaceDetectionDriver` (`vision-face-tracking` `task-02-face-landmarker-bridge`) stays idle until `M1Pipeline` starts it. Live latency in pipeline mode uses `audio/vad_start` as the onset reference (convention 14); this task only makes sure those events are emitted, the metrics are `m1-evaluation`'s.
- Model provisioning and session metadata: the composition root calls `ModelProvisioner` (`asr-integration` `phase-1/task-02-model-provisioning`, generic per ROADMAP convention 6) and waits for it to finish before it starts the recognizer and `FaceDetectionDriver`; a provisioning failure shows on the HUD and the pipeline stays in the panel-only "not ready" state instead of starting half the stages. It then calls `SessionContext.SetModels(...)` with each model's id, version and SHA-256 from `ModelStamp`. The events header is written at session start, before provisioning finishes, so it carries no models; `SetModels` emits an `app/models` event (pipeline-events contract) and reports read the model metadata from that event (AGENTS.md constraint 2); a measurement session without it is rejected by `m1-evaluation`. It also installs `AsrQueueReporter` (`asr-integration` `phase-3/task-06-device-load-test`), so `asr/queue` is emitted in the normal app, not only in the load-test variant.
- Replay runs for evaluation: `m1-evaluation` `task-03-m1-acceptance` needs each recorded session's pipeline events. This task provides the Editor batch entry `-executeMethod SCS.Editor.Replay.M1ReplayRunner.Run -session <dir>`. It runs outside Play mode, so it does not use the `M1Pipeline` MonoBehaviour pump or the scene's `EventLogHost`: it drives an engine-free pipeline core (`M1PipelineCore`, the same component graph `M1Pipeline` wraps) stepped by the replay clock; sets `AppStateHost` to `Running` through its batch entry; enters `SourceModeGate` Pipeline; creates the event writer directly; and calls `SessionContext.SetModels(...)`. It calls `SessionContext.BeginReplay(sessionDirectory, manifest)` with the session directory passed explicitly (pulled sessions live at arbitrary paths outside `persistentDataPath`) (`timebase-replay` `phase-4/task-06-replay-sources`; copies consent and `eval_session` from the recorded manifest and directs events to `events/replay-NNN/` inside that session, with the header's `session_kind: replay` and `replay_of`), builds the replay `PipelineSourceSet` with face results from `faces.jsonl` through `IFaceResultSource` and ASR through the D9 path (Editor backend, or precomputed `asr_events`), runs the pipeline at as-fast-as-possible replay pace and exits with a non-zero code on failure. The text gate is unchanged (dev build, consent, `eval_session`), so labelled consenting replays carry the text WER needs.
- Sensor sources and eval consent (round 4): in pipeline mode `M1Pipeline` takes its frame and pose sources from `timebase-replay`'s `SensorSourceRegistry` (`phase-3/task-05-xreal-device-sources`) after `SourceModeGate.TryEnterPipeline()`, claims the drainer role (the dev driver releases it on the mode change), and starts the face driver with `FaceDetectionDriver.StartDriving(registeredFrameSource)`; it releases the claim on exit. Live evaluation sessions need text for reference-checked latency (`m1-evaluation`), so in development builds the pipeline offers the same consent and eval-session confirmation the recorder uses (`timebase-replay` `phase-4/task-07-session-recorder`'s consent UI pattern, implemented here in this task's own file) before it starts, and sets `SessionContext`'s consent and `eval_session` flags; without confirmation the session runs with text disabled.
- Debug HUD: queue depths, drop counters and frame timing go to the HUD through the `HudLines` registry in `SCS.Core` (convention 8).
- Assembly references: `SCS.Runtime` should already reference `SCS.Core`, `SCS.Android`, gated `SCS.XREAL` (added by `foundations` `phase-3/task-05-permissions-and-lifecycle`) and `SCS.Replay` (added by `timebase-replay` `phase-4/task-06-replay-sources`); `SCS.Editor` should reference `SCS.Runtime` (`foundations`). This task is the plan's only editor of `SCS.Runtime.asmdef`, `SCS.Editor.asmdef` and the test `.asmdef` files and edits them only if a needed reference is missing (listed in File Ownership).
- Permissions and lifecycle: CAMERA before USB, RECORD_AUDIO, pause/resume and glasses unplug handling from `foundations` `phase-3/task-05-permissions-and-lifecycle`. The pipeline starts only when `AppStateHost.Current` (`SCS.Core/App/`, written by `AppController`) is `Running`.
- Offline rule (AGENTS.md constraint 1, amended): INTERNET is allowed; no cloud processing and no app traffic except on the glasses link; checked with an airplane-mode run. Airplane mode also drops wireless adb, so the run's evidence comes from the on-device log and event files pulled afterwards. Toggling airplane mode is a settings change: the owner does it by hand (AGENTS.md constraint 12).
- Privacy: no transcript text in logs above debug; event text only when the event log's privacy gate allows it.

## Before You Start

- [ ] Tasks 01–04 are `complete`/`adapted` with review `passed`/`waived` on the plan branch
- [ ] This task's `status.md` is not already `in-progress` or `complete`
- [ ] Read: KB docs of every component above (including `docs/ai-knowledge/architecture/association-v1.md` from task-04); `BootstrapSceneBuilder`; the pipeline-events contract or its KB doc; `docs/ai-knowledge/development/device-debugging.md`; `docs/ai-knowledge/development/headless-verification.md`
- [ ] A replayable session exists for the PlayMode test: synthetic, or a consenting scripted recording with `faces.jsonl` and transcripts/Editor ASR per D9
- [ ] Hardware: S25 + glasses; a consenting speaker for the live run
- [ ] Execution gates: [ROADMAP section 7](../../ROADMAP.md#7-how-blocks-are-executed-learning-mode)

## Scope

**In:** composition root, source switch (device/replay, chosen at startup by build type and a dev setting), entering pipeline mode through `SourceModeGate`, model provisioning before start plus `SessionContext.SetModels`, `AsrQueueReporter` installation, the `M1ReplayRunner` batch entry and its test, per-frame pump order, bounded queues and drop counters surfaced on the debug HUD, `PlacementInputMapper` (segment identity copy), `M1PipelineContributor` scene contributor, wiring the session `IEventSink` into every stage, publishing to `AnchorFeed` and turning off `CaptionDemoGate`, end-to-end PlayMode replay test (including the emitted events and the decision/shown join), device run, airplane-mode check, M1 pipeline KB doc, TECHNICAL_DESIGN update (including association v1 from task-04's KB doc), TODO.md annotation.

**Out:** tuning beyond what the device run needs to be usable; acceptance metrics and the M1 acceptance run (`m1-evaluation` `task-03-m1-acceptance`); new event types or emitters (each stage block owns its own); multi-speaker behaviour (M2).

## File Ownership

| File | Action | Notes |
|------|--------|-------|
| `SCS-Unity-Project/Assets/SCS/Core/Pipeline/M1PipelineCore.cs` | create | Engine-free component graph (audio → recognizer pump → transcript → association → placement mapping, face results via `IFaceResultSource`), with sources, recognizer and event sink injected through `SCS.Core` interfaces; stepped by a clock. `M1Pipeline` wraps it for Play mode/device; `M1ReplayRunner` steps it in batchmode |
| `SCS-Unity-Project/Assets/SCS/Runtime/Pipeline/M1Pipeline.cs` | create | Composition root and per-frame pump; starts only after `AppStateHost.Current == Running`, `SourceModeGate.TryEnterPipeline()` and completed model provisioning; calls `SessionContext.SetModels(...)`; installs `AsrQueueReporter`; starts `FaceDetectionDriver`; publishes anchors to `AnchorFeed`; sets `CaptionDemoGate.Enabled = false`; `Exit()`s the gate on stop; after provisioning it calls `FaceDetectionDriver.StartDriving()` (installed idle by `vision-face-tracking` `task-02-face-landmarker-bridge`) and `StopDriving()` on exit |
| `SCS-Unity-Project/Assets/SCS/Editor/Replay/M1ReplayRunner.cs` | create | `-executeMethod SCS.Editor.Replay.M1ReplayRunner.Run -session <dir>`: outside Play mode, steps `M1PipelineCore` with the replay clock, sets `AppStateHost` Running, enters `SourceModeGate` Pipeline, creates the event writer directly, calls `SetModels` (emits `app/models`), `SessionContext.BeginReplay(sessionDirectory, manifest)`, replay sources (`faces.jsonl` via `IFaceResultSource`, ASR per D9), as-fast-as-possible pace, events to `events/replay-NNN/`, non-zero exit on failure |
| `SCS-Unity-Project/Assets/SCS/Runtime/Pipeline/M1EvalConsentPrompt.cs` | create | Development builds only: consent and eval-session confirmation before a live pipeline run; sets `SessionContext` consent and `eval_session` (timebase-replay `phase-3/task-04-session-format` API); without confirmation text stays disabled |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Pipeline/M1ReplayRunnerTests.cs` | create | Runs the runner's core over a synthetic session: a new `events/replay-NNN/` directory appears with header `session_kind: replay`, `replay_of` set, and an `app/models` event present; a session at an arbitrary path outside `persistentDataPath` works; the original recording's `events/` files are untouched; a missing session directory or manifest fails with a clear error |
| `SCS-Unity-Project/Assets/SCS/Runtime/Pipeline/PipelineSourceSet.cs` | create | Device vs replay source construction |
| `SCS-Unity-Project/Assets/SCS/Runtime/Pipeline/PipelineStats.cs` | create | Queue depths, drop counters, per-stage timings; registered with `HudLines`; drop counts reported as the contract's `log/drop`-style events only if the contract defines them for stages |
| `SCS-Unity-Project/Assets/SCS/Core/Pipeline/PlacementInputMapper.cs` | create | Engine-free: `AssociationDecision` + anchor → `CaptionPlacementInput`, copying `segment_id`, `revision`, `decision_seq`, `final` unchanged and mapping `Hidden` to placement kind `hidden` (rendered as nothing by task-03) |
| `SCS-Unity-Project/Assets/SCS/Editor/Build/Contributors/M1PipelineContributor.cs` | create | `IBootstrapSceneContributor` (from `foundations` `phase-1/task-02-build-and-deploy`) that adds the pipeline root, the views and the XR rig references; asserts the `EventLogHost` from `timebase-replay` `phase-4/task-08-pipeline-event-log` is present; idempotent. `BootstrapSceneBuilder.cs` itself is not edited |
| `SCS-Unity-Project/Assets/SCS/Runtime/SCS.Runtime.asmdef` | modify (only if a reference is missing) | Only this task in the plan edits it; expected references come from `foundations` and `timebase-replay` (Context) |
| `SCS-Unity-Project/Assets/SCS/Editor/SCS.Editor.asmdef` | modify (only if a reference is missing) | `SCS.Runtime`/`SCS.Core` for the contributor |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/*.asmdef`, `SCS-Unity-Project/Assets/SCS/Tests/PlayMode/*.asmdef` | modify (only if a reference is missing) | `SCS.Replay` for the replay test; this task is the plan's only editor of test asmdefs |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Pipeline/PlacementInputMapperTests.cs` | create | Identity fields copied unchanged; panel decisions map to panel input with the decision's label |
| `SCS-Unity-Project/Assets/SCS/Tests/PlayMode/Pipeline/M1PipelineReplayTests.cs` | create | End-to-end replay assertions, including the `caption/shown` ↔ `association/decision` join; its setup generates the bootstrap scene with `BootstrapSceneBuilder` (the generated scene is gitignored, so the test never relies on a committed one); asserts provisioning completed before the recognizer started, an `app/models` event was emitted after provisioning, `asr/queue` events exist, and the gate is `Idle` again after the test |
| `docs/ai-knowledge/architecture/m1-pipeline.md` | create | Stage graph, threads, queues, source switch, record/pipeline mode through `SourceModeGate`, provisioning order, how to run in replay (`M1ReplayRunner`) and on device |
| `docs/ai-knowledge/README.md` | modify | Index row (via `check-kb-index`, mechanical bookkeeping) |
| `TECHNICAL_DESIGN.md` | modify | Single owner in this plan: note where the implemented pipeline refines the proposal, and record association v1 (from task-04's KB doc) in "Vision and speaker association" |
| `TODO.md` | modify | Single owner in this plan: annotate section 2 items touched by M1 with links (no boxes ticked until `m1-evaluation` `task-03-m1-acceptance`) |

The generated Bootstrap scene (`SCS-Unity-Project/Assets/Scenes/Generated/`) is a gitignored build artifact (ROADMAP convention 7): it is regenerated, inspected and never staged.

### Do NOT Modify

- Component internals from earlier plans and every file of tasks 01–04, including the dev drivers `AnchorDebugOverlay.cs`/`AnchorProbeDriver.cs` (task-02) and `CaptionDemoDriver.cs` (task-03): integrate through their public APIs (`AnchorFeed`, `CaptionDemoGate`, emitters, views); any internal change is an adaptation recorded in `status.md` with the owner's OK
- `timebase-replay/contracts/pipeline-events.md` event definitions (owned by `timebase-replay`)
- `SCS-Unity-Project/ProjectSettings/*` (call out any unavoidable change; none expected)
- `SCS-Unity-Project/Packages/com.xreal.xr/**`

## Implementation Steps

### Step 1: The stage graph and thread map
The agent draws the pipeline (text diagram) with each stage's thread, queue and timestamp field, and the per-frame pump order on the main thread (drain sources → audio chain → feed ASR → drain ASR results → transcript → drain vision results → tracker/activity → association → anchoring → views → events). It explains why that order keeps each stage working on the newest consistent data, and where overload shows up. Alternatives rejected: each component as its own `MonoBehaviour` with its own `Update` (hidden ordering, hard to replay deterministically); a job-system rewrite (premature).

### Step 2: Composition root, source switch and mode guard
`PipelineSourceSet` builds either device sources (Android, XREAL) or replay sources (Editor, tests, and optionally a dev-build replay of a pushed session). `M1Pipeline` constructs every component once, wires them, and pumps. Show the start order: wait for `AppStateHost.Current == Running`, enter `Pipeline` through `SourceModeGate` (why single-consumer sources make the two modes mutually exclusive, convention 13, and how the dev drivers of earlier plans stand down), run `ModelProvisioner` to completion, call `SessionContext.SetModels(...)`, then start the recognizer and `FaceDetectionDriver`. Show how the replay clock drives time in the Editor so the same logic sees identical timestamps. Then `PlacementInputMapper` with its EditMode test: the identity fields (`segment_id`, `revision`, `decision_seq`, `final`) pass through unchanged. Finally publish anchors to `AnchorFeed` and turn `CaptionDemoGate` off, and show that the task-02/03 dev aids now follow the pipeline without any edit to their files.

### Step 3: Stats, bounded queues and the event sink
`PipelineStats` reads queue depths and drop counters from each stage and shows them on the debug HUD through `HudLines` (no text content). The composition root obtains the session's `IEventSink` (from `timebase-replay` `phase-4/task-08-pipeline-event-log`) and passes it to each stage's emitter (audio, ASR, vision, task-02 anchors, task-03 shown captions, task-04 decisions), and installs `AsrQueueReporter` so `asr/queue` reaches the sink in the normal app. Explain the privacy gate for text fields and why emitters live in the stage blocks rather than here.

### Step 4: Scene contributor
Add `M1PipelineContributor` (an `IBootstrapSceneContributor`, the builder's extension point) that adds the pipeline root, the views and the XR rig references, and asserts the `EventLogHost` from `timebase-replay` task-08 is present. Generate the scene in batchmode with `-executeMethod`, list its root objects from the log to confirm only the intended ones were added, run the builder twice to show the output is identical (idempotent), and confirm `git status` shows nothing under `Assets/Scenes/Generated/` (gitignored). Stage the contributor and its `.meta` by name.

**Split point** (ROADMAP convention 16): if the block runs long, stop here, commit on the task branch with the owner's OK, and continue with step 5 in a new session. What exists at this point: a composition root that compiles, its EditMode tests, and a generated scene with the pipeline.

### Step 5: End-to-end PlayMode replay test (rung 3)
`M1PipelineReplayTests` replays a session through the whole pipeline and asserts: every final segment gets exactly one `final: true` placement; placements follow the canonical `labels.csv` expectations for clear cases (speaker visible and active → anchored; face absent → panel; `wearer` interval → never anchored, and hidden only when the wearer cues are confident); the in-memory event sink received `asr`, `association/decision`, `caption/anchor` and `caption/shown` events whose ids and capture times line up, and every `caption/shown` matches exactly one `association/decision` by (`segment_id`, `revision`, `decision_seq`), while `hidden` decisions have no `caption/shown` (roadmap D17); the `EventLogHost` is present exactly once; no queue overflows at real-time replay pace; anchors exist only for confirmed tracks. Run with `tools/unity/run-tests.sh PlayMode` and report counts.

Then `M1ReplayRunner`: the same replay `PipelineSourceSet` and the engine-free `M1PipelineCore`, driven from batchmode (no Play mode, no scene host: the runner sets `AppStateHost`, enters the gate, creates the writer and calls `SetModels` itself) through `SessionContext.BeginReplay(sessionDirectory, manifest)` so the events land in the recorded session's `events/replay-NNN/`. Show `M1ReplayRunnerTests` and one batchmode run over a synthetic session (`Unity -batchmode -nographics -projectPath ... -executeMethod SCS.Editor.Replay.M1ReplayRunner.Run -session <dir> -logFile ...`), and list the produced directory. Explain why the runner never writes into the recording's own `events/` files.

**Split point** (ROADMAP convention 16): a second natural stop. What exists: the full pipeline proven end to end in replay (rung 3) and the batch replay runner. Steps 6–8 (device run, airplane mode, clean-up) can follow in a new session on the same task branch.

### Step 6: Device run (rung 4) and owner check (rung 5)
Build and deploy (ask before install). With a consenting speaker in a quiet room: the owner checks the anchored caption follows the speaker, the panel takes over when the speaker steps out of view or the owner speaks, and the glasses view stays fluid. The agent watches `adb logcat -s Unity SCS.NetBind` for errors, stage drop counters and frame timing (via `m1-evaluation` `task-02-perf-thermal-capture`'s sampler if merged, otherwise `FrameTimingManager` stats on the HUD). If queues drop continuously or ASR falls behind real time, that is plan kill criterion 3.

### Step 7: Airplane-mode check
The owner enables airplane mode by hand (glasses stay attached; the glasses link is USB, not Wi-Fi), runs a short session, disables airplane mode, and the agent pulls the on-device log and event files to confirm captions were produced and no stage reported network errors. Optional extra evidence: compare the app's per-UID network usage on Wi-Fi/mobile interfaces before and after a normal session with `NetworkStatsManager`-backed `dumpsys netstats` output (command and output format to be confirmed at execution; record "not checked" if unclear). Record the result in `status.md`.

### Step 8: Docs
Write `m1-pipeline.md`, update TECHNICAL_DESIGN where the implementation refines it and with the association v1 rules from task-04's KB doc, annotate TODO.md, run `check-kb-index`. The task-02/03 dev aids stay as they are: they already follow the pipeline through `AnchorFeed` and `CaptionDemoGate` and are compiled out of release builds.

## Testing

- [ ] PlayMode: `M1PipelineReplayTests` via `tools/unity/run-tests.sh PlayMode`, XML parsed (`total > 0`, `failed = 0`) (rung 3) → overview "End-to-end M1 pipeline"
- [ ] EditMode: `PlacementInputMapperTests`, `M1ReplayRunnerTests` plus the existing suite via `tools/unity/run-tests.sh EditMode`
- [ ] Batchmode: the actual `-executeMethod SCS.Editor.Replay.M1ReplayRunner.Run -session <dir>` command over a synthetic session copied to an arbitrary path exits 0 and writes `events/replay-NNN/` with an `app/models` event (rung 1 evidence for the batch entry); any latency it produces is host (Editor/Mac) diagnostic only, never a device result
- [ ] If this task edited `SCS.Runtime.asmdef` or `SCS.Editor.asmdef`: `tools/unity/check-no-sdk-compile.sh` passes (a clone without the XREAL SDK still compiles; ROADMAP section 2)
- [ ] Device: live captions in the glasses, clean logcat (no exceptions, no `Failed to create XREAL session`), bounded queues (rung 4); owner check (rung 5)
- [ ] Airplane-mode run recorded (AGENTS.md constraint 1)
- [ ] Batchmode compile with a release-config build shows no dev drivers
- [ ] `pre-commit-check` passes
- Test data: synthetic or consenting scripted sessions; live run with a consenting speaker

## Documentation / KB Updates

- [ ] `docs/ai-knowledge/architecture/m1-pipeline.md` created
- [ ] TECHNICAL_DESIGN pipeline section updated where behaviour differs from the proposal; "Vision and speaker association" records association v1
- [ ] TODO.md section 2 items touched by M1 annotated with links (no boxes ticked until `m1-evaluation` `task-03-m1-acceptance` accepts M1)
- [ ] `check-kb-index`

## Owner Review Checklist

- [ ] Exactly one composition root; no component finds others with `Find*`/`GetComponent` at runtime
- [ ] Replay and device paths share all logic below the sources
- [ ] The scene comes only from `BootstrapSceneBuilder` running the new contributor; the generated scene is not committed, and two builder runs produce the same output
- [ ] No file of tasks 01–04 was edited; the dev aids follow the pipeline through `AnchorFeed` and `CaptionDemoGate`
- [ ] The pipeline cannot run while the recorder records (and vice versa): both go through `SourceModeGate`
- [ ] Models are provisioned before the recognizer and landmarker start, and the events header lists them
- [ ] `M1ReplayRunner` writes a recorded session's pipeline events into `events/replay-NNN/` without touching the recording's own files
- [ ] Every stage's events reach the session sink (checked in the replay test)
- [ ] Drop counters and queue depths are visible and were checked in the device run
- [ ] No transcript text in logs; event text only where the privacy gate allows
- Questions you should be able to answer:
  - What runs on which thread, and where does each stage's timestamp come from?
  - How does the replay test prove the same logic as the device run?
  - What would you look at first if captions start lagging during a long session?
  - How did the airplane-mode run show the app needs no network?
  - How does `m1-evaluation` get WER and placement for a recorded session, and where do those events land?

## Completion Criteria

- [ ] The full M1 pipeline runs end to end in a PlayMode replay test and live on device with captions in the glasses
- [ ] `M1ReplayRunner` produces `events/replay-NNN/` for a synthetic session from batchmode
- [ ] Owner accepted the live behaviour (rung 5) or the relevant kill criterion is reported
- [ ] Airplane-mode run passed and recorded
- [ ] Documentation / KB updates done
- [ ] Changes committed on `task/captions-anchoring/task-05-m1-pipeline-wiring` with the owner's OK
- [ ] `status.md` updated

## Kill Criteria

- Plan kill criterion 3: in the device run, queues drop continuously or the recognizer's input queue grows without bound (sustained RTF ≥ 1 including queueing) with vision, ASR and stereo render together. Stop: apply the load levers from `asr-integration` `phase-3/task-06-device-load-test` and `vision-face-tracking` `task-02-face-landmarker-bridge` before any acceptance run.
- The airplane-mode run fails because a component needs the network. Stop: find and remove the dependency; M1 cannot be accepted with it.

## Risks, Open Questions, Decisions Needed

- Editor replay of ASR may be unavailable (D9) — provisional: precomputed transcripts per session drive the replay test; device run covers live ASR.
- Starting order on device (XREAL session, permissions, camera start, mic start, model copy) can race — provisional: gate pipeline start on `AppStateHost.Current == Running`, `SourceModeGate` and completed provisioning; log each start step.
- Frame budget unknown until this run — provisional: start with frame skipping for the landmarker as configured in `vision-face-tracking` `task-02-face-landmarker-bridge`; record what was used.
- The `EventLogHost` contributor from `timebase-replay` task-08 might not be in the generated scene (for example a build profile excludes it) — provisional: the contributor's assertion and the replay test catch it; fix in the build profile, not by adding a second host.

## Conflict Avoidance Notes

- Every file in the File Ownership table is owned only by this task within the plan (ROADMAP convention 10, strict). Integration with tasks 01–04 goes through their public APIs; none of their files is modified.
- `TECHNICAL_DESIGN.md` and `TODO.md` have a single owner in this plan (this task); task-04 writes its rules to its own KB doc for this task to fold in.
- `SCS.Runtime.asmdef`, `SCS.Editor.asmdef` and the test `.asmdef` files are edited in this plan only by this task, and only if a reference is missing.
- KB index rows added by `check-kb-index` are mechanical bookkeeping.
- `BootstrapSceneBuilder.cs` belongs to the merged `foundations` plan and is not edited; the generated scene is never committed (ROADMAP convention 7).
