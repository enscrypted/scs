# Task: Clock-domain probe on device and ClockMapper

**Plan**: Timebase and sensor interfaces with record and replay (timebase-replay)
**Phase**: 2
**Task ID (phase-local)**: task-03
**Task Path**: phase-2/task-03-clock-domain-probe
**Depends On**: phase-1/task-01-monotonic-clock
**Issue**: none
**Milestone**: [M0 Foundations](../../../ROADMAP.md#1-product-goal-and-milestones)
**Verification rung required**: 4 (device probe), plus 2 (ClockMapper EditMode tests)
**Revisit before executing**: none (this block produces the results others revisit against)

## Objective

Measure, on the S25 with the glasses, which clock and unit the XREAL Eye frame timestamps use, how they relate to `CLOCK_BOOTTIME` (offset, drift, jitter), how the XREAL pose query behaves for past timestamps, and the Eye camera's resolution, intrinsics and camera-to-head extrinsics. Then implement `ClockMapper`, the component that converts a vendor timestamp to SCS's clock, in the form the data justifies.

## Why it matters

Captions are placed by projecting a face seen in a frame through the head pose *at that frame's capture time*; audio is matched to faces by time. Both depend on knowing exactly when a frame was captured on SCS's clock. RESEARCH.md gate 3 also still lacks the Eye resolution and timestamp jitter. This block turns unknowns into recorded evidence (AGENTS.md constraint 2) before task-05 and later plans build on them.

## Concepts you will learn

- **Clock domains, offset, drift and jitter.** Two clocks can differ by a constant *offset*, run at slightly different rates (*drift*, usually in parts per million), and have timestamps that wobble around the true time (*jitter*). Mapping one clock to another means estimating offset and drift and reporting the leftover error (residuals).
  - [Clock drift](https://en.wikipedia.org/wiki/Clock_drift)
  - [Jitter](https://en.wikipedia.org/wiki/Jitter)
- **Fitting a line, and why the lower envelope.** Arrival time = capture time + latency, and latency is never negative. So when you plot arrival time against the vendor timestamp, the true mapping sits along the *lower edge* of the points; an ordinary least-squares line through all points is biased by the average latency. The audio probe's analysis used the same lower-envelope idea.
  - [Simple linear regression](https://en.wikipedia.org/wiki/Simple_linear_regression)
  - [numpy.polyfit](https://numpy.org/doc/stable/reference/generated/numpy.polyfit.html)
- **Camera intrinsics and extrinsics.** Intrinsics (focal length and principal point, in pixels) describe how the camera projects 3D rays onto the image; extrinsics describe where the camera sits relative to the head/IMU. The XREAL SDK exposes focal length and principal point but no distortion coefficients.
  - [Camera resectioning (intrinsic and extrinsic parameters)](https://en.wikipedia.org/wiki/Camera_resectioning)
- **Predicted vs measured pose.** The head pose Unity renders with is predicted for when the image will be displayed, not when the camera captured a frame; querying a pose *at* a timestamp (`GetHeadPoseAtTime`) is how you get the latter, if the SDK supports past times.
  - [Unity XR input](https://docs.unity3d.com/Manual/xr_input.html)

## Context

- XREAL 3.1.9 Preview facts (local package, never copied here): `XREALRGBCameraTexture.GetTimeStamp()` returns the latest frame's timestamp in "native units" (domain unknown); `OnRGBCameraUpdate` fires per frame; `GetResolution()`; `XREALPlugin.GetCameraIntrinsic(XREAL_COMPONENT_RGB_CAMERA, ref focal, ref principal)`; `XREALPlugin.GetDevicePoseFromHead(XREAL_COMPONENT_RGB_CAMERA, ref Pose)`; `XREALPlugin.GetExtrinsicImuTCameraMain(float[16])` (column-major); `XREALPlugin.GetHeadPoseAtTime(ulong timestamp, float[] pose)`; `XREALPlugin.GetDeviceResolution(component, ref Vector2Int)`. Field test: about 30 fps YUV by default, each frame with an HMD timestamp, resolution not recorded (RESEARCH.md gate 3).
- `ScsTime.Source` / `BootTimeSource` (both in `SCS.Core`) from task-01. Add a sibling P/Invoke reading of `CLOCK_MONOTONIC` and `CLOCK_REALTIME` for the probe only, so the analysis can tell which clock the vendor uses. It lives beside the probe in `SCS.XREAL`, which references `SCS.Core` only (ROADMAP section 2); the probe must not reference `SCS.Android` or `SCS.Runtime`.
- `foundations` build path: `Assets/SCS/Editor/Build/ScsBuild.cs`, `tools/unity/build.sh`, `tools/device/deploy.sh`, `tools/device/logcat.sh`, `tools/device/device-info.sh`. This block adds a probe build variant to `ScsBuild.cs` (a file from an earlier plan; allowed because `foundations` has merged — record it in Adaptations if the build API differs from what is described here).
- Evaluation venv: `tools/eval/.venv` (DEV_SETUP section 10, gitignored). This is the first block in the roadmap that needs Python packages, so it **creates** `tools/eval/requirements.txt` (ROADMAP convention 5) with the versions looked up at execution time (numpy 2.5.5 was current on 2026-12-24); later blocks add lines to it. It also **creates the project's single Python package**, `tools/eval/scs_eval/` (`__init__.py` plus the analysis module `scs_eval/clock_probe.py`, with pytest tests under `tools/eval/tests/`). Every later Python tool lives in this package or imports it; command-line entry points under `tools/<area>/*.py` are thin wrappers that add `tools/eval` to `sys.path` and call into the package (layout set during the planning review, 2026-12-24).
- The probe records only timestamps, poses and calibration values: no images, no audio. Agents may read all of its output.

## Before You Start

- [ ] task-01 merged into the plan branch
- [ ] This task's `status.md` is not already `in-progress` or `complete`
- [ ] Read: `docs/ai-knowledge/architecture/timebase.md`, `docs/ai-knowledge/development/device-debugging.md` (launch, Android 17 checks), RESEARCH.md gate 3 row
- [ ] Hardware: S25 on wireless adb, glasses with Eye, Control Glasses (patched, local) running; versions recorded with `tools/device/device-info.sh`
- [ ] Owner sets the probe protocol length and number of runs (written into the measurement doc before running)

## Scope

### In
- `ClockDomainProbe` (dev-only, behind a `SCS_CLOCK_PROBE` scripting define set by a probe build variant) writing CSV/JSON under `Application.persistentDataPath/probes/clock-<stamp>/`
- `tools/eval/scs_eval/` package skeleton and `scs_eval/clock_probe.py` (the analysis), with `tools/sessions/analyze_clock_probe.py` as a thin wrapper and a `--selftest` on synthetic data
- `ClockMapper` in Core (identity-with-unit, fixed scale+offset, or online offset+drift with lower-envelope fitting) and its tests
- Measurement doc, RESEARCH.md evidence rows, TODO.md gate 3 note, KB timebase doc section

### Out
- Production frame source (task-05)
- Audio clock (`audio-capture` `task-02-audio-source-bridge` uses `AudioTimestamp` BOOTTIME directly)

## File Ownership

| File | Action | Notes |
|------|--------|-------|
| `SCS-Unity-Project/Assets/SCS/XREAL/Runtime/Diagnostics/ClockDomainProbe.cs` | create | `#if SCS_XREAL && SCS_CLOCK_PROBE` |
| `SCS-Unity-Project/Assets/SCS/XREAL/Runtime/Diagnostics/ProbeClocks.cs` | create | MONOTONIC/REALTIME P/Invoke readings for the probe only (`#if SCS_CLOCK_PROBE`) |
| `SCS-Unity-Project/Assets/SCS/Editor/Build/ScsBuild.cs` | modify | add the probe build variant (define + same scene) |
| `SCS-Unity-Project/Assets/SCS/Core/Time/ClockMapper.cs` | create | |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Time/ClockMapperTests.cs` | create | |
| `SCS-Unity-Project/Assets/SCS/XREAL/Runtime/SCS.XREAL.asmdef` | modify | add a `SCS.Core` reference (never `SCS.Android` or `SCS.Runtime`: ROADMAP section 2) |
| `tools/eval/scs_eval/__init__.py` | create | the single Python package (planning review decision); later plans add modules |
| `tools/eval/scs_eval/clock_probe.py` | create | the analysis logic |
| `tools/eval/tests/test_clock_probe.py` | create | pytest version of the selftest |
| `tools/sessions/analyze_clock_probe.py` | create | thin CLI wrapper over `scs_eval.clock_probe` |
| `tools/eval/requirements.txt` | create | first Python dependency list (ROADMAP convention 5); numpy at the version current at execution time |
| `docs/measurements/clock-domains-{YYYY-MM-DD}.md` | create | date from `date` |
| `docs/ai-knowledge/architecture/timebase.md` | modify | "Mapping other clocks" section |
| `RESEARCH.md`, `TODO.md` | modify | gate 3 evidence (resolution, jitter, timestamp domain) |
| `docs/ai-knowledge/development/device-debugging.md` | modify | `adb pull` observation on Android 17 |

### Do NOT Modify

- `SCS-Unity-Project/Assets/SCS/Core/Sensors/*`, `Core/Buffers/*` (task-02, merged; read-only here)
- `SCS-Unity-Project/Packages/com.xreal.xr/` — vendor package, never edited
- `ProjectSettings/*` — the probe define is passed by the build script, not saved into Player Settings (if it must be, call it out per AGENTS.md "Things to Avoid" 3)

## Implementation Steps

### Step 1: Explain the questions the probe answers
List them before writing code: (a) unit and clock of `GetTimeStamp()` (ns? µs? BOOTTIME? MONOTONIC? an HMD-internal clock?); (b) offset, drift and residual jitter against BOOTTIME; (c) frame interval distribution and drops; (d) does `GetHeadPoseAtTime(frameTs)` return plausible poses for the frame time and for times tens of ms in the past; (e) resolution, intrinsics, extrinsics. Explain the lower-envelope idea with a sketch of arrival-vs-source points. Alternatives rejected: assuming the SDK's timestamp equals BOOTTIME (unverified), stamping frames at arrival (adds unknown latency; kept only as a fallback).

### Step 2: Probe build variant
Add a probe variant to `ScsBuild` that sets the `SCS_CLOCK_PROBE` define for that build only (development build). Show how the variant is invoked through `tools/unity/build.sh` and that the normal build is unchanged (compile both).

### Step 3: `ClockDomainProbe`
A component (spawned by a `RuntimeInitializeOnLoadMethod` under the define, like `LensDimmingReset`) that waits for the XREAL session, records static calibration values once into `static.json`, starts Eye capture, and on each `OnRGBCameraUpdate` appends a `frames.csv` row: BOOTTIME at the event, MONOTONIC and REALTIME at the event, `GetTimeStamp()`, Unity frame count, `GetResolution()`. Each `Update` appends a `pose.csv` row: BOOTTIME (`ScsTime.Source.NowNs`), the XR head pose Unity reports, and the result of `GetHeadPoseAtTime` for the latest frame timestamp and for that timestamp minus a few fixed offsets (named constants). Writes go through a small buffered writer flushed off the main thread or at a low rate; no allocation per row in `Update` (reuse a `StringBuilder`/char buffer). Stops after the owner-set duration and logs the output path. Explain why the probe stores raw values only (analysis happens on the Mac).

### Step 4: Run on device (owner)
Build the probe variant, deploy (owner OK before install), launch via Control Glasses, follow the protocol (still head, slow turns, normal room light), pull the output with `adb pull` from the app's external files directory (owner OK). This is the project's first `adb pull` of app-specific storage on Android 17: record in `status.md` and in `device-debugging.md` whether it worked as-is (access to `Android/data/<package>/` does not depend on the build being debuggable, but its behaviour on Android 17 is unverified). Record versions (`tools/device/device-info.sh`) and conditions.

### Step 5: `analyze_clock_probe.py`
Write the analysis in `scs_eval/clock_probe.py` (the wrapper only parses arguments): identify unit and clock by fitting source timestamps against each Android clock (slope near 1 with ns, near 1e-3 if µs, etc.); fit the mapping by lower envelope (e.g. fit a line, keep points at or below it, refit; or a windowed-minimum hull) and report offset, drift in ppm, residual p50/p95/max, arrival latency floor and distribution, frame interval median/p90/p99/max and drop count (intervals beyond a stated multiple of the median), `GetHeadPoseAtTime` success rate per offset. `--selftest` generates synthetic data with known offset, drift, jitter, drops and unit, and checks the estimates. Show the selftest passing before running on real data.

### Step 6: Record the results
Write `docs/measurements/clock-domains-{date}.md` with constraint-2 metadata (device, Android build fingerprint, glasses firmware, SDK, Control Glasses, Unity, conditions, run count, sample counts, medians and tails). Add RESEARCH.md evidence rows (timestamp domain, resolution, jitter, intrinsics availability, extrinsic availability) and update TODO.md gate 3 ("still to record" items). If results differ between runs, report each run; never average them into one number without saying so.

### Step 7: `ClockMapper`
Implement the mapping the data supports: identity with unit conversion if the vendor clock is BOOTTIME; fixed scale+offset if it is another monotonic clock with negligible drift over a session; online lower-envelope offset+drift refit (bounded window, no allocation per update) if drift or re-basing matters. Expose `Map(sourceTs) → captureNs`, the current fit, and residual statistics. EditMode tests on synthetic sequences (constant offset, drift, jitter, outliers, a step change). Update the KB doc with the chosen design and the evidence link.

## Testing

- [ ] `analyze_clock_probe.py --selftest` passes (run in `tools/eval/.venv`)
- [ ] EditMode: `ClockMapperTests` — `tools/unity/run-tests.sh EditMode`, XML parsed
- [ ] Rung 1: normal and probe builds both compile
- [ ] Rung 4: probe ran on device for the owner-set duration and number of runs; output pulled; analysis output recorded
- [ ] Existing tests still pass; `pre-commit-check` passes
- Test data: probe output (timestamps and poses only) stays in a gitignored location (`artifacts/` or dev-drive `recordings/probes/`); only the summary goes into `docs/measurements/`

## Documentation / KB Updates

- [ ] `docs/measurements/clock-domains-{date}.md` (new)
- [ ] `docs/ai-knowledge/architecture/timebase.md` — mapping section; `check-kb-index` if the index entry changes
- [ ] RESEARCH.md gate 3 evidence rows; TODO.md gate 3 line
- [ ] `docs/ai-knowledge/development/device-debugging.md`: one line on whether `adb pull` of the app's external files directory works on Android 17 (observed in Step 4)

## Owner Review Checklist

- [ ] The probe writes no images or audio; it is compiled only into the probe variant
- [ ] The selftest recovers known synthetic parameters
- [ ] The measurement doc has every constraint-2 field and reports distributions, not single numbers
- [ ] `ClockMapper`'s chosen form is justified by the recorded results
- Questions you should be able to answer:
  - What clock and unit do Eye frame timestamps use, and how did the fit show it?
  - Why is the lower envelope the right fit for arrival times?
  - What is the difference between the pose Unity renders with and `GetHeadPoseAtTime(frameTs)`?
  - What does the frame-interval tail tell you about dropped frames?

## Completion Criteria

- [ ] Probe results recorded with full metadata (at least the owner-set number of runs)
- [ ] RESEARCH.md and TODO.md gate 3 updated with resolution and jitter
- [ ] `ClockMapper` implemented with passing tests and a form justified by the data
- [ ] Changes committed on `task/timebase-replay/phase-2/task-03-clock-domain-probe` (owner approved)
- [ ] `status.md` updated

## Kill Criteria
- If the residuals of the best fit do not stay bounded over a run (spread grows with time) or unexplained jumps recur in at least two runs, stop and bring it to the owner: the plan's first kill criterion applies (arrival-time fallback, revisit task-05 and `captions-anchoring`).
- If `GetHeadPoseAtTime` never returns plausible past poses, record it; anchoring will interpolate SCS's own pose buffer instead (not a kill, an adaptation for task-05 and `captions-anchoring` `task-02-face-to-world-anchoring`).

## Risks, Open Questions, Decisions Needed

- `OnRGBCameraUpdate` may fire in `Update` rather than at frame arrival, adding up to a frame of arrival jitter — the analysis reports the arrival distribution, and the lower envelope still bounds the mapping.
- Intrinsics may be reported for a resolution different from the delivered frames — record both and check consistency (principal point near image centre).
- The XREAL pose may be in a different world origin than Unity's camera rig — record both; `captions-anchoring` `task-01-camera-geometry` resolves conventions.
- Decision needed from the owner before running: protocol duration and number of runs.
