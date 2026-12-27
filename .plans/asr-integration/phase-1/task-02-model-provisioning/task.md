# Task: Offline model and native-artifact provisioning

**Plan**: Streaming ASR in the app on the capture timebase (asr-integration)
**Phase**: 1
**Task ID (phase-local)**: task-02
**Task Path**: phase-1/task-02-model-provisioning
**Depends On**: None within this plan; `asr-benchmark` `phase-4/task-06-engine-decision` (D6) merged
**Issue**: none
**Milestone**: [M1 One speaker, quiet room](../../../ROADMAP.md#1-product-goal-and-milestones)
**Verification rung required**: 1 (compile) and 4 (device log of first-run copy and version check)
**Revisit before executing**: ⚠ after `asr-benchmark` `phase-4/task-06-engine-decision` (engine/model choice, D6), and check whether `vision-face-tracking` `task-02-face-landmarker-bridge` already created `tools/models/` and `ModelProvisioner` (ROADMAP convention 6: create if absent, else extend)

What may change after D6:
- The model file set: sherpa-onnx streaming Zipformer has `encoder`, `decoder`, `joiner` ONNX files plus `tokens.txt` (INT8 or FP32 variant per D6); Moonshine streaming has its own model files per its API reference
- Download URLs (sherpa-onnx models are published as GitHub release assets of `k2-fsa/sherpa-onnx`; Moonshine models per its docs)
- Licenses: sherpa-onnx English LibriSpeech Zipformer models Apache-2.0 (avoid the 2023-06-21 GigaSpeech variant and the "kroko" model, per the research digest); Moonshine English and streaming models MIT. Re-verify at execution
- Native artifacts: the sherpa-onnx 2.0.4 Android AAR is published as a GitHub release asset, not on a Maven repository (checked 2026-12-24), so this task fetches it like a model; Moonshine's Android library is on Maven Central (`ai.moonshine:moonshine-voice` 0.1.6), so it needs no fetch, only a license record. The macOS arm64 desktop library for the Editor backend (phase-2/task-05) is fetched here too when the chosen engine publishes one. For sherpa-onnx, the **first candidates** for the C API library are the v2.0.4 GitHub release assets `sherpa-onnx-v2.0.4-osx-arm64-shared-lib.tar.bz2` and `sherpa-onnx-v2.0.4-osx-arm64-shared.tar.bz2` (shared C/C++ libraries; asset names listed by the GitHub releases API, checked 2026-12-24); the NuGet runtime package `org.k2fsa.sherpa.onnx.runtime.osx-arm64` (2.0.4 on nuget.org) is the second candidate; the release asset `sherpa-onnx-native-lib-osx-aarch64-2.0.4.jar` is the Java/JNI natives bundle, and whether it exposes the C API symbols task-05 needs is **unverified**. This task checks the candidate artifact's exported symbols (`nm -gU`) for the C API entry points before adding a manifest entry, and records in `RESEARCH.md` and `tools/models/README.md` which artifact actually provides the C API

## Objective

Make the chosen model, and any engine binaries that are not on a Maven repository, available offline, reproducibly and verifiably, through the one shared fetch tool of ROADMAP convention 6. `tools/models/fetch-models.sh` reads `tools/models/models.manifest.json` (URL, SHA-256, size, license, kind, destination per artifact), downloads into a cache, verifies, and installs into gitignored destinations together with each artifact's license file. At runtime a generic `ModelProvisioner` copies a model from StreamingAssets to `persistentDataPath` once, with a version check, so the engine can open it as a normal file. This task also records every D6 artifact's license in `RESEARCH.md` before anything is fetched or added, so the phase-2 tasks add dependencies that are already recorded (convention 9).

## Why it matters

The app must work with no network (AGENTS.md constraint 1), so the model ships inside the APK. Model weights are never committed (constraint 4/11), so every developer machine needs the same exact files, which the checksums guarantee. Engines load models from file paths, and on Android StreamingAssets are not files but entries inside the compressed APK, hence the copy.

## Concepts you will learn

- **StreamingAssets on Android.** Unity copies `Assets/StreamingAssets/` into the build verbatim. On Android those files sit inside the APK (a zip), so `File.Open` cannot read them; they must be read through `UnityWebRequest` and written to a real directory. Links: [Unity Manual: Streaming Assets](https://docs.unity3d.com/6000.0/Documentation/Manual/StreamingAssets.html), [Application.streamingAssetsPath](https://docs.unity3d.com/6000.0/Documentation/ScriptReference/Application-streamingAssetsPath.html), [UnityWebRequest](https://docs.unity3d.com/6000.0/Documentation/ScriptReference/Networking.UnityWebRequest.html).
- **persistentDataPath.** A per-app writable directory that survives app updates. The copy is done once and re-done only when the model version changes. Link: [Application.persistentDataPath](https://docs.unity3d.com/6000.0/Documentation/ScriptReference/Application-persistentDataPath.html).
- **Content pinning with checksums.** A manifest lists each file's URL and SHA-256 digest. The script refuses any file whose digest differs, so "the model" means exactly one set of bytes, which every measurement can name (constraint 2). Link: [sherpa-onnx streaming Zipformer models](https://k2-fsa.github.io/sherpa/onnx/pretrained_models/online-transducer/zipformer-transducer-models.html).
- **Gitignored binaries and Unity `.meta` files.** Unity creates a `.meta` file for every asset it imports, including a fetched AAR or desktop library. Because the binary itself is never committed (constraint 11), its `.meta` must not be committed either (an orphan `.meta` violates constraint 6), so the ignore rule covers both. Link: [Unity Manual: asset metadata](https://docs.unity3d.com/6000.0/Documentation/Manual/AssetMetadata.html).
- **Model licenses are separate from code licenses.** Weights carry their own terms (Apache-2.0, MIT, CC-BY, non-commercial). SCS records them before use and avoids non-commercial or unclear terms (constraint 4). Link: [Moonshine README (license section)](https://github.com/moonshine-ai/moonshine).

## Context

- Gitignore already covers `/SCS-Unity-Project/Assets/StreamingAssets/Models/` (checked 2026-12-24), but **not** the `.meta` files Unity generates for it: `Assets/StreamingAssets/Models.meta` and, when `StreamingAssets/` holds nothing committed, `Assets/StreamingAssets.meta`. Decision (this task): while no committed file lives in `StreamingAssets/` (foundations keeps build info in a generated `Resources` asset, not StreamingAssets), the whole folder exists only locally, so both `.meta` files are ignored too; committing an empty folder's `.meta` would break constraint 6 (no empty folders). A later block that commits a real file into `StreamingAssets/` removes the `StreamingAssets.meta` ignore rule and commits that `.meta` with its file. The dev-drive layout in DEV_SETUP section 3 has a `models/` folder outside git.
- `ScsBuild` (`foundations` `phase-1/task-02-build-and-deploy`) builds the APK; models in StreamingAssets are included automatically. Record the APK size delta.
- RESEARCH.md "Software stack options" holds license rows; add or update the rows for every D6 artifact (model, engine library: Maven dependency, release AAR, desktop library) before downloading or adding it. This task owns `RESEARCH.md` in this plan's phases 1–2, so tasks 03 and 05 never edit it.
- `vision-face-tracking` `task-02-face-landmarker-bridge` registers its Face Landmarker model in the same manifest. Whichever plan runs first creates the tool to the convention-6 spec; the other extends it (adds manifest entries, never a second script). Keep the manifest schema generic (no ASR-specific fields) so it serves both.
- Session info: `foundations` `phase-2/task-04-logging-and-session-info` provides the log facade (`ScsLog`) and session info collector; the manifest entry id and SHA of every loaded model should appear in session info so every measurement names the model.
- Never commit model files, archives or extracted weights (AGENTS.md constraint 11).

## Before You Start

- [ ] Every task in `Depends On` is `complete` or `adapted` with review `passed` or `waived` on the plan branch (merged)
- [ ] This task's `status.md` is not already `in-progress` or `complete`
- [ ] D6 recorded: exact engine, model name, precision variant
- [ ] Re-check each D6 artifact's current release, URL and license at execution time (model files; engine library from Maven or release AAR; macOS desktop library if published); record name, version, license, source URL, check date and GPL-3.0 compatibility in `RESEARCH.md` first
- [ ] If `tools/models/` already exists (vision ran first), read it and extend it instead of creating it
- [ ] Read ROADMAP section 7 (execution gates) and DEV_SETUP section 3 (dev drive layout)

## Scope

### In
- `tools/models/models.manifest.json`: one entry per artifact with `id`, `kind` (`model` | `android-aar` | `editor-native-lib`), `version`, files (URL, SHA-256, size), `license_id`, `license_url`, `dest` (repo-relative install directory). Keys follow ROADMAP convention 4 (`snake_case`)
- `tools/models/fetch-models.sh` (POSIX sh; `--only <id>` and `--kind <kind>` filters; downloads to a cache dir, verifies, extracts, installs into `dest` with `LICENSE` and, for models, a `model.json` stamp). Destinations: models → `SCS-Unity-Project/Assets/StreamingAssets/Models/{id}/`; a release AAR → a gitignored folder chosen in phase-2/task-03 (provisional `SCS-Unity-Project/Assets/Plugins/Android/ThirdParty/`); the Editor desktop library → `SCS-Unity-Project/Assets/Plugins/Editor/AsrNative/`; on macOS the script clears the quarantine attribute on files it verified
- `SCS-Unity-Project/Assets/SCS/Runtime/Models/ModelProvisioner.cs` (generic: first-run copy StreamingAssets → `persistentDataPath/models/{id}/` for any model id, with a version/SHA stamp check; Editor path reads directly)
- RESEARCH.md license rows for all D6 artifacts (including which artifact provides the macOS C API, after the symbol check); `.gitignore` rules for the download cache, every non-model destination, `Assets/StreamingAssets/Models.meta` and `Assets/StreamingAssets.meta`, each covering the binaries **and** their `.meta` files

### Out
- Loading the model into an engine (task-03, task-05)
- Model download inside the app (never: the app is offline)
- Quantizing or converting models (the NPU track)

## File Ownership

| File | Action | Notes |
|------|--------|-------|
| `tools/models/models.manifest.json` | create (or modify if vision created it) | Pinned artifacts and digests |
| `tools/models/fetch-models.sh` | create (or modify) | Download, verify, install |
| `tools/models/README.md` | create (or modify) | Usage, kinds, destinations, license handling |
| `SCS-Unity-Project/Assets/SCS/Runtime/Models/ModelProvisioner.cs` | create (or modify) | Generic first-run copy with version check |
| `SCS-Unity-Project/Assets/SCS/Core/Models/ModelStamp.cs` | create | Engine-free stamp parsing and comparison (testable in EditMode) |
| `SCS-Unity-Project/Assets/SCS/Runtime/Models/ModelProvisioningDevDriver.cs` | create | Dev-only `[RuntimeInitializeOnLoadMethod]` driver (compiled only with `DEVELOPMENT_BUILD`, ROADMAP convention 7) that provisions every model found in StreamingAssets at startup, so the first-run copy can be checked on device before any engine exists; idempotent, so later harnesses that also call `ModelProvisioner` are unaffected |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Models/ModelStampTests.cs` | create | Stamp parsing and comparison (pure logic); separate folder so the phase-1 sibling owns `Tests/EditMode/Speech/` and its folder `.meta` |
| `RESEARCH.md` | modify | License rows for every D6 artifact (model, engine library, desktop library) |
| `.gitignore` | modify | Download cache; release-AAR and Editor-native destinations, including `*.meta` beside them; `Assets/StreamingAssets/Models.meta` and `Assets/StreamingAssets.meta` (see Context) |
| `DEV_SETUP.md` | modify | One line pointing to `tools/models/fetch-models.sh` |

No `.asmdef` changes: `SCS.Runtime` already references `SCS.Core`, and `SCS.Tests.EditMode` references `SCS.Core` (`foundations` `phase-1/task-01-test-infrastructure`).

### Do NOT Modify

- `SCS-Unity-Project/Assets/SCS/Core/Speech/**`, `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Speech/**` — owned by phase-1/task-01-recognizer-interface
- Model files themselves in git (never committed)

## Implementation Steps

### Step 1: Explain the problem
Show why the engine needs a file path and why Android StreamingAssets are not files. Compare alternatives: (a) copy on first run (chosen: simple, one-time cost, works with every engine); (b) Android asset loading through the engine's `AssetManager` API (sherpa-onnx's Android API can read assets directly, but it ties the bridge to Android assets and breaks the Editor path); (c) Play Asset Delivery (rejected: needs Play distribution, not offline-sideload friendly).

### Step 2: Manifest
Record every D6 artifact's license in `RESEARCH.md` first (show the rows). Then write `models.manifest.json` for the D6 model and, where applicable, the release AAR and the macOS desktop library: files, URLs, SHA-256 (computed by downloading once and hashing with `shasum -a 256`, recorded with the date), sizes, license, kind, destination. Show it and explain each field, and why one generic manifest serves ASR and vision models alike.

### Step 3: Fetch script
Write `fetch-models.sh`: dependency checks (`curl`, `shasum`, `tar`/`unzip`), idempotent cache, verification failure exits non-zero and deletes the bad file, install into each entry's `dest` with `LICENSE` (and `model.json` for models: id, version, combined digest), `--only`/`--kind` filters. Add the `.gitignore` rules and prove them with `git check-ignore -v` on an installed binary and its `.meta`, on `Assets/StreamingAssets/Models.meta` and on `Assets/StreamingAssets.meta` (after a Unity import has created them). Show a run, then a negative test (corrupt one cached byte, re-run, must fail).

### Step 4: Runtime provisioner
Write `ModelProvisioner`: on device, compare the stamp in `persistentDataPath` with the APK's `model.json`; if missing or different, copy each file via `UnityWebRequest` to a temp name, then rename atomically, then write the stamp last. Use a coroutine or async load off the frame's critical path, logged with `ScsLog` (no model contents logged). In the Editor, point directly at `Assets/StreamingAssets/Models/`. Explain why the stamp is written last (a crash mid-copy must not look complete). Add `ModelProvisioningDevDriver` (dev builds only) so the copy runs on device at startup; the permanent call site is the composition root (`captions-anchoring` `task-05-m1-pipeline-wiring`), not this driver.

### Step 5: Tests and device check
EditMode test for `ModelStamp` (in `SCS.Core`, so it is testable without Unity APIs; `ModelProvisioner` in `SCS.Runtime` only does I/O). Build and deploy (foundations scripts; ask before `adb install`). On device: first launch logs "copied N files, stamp …", second launch logs "model up to date". Record the APK size before/after (in status.md Artifacts; it is a size, not a performance measurement).

## Testing

- [ ] `fetch-models.sh` verifies all digests; negative test fails as expected → overview Verification Strategy line 2
- [ ] EditMode `ModelStampTests` pass (XML parsed)
- [ ] Rung 4: logcat shows the first-run copy, then "up to date" on relaunch
- [ ] `git status` shows no model or binary files (nor their `.meta`) staged; `git check-ignore -v` confirms the install, cache, AAR and desktop-library paths and their `.meta` files, `Assets/StreamingAssets/Models.meta` and `Assets/StreamingAssets.meta` are ignored
- [ ] Desktop C API artifact: `nm -gU` output (or equivalent) shows the C API entry points task-05 binds; the artifact that provides them is the one in the manifest and `RESEARCH.md`
- [ ] `pre-commit-check` passes
- Test data: the public model files only

## Documentation / KB Updates

- [ ] `tools/models/README.md` written
- [ ] RESEARCH.md license row added before download
- [ ] DEV_SETUP: add one line pointing to `tools/models/fetch-models.sh` in the setup steps
- [ ] If KB files change, run `check-kb-index`

## Owner Review Checklist

- [ ] Manifest digests match a fresh download; the schema has nothing ASR-specific
- [ ] Every D6 artifact's license row was in `RESEARCH.md` before it was fetched
- [ ] Script fails loudly on mismatch and never installs a bad file
- [ ] Provisioner writes the stamp last and handles an interrupted copy
- [ ] No model bytes in git; license file installed beside the model

Questions you should be able to answer:
1. Why can't the engine read the model directly from StreamingAssets on Android?
2. What does the SHA-256 manifest buy us for measurements and for licensing?
3. What happens if the app is killed halfway through the first-run copy?
4. Which license covers the chosen model and the engine library, and where is that recorded?
5. Why must a fetched binary's `.meta` file be ignored along with it, and why is `StreamingAssets.meta` ignored while nothing committed lives in that folder?

## Completion Criteria

- [ ] A clean machine with the dev drive can run `fetch-models.sh` and get byte-identical models
- [ ] The device copies the model once and reports it up to date afterwards
- [ ] Licenses for every D6 artifact recorded in RESEARCH.md before fetching; license files installed beside each artifact
- [ ] Documentation / KB updates done or explicitly not needed
- [ ] Changes committed on `task/asr-integration/phase-1/task-02-model-provisioning` (owner OK before commit)
- [ ] `status.md` updated

### Kill Criteria
- The chosen model's license turns out to be non-commercial, unclear or GPL-incompatible at execution time → stop; owner decision (constraint 4), possibly revisit D6.

## Risks, Open Questions, Decisions Needed

- Risk: upstream re-publishes a model file under the same URL → digest mismatch flags it; update the manifest deliberately.
- Risk: first-run copy is slow for large models → measure and log the duration once; run it before the XREAL session needs the model.
- Open: install into StreamingAssets inside the repo tree vs a symlink to the dev drive. Provisional: copy into the gitignored StreamingAssets/Models (symlinks can confuse Unity import).
- Open: exact destination of a release AAR (it depends on how phase-2/task-03 wires the engine into the Gradle build). Provisional: a gitignored `Assets/Plugins/Android/ThirdParty/` folder; task-03 may only change the manifest entry's `dest` if its spike proves another location necessary, recorded as an adaptation and coordinated with the owner (task-02 is merged by then).
- Decision needed first: D6.
