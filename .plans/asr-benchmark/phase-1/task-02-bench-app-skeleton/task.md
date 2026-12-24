# Task: Standalone Android benchmark app with a null adapter

**Plan**: Streaming offline ASR benchmark on the S25 CPU (asr-benchmark)
**Phase**: 1
**Task ID (phase-local)**: task-02
**Task Path**: phase-1/task-02-bench-app-skeleton
**Depends On**: None (within the plan); `foundations` merged (device scripts, wireless adb workflow)
**Issue**: none
**Milestone**: [M1 One speaker, quiet room](../../../ROADMAP.md#1-product-goal-and-milestones)
**Verification rung required**: rung-4-equivalent evidence for the standalone bench app (ROADMAP convention 15): it installs over wireless adb, runs on the S25, and its results are pulled and checked; no Unity rung is claimed
**Revisit before executing**: ⚠ the candidate model list and versions (re-check at execution; the license records in Step 0 must match what phase 2 will fetch)

## Objective

Record the licenses of the bench app's build tooling and of every engine artifact and model phase 2 will fetch in `RESEARCH.md` (AGENTS.md constraint 4, ROADMAP convention 9), then create a small Kotlin Android app in `tools/asr-bench/android/` that feeds WAV files from app-specific storage through an `AsrEngine` adapter interface at real-time pace or at maximum speed, timestamps every partial/final event, samples thermal status and memory, and writes JSONL results; plus `tools/asr-bench/run-bench.sh` to push inputs, start a run and pull results, and `tools/asr-bench/fetch-bench-models.sh` to fetch engine artifacts from per-engine manifests. A null/echo adapter validates the harness.

## Why it matters

Engines must be compared on the real phone without Unity in the way: an IL2CPP build per change is slow, and Unity's render loop and GC would blur which costs belong to the engine. This app isolates the engine. The full in-app load test (camera + vision + stereo render + ASR) is `asr-integration` `phase-3/task-06-device-load-test`; this app is the controlled baseline it is compared against.

## Concepts you will learn

- **An Android app outside Unity**: a Gradle project with one module, a manifest, an `Activity` (or a foreground-less run driven by intent extras), and Kotlin code. Building with the Gradle wrapper makes the build reproducible; Android Studio from DEV_SETUP opens it.
  - https://developer.android.com/build
  - https://docs.gradle.org/current/userguide/gradle_wrapper.html
- **App-specific storage and adb**: files pushed to the app's external files directory (`/sdcard/Android/data/<package>/files/`) need no storage permission; `adb push`/`adb pull` move inputs and results; `adb shell am start -n <pkg>/<activity> --es key value` starts the run with parameters.
  - https://developer.android.com/training/data-storage/app-specific
  - https://developer.android.com/tools/adb
- **Clocks for measurement**: `SystemClock.elapsedRealtimeNanos()` (CLOCK_BOOTTIME) is monotonic and keeps counting in deep sleep — the same clock SCS uses as its timebase (ROADMAP section 2). Wall-clock time can jump and is never used for intervals.
  - https://developer.android.com/reference/android/os/SystemClock
- **Real-time pacing vs max speed**: real-time pacing feeds audio chunks only as fast as they would arrive from a microphone, which is what latency depends on; max-speed feeding measures throughput (RTF). Both are needed and are separate runs.
- **Thermal and memory APIs**: `PowerManager.getCurrentThermalStatus()` (API 29) returns levels from NONE to SHUTDOWN; `getThermalHeadroom(seconds)` (API 30) forecasts how close the device is to throttling. `Debug.getPss()` / `Debug.MemoryInfo` report memory use.
  - https://developer.android.com/reference/android/os/PowerManager
  - https://developer.android.com/games/optimize/adpf/thermal
  - https://developer.android.com/reference/android/os/Debug

## Context

- Benchmark input: 16 kHz mono WAV prepared by task-01's `prepare_corpus.py`; the JSONL event schema is defined in task-01 Step 3 (snake_case, integer nanoseconds: an `utt_start` record `{kind, utt_id, t_wall_ns}` when real-time playback of an utterance begins, events `{utt_id, kind, text, t_audio_ns, t_wall_ns}`, plus run-level records). Implement against the schema written in task-01's task.md. This task's own checks are self-contained (`check_results.py`, standard library only) and do not import `scs_eval`, so the two phase-1 tasks stay independent.
- Device facts: S25 on Android 17, wireless adb (`docs/ai-knowledge/development/device-debugging.md`); `adb install` requires the owner's OK each time (AGENTS.md constraint 12). Keep the screen on during runs (`FLAG_KEEP_SCREEN_ON`); Samsung battery management may kill background work.
- Privacy: the bench app never records audio; it only reads pushed files. Results contain recognized text of corpus utterances — consenting/scripted or licensed material only; result files with transcripts stay outside git, only summaries are committed.
- Use Android Studio and its SDK from DEV_SETUP (never Unity's bundled SDK for this project). Look up the current AGP/Kotlin/Gradle versions that Android Studio proposes at execution and record them.
- Engines are added as separate adapters (task-03, task-04), ideally as separate Gradle product flavors, because each bundles its own native libraries.
- Licenses before dependencies: this task owns `RESEARCH.md` in phase 1 (ROADMAP convention 10). It records the bench app's own build tooling (Gradle wrapper, Android Gradle Plugin, Kotlin standard library; no AndroidX or other libraries are used) before creating the project, and **all** phase-2 candidates before phase 2 starts, so tasks 03 and 04 (same phase) never edit it. All rows are marked dev-only (the bench app never ships). Candidates as of 2026-12-24: sherpa-onnx v2.0.4 release AAR (`sherpa-onnx-2.0.4.aar`; the static-ORT variant `sherpa-onnx-static-link-onnxruntime-2.0.4.aar`), Apache-2.0; English streaming Zipformer models `sherpa-onnx-streaming-zipformer-en-2023-06-26`, `…-en-2023-02-21`, the 20M English model (exact name from the model page) — each per its model card; excluded: `…-en-2023-06-21` (unverified GigaSpeech terms) and "kroko" models (license "other"); Moonshine `ai.moonshine:moonshine-voice` 0.1.6 (Maven Central), MIT code, English Tiny/Small/Medium streaming models MIT (non-English models non-commercial: excluded); Silero VAD v6.3 (MIT) if task-03 compares endpointing with VAD; Vosk only if the owner wants the optional baseline (GitHub release v0.3.50 vs RESEARCH.md's Maven 0.3.75: re-check).
- One fetch tool for the bench app (ROADMAP convention 6): `tools/asr-bench/fetch-bench-models.sh` reads per-engine manifests `tools/asr-bench/models/{engine}.manifest.json` (snake_case: `name`, `version`, `url`, `sha256`, `license`, `dest`); task-03 and task-04 each create only their own manifest. The app's model tool `tools/models/fetch-models.sh` (created by `asr-integration`) is separate.

## Before You Start

- [ ] Every task in `Depends On` is `complete` or `adapted` with review `passed` or `waived` on the plan branch (merged)
- [ ] This task's `status.md` is not already `in-progress` or `complete` (if it is, investigate first)
- [ ] Read ROADMAP section 7 (learning-mode gates)
- [ ] Read `docs/ai-knowledge/development/device-debugging.md` (pairing, logcat, install rules)
- [ ] Phone reachable: `adb devices -l`

## Scope

**In**: license records in `RESEARCH.md` for the bench app's build tooling and every phase-2 artifact (Step 0); Gradle project (wrapper committed: the wrapper jar is a small binary, mention it in the PR), `AsrEngine` interface, WAV reader, real-time/max-speed feeder, event recorder, thermal/memory sampler, JSONL writer, run summary record (device fingerprint, app version, engine id, config), null/echo adapter, `run-bench.sh` with `--models-dir` and `--config`, `fetch-bench-models.sh`, `check_results.py`, README section.

**Out**: real engines (task-03/04); audio capture from a microphone; any UI beyond a status text; Unity.

## File Ownership

| File | Action | Notes |
|------|--------|-------|
| `tools/asr-bench/android/settings.gradle.kts`, `build.gradle.kts`, `gradle.properties` | create | Single app module |
| `tools/asr-bench/android/gradlew`, `gradlew.bat`, `gradle/wrapper/*` | create | Gradle wrapper (small jar) |
| `tools/asr-bench/android/app/build.gradle.kts` | create | Declares flavors `nullEngine`, `sherpa`, `moonshine` and applies per-engine files below, so phase-2 tasks never edit this file |
| `tools/asr-bench/android/app/sherpa.gradle.kts`, `app/moonshine.gradle.kts` | create | Empty stubs (comment only); task-03 / task-04 fill their own file |
| `tools/asr-bench/android/app/src/main/AndroidManifest.xml` | create | No INTERNET permission needed |
| `tools/asr-bench/android/app/src/main/java/.../AsrEngine.kt` | create | Adapter interface |
| `tools/asr-bench/android/app/src/main/java/.../WavReader.kt` | create | PCM16 mono 16 kHz |
| `tools/asr-bench/android/app/src/main/java/.../Feeder.kt` | create | Real-time and max-speed modes |
| `tools/asr-bench/android/app/src/main/java/.../ResultWriter.kt` | create | JSONL |
| `tools/asr-bench/android/app/src/main/java/.../DeviceSampler.kt` | create | Thermal status/headroom, PSS |
| `tools/asr-bench/android/app/src/main/java/.../BenchActivity.kt` | create | Reads intent extras, runs on a background thread |
| `tools/asr-bench/android/app/src/nullEngine/java/.../NullEngine.kt` | create | Echo adapter |
| `RESEARCH.md` | modify | Stack-table rows (marked dev-only) for the bench app's build tooling and every phase-2 artifact and model (name, version, license, source URL, training-data note, check date, GPL-3.0 compatibility), written before anything is added |
| `tools/asr-bench/check_results.py` | create | Standard-library-only validator for pulled JSONL: record kinds present, `t_wall_ns` monotonic per utterance, wall duration vs audio duration in real-time mode reported (not asserted against an invented tolerance) |
| `tools/asr-bench/run-bench.sh` | create | `run-bench.sh --corpus <dir> --flavor <engine> --mode realtime|maxspeed [--models-dir <dir>] [--config <file>]`: `mkdir -p` of the app's external files dir on the device, push / start / wait / pull |
| `tools/asr-bench/fetch-bench-models.sh` | create | Reads `tools/asr-bench/models/{engine}.manifest.json`, downloads to the gitignored models dir, verifies SHA-256, refuses entries whose license is not recorded in RESEARCH.md |
| `tools/asr-bench/android/README.md` | create | "Running on the phone": build, install, run, results, cool-down stub |
| `tools/asr-bench/android/.gitignore` | create | Gradle `build/` dirs, local files, and `app/libs/*.aar` (engine AARs are fetched, never committed); root `.gitignore` is owned by task-01 in this phase |

### Do NOT Modify

- `tools/eval/**`, `tools/asr-bench/corpus/**`, `tools/asr-bench/scripts/**`, `tools/asr-bench/prepare_corpus.py` — owned by phase-1/task-01-corpus-and-metrics (same phase)
- `tools/asr-bench/models/*.manifest.json` — created by phase-2 tasks (one per engine)
- `tools/asr-bench/README.md`, `.gitignore` — owned by phase-1/task-01-corpus-and-metrics (same phase); link to `android/README.md` from it later (task-06 or a later edit)
- `SCS-Unity-Project/**`

## Implementation Steps

### Step 0: Licenses before anything is fetched
With the owner, record the bench app's build tooling first (Gradle wrapper and Android Gradle Plugin at the versions Android Studio proposes, Kotlin standard library; all Apache-2.0 per their projects, re-checked), then re-check the current sherpa-onnx release, its English streaming model list and model cards, and the Moonshine Maven artifact and model licenses (and Vosk only if the owner wants the baseline). Add one `RESEARCH.md` stack-table row per artifact and model: name, version, license, source URL, training-data note, check date (from `date`), GPL-3.0 compatibility; mark the excluded models and why. Explain why this happens before any code (AGENTS.md constraint 4; the demo APK will be distributed, ROADMAP D13) and why one task records both engines (two phase-2 tasks must not edit the same file). Alternative rejected: per-engine license files consolidated later (records would land after the fetch).

### Step 1: Why a separate app, and the project skeleton
Explain the isolation argument and what the in-app test adds later. Create the Gradle project with Android Studio's empty-activity template (no Compose needed), package `io.github.enscrypted.scs.asrbench`, minSdk 29, targetSdk as Android Studio proposes; commit the wrapper. Declare all three flavors now and apply `sherpa.gradle.kts` / `moonshine.gradle.kts` (empty stubs) from `app/build.gradle.kts`, so the two engine tasks in phase 2 can run in either order without touching the same file. Build with `./gradlew assembleNullEngineDebug`. Alternative rejected: an Android instrumentation test as the harness (more ceremony, harder to run long sessions).

### Step 2: Adapter interface and WAV reader
`AsrEngine` with `id`, `configure(config: Map<String,String>)`, `acceptPcm16(samples: ShortArray, count: Int, tAudioS: Double)`, `poll(): List<AsrEvent>`, `finishUtterance()`, `close()`; events carry kind, text, optional word times. Polling (not callbacks) mirrors how Unity will consume results. `WavReader` validates header (16 kHz, mono, PCM16) and fails loudly otherwise. Explain the WAV header fields.

### Step 3: Feeder and timestamps
Feeder splits audio into fixed chunks (configurable size), in real-time mode sleeps until each chunk's audio time has elapsed (based on `elapsedRealtimeNanos`, correcting for drift rather than sleeping a fixed amount), in max-speed mode feeds immediately. Every event is stamped with `t_wall_ns` and the audio time fed so far; in real-time mode the feeder also writes an `utt_start` record with the wall time at which each utterance's first sample is played, which is what task-01's wall-time latency is measured from. Explain drift-free pacing, and why latency is measured on wall time (processing delay only shows there).

### Step 4: Sampler, results and run summary
`DeviceSampler` samples thermal status, headroom and PSS on a timer into run-level JSONL records. `ResultWriter` writes one JSONL per run plus a summary record (Build fingerprint via `Build.FINGERPRINT`, app version, engine id and config, mode, chunk size, battery level, charging state). Keep the screen on. Explain why charging state matters for thermals.

### Step 5: Null adapter, `run-bench.sh` and `fetch-bench-models.sh`
Null adapter emits a partial after each chunk and a final at utterance end, echoing chunk counts. `run-bench.sh --corpus <dir> --flavor <engine> --mode <mode> [--models-dir <dir>] [--config <file>]`: checks `adb devices`, `adb shell mkdir -p` the app's external files directory (`adb push` needs it to exist; it is normally created when the app first runs), pushes the corpus and, when given, the models directory and the config file, asks before install, starts via `am start` with extras (config path, mode), waits for a done marker file, pulls results into `artifacts/asr-bench/<run-id>/` (`artifacts/` is already gitignored). Then check the pulled files with `tools/eval/.venv/bin/python tools/asr-bench/check_results.py artifacts/asr-bench/<run-id>/` (no `scs_eval` import; the full report comes once task-01 has merged, in phase 2). `fetch-bench-models.sh <engine>` reads that engine's manifest, downloads, verifies SHA-256 and refuses an entry whose name is missing from RESEARCH.md; test it with a tiny local manifest pointing at a file served from a temp dir.

## Testing

- [ ] Kotlin unit tests (JVM, `./gradlew testNullEngineDebugUnitTest`) for WavReader header parsing and Feeder pacing math (with a fake clock)
- [ ] Device run (rung-4-equivalent for the bench app): null adapter over a few corpus files in real-time mode: `check_results.py` reports wall duration vs audio duration (report the measured difference, do not assert a tolerance you made up), events monotonic, `utt_start` records present
- [ ] Max-speed run completes and reports RTF for the null adapter (a harness overhead baseline)
- [ ] `run-bench.sh` with `--models-dir` and `--config` pushes both (checked with `adb shell ls` on the app directory); `fetch-bench-models.sh` verifies a checksum and fails on a wrong one
- [ ] `check_results.py --selftest` passes on synthetic good and bad JSONL (Python, standard library; report the result separately from the device run)
- [ ] RESEARCH.md rows exist for the build tooling and every artifact listed in Context (reviewer check; licensing is a risk area)
- [ ] `pre-commit-check` passes; no APKs or results committed

## Documentation / KB Updates

- [ ] `tools/asr-bench/android/README.md` (commands, where results land, cool-down protocol stub for task-05)
- [ ] `RESEARCH.md` stack-table rows (Step 0)
- [ ] No KB doc yet (task-06 writes `asr-engine.md`); write "No KB update required" in status if unchanged

## Owner Review Checklist

- [ ] The app requests no permissions it does not need (`aapt2 dump permissions` output in the review)
- [ ] The build tooling and every phase-2 artifact and model have RESEARCH.md rows with license, check date and "dev-only", written before anything is added or fetched
- [ ] Pacing code uses the monotonic clock only
- [ ] The adapter interface is small enough that both real engines fit it
- [ ] Questions you should be able to answer: Why benchmark outside Unity first? What is the difference between real-time and max-speed runs, and which metric comes from each? Why `elapsedRealtimeNanos` and not `System.currentTimeMillis`? What does thermal headroom predict?

## Completion Criteria

- [ ] RESEARCH.md license rows for the build tooling and all phase-2 candidates committed
- [ ] App builds with the wrapper; unit tests pass
- [ ] Null-adapter real-time and max-speed runs on the S25, pulled and checked by `check_results.py`
- [ ] `run-bench.sh` (incl. `--models-dir`, `--config`) and `fetch-bench-models.sh` work end to end (install step asked for)
- [ ] Documentation / KB updates done or explicitly not needed
- [ ] Changes committed on `task/asr-benchmark/phase-1/task-02-bench-app-skeleton`
- [ ] `status.md` updated

## Kill Criteria

None at block level.

## Risks, Open Questions, Decisions Needed

- Risk: Android 17 background restrictions stop a long run when the screen turns off — keep the activity in the foreground with the screen on; record any kill in the run summary.
- Open: launch via `am start` from adb is a settings-free action but starts an app — provisional: allowed after the owner OKs the install for this app; ask once per session.
- Risk: the Gradle wrapper jar is a binary — it is small and standard; mention it explicitly in the commit/PR so the owner can object.
