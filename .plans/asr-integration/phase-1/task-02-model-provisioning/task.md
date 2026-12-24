# Task: Offline model provisioning

**Plan**: Streaming ASR in the app on the capture timebase (asr-integration)
**Phase**: 1
**Task ID (phase-local)**: task-02
**Task Path**: phase-1/task-02-model-provisioning
**Depends On**: None within this plan; `asr-benchmark` task-06 (D6) merged
**Issue**: none
**Milestone**: [M1 One speaker, quiet room](../../../ROADMAP.md#1-product-goal-and-milestones)
**Verification rung required**: 1 (compile) and 4 (device log of first-run copy and version check)
**Revisit before executing**: ⚠ after `asr-benchmark` task-06 (engine/model choice, D6)

What may change after D6:
- The model file set: sherpa-onnx streaming Zipformer has `encoder`, `decoder`, `joiner` ONNX files plus `tokens.txt` (INT8 or FP32 variant per D6); Moonshine streaming has its own model files per its API reference
- Download URLs (sherpa-onnx models are published as GitHub release assets of `k2-fsa/sherpa-onnx`; Moonshine models per its docs)
- Licenses: sherpa-onnx English LibriSpeech Zipformer models Apache-2.0 (avoid the 2023-06-21 GigaSpeech variant and the "kroko" model, per the research digest); Moonshine English and streaming models MIT. Re-verify at execution

## Objective

Make the chosen model available offline, reproducibly and verifiably. A Mac-side script downloads pinned files with SHA-256 checks into gitignored locations, together with the model's license file. At runtime the app copies the model from StreamingAssets to `persistentDataPath` once, with a version check, so the engine can open it as a normal file.

## Why it matters

The app must work with no network (AGENTS.md constraint 1), so the model ships inside the APK. Model weights are never committed (constraint 4/11), so every developer machine needs the same exact files, which the checksums guarantee. Engines load models from file paths, and on Android StreamingAssets are not files but entries inside the compressed APK, hence the copy.

## Concepts you will learn

- **StreamingAssets on Android.** Unity copies `Assets/StreamingAssets/` into the build verbatim. On Android those files sit inside the APK (a zip), so `File.Open` cannot read them; they must be read through `UnityWebRequest` and written to a real directory. Links: [Unity Manual: Streaming Assets](https://docs.unity3d.com/6000.0/Documentation/Manual/StreamingAssets.html), [Application.streamingAssetsPath](https://docs.unity3d.com/6000.0/Documentation/ScriptReference/Application-streamingAssetsPath.html), [UnityWebRequest](https://docs.unity3d.com/6000.0/Documentation/ScriptReference/Networking.UnityWebRequest.html).
- **persistentDataPath.** A per-app writable directory that survives app updates. The copy is done once and re-done only when the model version changes. Link: [Application.persistentDataPath](https://docs.unity3d.com/6000.0/Documentation/ScriptReference/Application-persistentDataPath.html).
- **Content pinning with checksums.** A manifest lists each file's URL and SHA-256 digest. The script refuses any file whose digest differs, so "the model" means exactly one set of bytes, which every measurement can name (constraint 2). Link: [sherpa-onnx streaming Zipformer models](https://k2-fsa.github.io/sherpa/onnx/pretrained_models/online-transducer/zipformer-transducer-models.html).
- **Model licenses are separate from code licenses.** Weights carry their own terms (Apache-2.0, MIT, CC-BY, non-commercial). SCS records them before use and avoids non-commercial or unclear terms (constraint 4). Link: [Moonshine README (license section)](https://github.com/moonshine-ai/moonshine).

## Context

- Gitignore already covers `/SCS-Unity-Project/Assets/StreamingAssets/Models/` (checked 2026-12-24). The dev-drive layout in DEV_SETUP section 3 has a `models/` folder outside git.
- `ScsBuild` (foundations task-02) builds the APK; models in StreamingAssets are included automatically. Record the APK size delta.
- `foundations` task-04 provides the log facade (`ScsLog`) and the session info collector; the manifest version and model SHA should appear in session info so every measurement names the model.
- RESEARCH.md "Software stack options" holds license rows; add or update the row for the chosen model before downloading it.
- Never commit model files, archives or extracted weights (AGENTS.md constraint 11).

## Before You Start

- [ ] Every task in `Depends On` is `complete` or `adapted` with review `passed` or `waived` on the plan branch (merged)
- [ ] This task's `status.md` is not already `in-progress` or `complete`
- [ ] D6 recorded: exact engine, model name, precision variant
- [ ] Re-check the model's current release, URL and license at execution time; record name, version, license, source URL and check date in `RESEARCH.md` first
- [ ] Read ROADMAP section 7 (execution gates) and DEV_SETUP section 3 (dev drive layout)

## Scope

### In
- `tools/models/models.manifest.json` (model id, engine, version, files with URL, SHA-256, size, license id, license URL)
- `tools/models/fetch-models.sh` (POSIX sh; downloads to a cache dir, verifies, extracts, installs into StreamingAssets/Models/{model-id}/ with `LICENSE` and a `model.json` stamp)
- `Assets/SCS/Runtime/Speech/ModelProvisioner.cs` (first-run copy StreamingAssets → `persistentDataPath/models/{model-id}/` with a version/sha stamp check; Editor path reads directly)
- RESEARCH.md license row; `.gitignore` check (add the download cache dir if not covered)

### Out
- Loading the model into an engine (task-03, task-05)
- Model download inside the app (never: the app is offline)
- Quantizing or converting models (the NPU track)

## File Ownership

| File | Action | Notes |
|------|--------|-------|
| `tools/models/models.manifest.json` | create | Pinned files and digests |
| `tools/models/fetch-models.sh` | create | Download, verify, install |
| `tools/models/README.md` | create | Usage, where files go, license handling |
| `SCS-Unity-Project/Assets/SCS/Runtime/Speech/ModelProvisioner.cs` | create | First-run copy with version check |
| `SCS-Unity-Project/Assets/SCS/Core/Models/ModelStamp.cs` | create | Engine-free stamp parsing and comparison (testable in EditMode) |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Models/ModelStampTests.cs` | create | Stamp parsing and comparison (pure logic); separate folder so the phase-1 sibling owns `Tests/EditMode/Speech/` and its folder `.meta` |
| `RESEARCH.md` | modify | Model license row |
| `.gitignore` | modify (only if needed) | Download cache dir |

### Do NOT Modify

- `Assets/SCS/Core/Speech/**`, `Assets/SCS/Tests/EditMode/Speech/FakeRecognizerTests.cs`, `RecognizerTypesTests.cs` — owned by phase-1/task-01-recognizer-interface
- Model files themselves in git (never committed)

## Implementation Steps

### Step 1: Explain the problem
Show why the engine needs a file path and why Android StreamingAssets are not files. Compare alternatives: (a) copy on first run (chosen: simple, one-time cost, works with every engine); (b) Android asset loading through the engine's `AssetManager` API (sherpa-onnx's Android API can read assets directly, but it ties the bridge to Android assets and breaks the Editor path); (c) Play Asset Delivery (rejected: needs Play distribution, not offline-sideload friendly).

### Step 2: Manifest
Write `models.manifest.json` for the D6 model: files, URLs, SHA-256 (computed by downloading once and hashing with `shasum -a 256`, recorded with the date), sizes, license. Show it and explain each field.

### Step 3: Fetch script
Write `fetch-models.sh`: dependency checks (`curl`, `shasum`, `tar`/`unzip`), idempotent cache, verification failure exits non-zero and deletes the bad file, install into `StreamingAssets/Models/{model-id}/` with `LICENSE` and `model.json` (id, version, combined digest). Show a run, then a negative test (corrupt one cached byte, re-run, must fail).

### Step 4: Runtime provisioner
Write `ModelProvisioner`: on device, compare the stamp in `persistentDataPath` with the APK's `model.json`; if missing or different, copy each file via `UnityWebRequest` to a temp name, then rename atomically, then write the stamp last. Use a coroutine or async load off the frame's critical path, logged with `ScsLog` (no model contents logged). In the Editor, point directly at `Assets/StreamingAssets/Models/`. Explain why the stamp is written last (a crash mid-copy must not look complete).

### Step 5: Tests and device check
EditMode test for `ModelStamp` (in `SCS.Core`, so it is testable without Unity APIs; `ModelProvisioner` in `SCS.Runtime` only does I/O). Build and deploy (foundations scripts; ask before `adb install`). On device: first launch logs "copied N files, stamp …", second launch logs "model up to date". Record the APK size before/after (in status.md Artifacts; it is a size, not a performance measurement).

## Testing

- [ ] `fetch-models.sh` verifies all digests; negative test fails as expected → overview Verification Strategy line 2
- [ ] EditMode `ModelStampTests` pass (XML parsed)
- [ ] Rung 4: logcat shows the first-run copy, then "up to date" on relaunch
- [ ] `git status` shows no model files staged; `git check-ignore` confirms the install and cache paths are ignored
- [ ] `pre-commit-check` passes
- Test data: the public model files only

## Documentation / KB Updates

- [ ] `tools/models/README.md` written
- [ ] RESEARCH.md license row added before download
- [ ] DEV_SETUP: add one line pointing to `tools/models/fetch-models.sh` in the setup steps
- [ ] If KB files change, run `check-kb-index`

## Owner Review Checklist

- [ ] Manifest digests match a fresh download
- [ ] Script fails loudly on mismatch and never installs a bad file
- [ ] Provisioner writes the stamp last and handles an interrupted copy
- [ ] No model bytes in git; license file installed beside the model

Questions you should be able to answer:
1. Why can't the engine read the model directly from StreamingAssets on Android?
2. What does the SHA-256 manifest buy us for measurements and for licensing?
3. What happens if the app is killed halfway through the first-run copy?
4. Which license covers the chosen model, and where is that recorded?

## Completion Criteria

- [ ] A clean machine with the dev drive can run `fetch-models.sh` and get byte-identical models
- [ ] The device copies the model once and reports it up to date afterwards
- [ ] License recorded in RESEARCH.md; license file ships beside the model
- [ ] Documentation / KB updates done or explicitly not needed
- [ ] Changes committed on `task/asr-integration/phase-1/task-02-model-provisioning` (owner OK before commit)
- [ ] `status.md` updated

### Kill Criteria
- The chosen model's license turns out to be non-commercial, unclear or GPL-incompatible at execution time → stop; owner decision (constraint 4), possibly revisit D6.

## Risks, Open Questions, Decisions Needed

- Risk: upstream re-publishes a model file under the same URL → digest mismatch flags it; update the manifest deliberately.
- Risk: first-run copy is slow for large models → measure and log the duration once; run it before the XREAL session needs the model.
- Open: install into StreamingAssets inside the repo tree vs a symlink to the dev drive. Provisional: copy into the gitignored StreamingAssets/Models (symlinks can confuse Unity import).
- Decision needed first: D6.
