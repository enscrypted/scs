# Task: End-to-end M1 pipeline wiring

**Plan**: Captions anchored to one speaker, with a stable panel and abstain (captions-anchoring)
**Phase**: —
**Task ID (phase-local)**: task-05
**Task Path**: task-05-m1-pipeline-wiring
**Depends On**: task-01-camera-geometry, task-02-face-to-world-anchoring, task-03-caption-and-panel-rendering, task-04-association-v1
**Issue**: none
**Milestone**: [M1](../../ROADMAP.md#1-product-goal-and-milestones)
**Verification rung required**: 3 (end-to-end PlayMode replay), 4 (device run with live captions, clean logcat) and 5 (owner check in the glasses, airplane-mode run)
**Revisit before executing**: ⚠ depends on (a) decision D9 from `asr-integration` `phase-2/task-05-editor-asr-backend` (Editor ASR backend vs precomputed transcripts for replay), (b) the load levers and measurements from `asr-integration` `phase-3/task-06-device-load-test` and `vision-face-tracking` `task-02-face-landmarker-bridge`. What may change: the replay path for ASR, default frame skipping. (The pipeline event log, `timebase-replay` `phase-4/task-08-pipeline-event-log`, is merged before this plan starts.)

**Risk areas**: frame budget, timebase, speaker attribution (end-to-end). Both reviews plus a re-review.

## Objective

Compose every M1 stage into the running app: sources → audio (resample, VAD) → ASR → transcript model → vision (preprocess, landmarker, tracker, activity) → association → anchoring → caption/panel rendering, with a switch between device sources and replay sources, an end-to-end replay PlayMode test in the Editor, a live run on the S25 with captions in the glasses, and the offline check.

## Why it matters

This is the block where M1 becomes something you can wear: one speaker's captions anchored to their face, with the panel taking over honestly. It also gives `m1-evaluation` `task-03-m1-acceptance` a complete system to measure.

## Concepts you will learn

- **Composition root.** One place constructs every component and connects them; everything else receives its dependencies through constructors or interfaces. That is what lets the same pipeline run on device sources or replay sources without the logic knowing. Link: [Composition Root (Mark Seemann)](https://blog.ploeh.dk/2011/07/28/CompositionRoot/).
- **Main-thread pump with off-thread workers.** Capture, ASR and the landmarker work on their own threads; the main thread drains their queues once per frame in a fixed order and runs the cheap engine-free logic. Bounded queues and drop counters make overload visible instead of silent. Link: [Unity `FrameTimingManager`](https://docs.unity3d.com/6000.0/Documentation/ScriptReference/FrameTimingManager.html) (for watching the frame budget).
- **Editing scenes through code.** Scenes are serialized assets; SCS generates the Bootstrap scene from one Editor script (`BootstrapSceneBuilder`) run through `-executeMethod`, never by editing YAML or patching the saved scene (AGENTS.md constraint 7, ROADMAP convention 7). Link: [Unity `EditorSceneManager`](https://docs.unity3d.com/6000.0/Documentation/ScriptReference/SceneManagement.EditorSceneManager.html).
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
- Scene: the Bootstrap scene is produced only by `BootstrapSceneBuilder` (`SCS-Unity-Project/Assets/SCS/Editor/Build/BootstrapSceneBuilder.cs`, from `foundations` `phase-1/task-02-build-and-deploy`; ROADMAP convention 7). This task adds an `IBootstrapSceneContributor` (`M1PipelineContributor`, the builder's extension point) that adds the pipeline root, then regenerates the scene; it never edits the builder or patches the saved scene.
- Debug HUD: queue depths, drop counters and frame timing go to the HUD through the `HudLines` registry in `SCS.Core` (convention 8).
- Permissions and lifecycle: CAMERA before USB, RECORD_AUDIO, pause/resume and glasses unplug handling from `foundations` `phase-3/task-05-permissions-and-lifecycle`. The pipeline starts only in the app's Running state.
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

**In:** composition root, source switch (device/replay, chosen at startup by build type and a dev setting), per-frame pump order, bounded queues and drop counters surfaced on the debug HUD, `M1PipelineContributor` scene contributor, wiring the session `IEventSink` into every stage, end-to-end PlayMode replay test (including the emitted events), device run, airplane-mode check, retirement of task-02/task-03 dev drivers once the real pipeline covers them, M1 pipeline KB doc, TECHNICAL_DESIGN update (including association v1 from task-04's KB doc).

**Out:** tuning beyond what the device run needs to be usable; acceptance metrics and the M1 acceptance run (`m1-evaluation` `task-03-m1-acceptance`); new event types or emitters (each stage block owns its own); multi-speaker behaviour (M2).

## File Ownership

| File | Action | Notes |
|------|--------|-------|
| `SCS-Unity-Project/Assets/SCS/Runtime/Pipeline/M1Pipeline.cs` | create | Composition root and per-frame pump |
| `SCS-Unity-Project/Assets/SCS/Runtime/Pipeline/PipelineSourceSet.cs` | create | Device vs replay source construction |
| `SCS-Unity-Project/Assets/SCS/Runtime/Pipeline/PipelineStats.cs` | create | Queue depths, drop counters, per-stage timings; registered with `HudLines`; drop counts reported as the contract's `log/drop`-style events only if the contract defines them for stages |
| `SCS-Unity-Project/Assets/SCS/Editor/Build/Contributors/M1PipelineContributor.cs` | create | `IBootstrapSceneContributor` (from `foundations` `phase-1/task-02-build-and-deploy`) that adds the pipeline root with references to the views and the XR rig; idempotent. `BootstrapSceneBuilder.cs` itself is not edited |
| `SCS-Unity-Project/Assets/Scenes/Bootstrap.unity` | modify (regenerated by the builder only) | Never edited as YAML or patched by hand |
| `SCS-Unity-Project/Assets/SCS/Runtime/Anchoring/AnchorDebugOverlay.cs`, `Assets/SCS/Runtime/Captions/CaptionDemoDriver.cs` | modify | Keep as dev-only debug aids behind a switch, or remove if fully superseded (owner choice) |
| `SCS-Unity-Project/Assets/SCS/Tests/PlayMode/Pipeline/M1PipelineReplayTests.cs` | create | End-to-end replay assertions |
| `docs/ai-knowledge/architecture/m1-pipeline.md` | create | Stage graph, threads, queues, source switch, how to run in replay and on device |
| `docs/ai-knowledge/README.md` | modify | Index row (via `check-kb-index`) |
| `TECHNICAL_DESIGN.md` | modify | Single owner in this plan: note where the implemented pipeline refines the proposal, and record association v1 (from task-04's KB doc) in "Vision and speaker association" |

### Do NOT Modify

- Component internals from earlier plans and tasks 01–04 (change them only through an adaptation recorded in `status.md`, with the owner's OK), except the two dev drivers listed above
- `timebase-replay/contracts/pipeline-events.md` event definitions (owned by `timebase-replay`)
- `SCS-Unity-Project/ProjectSettings/*` (call out any unavoidable change; none expected)
- `SCS-Unity-Project/Packages/com.xreal.xr/**`

## Implementation Steps

### Step 1: The stage graph and thread map
The agent draws the pipeline (text diagram) with each stage's thread, queue and timestamp field, and the per-frame pump order on the main thread (drain sources → audio chain → feed ASR → drain ASR results → transcript → drain vision results → tracker/activity → association → anchoring → views → events). It explains why that order keeps each stage working on the newest consistent data, and where overload shows up. Alternatives rejected: each component as its own `MonoBehaviour` with its own `Update` (hidden ordering, hard to replay deterministically); a job-system rewrite (premature).

### Step 2: Composition root and source switch
`PipelineSourceSet` builds either device sources (Android, XREAL) or replay sources (Editor, tests, and optionally a dev-build replay of a pushed session). `M1Pipeline` constructs every component once, wires them, and pumps. Show how the replay clock drives time in the Editor so the same logic sees identical timestamps.

### Step 3: Stats, bounded queues and the event sink
`PipelineStats` reads queue depths and drop counters from each stage and shows them on the debug HUD through `HudLines` (no text content). The composition root obtains the session's `IEventSink` (from `timebase-replay` `phase-4/task-08-pipeline-event-log`) and passes it to each stage's emitter (audio, ASR, vision, task-02 anchors, task-03 shown captions, task-04 decisions). Explain the privacy gate for text fields and why emitters live in the stage blocks rather than here.

### Step 4: Extend the scene builder
Add `M1PipelineContributor` (an `IBootstrapSceneContributor`, the builder's extension point) that adds the pipeline root (with references to the views and the XR rig), regenerate the scene in batchmode with `-executeMethod`, confirm the scene diff contains only the intended objects, and re-run it to show it is idempotent. Stage the builder, the scene and any new `.meta` files by name.

### Step 5: End-to-end PlayMode replay test (rung 3)
`M1PipelineReplayTests` replays a session through the whole pipeline and asserts: every final segment gets exactly one `final: true` placement; placements follow the canonical `labels.csv` expectations for clear cases (speaker visible and active → anchored; face absent → panel; `wearer` interval → never anchored); the in-memory event sink received `asr`, `association/decision`, `caption/anchor` and `caption/shown` events whose ids and capture times line up; no queue overflows at real-time replay pace; anchors exist only for confirmed tracks. Run with `tools/unity/run-tests.sh PlayMode` and report counts.

### Step 6: Device run (rung 4) and owner check (rung 5)
Build and deploy (ask before install). With a consenting speaker in a quiet room: the owner checks the anchored caption follows the speaker, the panel takes over when the speaker steps out of view or the owner speaks, and the glasses view stays fluid. The agent watches `adb logcat -s Unity SCS.NetBind` for errors, stage drop counters and frame timing (via `m1-evaluation` `task-02-perf-thermal-capture`'s sampler if merged, otherwise `FrameTimingManager` stats on the HUD). If queues drop continuously or ASR falls behind real time, that is plan kill criterion 3.

### Step 7: Airplane-mode check
The owner enables airplane mode by hand (glasses stay attached; the glasses link is USB, not Wi-Fi), runs a short session, disables airplane mode, and the agent pulls the on-device log and event files to confirm captions were produced and no stage reported network errors. Optional extra evidence: compare the app's per-UID network usage on Wi-Fi/mobile interfaces before and after a normal session with `NetworkStatsManager`-backed `dumpsys netstats` output (command and output format to be confirmed at execution; record "not checked" if unclear). Record the result in `status.md`.

### Step 8: Clean-up and docs
Retire or gate the task-02/03 dev drivers (owner choice), write `m1-pipeline.md`, update TECHNICAL_DESIGN where the implementation refines it and with the association v1 rules from task-04's KB doc, run `check-kb-index`.

## Testing

- [ ] PlayMode: `M1PipelineReplayTests` via `tools/unity/run-tests.sh PlayMode`, XML parsed (`total > 0`, `failed = 0`) (rung 3) → overview "End-to-end M1 pipeline"
- [ ] EditMode suite still passes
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
- [ ] The scene changed only through `BootstrapSceneBuilder` running the new contributor; the scene diff is small and intended, and re-running the builder produces no diff
- [ ] Every stage's events reach the session sink (checked in the replay test)
- [ ] Drop counters and queue depths are visible and were checked in the device run
- [ ] No transcript text in logs; event text only where the privacy gate allows
- Questions you should be able to answer:
  - What runs on which thread, and where does each stage's timestamp come from?
  - How does the replay test prove the same logic as the device run?
  - What would you look at first if captions start lagging during a long session?
  - How did the airplane-mode run show the app needs no network?

## Completion Criteria

- [ ] The full M1 pipeline runs end to end in a PlayMode replay test and live on device with captions in the glasses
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
- Starting order on device (XREAL session, permissions, camera start, mic start) can race — provisional: gate pipeline start on the foundations app state machine; log each start step.
- Frame budget unknown until this run — provisional: start with frame skipping for the landmarker as configured in `vision-face-tracking` `task-02-face-landmarker-bridge`; record what was used.
- Decision needed from the owner: keep or remove the dev drivers (step 8).

## Conflict Avoidance Notes

- This task modifies `AnchorDebugOverlay.cs` (task-02) and `CaptionDemoDriver.cs` (task-03); it depends on both, so they never run in parallel (ROADMAP convention 10).
- `TECHNICAL_DESIGN.md` has a single owner in this plan (this task); task-04 writes its rules to its own KB doc for this task to fold in.
- KB index rows added by `check-kb-index` are mechanical bookkeeping.
- `BootstrapSceneBuilder.cs` belongs to the merged `foundations` plan and is not edited; scene additions go through `IBootstrapSceneContributor` classes, so later plans add their own contributors without conflicts.
