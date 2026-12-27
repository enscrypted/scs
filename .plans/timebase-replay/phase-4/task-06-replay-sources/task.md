# Task: Replay sources and replay clock

**Plan**: Timebase and sensor interfaces with record and replay (timebase-replay)
**Phase**: 4
**Task ID (phase-local)**: task-06
**Task Path**: phase-4/task-06-replay-sources
**Depends On**: phase-3/task-04-session-format
**Issue**: none
**Milestone**: [M0 Foundations](../../../ROADMAP.md#1-product-goal-and-milestones)
**Verification rung required**: 3
**Revisit before executing**: none (task-04's frozen format is the input)

## Objective

Create the `SCS.Replay` assembly: file-backed implementations of `IFrameSource`, `IAudioSource` and `IPoseSource` that read a recorded or synthetic session, a replay clock with real-time, as-fast-as-possible and stepped modes, `SessionContext.BeginReplay` so replay runs write their pipeline events into the recorded session (`events/replay-NNN/`), and a small Editor replay visualizer, proven by a PlayMode test.

## Why it matters

The Editor has no Eye camera, glasses microphone or real 6DoF. Replay is how every later M1 block (VAD, ASR, faces, association, captions) is developed and tested headlessly, and how bugs seen on device become reproducible test cases. M0 is done only when a recorded session replays in the Editor (ROADMAP section 1).

## Concepts you will learn

- **Simulated time.** A replay clock decides when each recorded sample is "delivered". Real-time pacing mimics the device; as-fast-as-possible makes tests quick; stepped mode lets a test advance time explicitly and check state after each step. Sample timestamps never change — only delivery pacing does.
- **EditMode vs PlayMode tests.** EditMode tests run in the Editor without entering Play Mode (good for pure logic); PlayMode tests run frames and MonoBehaviours, which replay delivery and the visualizer need.
  - [Unity Test Framework: Edit Mode vs Play Mode tests](https://docs.unity3d.com/Packages/com.unity.test-framework@1.4/manual/edit-mode-vs-play-mode-tests.html)
- **Determinism.** Given the same session and stepped clock, a replay must produce exactly the same sequence every run; tests rely on that.
- **Assembly boundaries.** `SCS.Replay` depends on `SCS.Core` only among SCS assemblies (plus UnityEngine for the visualizer component), so it can be referenced by tests and by the composition root in `SCS.Runtime` without pulling in device code (ROADMAP section 2).
  - [Unity: assembly definition files](https://docs.unity3d.com/Manual/assembly-definition-files.html)

## Context

- Contracts `sensor-samples` (frozen, task-02) and `session-format` (frozen, task-04). Session reader in `Assets/SCS/Core/Sessions/SessionReader.cs`.
- Synthetic sessions from `tools/sessions/make_synthetic_session.py` (with `ground_truth.json`) and C#-built test sessions from task-04's test helpers.
- Planned layout: `Assets/SCS/Sensors/Replay/` → `SCS.Replay.asmdef` (SCS-Unity-Project/AGENTS.md).
- The PlayMode test assembly was created by `foundations` `phase-1/task-01-test-infrastructure`; add a reference to `SCS.Replay` (a file from an earlier plan; allowed after `foundations` merged).
- Assembly references (ROADMAP section 2): this block is the **only phase-4 task that edits `.asmdef` files** (strict file ownership, ROADMAP convention 10). It adds `SCS.Replay` to `SCS.Runtime.asmdef` (the composition root will choose device or replay sources), to `SCS.Editor.asmdef` (the replay menu), and to both test assemblies (`ReplayClockTests` in EditMode, `ReplayTests` in PlayMode). task-07 and task-08 in the same phase need no asmdef change.
- **Replay runs and their events** (session-format and pipeline-events contracts, final planning pass): replaying a recorded session must not create a fresh app session, or its events would land away from the session's labels and lack its consent. `SessionContext.BeginReplay(sessionDirectory, manifest)` (added here to task-04's `SessionContext.cs`; this is the only phase-4 task touching it) takes the recorded session's directory explicitly (the manifest carries no path, and pulled sessions live outside the Editor's `persistentDataPath`, for example on the dev drive), then sets `SessionKind = replay`, copies the replayed manifest's `consent` (including `eval_session`), points `EventsDirectory` at the next free `events/replay-NNN/` inside that directory, and raises "session changed" so task-08's writer reopens its files there with `session_kind: "replay"` and `replay_of` in the header. Recording-time files in `events/` are never touched. The Editor replay runner that drives the full M1 pipeline over a session is built later by `captions-anchoring` `task-05-m1-pipeline-wiring` on top of this.
- Later plans add replay sources for their optional tracks in this assembly (for example `vision-face-tracking` `task-03-session-face-annotation` adds a face-observation replay source). `ReplaySession` therefore exposes the manifest's track list and skips unknown tracks per the contract's extension rule, so adding a track never requires changing the three core sources.

## Before You Start

- [ ] task-04 merged into the plan branch
- [ ] This task's `status.md` is not already `in-progress` or `complete`
- [ ] Read: both contracts, `docs/ai-knowledge/architecture/session-format.md`

## Scope

### In
- `SCS.Replay.asmdef`; `ReplaySession` (opens a session, exposes tracks), `ReplayClock` (modes: real-time, as-fast-as-possible, stepped), `ReplayFrameSource`, `ReplayAudioSource`, `ReplayPoseSource` (pooled buffers, same drain/release semantics as device sources, `droppedCount` if the consumer lags)
- `ReplayVisualizer` component + Editor menu "SCS > Replay Session…" to open a session folder and play it in a scene: pose as a moving gizmo, current frame (Y plane) on a quad, audio level bar, timeline readout
- `SessionContext.BeginReplay(sessionDirectory, manifest)` with EditMode tests, including a session at an arbitrary path outside `persistentDataPath`
- PlayMode test: replay a C#-built synthetic session in stepped mode and assert order, timestamps and payload identity against the ground truth

### Out
- Feeding replay into the full M1 pipeline (`captions-anchoring` `task-05-m1-pipeline-wiring`)
- Audio playback through speakers (not needed; level display only)

## File Ownership

| File | Action | Notes |
|------|--------|-------|
| `SCS-Unity-Project/Assets/SCS/Sensors/Replay/SCS.Replay.asmdef` | create | references `SCS.Core` |
| `SCS-Unity-Project/Assets/SCS/Sensors/Replay/ReplaySession.cs` | create | |
| `SCS-Unity-Project/Assets/SCS/Sensors/Replay/ReplayClock.cs` | create | |
| `SCS-Unity-Project/Assets/SCS/Sensors/Replay/ReplayFrameSource.cs` | create | |
| `SCS-Unity-Project/Assets/SCS/Sensors/Replay/ReplayAudioSource.cs` | create | |
| `SCS-Unity-Project/Assets/SCS/Sensors/Replay/ReplayPoseSource.cs` | create | |
| `SCS-Unity-Project/Assets/SCS/Sensors/Replay/ReplayVisualizer.cs` | create | MonoBehaviour |
| `SCS-Unity-Project/Assets/SCS/Editor/Replay/ReplayMenu.cs` | create | Editor menu; scene objects created by script, not YAML edits |
| `SCS-Unity-Project/Assets/SCS/Editor/SCS.Editor.asmdef` | modify | reference `SCS.Replay` (replay menu) |
| `SCS-Unity-Project/Assets/SCS/Runtime/SCS.Runtime.asmdef` | modify | reference `SCS.Replay` (composition root selects device or replay sources; ROADMAP section 2) |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/SCS.Tests.EditMode.asmdef` | modify | reference `SCS.Replay` (for `ReplayClockTests`) |
| `SCS-Unity-Project/Assets/SCS/Tests/PlayMode/Replay/ReplayTests.cs` | create | |
| `SCS-Unity-Project/Assets/SCS/Tests/PlayMode/SCS.Tests.PlayMode.asmdef` | modify | reference `SCS.Replay` |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Replay/ReplayClockTests.cs` | create | pure clock logic |
| `SCS-Unity-Project/Assets/SCS/Core/Sessions/SessionContext.cs` | modify | add `BeginReplay(sessionDirectory, manifest)` (created by phase-3/task-04-session-format; additive, described in the frozen `session-format` contract) |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Sessions/SessionContextReplayTests.cs` | create | `BeginReplay` behaviour |
| `docs/ai-knowledge/architecture/session-format.md` | modify | "Replaying a session" section (created by phase-3/task-04; the only phase-4 task editing it) |

### Do NOT Modify

- `SCS-Unity-Project/Assets/SCS/Runtime/Recording/*`, `Assets/SCS/Core/Recording/*`, `tools/sessions/pull-session.sh`, `docs/ai-knowledge/development/device-debugging.md` — owned by phase-4/task-07-session-recorder
- `SCS-Unity-Project/Assets/SCS/Core/Telemetry/*`, `Runtime/Telemetry/*`, `Editor/Build/Contributors/EventLogContributor.cs`, `Tests/PlayMode/Telemetry/*` — owned by phase-4/task-08-pipeline-event-log
- `Core/Sessions/*` other than `SessionContext.cs` — frozen format; amend via `manage-contracts` only
- `Assets/SCS/XREAL/*`

## Implementation Steps

### Step 1: Explain replay and the clock modes
Show how a recorded sample's timestamp relates to replay delivery in each mode, and why stepped mode makes tests deterministic. Alternatives rejected: replaying by Unity frame count (ties tests to frame rate), rewriting timestamps to "now" on replay (breaks the one-timebase rule and hides timing bugs).

### Step 2: `ReplayClock` with EditMode tests
Implement the three modes behind one small API (`CurrentNs`, `Advance`/`Tick(realDelta)`, `Mode`). Test each mode with a `ManualTimeSource` from task-01.

### Step 3: `ReplaySession` and the three sources
Open a session with the task-04 reader; each source delivers samples whose timestamp is at or before the replay clock's current time, through pooled buffers, honouring `drain`/`release`. Explain how audio chunk boundaries and `discontinuity` flags are preserved exactly as recorded, and how unknown tracks are skipped.

### Step 3b: `BeginReplay`
Add `SessionContext.BeginReplay(sessionDirectory, manifest)`. Explain why the directory is passed explicitly (pulled sessions sit at arbitrary paths; the manifest has no path field), and why a replay writes into the recorded session (labels, faces and replay events side by side; consent and `eval_session` inherited, so the text gate needs no special case) and why it never overwrites recording-time `events/`. EditMode tests (`SessionContextReplayTests`): `SessionKind` becomes `replay`; consent and `eval_session` are copied; `EventsDirectory` is `events/replay-000/` on the first replay and `replay-001/` on the next; "session changed" fires once; existing files in `events/` are untouched; a session copied to an arbitrary temp path (as a pulled session would be) gets its replay events under that path, not under `persistentDataPath`; a directory whose manifest does not match fails loudly.

### Step 4: PlayMode test
Build a synthetic session in a temp directory (task-04's C# helper), replay it stepped, and assert: every sample delivered once, in order, with identical timestamps, payload bytes and audio `discontinuity` flags; frame counters match the ground truth; an extra unknown track in the manifest is skipped without error; pool fully returned at the end. Run with `tools/unity/run-tests.sh PlayMode`.

### Step 5: Visualizer and menu
`ReplayVisualizer` draws pose, frame and audio level; the Editor menu opens a session folder (a Python-generated synthetic session or, later, a device recording) and plays it in real time. Scene objects are created from code at play time (no committed scene edits needed; if a scene is needed, build it with an Editor script per constraint 7).

### Step 6: Owner check
The owner opens a synthetic session with the menu and watches the pose gizmo, frames (with visible counters) and audio level move in sync. After task-07 merges, the same check is repeated with a device recording (noted for task-07).

## Testing

- [ ] EditMode: `ReplayClockTests`, `SessionContextReplayTests` — XML parsed
- [ ] Rung 1: `tools/unity/check-no-sdk-compile.sh` passes (this block edits `SCS.Runtime.asmdef` and `SCS.Editor.asmdef`)
- [ ] PlayMode: `ReplayTests` — `tools/unity/run-tests.sh PlayMode`, XML parsed (total > 0, failed = 0) — rung 3
- [ ] Owner: visualizer replay of a synthetic session in the Editor
- [ ] Existing tests still pass; `pre-commit-check` passes
- Test data: synthetic sessions only (generated at test time or into `artifacts/`)

## Documentation / KB Updates

- [ ] `docs/ai-knowledge/architecture/session-format.md`: "Replaying a session" section (menu, modes, test helper, `BeginReplay` and `events/replay-NNN/`); `check-kb-index` if the index line changes
- [ ] `SCS-Unity-Project/AGENTS.md` assembly table already lists `SCS.Replay` — no change unless the layout differs

## Owner Review Checklist

- [ ] Replay never rewrites timestamps
- [ ] Stepped replay is deterministic (test run twice gives identical results)
- [ ] `SCS.Replay` has no reference to `SCS.XREAL` or Android code
- Questions you should be able to answer:
  - When would you use real-time vs as-fast-as-possible vs stepped replay?
  - Why is replaying "by Unity frame" a bad idea for timing tests?
  - How would you turn a bug seen on the glasses into a replay test?
  - Where do the pipeline events of a replay run end up, and why do they inherit the recorded session's consent?

## Completion Criteria

- [ ] `SCS.Replay` assembly with three sources and the clock; PlayMode test passing (parsed XML)
- [ ] Owner watched a synthetic session replay in the visualizer
- [ ] Changes committed on `task/timebase-replay/phase-4/task-06-replay-sources` (owner approved)
- [ ] `status.md` updated

## Kill Criteria
- If replay does not reproduce recorded order and timestamps exactly, the plan's third kill criterion applies: fix the format or reader before any other plan builds on replay.

## Risks, Open Questions, Decisions Needed

- Large frame payloads may make real-time replay of full-resolution sessions slow in the Editor — read ahead on a background thread if needed; tests use small synthetic sessions.
- No owner decision needed before starting.

## Conflict Avoidance Notes

- task-07 runs in the same phase and owns `Runtime/Recording/` and `tools/sessions/pull-session.sh`; neither task edits the other's files. The device-recording replay check happens after both merge.
