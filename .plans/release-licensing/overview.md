# Plan: Demo release and licensing

**Status**: not-started
**Type**: technical
**Created**: 2026-12-24
**Target Date**: before the Open Sauce demo, 2027-07-17
**Issue**: none
**Base branch**: master
**Plan branch**: plan/release-licensing
**Unattended**: not checked
**Roadmap**: [ROADMAP](../ROADMAP.md) — milestone R (demo release)
**Detail level**: outline — no task files yet; detail with create-plan when the dependencies below have finished (see ROADMAP section 9). Licensing reads can start at any time.

## Outcome

**Before**:
- SCS is GPL-3.0 source, and no binary has ever left the owner's devices.
- An APK would link proprietary components (Unity runtime, XREAL SDK, possibly Qualcomm runtime libraries).
- The XREAL APIs Terms have not been read (RESEARCH.md: unverified), and no linking exception exists.
- Dependency and model licenses are recorded per dependency in RESEARCH.md but are not collected into notices.
- No release build configuration exists.

**After**: Everything a distributable release APK needs is in place, and `demo-readiness` builds the final APK from the final reviewed commit and verifies it with this plan's scripts:
- The licensing questions are answered and written down (D13, D16).
- The owner's GPLv3 section 7 additional permission is in place.
- A NOTICE file covers every shipped dependency and model.
- A release build profile exists: signed with a local key, no debug features, recorder compiled out, event log off.
- Reusable release scripts exist: license inventory, `aapt2` permission dump, offline proof (airplane-mode run, per-UID netstats) and an APK-vs-tag check that the APK was built from a tagged commit.
- Supported Android versions are stated honestly (D15).
- The APK is shown to be offline per amended constraint 1.

**Measure**: A release checklist where every item links to evidence:
- the license inventory check script passes against the built APK's contents
- `aapt2 dump permissions` output recorded
- an airplane-mode run plus a per-UID `dumpsys netstats` record
- the signed APK's signing certificate fingerprint recorded (never the keystore)
- the APK-vs-tag check passes on a release candidate built from a tagged commit (the final tag is made by `demo-readiness`)

**Hypothesis**: Doing the license reads early and the release mechanics as ordinary blocks avoids a last-minute discovery that some component cannot be redistributed.

## Objective

Make a public demo APK legally and technically shippable, or find out early that it cannot be and fall back to source-only plus a demo on the owner's own phone.

## Scope

### In Scope
- Reading the XREAL APIs Terms of Service and any SDK redistribution terms (accepted at download, https://developer.xreal.com/download/), plus Unity's terms for distributing a Personal-license build (https://unity.com/legal/editor-terms-of-service/software). Also the Qualcomm runtime licenses, if `npu-acceleration` adopts QNN (D14).
- Owner-written GPLv3 section 7 additional permission (linking exception) for the proprietary components. Intent decided by the owner on 2026-12-24 (OD1): SCS code stays GPL-3.0 with a narrow additional permission naming Unity, the XREAL SDK and the Qualcomm runtime (if shipped); this plan drafts the text and the owner approves it (not legal advice):
  - The owner is the copyright holder of SCS code.
  - Third-party GPL code cannot be relicensed, so the repo must contain none (AGENTS.md constraint 4).
- License inventory and NOTICE:
  - Generated from RESEARCH.md rows.
  - Cross-checked against the APK's actual contents: native libraries, AAR metadata, assets and model files.
  - SPDX identifiers where available.
- Release build profile and signing:
  - Local keystore, never committed or printed (AGENTS.md constraint 11). Unity signs from PlayerSettings, so the build script reads the keystore path and passwords from environment variables at build time and sets them for that build only. Any change to `ProjectSettings/*` this needs is called out in the block's report (AGENTS.md "Things to Avoid" 3).
  - Version code and name.
  - No Development Build and no dev drivers.
  - Recorder compiled out (`timebase-replay` `phase-4/task-07-session-recorder` release stub).
  - Pipeline event log compiled out of release builds (D-release-licensing-2, roadmap D18; `timebase-replay` `phase-4/task-08-pipeline-event-log`, pipeline-events requirement 10).
- Offline proof of the release APK: permissions recorded, airplane-mode run, per-UID netstats (amended constraint 1).
- Corresponding source:
  - A tagging procedure and an APK-vs-tag check script; `demo-readiness` applies them to the final reviewed commit.
  - Build notes template: Unity version, XREAL SDK version, which is provisioned separately and not in the repo, model versions and checksums.
- Release notes:
  - supported Android versions, including the Control Glasses Android 17 caveat (D15)
  - measured limits cited directly from the measurement docs in `docs/measurements/`, with their conditions
  - a privacy statement: no cloud, no saved media by default
- Patent decision record for US 12,266,361 (D16).

### Out of Scope
- **Legal advice.** This plan records readings and the owner's decisions. Any question needing counsel is listed, not answered.
- **Distributing the patched Control Glasses or any vendor binary outside our APK.** Never (DEV_SETUP 8a).
- **Play Store publishing, accounts or store policies.** Not planned for the demo.
- **Translation, wider devices.** Later plans.

## Kill Criteria (provisional)

- The XREAL terms forbid redistributing the SDK's binaries inside a third-party APK, or require an agreement the owner will not sign. In that case there is no public APK: release source only and demo on the owner's phone.
- A shipped component's license is incompatible with GPL-3.0 plus the owner's exception. An example is third-party GPL-only code linked with proprietary libraries, or non-commercial model weights. Replace or drop the component before release; if neither is possible, no public APK.
- The release APK makes network traffic beyond the glasses link, or needs any network service to work. Block the release until it is fixed (constraint 1).

## Verification Strategy (provisional)

- **Every shipped component is listed with its license.** An inventory script (Python, pytest reported separately per convention 15) lists every native library, AAR, asset and model in the built APK. It fails on any entry missing from NOTICE or RESEARCH.md.
- **The licensing reads and decisions are recorded.** D13, D15 and D16 rows are written in this overview's Decisions, RESEARCH.md and the ROADMAP, with the dates the source texts were read. The owner signs off; this is a manual check.
- **The release build is release-grade.** On the built APK:
  - `aapt2 dump badging/permissions` and the manifest are recorded
  - not debuggable
  - no dev drivers: recorder stub present, no dev scene contributors
  - event log default off

  Device run (rung 4), then the owner on device (rung 5).
- **The release is offline.** Airplane-mode session plus a per-UID `dumpsys netstats` record showing traffic only on the glasses link. Device run, owner present.
- **The source corresponds to the binary.** The APK-vs-tag script checks that a release candidate's recorded commit equals the tagged commit and that the build notes list the build inputs (pytest for the script). `demo-readiness` re-runs it on the final APK and tag.

## Outline blocks

| Proposed task path | Title | Scope | Depends on | Likely to change because… |
|---|---|---|---|---|
| `task-01-license-inventory-and-notice` | License inventory and NOTICE | A script reads RESEARCH.md license rows and the contents of a built APK (`unzip -l`, AAR metadata) and produces a NOTICE / third-party file with SPDX identifiers. It fails on any unlisted component. The block ends when the script runs on a current dev APK. Concepts: SPDX, attribution duties (CC BY datasets do not ship; models do), what "shipping" means for each artifact. | `foundations` `phase-1/task-02-build-and-deploy` (build scripts); M1 dependencies recorded | Which models and libraries ship depends on D6, D8 and D14 |
| `task-02-vendor-terms-reading` | XREAL, Unity and Qualcomm terms (D13, part 1) | Read the XREAL APIs Terms of Service and any SDK license, Unity Personal distribution terms and, if D14 adopted QNN, the Qualcomm runtime licenses. Record what each allows: redistribution in an APK, attribution, restrictions such as biometric or education clauses. Notes go in RESEARCH.md with dates, and questions needing counsel are listed. The block ends with a dated terms table in RESEARCH.md (component, terms source and date read, redistribution allowed, attribution, restrictions) that task-01's inventory script cross-checks, so a shipped component without a terms row fails the check, and with the owner's decision on whether a public APK is possible. Concepts: proprietary SDK terms, revocable licenses, use restrictions. | none; can run any time | Vendors may change terms; re-read before release |
| `task-03-gpl-additional-permission` | GPLv3 section 7 linking exception (D13, part 2) | Check the repo contains no third-party GPL/copyleft code. The owner drafts and approves the additional-permission text naming the proprietary components (Unity runtime, XREAL SDK, Qualcomm runtime if used); it goes into LICENSE/README and the notice. The block ends with the committed text and a check script that scans for third-party license headers. Concepts: GPLv3 section 7 additional permissions, the copyright holder's rights, corresponding source. | task-02 | Its wording depends on what task-02 finds |
| `task-04-release-build-and-offline-proof` | Release build, signing and offline proof | A release profile in the SCS build entry points: not debuggable, recorder release stub, no dev contributors or drivers, pipeline event log compiled out (OD3), version code and name. Signing with a local keystore (never committed or printed; path and passwords from environment variables at build time; any `ProjectSettings` change called out) and an APK contents check against task-01's inventory. Then `aapt2` records, an airplane-mode run and per-UID netstats on the device. The block ends with a release APK installed by the owner, launched from Control Glasses and shown to be offline. Concepts: Android app signing, release vs debug builds, manifest permissions. | task-01; `timebase-replay` `phase-4/task-07-session-recorder` and `phase-4/task-08-pipeline-event-log` merged | M2/M3 may add components needing release flags |
| `task-05-source-tag-and-release-notes` | Corresponding source procedure, release notes, D15 and D16 | Write the tagging procedure and an APK-vs-tag check script (the APK's recorded commit equals the tagged commit; build notes list the Unity, XREAL SDK and model versions with checksums), proven on a release candidate. Draft release notes: supported Android versions and the Control Glasses Android 17 caveat (D15), measured limits cited from `docs/measurements/` with their conditions, the privacy statement and the patent decision (D16). The block ends with the scripts passing on a tagged release candidate and draft notes the owner reviews; the final tag, final APK and publication happen in `demo-readiness`, and every push or release needs the owner's OK. Concepts: corresponding source under GPLv3, honest product claims. | task-03, task-04 | XREAL Android 17 support status at release time |

## Concepts the owner will learn

- **GPL-3.0 text and its section 7 additional permissions.** https://opensource.org/license/gpl-3-0 (gnu.org could not be fetched from this machine on 2026-12-24; the repo's `LICENSE` holds the full text)
- **SPDX license identifiers.** https://spdx.org/licenses/
- **Machine-readable licensing per file (REUSE).** https://reuse.software/
- **Android app signing.** https://developer.android.com/studio/publish/app-signing
- **Unity's keystore manager.** https://docs.unity3d.com/6000.0/Documentation/Manual/android-keystore-manager.html
- **`aapt2` for inspecting APK manifests and permissions.** https://developer.android.com/tools/aapt2

## Key decisions

- **D13** (ROADMAP): the GPL linking exception and XREAL redistribution. Decided in task-02 and task-03.
- **D15** (ROADMAP): the supported-Android statement. Decided in task-05.
- **D16** (ROADMAP): patent freedom-to-operate (US 12,266,361; https://patents.google.com/patent/US12266361B2/en). Owner's call in task-05: seek a review, or record the risk.
- **D-release-licensing-1: release channel.** Options: GitHub Release vs handing out APKs at the demo only. Decided by the owner in task-05.
- **D-release-licensing-2: event log in release.** Decided by the owner on 2026-12-24 (OD3): compiled out of release builds; dev builds keep it, on by default. The live demo runs a dev build; the release build is the distributable APK. This changes `timebase-replay/contracts/pipeline-events.md` requirement 10, so task-04 records it through the contract change protocol (Change Log, consumers notified). The recorder and every dev tool (dev drivers, correction UI, probes) are compiled out of release too.

## Dependencies

- Can start any time: task-02 needs nothing.
- task-04 needs `foundations` (build scripts), and `timebase-replay` `phase-4/task-07-session-recorder` and `phase-4/task-08-pipeline-event-log` merged.
- task-05 needs task-03 and task-04, and cites whatever measurement docs exist in `docs/measurements/`. This plan has no dependency on `demo-readiness`; `demo-readiness` depends on it and re-runs its scripts on the final APK and tag.
- If D14 adopts QNN, the `npu-acceleration` outcome adds the Qualcomm runtime to tasks 01–03.

## Contracts

None produced. Consumes RESEARCH.md license rows (convention 9) and the release-build behaviour defined in `timebase-replay/contracts/pipeline-events.md` (release defaults).

## Key Files (expected)

| File/Directory | Relevance |
|---|---|
| `LICENSE`, `README.md` (additional permission, licensing section) | GPLv3 plus section 7 permission |
| `NOTICE` or `THIRD_PARTY_NOTICES.md` | Attributions for shipped components |
| `tools/release/check_inventory.py`, `tools/release/check_headers.py` | Inventory and header checks |
| `SCS-Unity-Project/Assets/SCS/Editor/Build/` (release profile) | Release build entry |
| `docs/releases/{version}.md` | Release notes and build notes |

## Open Questions

- Does the XREAL SDK ship any open-source components with notice duties of their own? Provisional: check the SDK package contents in task-01 and task-02.
- Does a public APK need XREAL's permission beyond the APIs Terms? Provisional: unknown until task-02. If unclear, list it as a counsel question and fall back per kill criterion 1.
- Should model weights ship inside the APK or download on first run? A download would need a network and conflict with offline-after-install. Provisional: ship inside the APK, subject to size.

## Risks

- **The terms forbid redistribution.** Mitigation: task-02 runs early; fallback is source-only plus a demo on the owner's phone.
- **Android 17 users cannot use the APK without a patched Control Glasses, which we cannot distribute.** Mitigation: D15 statement; recheck XREAL releases before the demo.
- **Keystore loss or leak.** Mitigation: back it up outside the repo; never print or commit it (constraint 11).
- **Last-minute dependency changes from M3.** Mitigation: the inventory check runs on every release candidate.

## Success Criteria

- [ ] Vendor terms read, dated and recorded; D13 decided
- [ ] GPLv3 section 7 additional permission text approved by the owner and committed (or "no public APK" recorded)
- [ ] NOTICE complete; the inventory check passes on the release APK
- [ ] Release APK signed locally, not debuggable, recorder and dev tools out, event log off
- [ ] Offline proof recorded (permissions, airplane mode, per-UID netstats)
- [ ] Source tag plus build notes; release notes with D15 and D16 and measured limits
- [ ] Owner sign-off before anything is published

## References

- **Related plans**: `demo-readiness` (consumer: builds, tags and verifies the final APK with this plan's scripts), `npu-acceleration`, every M1 plan (dependencies); ROADMAP D13–D16 and the risk register
- **Docs**: RESEARCH.md "Licensing"; DEV_SETUP 8a (Control Glasses patch never distributed); README "License"
- **Links**: checked 2026-12-24 (gnu.org unreachable from this machine; opensource.org used instead)
