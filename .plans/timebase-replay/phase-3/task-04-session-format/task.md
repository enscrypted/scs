# Task: Session format, writer, reader, synthetic sessions

**Plan**: Timebase and sensor interfaces with record and replay (timebase-replay)
**Phase**: 3
**Task ID (phase-local)**: task-04
**Task Path**: phase-3/task-04-session-format
**Depends On**: phase-1/task-02-sample-types-and-buffers, phase-2/task-03-clock-domain-probe
**Issue**: none
**Milestone**: [M0 Foundations](../../../ROADMAP.md#1-product-goal-and-milestones)
**Verification rung required**: 2
**Revisit before executing**: ⚠ task-03 results (Eye resolution and frame interval → frame encoding and rate, decision D5; chosen `ClockMapper` form → manifest `clock` fields; which camera-from-head transform is available → manifest `camera` fields)

What may change: the frame track's encoding and default resolution/rate; the manifest's camera and clock blocks; whether a raw-I420 option is worth implementing at all.

## Objective

Define and implement the on-disk session format: a directory with a manifest and per-track files, written by a background thread without stalling the main thread, readable by both C# (replay) and Python (Mac tools), plus generators for synthetic sessions with known ground truth and an inspect tool.

## Why it matters

Recorded sessions are how SCS gets tested without the glasses: speech, vision, association and layout are all developed against replayed sessions (AGENTS.md "Testing Approach: Record and Replay"). The format must preserve exact timestamps and payloads, carry the versions every measurement needs (constraint 2), and hold no personal data in its metadata (constraint 3).

## Concepts you will learn

- **Append-only, crash-tolerant files.** Writing each track sequentially and the manifest last means a crash leaves readable data; the reader tolerates a truncated last row. This is the same idea as a log-structured file.
  - [JSON Lines](https://jsonlines.org/)
  - [Python csv module](https://docs.python.org/3/library/csv.html)
- **Background writer threads.** Disk writes can stall for milliseconds; doing them on Unity's main thread shows up as dropped frames in the glasses. The main thread enqueues work; a dedicated thread drains the queue and writes. A bounded queue makes overload visible (drops counted) instead of silently growing memory.
  - [BlockingCollection<T>](https://learn.microsoft.com/en-us/dotnet/api/system.collections.concurrent.blockingcollection-1)
  - [Producer–consumer problem](https://en.wikipedia.org/wiki/Producer%E2%80%93consumer_problem)
- **Storage trade-offs for frames.** Raw I420 is exact but large; the Y (luma) plane alone is two-thirds of I420 and enough for face landmarks in grey, or for timing checks; JPEG is small but lossy and costs CPU (and needs Unity's `ImageConversion`, an engine API, so it cannot live in engine-free Core). The choice (D5) is a measured trade-off, not a preference.
  - [YCbCr](https://en.wikipedia.org/wiki/YCbCr)
- **Schema versioning.** A `schemaVersion` plus per-track `format` strings let old sessions keep working or fail loudly when the format changes.
- **WAV and raw PCM.** WAV is a small header plus raw samples; storing raw interleaved float32 plus an index of chunk timestamps keeps exact capture times that a WAV file cannot hold.
  - [Python wave module](https://docs.python.org/3/library/wave.html)

## Context

- Contract: [`contracts/session-format.md`](../../contracts/session-format.md) (draft). This block implements it, resolves its Open Questions, and freezes it with `manage-contracts`.
- Sample types and pool from task-02 (`sensor-samples` contract, frozen). Clock mapping parameters from task-03 (`ClockMapper`, measurement doc).
- JSON in engine-free Core: `JsonUtility` is a Unity API. Plan's provisional answer: CSV for pose and indexes, a small hand-written serializer/parser for the flat manifest; Newtonsoft (`com.unity.nuget.newtonsoft-json`) only if the hand-written route proves brittle — if chosen, re-check the current version and license at execution time and record it in RESEARCH.md first (constraint 4).
- Python tools run in `tools/eval/.venv` (numpy 2.5.5, soundfile 0.14.0 current on 2026-12-24; re-check before installing).
- Sessions never enter git: generated synthetic sessions go to `artifacts/` (gitignored) or the dev-drive `recordings/`; EditMode tests build small sessions in a temp directory at test time (no committed binary fixtures).

## Before You Start

- [ ] task-02 and task-03 merged into the plan branch
- [ ] This task's `status.md` is not already `in-progress` or `complete`
- [ ] **Revisit**: re-read task-03's measurement doc; update this task file's frame-track defaults (D5) and the contract's camera/clock blocks before writing code (plan edit, owner OK)
- [ ] Read: both contracts; `docs/ai-knowledge/architecture/timebase.md`

## Scope

### In
- `SessionManifest` model + hand-written JSON writer/reader for it
- Track writers/readers: pose CSV, frames index + payload files (Y8 raw and I420 raw in Core; a JPEG codec hook interface `IFrameEncoder` whose Unity implementation is deferred until D5 picks it), audio PCM + index (format and reader only; the audio track is *written* by `audio-capture` task-05), `events.jsonl` slot (reserved)
- `BackgroundSessionWriter` (bounded queue, drop counting, flush on close, manifest rewrite on close)
- Reader with truncated-row tolerance and `closedCleanly` detection
- `tools/sessions/make_synthetic_session.py` (pose trajectory, frames with an encoded frame counter/moving pattern, PCM tones with known onsets, `ground_truth.json`)
- `tools/sessions/inspect_session.py` (validates against the contract: schema, monotonic times, counts, gaps)
- A measured write-cost check on the S25 for the D5 candidates (dev build, synthetic frames at the task-03 resolution and rate), to decide D5

### Out
- Recording from real sensors (task-07), replay delivery (task-06)
- Event schema (owned by `m1-evaluation` task-01)

## File Ownership

| File | Action | Notes |
|------|--------|-------|
| `SCS-Unity-Project/Assets/SCS/Core/Sessions/SessionManifest.cs` | create | model + JSON |
| `SCS-Unity-Project/Assets/SCS/Core/Sessions/ManifestJson.cs` | create | minimal writer/parser for the flat manifest |
| `SCS-Unity-Project/Assets/SCS/Core/Sessions/PoseTrack.cs` | create | writer/reader |
| `SCS-Unity-Project/Assets/SCS/Core/Sessions/FrameTrack.cs` | create | index + raw payloads, `IFrameEncoder` |
| `SCS-Unity-Project/Assets/SCS/Core/Sessions/AudioTrack.cs` | create | format + reader (+ writer used by audio-capture task-05) |
| `SCS-Unity-Project/Assets/SCS/Core/Sessions/BackgroundSessionWriter.cs` | create | |
| `SCS-Unity-Project/Assets/SCS/Core/Sessions/SessionReader.cs` | create | |
| `SCS-Unity-Project/Assets/SCS/Runtime/Diagnostics/SessionWriteBenchmark.cs` | create | dev-only D5 write-cost check, behind a define |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Sessions/*.cs` | create | round-trip tests, synthetic builder |
| `tools/sessions/make_synthetic_session.py` | create | |
| `tools/sessions/inspect_session.py` | create | |
| `.plans/timebase-replay/contracts/session-format.md` | modify | resolve, Change Log, freeze |
| `docs/ai-knowledge/architecture/session-format.md` | create | KB doc |
| `TECHNICAL_DESIGN.md` | modify | one sentence linking the format doc in "Sensor interfaces and replay" |

### Do NOT Modify

- `SCS-Unity-Project/Assets/SCS/XREAL/Runtime/Sensors/*` — owned by phase-3/task-05-xreal-device-sources
- `SCS-Unity-Project/Assets/SCS/Core/Sensors/*`, `Core/Buffers/*`, `Core/Time/*` — merged earlier; change only through a contract amendment
- `SCS-Unity-Project/Assets/SCS/XREAL/Runtime/SCS.XREAL.asmdef` — task-05 owns it in this phase

## Implementation Steps

### Step 1: Walk the format and decide the open questions
Explain the directory layout from the contract, why the manifest is written last, and why CSV for pose and indexes. Resolve the contract's Open Questions 2–4 with the owner (record in the Change Log). Leave D5 for step 6.

### Step 2: Manifest model and JSON
Write `SessionManifest` and a minimal JSON writer/parser covering only the types the manifest uses (strings with escaping, numbers, booleans, flat objects, arrays of flat objects). Tests: round trip, escaping, unknown fields ignored, missing required fields fail with a clear message. Alternative considered: Newtonsoft (dependency + license step) — keep as fallback.

### Step 3: Pose and frame tracks
Implement pose CSV writer/reader and the frame index + raw payload writer/reader (Y8 and I420 with strides normalized on write). Tests: exact timestamp round trip (no float formatting of `long`s), payload bytes identical, stride handling.

### Step 4: Audio track format and reader
Implement the PCM float32 little-endian payload with its index and the reader (the writer API exists for `audio-capture` task-05). Tests with synthetic chunks, including a discontinuity flag if the contract kept it.

### Step 5: `BackgroundSessionWriter`
Bounded queue, one writer thread, buffers returned to the pool after writing, drop counters per track, `Close()` flushes and rewrites the manifest. Tests: ordering preserved, drops counted when the queue is full (use a deliberately slow fake sink), clean close, and a simulated crash (no `Close`) that the reader recovers with `closedCleanly: false`.

### Step 6: Decide D5 with a measured write cost
Explain the candidates (raw I420, Y8 full, Y8 reduced resolution and/or rate, JPEG via `ImageConversion` on a worker-friendly path if possible). Build the dev-only `SessionWriteBenchmark` that feeds synthetic frames at task-03's resolution and frame rate into the writer for an owner-set duration on the S25 and logs bytes/s, queue depth and drops. Record the results in `docs/measurements/session-write-{date}.md` (constraint-2 metadata), pick D5 with the owner, and update the contract and the roadmap decision table status via the owner (the roadmap is not edited by this block; note the decision in `status.md` and the overview Decisions table).

### Step 7: Python tools
`make_synthetic_session.py`: generates a session directory with a known pose trajectory, frames carrying an encoded frame counter (so replay order is checkable without a model), PCM with tones/chirps at known onsets, and `ground_truth.json`. `inspect_session.py`: validates against the contract and prints a summary (duration, rates, gaps, drops). Both have a `--selftest`. Generated output goes to `artifacts/`.

### Step 8: Freeze and document
Freeze `session-format` with `manage-contracts` (consumers in this plan listed). Write `docs/ai-knowledge/architecture/session-format.md` (layout, versioning, where sessions live, privacy rules, tools); link it from TECHNICAL_DESIGN; run `check-kb-index`.

## Testing

- [ ] EditMode tests in steps 2–5 — `tools/unity/run-tests.sh EditMode`, XML parsed (total > 0, failed = 0)
- [ ] `make_synthetic_session.py --selftest` and `inspect_session.py --selftest` pass; inspect validates a generated session
- [ ] Cross-language check: the C# reader reads a Python-generated synthetic session (a manual step via a small Editor menu or test runner filter, result recorded in `status.md`). Automated EditMode tests build their own sessions in C# so they never depend on generated files
- [ ] Rung 4 (D5 only): write benchmark ran on the S25; results recorded
- [ ] Existing tests still pass; `pre-commit-check` passes
- Test data: synthetic only

## Documentation / KB Updates

- [ ] `docs/ai-knowledge/architecture/session-format.md` (new); `check-kb-index`
- [ ] `docs/measurements/session-write-{date}.md` (new)
- [ ] TECHNICAL_DESIGN link; contract frozen

## Owner Review Checklist

- [ ] Timestamps are written as integers, never via float formatting
- [ ] The main thread never touches the disk in the writer path
- [ ] The manifest holds no personal data; consent fields are counts and flags only
- [ ] D5 was decided from the recorded write-cost results
- Questions you should be able to answer:
  - What happens to a session if the app is killed mid-recording, and how does the reader cope?
  - Why can the JPEG option not live in `SCS.Core`?
  - What does `schemaVersion` protect you from?
  - How does the synthetic session let a test check replay order without any vision model?

## Completion Criteria

- [ ] Writer, reader and tracks implemented with passing EditMode tests (parsed XML)
- [ ] Python generator and inspector work with selftests
- [ ] D5 decided from a recorded on-device write-cost measurement
- [ ] `session-format` contract frozen; KB doc written and indexed
- [ ] Changes committed on `task/timebase-replay/phase-3/task-04-session-format` (owner approved)
- [ ] `status.md` updated

### Kill Criteria
- If even the smallest D5 candidate (Y8 at reduced resolution and rate) drops frames or grows the queue without bound in the write benchmark, stop and apply the plan's second kill criterion before task-07.

## Risks, Open Questions, Decisions Needed

- Storage speed of app-private external storage on the S25 is unmeasured — step 6 measures it.
- Hand-written JSON parser bugs — keep the manifest flat and test it; fall back to Newtonsoft with a license record if it grows.
- Owner decision needed: D5 (step 6), contract open questions (step 1).
