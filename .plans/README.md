# Development Plans

Git-native development plans for this repository. Each plan is a directory with
an overview, tasks, and per-task status files. The full rules (states, who
changes them, branches, archive) live in the lifecycle spec linked under
Status below; this page is the short version.

## Roadmap

The top-level roadmap (milestones, plan order, decisions, risks, learning-mode execution gates) is [ROADMAP.md](ROADMAP.md). It is not a plan and is not archived with them.

## Plans

<!-- One row per plan, added by create-plan / create-bug-plan and removed when
     the plan is archived. No status column: task status lives only in each
     task's status.md, so parallel branches never edit the same line. -->

| Plan | Type | Objective | Created |
|------|------|-----------|---------|
| [Foundations: SCS runs on the glasses, with tests and a device loop](foundations/overview.md) | technical | Deliver the M0 skeleton every later plan builds on: assemblies and test infrastructure, build and deploy scripts, the first SCS device run (closing the TODO gate), logging and device/session info, permissions and lifecycle, and the Unity line decision. | 2026-12-24 |
| [Timebase and sensor interfaces with record and replay](timebase-replay/overview.md) | technical | Deliver the clock abstraction, sensor sample types and interfaces, a measured XREAL-to-BOOTTIME clock mapping, the session format with the canonical label format, XREAL device sources, replay sources, a dev-build-only recorder, and the pipeline event log (`IEventSink`). | 2026-12-24 |
| [Audio pipeline: glasses capture on the capture timebase, resampling, levels and VAD](audio-capture/overview.md) | technical | Deliver the audio half of the M1 pipeline up to (not including) speech recognition: timestamped capture on the device, a device `IAudioSource`, resampling, levels and VAD in `SCS.Core`, an audio track in recorded sessions, and a measured A/V sync offset. | 2026-12-24 |
| [Streaming offline ASR benchmark on the S25 CPU](asr-benchmark/overview.md) | technical | Build a reusable ASR evaluation toolkit (Python metrics + a standalone Android benchmark app), measure the candidate engines on the S25 CPU, and choose the engine and model for M1. | 2026-12-24 |
| [Streaming ASR in the app on the capture timebase](asr-integration/overview.md) | technical | Integrate the benchmark-selected streaming ASR engine into the SCS app behind `IStreamingRecognizer`. | 2026-12-24 |
| [Vision: faces in Eye frames, tracking, and visual speech activity](vision-face-tracking/overview.md) | technical | Deliver the vision half of the M1 pipeline: Eye frame preprocessing, a MediaPipe Face Landmarker bridge on Android, a Mac-side annotator for recorded sessions, a multi-face-capable tracker, and visual speech activity per track. | 2026-12-24 |
| [Captions anchored to one speaker, with a stable panel and abstain](captions-anchoring/overview.md) | product | Deliver the presentation and attribution half of M1: camera geometry, face-to-world anchoring, caption and stable-panel rendering, association v1 with explicit abstain and a wearer-voice safeguard, and the end-to-end wiring of every M1 stage in the app scene. | 2026-12-24 |
| [M1 evaluation: metrics, performance capture and acceptance](m1-evaluation/overview.md) | technical | Turn the pipeline event log into M1 metrics on the Mac, add device performance capture (thermal, battery, frame timing, Perfetto recipe, soak procedure), then use both to run and record the M1 acceptance protocol. | 2026-12-24 |
| [Multi-speaker tracking: two or three faces, stable IDs, per-person activity](multi-speaker-tracking/overview.md) | technical | (outline) Extend the M1 vision pipeline from one speaker to two or three: measure multi-face throughput, harden the tracker against crossings and short exits, define the multi-speaker label-to-track mapping used for scoring, and deliver per-track visual activity that association v2 can compare across people. | 2026-12-24 |
| [Voice continuity: is the same voice still speaking?](voice-continuity/overview.md) | technical | (outline) Decide (D11) whether speaker embeddings may be used at all under their licenses and a biometric-use reading, then benchmark extraction on the S25, build a turn-change detector and session-local voice clustering, and expose them as a cue for `association-v2`. | 2026-12-24 |
| [Association v2: attributing turns among two or three speakers, with abstain](association-v2/overview.md) | product | (outline) Use M1's measured error patterns to choose the M2 association approach (D10), build multi-candidate evidence and a calibrated fusion with explicit abstain, define the overlap policy, and add safeguards against switching captions to the wrong person. | 2026-12-24 |
| [Room-mode caption UX: several captions, settings, correction and wearer testing](caption-ux-room/overview.md) | product | (outline) Turn M1's single-caption presentation into a room-mode presentation: a multi-caption layout, a readability settings model and UI, correction and dismiss actions, and a wearer test that sets defensible defaults. | 2026-12-24 |
| [M2 evaluation: attribution metrics, multi-speaker sessions and room acceptance](m2-evaluation/overview.md) | technical | (outline) Extend the M1 evaluation chain to room mode: multi-speaker metrics, a multi-speaker labelling and recording protocol, a replay regression suite, live room sessions with full-load thermals, and the M2 acceptance run. | 2026-12-24 |
| [NPU acceleration for streaming ASR (on-device QNN)](npu-acceleration/overview.md) | technical | (outline) Teach and measure on-chip AI acceleration end to end: quantization, fixed shapes, the QNN execution provider, compiling on the device with a context cache, and an own streaming decode loop around the NPU-hosted encoder. | 2026-12-24 |
| [Focus mode: caption the one person the wearer is looking at](focus-mode/overview.md) | product | (outline) Add an explicit focus mode on top of M2's multi-speaker tracking and association: target selection with hysteresis, a focus prior in association, lock/lost-target UX, and an evaluation of selection and leakage. | 2026-12-24 |
| [Audio for a loud hall: noise rig, input paths, pickup and denoising](noisy-audio/overview.md) | technical | (outline) Build the noise test rig and the public-recording policy, characterise input paths and the forward-pickup hypothesis, probe the phone's microphones, benchmark and (if justified) integrate a denoiser, and produce the hall-audio evidence for the external-microphone decision. | 2026-12-24 |
| [Demo readiness for Open Sauce 2027](demo-readiness/overview.md) | product | (outline) Prepare the demo script and failure behaviour, the offline demo build and its evidence, the battery and thermal plan, rehearsals, and the truthful demo description, all before 2027-07-17. | 2026-12-24 |
| [Demo release and licensing](release-licensing/overview.md) | technical | (outline) Make a public demo APK legally and technically shippable, or find out early that it cannot be and fall back to source-only plus a demo on the owner's own phone. | 2026-12-24 |
| [Offline translation of captions (after the demo)](offline-translation/overview.md) | product | (outline) Add offline translation of final caption segments for one language pair, chosen and gated by measured quality, latency, thermal headroom and licensing. | 2026-12-24 |
| [Wider device support (post-demo)](wider-device-support/overview.md) | technical | (outline) Extend SCS beyond the reference phone through measurement: re-check XREAL compatibility, profile candidate devices, choose the configuration from measured capability, and re-evaluate the Unity line. | 2026-12-24 |

## How It Works

### Lifecycle

1. **Create**: `/create-plan` (or `/create-bug-plan`) writes the plan on its
   plan branch `plan/{slug}`, cut from the base branch; you review and freeze
   it there. No PR yet.
2. **Define contracts**: `/manage-contracts` records shared interfaces before
   parallel work starts.
3. **Execute**: `/execute-task {plan}/{task}` runs one task on its own task
   branch; `/execute-plan {plan}` runs the remaining tasks in dependency waves.
4. **Review, then merge locally**: each task is reviewed by an agent that did
   not write it (a fresh-context reviewer plus a cross-agent reviewer), at most
   3 rounds; once it passes, its task branch merges into the plan branch
   (`--no-ff`) and is deleted. Tasks never open PRs.
5. **Complete**: when every task is merged into the plan branch, the
   completion step verifies the integrated result, captures reusable knowledge
   with `/document-solution`, removes the plan directory in a final archive
   commit, and opens **one PR** from `plan/{slug}` to the base branch. Merging
   it is yours. Git history keeps the plan: `git log --all -- .plans/{slug}/`.
   Rerun it with `/transition-plan {slug} --to complete`;
   `/transition-plan {slug} --to cancelled` abandons a plan (nothing merges).

### Status

Task status lives only in each task's `status.md`; the overview's `**Status**`
line and this index carry no per-task state. The valid status words and who may
change them are defined once in the harness's lifecycle spec:
`.agent-harness/skills/create-plan/references/plan-lifecycle.md` (also synced to
`.claude/skills/create-plan/references/` and `.agents/skills/create-plan/references/`).

### Directory Structure

```text
.plans/
  README.md                       # this file
  {plan-slug}/
    overview.md                   # outcome, scope, kill criteria, verification, DAG
    run-log.md                    # one row per execute-task run
    contracts/{contract-name}.md  # shared interfaces between parallel tasks
    task-01-{slug}/               # flat layout; larger plans use phase-N/task-NN-{slug}/
      task.md                     # objective, steps, file ownership, criteria
      status.md                   # state, review, history, adaptations
```

### Branches

- Plan: `plan/{plan-slug}`, e.g. `plan/user-auth` — plan files plus every
  merged task; the only branch that becomes a PR
- Tasks: `task/{plan-slug}/{task-path}`, e.g. `task/user-auth/task-01-db-schema`
  — cut from the plan branch, merged back locally after review, then deleted

Nothing is committed directly on the base branch; merging the plan PR is
always yours.

### Parallel Execution

Tasks in the same wave (no dependencies between them) can run in parallel, each
in its own worktree. Every task lists the files it owns, and shared contracts
fix the interfaces, so parallel work integrates cleanly. Respect any
parallelism cap in `AGENTS.md`.

### Skills

- `/create-plan`, `/create-bug-plan`: create a plan
- `/execute-task`, `/execute-plan`: run tasks
- `/add-defect`: record a defect found during the plan
- `/manage-contracts`: define or amend shared interfaces
- `/transition-plan`: complete a plan (opens the plan PR) or cancel it
- `pre-commit-check`: runs before every task commit
