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

Define and implement the on-disk session format: one directory per session (`scs/{session_id}/`, owned by `SessionContext`) with a manifest and per-track files, written by a background thread without stalling the main thread, readable by both C# (replay) and Python (Mac tools); the canonical `labels.csv` ground-truth format with C# and Python readers; a helper that registers added tracks; plus generators for synthetic sessions with known ground truth and an inspect tool.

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
- **Schema versioning and extension.** A `schema_version` plus per-track `format` ids let old sessions keep working or fail loudly when a format changes; readers skip tracks they do not know, so later plans can add tracks (faces, labels) without breaking replay.
- **Ground truth as intervals.** Every M1 metric compares the system against what really happened: who spoke from when to when. Storing that once, as speaking intervals in one file, lets ASR onsets, VAD references, visual-activity labels and placement scoring all derive from the same hand-made labels instead of four incompatible ones.
  - [Speaker diarisation (who spoke when)](https://en.wikipedia.org/wiki/Speaker_diarisation)
- **WAV and raw PCM.** WAV is a small header plus raw samples; storing raw interleaved float32 plus an index of chunk timestamps keeps exact capture times that a WAV file cannot hold.
  - [Python wave module](https://docs.python.org/3/library/wave.html)

## Context

- Contract: [`contracts/session-format.md`](../../contracts/session-format.md) (draft). This block implements it, resolves its Open Questions, and freezes it with `manage-contracts`. It includes the session directory rule (ROADMAP convention 2: every app run has a `session_id`; a recording begins a new session; the event log writes `events/` into the current session), the track-extension rule, the optional tracks and the canonical `labels.csv` schema (ROADMAP convention 3), which every later plan's ground truth uses.
- `SessionContext` (created here, in `SCS.Core`) is the single owner of `session_id` and the session directory path. task-07 (recorder) and task-08 (event log) both consume it; neither creates its own ids.
- Sample types and pool from task-02 (`sensor-samples` contract, frozen). Clock mapping parameters from task-03 (`ClockMapper`, measurement doc).
- JSON in engine-free Core: `JsonUtility` is a Unity API. Plan's provisional answer: CSV for pose and indexes, a small hand-written serializer/parser for the flat manifest; Newtonsoft (`com.unity.nuget.newtonsoft-json`) only if the hand-written route proves brittle — if chosen, re-check the current version and license at execution time and record it in RESEARCH.md first (constraint 4).
- Python tools run in `tools/eval/.venv` with the `scs_eval` package installed editable by task-03 (numpy 2.5.5, soundfile 0.14.0 current on 2026-12-24; re-check before installing). Licenses first (ROADMAP convention 9): this block is the only `RESEARCH.md` owner in phase 3, so before installing soundfile (or any other new Python package) it adds a dev-only `RESEARCH.md` row with name, version, license, source, check date and GPL-3.0 note. soundfile's wheels bundle libsndfile, which is LGPL: record that, and that it is a Mac-side dev tool never shipped in the APK.
- Device benchmark installation (ROADMAP convention 7): `SessionWriteBenchmark` runs only in a dedicated dev build variant (`SCS_SESSION_WRITE_BENCH` define added to `ScsBuild.cs` here, the way task-03 added the probe variant) and installs itself through a `[RuntimeInitializeOnLoadMethod]` driver in the same file; the generated Bootstrap scene is untouched.
- This block is large; it has two **Split points** (ROADMAP convention 16): after Step 5 (C# core: context, manifest, tracks, writer) and after Step 6 (D5 decided). The owner may stop at either, commit on the same task branch and continue in a new session.
- Sessions never enter git: generated synthetic sessions go to `artifacts/` (gitignored) or the dev-drive `recordings/`; EditMode tests build small sessions in a temp directory at test time (no committed binary fixtures).

## Before You Start

- [ ] task-02 and task-03 merged into the plan branch
- [ ] This task's `status.md` is not already `in-progress` or `complete`
- [ ] **Revisit**: re-read task-03's measurement doc; update this task file's frame-track defaults (D5) and the contract's camera/clock blocks before writing code (plan edit, owner OK)
- [ ] Read: both contracts; `docs/ai-knowledge/architecture/timebase.md`

## Scope

### In
- `SessionManifest` model + hand-written JSON writer/reader for it
- `SessionContext`: creates `session_id`s (`s-YYYYMMDD-HHMMSS-xxxx`), owns the session root (`<base>/scs/{session_id}/`, base injected so tests use a temp dir and the app passes `Application.persistentDataPath`), carries the session's consent fields including `eval_session` (manifest `consent.eval_session`) passed to `Begin(...)` (the recorder sets them after its consent step; task-08's privacy gate reads them); exposes `SessionKind` (`live` or `synthetic`; `replay` is set by phase-4/task-06-replay-sources' `BeginReplay`), `EventsDirectory` (the directory the event log writes to, default `events/` inside the session; `BeginReplay` points it at `events/replay-NNN/`) and `SetModels(...)` / `Models` (array of `{id, version, sha256}` set by whoever provisions models — the `captions-anchoring` `task-05-m1-pipeline-wiring` composition root, from `ModelProvisioner`/`ModelStamp`; task-08 copies it into the event header); raises a "session changed" event that task-07 and task-08 subscribe to; the manifest is written when a session begins and rewritten on close
- Track writers/readers: pose CSV, frames index + payload files (Y8 raw and I420 raw in Core; a JPEG codec hook interface `IFrameEncoder` whose Unity implementation is deferred until D5 picks it), audio PCM + index with the `discontinuity` column (writer API and reader here; `audio-capture` `task-05-audio-recording-and-av-sync` only adds a recorder adapter that calls this writer), the `events/` directory entry (its files are written by task-08)
- Unknown-track skip and known-track format validation in the reader
- `LabelsFile` (C# reader for `labels.csv`, both time bases) for replay tests in later plans, plus `LabelsFile.MapSpeakersToTracks(...)`: the single C# implementation of the `session-format` contract's M1 `pN`→track rule (greatest confirmed overlap; within the margin or no confirmed track → `unmapped`), with the named constant `LabelsFile.SpeakerTrackOverlapMargin`
- `BackgroundSessionWriter` (bounded queue, drop counting, flush on close, manifest rewrite on close)
- Reader with truncated-row tolerance and `closedCleanly` detection
- `tools/sessions/make_synthetic_session.py` (pose trajectory, frames with an encoded frame counter/moving pattern, PCM tones with known onsets, `ground_truth.json`)
- `tools/sessions/inspect_session.py` (validates against the contract: schema, monotonic times, counts, gaps, label rules)
- `tools/sessions/session_tracks.py add <session-dir> <name> <path> <format>` (registers an added track in the manifest; used by the owner for `labels` and by later plans for `faces` and `asr_events`) and the Python `labels.csv` reader/validator `scs_eval.sessions.labels` (imported by every later Mac tool; the only Python label reader), including `map_speakers_to_tracks(...)` and `SPEAKER_TRACK_OVERLAP_MARGIN`, the Python twin of the C# mapping (same rule, same constant value)
- A measured write-cost check on the S25 for the D5 candidates (dev build, synthetic frames at the task-03 resolution and rate), to decide D5

### Out
- Recording from real sensors (task-07), replay delivery (task-06)
- Event writer and schema — phase-4/task-08-pipeline-event-log (this block only reserves the `events/` track entry)

## File Ownership

| File | Action | Notes |
|------|--------|-------|
| `SCS-Unity-Project/Assets/SCS/Core/Sessions/SessionContext.cs` | create | session ids, session directory, consent incl. `eval_session`, `SessionKind`, `EventsDirectory`, `SetModels`/`Models` (raises a `ModelsChanged` event that phase-4/task-08's writer turns into an `app/models` event; models are not in the event header), "session changed" event (phase-4/task-06-replay-sources later adds `BeginReplay`) |
| `SCS-Unity-Project/Assets/SCS/Core/Sessions/LabelsFile.cs` | create | `labels.csv` reader (both time bases), `MapSpeakersToTracks`, `SpeakerTrackOverlapMargin` |
| `SCS-Unity-Project/Assets/SCS/Core/Sessions/SessionManifest.cs` | create | model + JSON (`snake_case` keys) |
| `SCS-Unity-Project/Assets/SCS/Core/Sessions/ManifestJson.cs` | create | minimal writer/parser for the flat manifest |
| `SCS-Unity-Project/Assets/SCS/Core/Sessions/PoseTrack.cs` | create | writer/reader |
| `SCS-Unity-Project/Assets/SCS/Core/Sessions/FrameTrack.cs` | create | index + raw payloads, `IFrameEncoder` |
| `SCS-Unity-Project/Assets/SCS/Core/Sessions/AudioTrack.cs` | create | format, writer and reader incl. `discontinuity` (the writer is reused by `audio-capture` `task-05-audio-recording-and-av-sync`'s recorder adapter) |
| `SCS-Unity-Project/Assets/SCS/Core/Sessions/BackgroundSessionWriter.cs` | create | |
| `SCS-Unity-Project/Assets/SCS/Core/Sessions/SessionReader.cs` | create | |
| `SCS-Unity-Project/Assets/SCS/Runtime/Diagnostics/SessionWriteBenchmark.cs` | create | dev-only D5 write-cost check, `#if DEVELOPMENT_BUILD && SCS_SESSION_WRITE_BENCH`, installed by its own `[RuntimeInitializeOnLoadMethod]` driver (ROADMAP convention 7) |
| `SCS-Unity-Project/Assets/SCS/Editor/Build/ScsBuild.cs` | modify | add the `SCS_SESSION_WRITE_BENCH` dev build variant (only phase-3 task touching it) |
| `RESEARCH.md` | modify | dev-only license rows for new Python packages (soundfile: bundles LGPL libsndfile), written before installing; only phase-3 owner |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Sessions/*.cs` | create | round-trip tests, synthetic builder |
| `tools/eval/scs_eval/sessions/__init__.py` | create | session subpackage of the single Python package (created by phase-2/task-03) |
| `tools/eval/scs_eval/sessions/labels.py` | create | the only Python `labels.csv` reader/validator; `map_speakers_to_tracks`, `SPEAKER_TRACK_OVERLAP_MARGIN` |
| `tools/eval/scs_eval/sessions/tracks.py` | create | manifest track registration (logic behind `session_tracks.py`) |
| `tools/eval/scs_eval/sessions/reader.py` | create | session directory reader used by inspect and later tools |
| `tools/eval/scs_eval/sessions/synthetic.py` | create | synthetic session generator logic |
| `tools/eval/tests/test_sessions.py` | create | pytest for labels, tracks, reader, synthetic |
| `tools/sessions/make_synthetic_session.py` | create | thin CLI wrapper over `scs_eval.sessions.synthetic` |
| `tools/sessions/inspect_session.py` | create | thin CLI wrapper over `scs_eval.sessions.reader` |
| `tools/sessions/session_tracks.py` | create | thin CLI wrapper over `scs_eval.sessions.tracks` |
| `.plans/timebase-replay/contracts/session-format.md` | modify | resolve, Change Log, freeze |
| `docs/ai-knowledge/architecture/session-format.md` | create | KB doc |
| `TECHNICAL_DESIGN.md` | modify | one sentence linking the format doc in "Sensor interfaces and replay" |
| `tools/eval/requirements.txt` | modify | only if the Python tools need a package not yet listed |

### Do NOT Modify

- `SCS-Unity-Project/Assets/SCS/XREAL/Runtime/Sensors/*` — owned by phase-3/task-05-xreal-device-sources
- `SCS-Unity-Project/Assets/SCS/Core/Sensors/*`, `Core/Buffers/*`, `Core/Time/*` — merged earlier; change only through a contract amendment
- `SCS-Unity-Project/Assets/SCS/XREAL/Runtime/SCS.XREAL.asmdef` — task-05 owns it in this phase

## Implementation Steps

### Step 1: Walk the format and decide the open questions
Explain the directory layout from the contract, the one-session-directory rule (events always, sensor tracks when recording; a recording starts a new session), why the manifest is rewritten on close, why CSV for pose and indexes, and the `labels.csv` schema with its derived views (onsets, VAD reference, per-person windows, placement scoring). Alternative rejected: separate label files per consumer (ASR onsets, VAD sidecar, vision labels, placement sheet) — four formats drift apart and the owner would label the same session four times. Resolve the contract's Open Questions 2–4 with the owner (record in the Change Log). Leave D5 for step 6.

### Step 2: `SessionContext`, manifest model and JSON
Write `SessionContext` (id generation with an injected clock and random source, so tests are deterministic; session root under an injected base path; consent fields including `eval_session`; `SessionKind`; `EventsDirectory`; `SetModels`/`Models` (raises a `ModelsChanged` event that phase-4/task-08's writer turns into an `app/models` event; models are not in the event header); "session changed" event; begin/close). Write `SessionManifest` with `snake_case` keys and a minimal JSON writer/parser covering only the types the manifest uses (strings with escaping, numbers, booleans, flat objects, arrays of flat objects). Tests: round trip, escaping, unknown fields ignored, missing required fields fail with a clear message, `SessionContext` ids unique and directories created under the injected base. Alternative considered: Newtonsoft (dependency + license step) — keep as fallback.

### Step 3: Pose and frame tracks
Implement pose CSV writer/reader and the frame index + raw payload writer/reader (Y8 and I420 with strides normalized on write). Tests: exact timestamp round trip (no float formatting of `long`s), payload bytes identical, stride handling.

### Step 4: Audio track format and reader
Implement the PCM float32 little-endian payload with its index and the reader (the writer API exists for `audio-capture` `task-05-audio-recording-and-av-sync`). Tests with synthetic chunks, including chunks with `discontinuity` set (the flag round-trips).

### Step 5: `BackgroundSessionWriter`
Bounded queue, one writer thread, buffers returned to the pool after writing, drop counters per track, `Close()` flushes and rewrites the manifest. Tests: ordering preserved, drops counted when the queue is full (use a deliberately slow fake sink), clean close, and a simulated crash (no `Close`) that the reader recovers with `closedCleanly: false`.

> **Split point** (ROADMAP convention 16): the C# core (context, manifest, tracks, writer) is complete and tested here. The owner may stop, commit on the task branch and continue Step 6 in a new session.

### Step 6: Decide D5 with a measured write cost
Explain the candidates (raw I420, Y8 full, Y8 reduced resolution and/or rate, JPEG via `ImageConversion` on a worker-friendly path if possible). Build the dev-only `SessionWriteBenchmark` (its own build variant and `[RuntimeInitializeOnLoadMethod]` driver) that feeds synthetic frames at task-03's resolution and frame rate into the writer for an owner-set duration on the S25 and logs bytes/s, queue depth and drops. Record the results in `docs/measurements/session-write-{date}.md` (constraint-2 metadata), pick D5 with the owner, and update the contract and the roadmap decision table status via the owner (the roadmap is not edited by this block; note the decision in `status.md` and the overview Decisions table).

> **Split point**: D5 is decided and recorded. The remaining steps (reader rules, labels, Python tools, freeze) can continue in a new session on the same task branch.

### Step 6b: Reader extension rules and `labels.csv`
Make the reader skip unknown track names (with a log line) and fail loudly on a known name with an unknown format id. Implement `LabelsFile` (C#, the only C# label reader) and `scs_eval.sessions.labels` (Python, the only Python label reader) for both time bases, with validation (one speaker's intervals do not overlap; `end_ns > start_ns`; allowed `speaker` values). Tests in both languages on the same small fixture strings built in the test (no committed data files).

Then implement the M1 `pN`→track mapping once per language (`LabelsFile.MapSpeakersToTracks`, `scs_eval.sessions.labels.map_speakers_to_tracks`). Explain the rule (greatest confirmed overlap; ambiguous or empty → `unmapped`, never guessed) and why it lives here rather than in each consumer: `vision-face-tracking` `task-05-visual-speech-activity`, `captions-anchoring` `task-04-association-v1` and `m1-evaluation` `task-01-metrics-scripts` must agree, or their numbers are not comparable. **Owner decision before first use:** the default of the overlap margin constant (`SpeakerTrackOverlapMargin` / `SPEAKER_TRACK_OVERLAP_MARGIN`, a fraction of the interval); record it in `status.md` and the KB doc. Tests in both languages on the same synthetic cases: one confirmed track; no confirmed track; two tracks within the margin; two tracks clearly apart.

### Step 7: Python tools
`make_synthetic_session.py`: generates a session directory with a known pose trajectory, frames carrying an encoded frame counter (so replay order is checkable without a model), PCM with tones/chirps at known onsets, and `ground_truth.json`. The generator also writes a matching `labels.csv` (`p1` intervals for its tones) so label consumers can be tested without real recordings. `inspect_session.py`: validates against the contract and prints a summary (duration, rates, gaps, drops, label rows per speaker). `session_tracks.py`: adds a track entry to `manifest.json` safely (validates the path exists, refuses duplicates). All have a `--selftest`. Before adding any new Python dependency to `tools/eval/requirements.txt` (created by task-03; current versions looked up at execution time), add its dev-only `RESEARCH.md` row. Generated output goes to `artifacts/`.

### Step 8: Freeze and document
Freeze `session-format` with `manage-contracts` (consumers in this plan listed). Write `docs/ai-knowledge/architecture/session-format.md` (layout, session directory and `SessionContext` (incl. `EventsDirectory`, `SetModels`, how replay runs write `events/replay-NNN/`), the `pN`→track mapping and the chosen margin value, versioning and the track-extension rule, the `labels.csv` format and how to label a session by hand, where sessions live: the phone's app-specific storage (external `Android/data/<package>/files`, path recorded by task-03, readable with `adb pull`) and the dev drive's `recordings/` as the canonical Mac location, privacy rules, tools); link it from TECHNICAL_DESIGN; run `check-kb-index`.

## Testing

- [ ] EditMode tests in steps 2–5 — `tools/unity/run-tests.sh EditMode`, XML parsed (total > 0, failed = 0)
- [ ] Python checks (ROADMAP convention 15; reported as `pytest: N passed`, not a Unity rung): `tools/eval/.venv/bin/python -m pytest tools/eval/tests/test_sessions.py` passes; `make_synthetic_session.py --selftest`, `inspect_session.py --selftest`, `session_tracks.py --selftest` pass when run with `tools/eval/.venv/bin/python`; inspect validates a generated session including its `labels.csv`
- [ ] EditMode: unknown-track skip, known-track bad-format failure, `LabelsFile` with both time bases, `MapSpeakersToTracks` synthetic cases (same cases as the Python tests), `SessionContext` behaviour (consent and `eval_session` in the manifest, `EventsDirectory` default, `SetModels` round trip) `SetModels` raises `ModelsChanged` once per change (no event when the set is unchanged).
- [ ] Cross-language check: the C# reader reads a Python-generated synthetic session (a manual step via a small Editor menu or test runner filter, result recorded in `status.md`). Automated EditMode tests build their own sessions in C# so they never depend on generated files
- [ ] Rung 4 (D5 only): write benchmark ran on the S25; results recorded
- [ ] Existing tests still pass; `pre-commit-check` passes
- Test data: synthetic only

## Documentation / KB Updates

- [ ] `docs/ai-knowledge/architecture/session-format.md` (new); `check-kb-index`
- [ ] `docs/measurements/session-write-{date}.md` (new)
- [ ] TECHNICAL_DESIGN link; contract frozen
- [ ] `RESEARCH.md` dev-only rows for new Python packages

## Owner Review Checklist

- [ ] Timestamps are written as integers, never via float formatting
- [ ] The main thread never touches the disk in the writer path
- [ ] The manifest holds no personal data; consent fields are counts and flags only
- [ ] D5 was decided from the recorded write-cost results
- [ ] New Python packages have dev-only `RESEARCH.md` rows written before installation (soundfile's LGPL libsndfile noted)
- Questions you should be able to answer:
  - What happens to a session if the app is killed mid-recording, and how does the reader cope?
  - Why can the JPEG option not live in `SCS.Core`?
  - What do `schema_version` and the per-track `format` ids protect you from?
  - How does the synthetic session let a test check replay order without any vision model?
  - Why does one `labels.csv` serve ASR latency, VAD, visual activity and placement scoring, and what does `time_base` change?
  - Why does starting a recording begin a new session directory?
  - Why is the `pN`→track mapping implemented once in this block, and what happens to an interval where two tracks overlap it about equally?

## Completion Criteria

- [ ] Writer, reader and tracks implemented with passing EditMode tests (parsed XML)
- [ ] Python generator and inspector work with selftests
- [ ] D5 decided from a recorded on-device write-cost measurement
- [ ] `session-format` contract frozen; KB doc written and indexed
- [ ] Changes committed on `task/timebase-replay/phase-3/task-04-session-format` (owner approved)
- [ ] `status.md` updated

## Kill Criteria
- If even the smallest D5 candidate (Y8 at reduced resolution and rate) drops frames or grows the queue without bound in the write benchmark, stop and apply the plan's second kill criterion before task-07.

## Risks, Open Questions, Decisions Needed

- Storage speed of the app-specific (external) storage on the S25 is unmeasured — step 6 measures it.
- Hand-written JSON parser bugs — keep the manifest flat and test it; fall back to Newtonsoft with a license record if it grows.
- Owner decision needed: D5 (step 6), contract open questions (step 1).
