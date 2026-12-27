# Plan: Wider device support (post-demo)

**Status**: not-started
**Type**: technical
**Created**: 2026-12-24
**Target Date**: none
**Issue**: none
**Base branch**: master
**Plan branch**: plan/wider-device-support
**Unattended**: not checked
**Roadmap**: [ROADMAP](../ROADMAP.md) — "Later" (after the demo)
**Detail level**: outline — no task files yet; detail with create-plan when the dependencies below have finished (see ROADMAP section 9).
**Start gate**: at least one candidate device other than the reference S25 is available to the owner. Until then, only the reference-only result is possible (task-01's survey, task-02's profile of the reference device, task-03's chooser, task-05's Unity re-evaluation), and the supported-devices table lists only the reference device.

## Outcome

**Before**: SCS has been verified only on the reference setup: a Galaxy S25 (SM-S931U1) on Android 17 / One UI 9 with XREAL One Pro + Eye. The S25 is a reference device, not a verified minimum (README). Other phones and Android versions are unknown, and the repo forbids assigning model tiers from phone names (RESEARCH "previous proposal errors").
**After**: Any candidate device the owner has access to is checked with the same device check list and a measured capability profile. The app then picks its configuration from measurements (model size, frame rate, vision cadence), never from the device name. A supported-devices list states what was measured and under which conditions.
**Measure**: Per candidate device, recorded per AGENTS.md constraint 2:
- device check list result
- capability profile (ASR RTF and latency, vision throughput, thermal headroom over a fixed protocol)
- M1 acceptance subset results

Plus a supported-devices table in `docs/measurements/` whose rows link to that evidence.
**Hypothesis**: A measured profile plus abstain-safe defaults lets SCS run correctly, if less capably, on other XREAL-compatible phones without device-name tiers.

## Objective

Extend SCS beyond the reference phone through measurement: re-check XREAL compatibility, profile candidate devices, choose the configuration from measured capability, and re-evaluate the Unity line.

## Scope

### In Scope
- Re-checking the XREAL compatibility list, SDK and Control Glasses release notes, and Android-version support at that time (https://docs.xreal.com/XREALDevices/Compatibility).
- Candidate devices (for example S24 or S26 series) as benchmark candidates, only if the owner has them. No purchases are assumed; candidate availability is the plan's start gate (header).
- A capability profile measured by a dev-only benchmark protocol, plus runtime configuration from that profile with conservative, abstain-safe defaults. Any probe that runs on a user's phone at first run is short and synthetic (generated signals and timing loads, no bundled corpus audio or other licensed data).
- Re-running the foundations device check list (`foundations` `phase-2/task-03-first-device-run`) and an M1 acceptance subset (`m1-evaluation` `task-03-m1-acceptance` protocol) per device.
- Re-evaluating the Unity line (decision D1 follow-up) against Unity support dates (https://unity.com/releases/unity-6/support) and XREAL's listed versions.

### Out of Scope
- **Non-XREAL glasses** (for example VITURE, whose Unity SDK requires its own neckband host per RESEARCH). That would be a different product path.
- **A phone-only mode.** Excluded by AGENTS.md: there is no phone-only product stage.
- **Buying devices.** The owner's decision, outside the plan.
- **Store distribution.** Covered by `release-licensing` decisions.

## Kill Criteria (provisional)

- XREAL does not list or support a candidate device or Android version, and the reference workarounds do not transfer after the device check list. That device is excluded and listed as unsupported, with the reason.
- With the smallest supported model and the lowest vision cadence, a device's measured profile still cannot keep ASR at real time (RTF ≥ 1 sustained). The device is unsupported; no tier hacks.
- The configuration-from-profile approach produces more wrong placements than the reference-device rate on the M1 acceptance subset, beyond an owner-set tolerance recorded before measuring. Revert to fixed safe defaults and abstain more.

## Verification Strategy (provisional)

- **Each device has a recorded check-list result.** The foundations device check list run per device, with versions per constraint 2. Device run (rung 4), then the owner (rung 5).
- **Configuration follows measurements.** EditMode tests that the configuration chooser maps profiles to settings and never reads the device model name. Then a device run showing the chosen configuration in logs and the HUD.
- **Correctness holds on each device.** The M1 acceptance subset runs per device, and placement outcomes are compared to the reference rates.
- **The Unity line decision is recorded.** An updated D1 record in DEV_SETUP, RESEARCH.md and the ROADMAP.

## Outline blocks

| Proposed task path | Title | Scope | Depends on | Likely to change because… |
|---|---|---|---|---|
| `task-01-compatibility-survey` | Compatibility survey | Re-check XREAL's compatibility list, the current SDK and Control Glasses pair and the Android versions. List the candidate devices the owner actually has, then record what each claims and what is unverified. The block ends with a short table and the owner's choice of devices to test. Concepts: vendor compatibility claims vs measurement. | demo complete (`demo-readiness`) | XREAL releases between now and then |
| `task-02-capability-probe` | Measured capability profile | A dev-build-only protocol (ASR on the benchmark corpus pushed over adb, never bundled; vision throughput with rendering; thermal headroom over a set duration) that writes a device profile file plus a measurement doc, and, if D-wider-device-support-1 chooses first-run profiling, a short synthetic runtime probe with no corpus audio. The block ends with profiles for the reference device and, once the start gate is met, one candidate. Concepts: profiling methodology, thermal headroom, why device-name tiers fail. | `asr-integration`, `vision-face-tracking`, `m1-evaluation` `task-02-perf-thermal-capture` | Which knobs matter depends on M1–M3 bottlenecks |
| `task-03-profile-driven-configuration` | Configuration from the profile | An engine-free configuration chooser in `SCS.Core` maps a profile to model size, frame cadence and vision cadence, with conservative defaults when no profile exists. It is wired at startup, and tests assert it never reads `Build.MODEL`. The block ends with a device run showing the chosen configuration. Concepts: adaptive quality, safe defaults, abstain-first degradation. | task-02 | M2/M3 may add knobs (focus mode, denoisers) |
| `task-04-per-device-validation` | Per-device check list and M1 subset | Run the foundations device check list and the M1 acceptance subset on each chosen device. Record the results and add rows to the supported-devices table with links to evidence. The block ends with the table. Concepts: honest support claims. | task-03; start gate met (a candidate device available) | Device availability |
| `task-05-unity-line-reevaluation` | Unity line re-evaluation | Revisit D1: current support dates, XREAL-listed Unity versions, the CVE status of the pinned editor. Build and run the bootstrap on the candidate line, and get the owner's decision; any `ProjectVersion.txt` change is a separate approved commit. The block ends with a decision record. Concepts: LTS support windows, upgrade risk. | task-01 | Unity and XREAL release cadence |

## Concepts the owner will learn

- **Vendor compatibility claims.** https://docs.xreal.com/XREALDevices/Compatibility
- **Device identification on Android, and why not to tier on it.** https://developer.android.com/reference/android/os/Build
- **Thermal headroom.** https://developer.android.com/games/optimize/adpf/thermal
- **Unity LTS support windows.** https://unity.com/releases/unity-6/support

## Key decisions

- **D1 follow-up** (ROADMAP): the Unity line after the demo. Decided in task-05.
- **D-wider-device-support-1: profile format, storage and when it is measured.** Options: app-specific file vs a bundled default; dev-only protocol vs a short synthetic first-run probe. Decided in task-02.
- **D-wider-device-support-2: the minimum supported profile.** The owner sets it from measurements, never from device names. Decided in task-04.

## Dependencies

- The demo complete (`demo-readiness`), M1 plans merged, `release-licensing` decisions (what is distributed).
- If D14 adopts the NPU, `npu-acceleration` adds a device-specific runtime dimension to the profile.

## Contracts

Consumes the `asr-benchmark` result schema and the `timebase-replay/contracts/pipeline-events.md` `perf/*` events. May later define a `device-profile` contract if several plans read the profile.

## Key Files (expected)

| File/Directory | Relevance |
|---|---|
| `SCS-Unity-Project/Assets/SCS/Core/Config/` | Engine-free configuration chooser |
| `SCS-Unity-Project/Assets/SCS/Runtime/` (capability probe, dev driver) | Profile capture |
| `docs/measurements/devices-*.md` | Supported-devices evidence |

## Open Questions

- Which candidate devices will the owner have? Provisional: none assumed; without one, the plan delivers only the reference-only result described under the start gate.
- Should profiles be computed on first run on the user's phone, or shipped for known devices? Provisional: compute on first run with a short synthetic probe (no bundled corpus audio) and conservative defaults until it finishes; the full benchmark protocol stays dev-only.

## Risks

- **Android-version differences**, such as the Android 17 networking workaround, may not transfer. Mitigation: run the device check list first on every device.
- **Profiles measured once may not hold under heat.** Mitigation: include thermal headroom and sustained segments in the protocol.

## Success Criteria

- [ ] Compatibility survey recorded
- [ ] Capability profile for the reference device, and for at least one candidate once the start gate is met, recorded per constraint 2
- [ ] Configuration chooser tested to ignore device names; device run shows it working
- [ ] Supported-devices table with evidence links
- [ ] Unity line decision recorded

## References

- **Related plans**: `foundations`, `asr-integration`, `vision-face-tracking`, `m1-evaluation`, `release-licensing`, `npu-acceleration`
- **Docs**: README "Hardware"; RESEARCH.md "Decision snapshot", "Unity versions", "Previous proposal errors"; TODO "Later"
- **Links**: checked 2026-12-24
