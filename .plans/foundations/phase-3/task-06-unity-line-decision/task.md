# Task: Unity line decision (D1)

**Plan**: Foundations: SCS runs on the glasses, with tests and a device loop (foundations)
**Phase**: 3
**Task ID (phase-local)**: task-06
**Task Path**: phase-3/task-06-unity-line-decision
**Depends On**: phase-2/task-03-first-device-run
**Issue**: none
**Milestone**: M0 ([ROADMAP section 1](../../../ROADMAP.md#1-product-goal-and-milestones)), decision D1 ([ROADMAP section 5](../../../ROADMAP.md#5-decision-points))
**Verification rung required**: 4 (the bootstrap built by the candidate editor installs, launches and passes `check-session.sh` on device)
**Revisit before executing**: ⚠ depends on the then-current Unity 6.3 LTS patch and XREAL's supported-version list. What may change: the candidate patch (6000.3.31f1 as of 2026-12-24), whether XREAL has listed 6.3, and whether a newer XREAL SDK changes the Gradle workaround

## Objective

Decide whether SCS stays on Unity 6000.0.85f2 or moves to the current Unity 6.3 LTS. Build and run the same Bootstrap app with both editors on the device, compare the evidence, and record the decision. The project's editor is not changed in this block.

## Why it matters

Unity 6.0 standard support ended in October 2026 for Personal users, and 6.3 LTS is supported to December 2027 (RESEARCH, Unity versions). XREAL lists only 6000.0 among Unity 6 lines. DEV_SETUP section 2 and TODO.md defer this decision to "the first XREAL test build". Every later plan builds on the chosen editor, so deciding now avoids migrating a larger project later.

## Concepts you will learn

- **Unity release streams and support**: LTS lines get fixes for a long window. A line out of support gets no security fixes; example: CVE-2025-59489 affected 6000.0 before 6000.0.58f2. Moving lines can change Gradle/AGP versions, settings serialization and package compatibility. Links: [Unity 6 support](https://unity.com/releases/unity-6/support), [Unity security advisory (Sept 2025)](https://unity.com/security/sept-2025-01), [Upgrade to Unity 6.3](https://docs.unity3d.com/6000.3/Documentation/Manual/UpgradeGuideUnity63.html).
- **Evaluating a toolchain change safely**: change one variable at a time (same scene, same SDK, same device), in an isolated copy, with the same check list, and decide from recorded evidence. The decision and the migration are separate steps.

## Context

- Current: 6000.0.85f2 (2026-11-03), pinned in `ProjectVersion.txt`. Candidate as of 2026-12-24: 6000.3.31f1 (Unity release API, 2026-12-17); re-check the current 6.3 patch at execution time (`https://services.api.unity.com/unity/editor/release/v1/releases`).
- Why only 6.3 is evaluated: 6000.7 LTS (6000.7.1f1, 2026-12-17, also listed in RESEARCH "Unity versions" and DEV_SETUP section 2) is excluded. It is the newest line, XREAL lists neither 6.3 nor 6.7, and every extra line multiplies the evaluation without evidence that it is needed; 6.3 already gives supported status until December 2027, past the demo. Revisit 6.7 after the demo (ROADMAP section 9, Later).
- Known facts (RESEARCH, DEV_SETUP 2):
  - 6000.3.26f1+ uses Gradle 9.3.1 / AGP 9.1.1, the same versions 6000.0.85f2 used in the XREAL sample builds (needs `android.uniquePackageNames=false`).
  - A duplicate `libc++_shared.so` may need handling later.
  - Rider 2025.1.2 is unverified with 6.3.
- Isolation:
  - Copy `SCS-Unity-Project` to a throwaway location on the dev drive (e.g. `<DevDrive>/scratch/scs-unity63/`), excluding `Library/ Temp/ Logs/ UserSettings/`.
  - Copy the locally provisioned XREAL package into the copy (still never committed).
  - Open and build with the candidate editor via batchmode, using `ScsBuild.BuildDevelopment`.
  - Give the copy a different application id suffix (e.g. `.u63`, set in the copy only) so it installs beside the real dev build.
  - The repo checkout and its `Library/` stay untouched (AGENTS.md: never delete `Library/`; a reimport takes minutes).
- Installing an editor: `unity install <version> -c <changeset> -a arm64 -m android --cm --accept-eula` (DEV_SETUP section 4). This is a large tooling install, so ask the owner first.
- Device check: the "SCS device check list" from task-03 (`check-session.sh`, owner checks for the world-locked cube and clear lenses).

## Before You Start

- [ ] Every task in `Depends On` is `complete` or `adapted` with review `passed` or `waived` on the plan branch (merged)
- [ ] This task's `status.md` is not already `in-progress` or `complete`
- [ ] Re-check: the current 6.3 LTS patch, XREAL's Unity version list and release notes for a newer SDK (live sources; record the URLs and dates)
- [ ] Owner approves installing the candidate editor (disk and time) and installing a second APK
- [ ] Read DEV_SETUP sections 2 and 4, RESEARCH "Unity versions", ROADMAP section 7

## Scope

**In**:
- Re-check versions.
- Throwaway copy; build both profiles with the candidate editor.
- Compare: build success, warnings, XREAL validators, APK manifest, device run with the check list.
- Decision record.

**Out**:
- Changing `ProjectVersion.txt`, `packages-lock.json` or `ProjectSettings/*` in the repo.
- Migrating. If the decision is "move", the owner approves a follow-up task added to this plan, which does the migration as separate reviewed commits.

## File Ownership

Paths in this table are repo-relative. Short paths starting with `Assets/`, `Packages/` or `ProjectSettings/` (in Do NOT Modify and the steps) are relative to `SCS-Unity-Project/`.

| File | Action | Notes |
|------|--------|-------|
| `docs/measurements/unity-line-{YYYY-MM-DD}.md` | create | Side-by-side evidence, versions, conditions (constraint 2); date from `date` |
| `DEV_SETUP.md` | modify | Section 2: decision and reason |
| `RESEARCH.md` | modify | "Unity versions" table: tested result (the TMP font license row was recorded by phase-1/task-02-build-and-deploy) |
| `TODO.md` | modify | Check "Decide the Unity line…" with the outcome |
| `.plans/ROADMAP.md` | modify | D1 status row |

### Do NOT Modify

- `SCS-Unity-Project/ProjectSettings/ProjectVersion.txt`, `Packages/manifest.json`, `Packages/packages-lock.json`, `ProjectSettings/*`: no editor change in this block
- Everything owned by phase-3/task-05-permissions-and-lifecycle (`Assets/SCS/**`, `device-debugging.md`, the lifecycle docs)

## Implementation Steps

### Step 1: Explain the decision frame
What each line offers: support window, XREAL listing, known build differences. State the decision rule before seeing results. Provisional rule: move only if the candidate builds both profiles, passes the XREAL validators, and passes the full device check list with no new workaround. Otherwise stay, and re-evaluate when XREAL lists 6.3 or a security fix demands it. The owner may change the rule now, before measuring.

### Step 2: Prepare the candidate
Re-check versions live. Install the candidate editor (owner OK). Make the throwaway copy, embed the XREAL package, set the application id suffix in the copy. Explain why the copy is isolated.

### Step 3: Build with both editors
- Build dev and release with the candidate. Capture the logs, the build report summary, warnings that differ from 6000.0.85f2 (CS0618 obsolete warnings in XREAL code are known), and validator output.
- `aapt2` dumps: permissions, provider order, debuggable.
- Note anything the candidate rewrote in its copy's `ProjectSettings` (diff the copy against the repo) as evidence of migration cost.

### Step 4: Device run
Install the candidate APK (owner OK). Run the device check list with both builds back to back, the same conditions, and the same number of launches agreed beforehand. Record PASS/FAIL per check and any log differences.

### Step 5: Decide and record
Apply the rule. Write the measurement doc, DEV_SETUP section 2, the RESEARCH row, the TODO checkbox and the ROADMAP D1 row. If "move": draft the follow-up task's scope (files touched, verification) for the owner to approve as a plan edit. If "stay": write down the triggers for re-evaluating. Then delete the throwaway copy and the candidate APK if the owner agrees.

## Testing

- [ ] Candidate builds (dev and release) evidence recorded → "Unity line decided"
- [ ] Device check list results for both editors recorded (rung 4)
- [ ] Repo checkout unchanged except the docs listed (`git status` shows only owned files)
- [ ] `pre-commit-check` passes
- Test data: none

## Documentation / KB Updates

- [ ] DEV_SETUP section 2, RESEARCH Unity table, TODO checkbox, ROADMAP D1
- [ ] KB: no change unless the build procedure differs by line (then `build-and-deploy.md`, which is shared with no task in this phase)

## Owner Review Checklist

- [ ] The decision rule was written down before the results
- [ ] Both editors were tested under the same conditions with the same check list
- [ ] The repo's editor pin is unchanged
- Questions you should be able to answer:
  - What does staying on an out-of-support line risk, concretely?
  - What did the candidate change in project settings, and what would a migration touch?
  - What would make you revisit this decision?

## Completion Criteria

- [ ] Decision recorded with evidence from both editors
- [ ] Docs updated; throwaway artifacts cleaned up with the owner's OK
- [ ] Changes committed on `task/foundations/phase-3/task-06-unity-line-decision` (after the owner's review)
- [ ] `status.md` updated

## Kill Criteria

This block is a spike (ROADMAP section 3, "Spikes"). Fallback for every tripwire: stay on 6000.0.85f2 and record the evidence.

- The 6000.3 LTS candidate cannot be installed with the Android modules, or the bootstrap does not import and compile cleanly in the throwaway copy after the documented fixes (Gradle properties template, `android.uniquePackageNames=false`, settings scripts re-applied) → stop, stay.
- The candidate APK builds but, on the device check list from phase-2/task-03-first-device-run, does not start an XREAL session (`SCS.NetBind` before `Loader init success`, no `nr_leopard_mcu_id`/`nr_display_id` failure) or loses 6DoF/rendering that 6000.0.85f2 has → stop, stay.
- The candidate needs a change the owner has not approved to proceed further (an XREAL SDK change, a package upgrade beyond what the editor bundles, or edits to vendor code) → stop, stay, and list the change as the open question for after the demo.

## Risks, Open Questions, Decisions Needed

- Risk: a single device run hides intermittent problems. Mitigation: the owner chooses the launch count before running; single-run results are labelled as such.
- Open: does the candidate change Gradle templates (`gradleTemplate.properties`)? Provisional: check the diff in the copy; a change there is part of the migration cost.
- Decision needed: the decision rule (Step 1) and D1 itself, both the owner's.
