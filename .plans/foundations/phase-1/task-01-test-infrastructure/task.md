# Task: Assemblies and headless test infrastructure

**Plan**: Foundations: SCS runs on the glasses, with tests and a device loop (foundations)
**Phase**: 1
**Task ID (phase-local)**: task-01
**Task Path**: phase-1/task-01-test-infrastructure
**Depends On**: None
**Issue**: none
**Milestone**: M0 ([ROADMAP section 1](../../../ROADMAP.md#1-product-goal-and-milestones))
**Verification rung required**: 2 (EditMode, XML parsed), plus a PlayMode smoke run (rung 3)
**Revisit before executing**: none

## Objective

Create the first real assemblies (`SCS.Core`, `SCS.Runtime`) and the EditMode/PlayMode test assemblies, with a small, meaningful first piece of code and tests. Add `tools/unity/run-tests.sh`, which runs either test platform headlessly and fails honestly (zero tests counts as a failure).

## Why it matters

Every later block proves itself with tests (AGENTS.md constraint 13, verification ladder rungs 2–3). A runner that parses the results XML is what makes "tests pass" a fact rather than an exit code: the Unity Test Framework exits 0 even when no test ran. Engine-free `SCS.Core` is where the timebase, DSP, tracking and association logic will live (ROADMAP section 2, rule 4).

## Concepts you will learn

- **Assembly definitions (`.asmdef`)**: Unity compiles scripts into assemblies. Without asmdefs, everything lands in `Assembly-CSharp` and every change recompiles everything. An asmdef draws a boundary: it names its references, its platforms, and whether it may use `UnityEngine` at all (`noEngineReferences`). That boundary keeps `SCS.Core` free of Unity APIs, so it can be tested quickly and reasoned about like plain C#. Links: [Unity: organize scripts into assemblies](https://docs.unity3d.com/6000.0/Documentation/Manual/assembly-definition-files.html), [asmdef reference](https://docs.unity3d.com/6000.0/Documentation/Manual/ScriptCompilationAssemblyDefinitionFiles.html).
- **Unity Test Framework: EditMode vs PlayMode**: EditMode tests run inside the Editor without entering Play Mode; they are fast and ideal for pure logic. PlayMode tests start the player loop, so `MonoBehaviour` lifecycles, coroutines and frames run; they test behavior. Test code lives in its own asmdef that references NUnit and is compiled only with `UNITY_INCLUDE_TESTS`. Links: [Test Framework manual](https://docs.unity3d.com/Packages/com.unity.test-framework@1.4/manual/index.html), [EditMode vs PlayMode](https://docs.unity3d.com/Packages/com.unity.test-framework@1.4/manual/edit-mode-vs-play-mode-tests.html), [create a test assembly](https://docs.unity3d.com/Packages/com.unity.test-framework@1.4/manual/workflow-create-test-assembly.html).
- **NUnit**: the assertion and test-runner library Unity builds on: `[Test]`, `[TestCase]` for table-driven tests, `Assert.That(…, Is.EqualTo(…))`. It writes results as NUnit XML, which the runner script parses. Link: [NUnit intro](https://docs.nunit.org/articles/nunit/intro.html).
- **Batchmode and the zero-test trap**: `-batchmode -runTests` runs tests without the GUI. Per the Test Framework source, exit codes are 0 ok, 2 failed, 3 run error, 4 platform not found, and a run where no test executed **also exits 0**. Pass `-quit` with `-runTests` and the runner may exit before writing results. So the script must read `<test-run total=… failed=…>` from the XML. Links: [command-line reference](https://docs.unity3d.com/Packages/com.unity.test-framework@1.4/manual/reference-command-line.html), [Editor command-line arguments](https://docs.unity3d.com/6000.0/Documentation/Manual/EditorCommandLineArguments.html), repo doc `docs/ai-knowledge/development/headless-verification.md`.

## Context

- Assembly layout to follow: `SCS-Unity-Project/AGENTS.md` "Planned assembly layout". Create a folder only together with real content (no empty folders; constraint 6).
- Assembly reference direction (ROADMAP section 2, binding for every later plan): `SCS.Core` references nothing; `SCS.Android`, `SCS.XREAL` and `SCS.Replay` reference `SCS.Core` only; `SCS.Runtime` is the composition root and references `SCS.Core`, `SCS.Android`, `SCS.Replay` and (gated by `SCS_XREAL`) `SCS.XREAL`; `SCS.Editor` may reference the runtime assemblies (`SCS.Core`, `SCS.Runtime`, `SCS.Android`, `SCS.Replay`, gated `SCS.XREAL`) but never `SCS.XREAL.Editor`, which already references `SCS.Editor` (that would be a cycle); test assemblies reference what they test. Hooks that lower assemblies need (HUD lines, the event sink, permissions) are interfaces or registries in `SCS.Core`. This block writes the rule into `SCS-Unity-Project/AGENTS.md` next to the planned layout, so every later asmdef change is checked against it. The same edit records two layout facts later plans rely on (planning review round 3): (1) besides the one EditMode and one PlayMode test asmdef, tests of `SCS_XREAL`-gated code go in an extra test asmdef gated the same way (for example `SCS.Tests.EditMode.XREAL`, added by `timebase-replay` `phase-3/task-05-xreal-device-sources`); (2) generated build artifacts in gitignored folders (`Assets/Scenes/` with `Assets/Scenes.meta`, `Assets/SCS/Generated/` with its `.meta`; ROADMAP convention 7) are a deliberate exception to the commit-with-`.meta` rule, approved by the owner on 2026-12-24 and recorded in root AGENTS.md constraint 6; the note here only points to it.
- `Packages/manifest.json` already lists `com.unity.test-framework` 1.6.0 (the editor-bundled line; the registry's `latest` tag is 1.4.6, and the 1.4 docs are the newest published manual). Do not change it.
- The first real code is **`ProductVersion`** in `SCS.Core` (`Assets/SCS/Core/Versioning/ProductVersion.cs`): an immutable value type that parses, compares and formats dotted version strings with an optional suffix. Examples: XREAL SDK `3.1.9`, Unity `6000.0.85f2`, Control Glasses `3.1.2.20260626155612`. Later blocks use it in the session manifest and in device info (task-04), so its tests are useful, not a placeholder.
- `SCS.Runtime` gets a small `RuntimeInfo` static (`Assets/SCS/Runtime/Diagnostics/RuntimeInfo.cs`) exposing `Application.version`, `Application.unityVersion` and `Application.platform` as `ProductVersion`s or strings, which the PlayMode smoke test reads.
- The headless commands and the XML check are in `docs/ai-knowledge/development/headless-verification.md`. That doc says "nothing here has been run on this project yet"; this block runs it for the first time and updates it.
- Unity location: `UNITY` environment variable, as in AGENTS.md key commands (`<Hub installs location>/6000.0.85f2/Unity.app/Contents/MacOS/Unity`). Never hard-code a machine path.

## Before You Start

- [ ] Every task in `Depends On` is `complete` or `adapted` with review `passed` or `waived` on the plan branch (merged)
- [ ] This task's `status.md` is not already `in-progress` or `complete` (if it is, investigate first)
- [ ] Read `docs/ai-knowledge/development/headless-verification.md`, `SCS-Unity-Project/AGENTS.md`, ROADMAP section 7 (learning-mode gates)
- [ ] The Editor is closed for batchmode (`ls SCS-Unity-Project/Temp/UnityLockfile` shows nothing), or the owner agrees to close it
- [ ] `UNITY` points at the 6000.0.85f2 editor

## Scope

**In**: `SCS.Core` and `SCS.Runtime` asmdefs with first content; the assembly reference-direction rule in `SCS-Unity-Project/AGENTS.md`; EditMode and PlayMode test asmdefs with tests; `tools/unity/run-tests.sh`; optional `tools/unity/unity-env.sh` (shared helpers: locate Unity, check the lock file, artifacts dir); KB doc update.
**Out**: `SCS.Android` (task-04), build scripts (task-02), Unity CLI adoption (only if kill criterion 2 trips), CI (no hosted Unity CI on a Personal license; RESEARCH).

## File Ownership

Paths in this table are repo-relative. Short paths starting with `Assets/`, `Packages/` or `ProjectSettings/` (in Do NOT Modify and the steps) are relative to `SCS-Unity-Project/`.

| File | Action | Notes |
|------|--------|-------|
| `SCS-Unity-Project/Assets/SCS/Core/SCS.Core.asmdef` | create | `rootNamespace: SCS.Core`, `noEngineReferences: true`, `autoReferenced: false` |
| `SCS-Unity-Project/Assets/SCS/Core/Versioning/ProductVersion.cs` | create | Parse/compare/format; no Unity APIs |
| `SCS-Unity-Project/Assets/SCS/Runtime/SCS.Runtime.asmdef` | create | References `SCS.Core` |
| `SCS-Unity-Project/Assets/SCS/Runtime/Diagnostics/RuntimeInfo.cs` | create | Static info read by the smoke test |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/SCS.Tests.EditMode.asmdef` | create | Editor-only; references `SCS.Core`, NUnit; `UNITY_INCLUDE_TESTS` |
| `SCS-Unity-Project/Assets/SCS/Tests/EditMode/Versioning/ProductVersionTests.cs` | create | Table-driven tests |
| `SCS-Unity-Project/Assets/SCS/Tests/PlayMode/SCS.Tests.PlayMode.asmdef` | create | References `SCS.Core`, `SCS.Runtime`, NUnit |
| `SCS-Unity-Project/Assets/SCS/Tests/PlayMode/RuntimeSmokeTests.cs` | create | One `[UnityTest]` that yields a frame and reads `RuntimeInfo` |
| `.meta` files for every asset and folder above | create (by import) | Never by hand (constraint 6) |
| `tools/unity/run-tests.sh` | create | POSIX `sh`, executable |
| `tools/unity/unity-env.sh` | create (optional) | Sourced helper |
| `docs/ai-knowledge/development/headless-verification.md` | modify | First-run facts, script usage |
| `SCS-Unity-Project/AGENTS.md` | modify | "Planned assembly layout": add the reference-direction rule, the gated-test-asmdef pattern (`SCS.Tests.EditMode.XREAL`) and a pointer to the generated-artifact exception (approved by the owner 2026-12-24 and already recorded in root AGENTS.md constraint 6; additive, root AGENTS.md is not changed by this block) |

### Do NOT Modify

- `SCS-Unity-Project/Assets/SCS/Editor/**`, `Assets/Scenes/**`, `tools/device/**`, `tools/unity/build.sh`, `docs/ai-knowledge/development/build-and-deploy.md`: owned by phase-1/task-02-build-and-deploy
- `docs/ai-knowledge/README.md`: owned by phase-1/task-02 this phase (its index row for headless-verification gets the date refresh there, or `check-kb-index` reports it at task-02)
- `Packages/manifest.json`, `ProjectSettings/*`, `ProjectVersion.txt`

## Implementation Steps

### Step 1: Explain assemblies and lay out the boundary
Explain asmdefs and why `SCS.Core` is engine-free (testability, fast compile, no main-thread coupling). Show the planned layout, the reference direction (which assembly may reference which, and why a cycle such as `SCS.XREAL` → `SCS.Runtime` → `SCS.XREAL` cannot compile), and what this block creates. Add the rule to `SCS-Unity-Project/AGENTS.md`, together with the gated-test-asmdef pattern and the generated-artifact exception (approved by the owner on 2026-12-24 and written into root AGENTS.md constraint 6; this block only points to it). Alternatives rejected: a single runtime assembly (couples logic to Unity APIs); putting tests in `Assembly-CSharp` (tests cannot reference it; Test Framework docs).

### Step 2: `ProductVersion` in `SCS.Core`
Write the asmdef and `ProductVersion` (numeric components, optional suffix such as `f2`, `Preview`, `CompareTo`, `Equals`, `TryParse`, `ToString`). Explain the value-type design and how suffixes are ordered. Unity's `6000.0.85f2` has a letter channel; keep it as an opaque suffix that compares after the numbers, documented in XML comments. Show the code. Reject: `System.Version` (only 4 numeric parts, no suffix; Control Glasses has 4 parts plus Unity's letter forms).

### Step 3: EditMode tests
Write the test asmdef and `ProductVersionTests` using `[TestCase]` tables: parsing valid and invalid strings, ordering, equality, round-trip formatting. Explain NUnit's constraint model and why table-driven tests suit a parser. Run in the Editor's Test Runner once to show the owner.

### Step 4: `SCS.Runtime` and the PlayMode smoke test
Write the `SCS.Runtime` asmdef, `RuntimeInfo`, and the PlayMode test (`[UnityTest]` coroutine that yields one frame and asserts `RuntimeInfo` values are non-empty). Explain what PlayMode adds: the player loop, frames, `MonoBehaviour` lifecycle. Note that XR is not initialized in Editor PlayMode tests here; XR behavior is verified on device.

### Step 5: `tools/unity/run-tests.sh`
POSIX `sh` script: `run-tests.sh EditMode|PlayMode [--filter X]`.
1. Resolve `UNITY` (error with a clear message if unset).
2. Refuse to run if `SCS-Unity-Project/Temp/UnityLockfile` exists.
3. `mkdir -p artifacts`.
4. Run `-batchmode -runTests -testPlatform … -testResults "$PWD/artifacts/{platform}.xml" -logFile artifacts/{platform}.log`, without `-quit`. Add `-nographics` for EditMode only.
5. Parse `total` and `failed` with the sed snippet from the KB.
6. Print `PASS: N tests` or `FAIL: total=… failed=…` plus the Unity exit code, and exit non-zero on `total=0`, `failed>0` or a missing XML.

Explain each exit path and show the script. Reject: trusting Unity's exit code (zero-test trap); hosted CI (Personal license).

### Step 6: First headless runs and the KB update
Run an import/compile pass (rung 1) and check the log for `error CS`. Then run `run-tests.sh EditMode` and `run-tests.sh PlayMode`. Prove the zero-test trap is handled: run once with a filter that matches nothing and show the script fails. Update the KB doc with the first-run facts:
- the observed exit codes;
- whether batchmode licensing worked on this machine;
- the run times as observed (stated as single observations, not benchmarks);
- the script usage.

## Testing

- [ ] `ProductVersionTests` (EditMode): at least valid/invalid parsing, ordering incl. suffixes, equality, round-trip → serves "Assemblies and test runner work"
- [ ] `RuntimeSmokeTests` (PlayMode) passes → same
- [ ] `run-tests.sh EditMode` → `PASS` with `total > 0`; `run-tests.sh PlayMode` → `PASS`
- [ ] Negative check: a non-matching `--filter` makes the script exit non-zero (zero-test trap)
- [ ] Import log has no `error CS` / `Scripts have compiler errors`
- [ ] Existing code still compiles (settings scripts, `SCS.XREAL`)
- [ ] `pre-commit-check` passes (includes `.meta` pairing)
- Test data: none (pure logic)

## Documentation / KB Updates

- [ ] `docs/ai-knowledge/development/headless-verification.md`: replace "nothing here has been run" with first-run facts and `tools/unity/run-tests.sh` usage; `last_updated` from `date`
- [ ] AGENTS.md "Key commands" mentions "no wrapper scripts or tests exist yet". Leave AGENTS.md to the owner, but list this as a follow-up in the task report (one-line change suggestion)
- [ ] Run `check-kb-index` (index row date refresh lands with task-02, which owns the README this phase)

## Owner Review Checklist

- [ ] `SCS.Core.asmdef` has `noEngineReferences: true`; nothing in `SCS.Core` uses `UnityEngine`
- [ ] The reference-direction rule is in `SCS-Unity-Project/AGENTS.md`, and the new asmdefs follow it (`SCS.Runtime` → `SCS.Core`, nothing → `SCS.Runtime`)
- [ ] `SCS-Unity-Project/AGENTS.md` also names the gated test asmdef pattern and points to the generated-artifact exception in root AGENTS.md constraint 6 (approved 2026-12-24)
- [ ] Every new folder and asset has its `.meta`, created by an import
- [ ] Tests assert behavior, not implementation details; the test names read as specifications
- [ ] The script never passes `-quit` with `-runTests` and fails on `total=0`
- Questions you should be able to answer:
  - Why does an engine-free assembly make tests faster and design cleaner?
  - When would you write a PlayMode test instead of an EditMode test?
  - What exactly is the "zero-test trap", and how does the script defend against it?
  - Where do the results XML and log go, and why are they not committed?

## Completion Criteria

- [ ] Both test platforms pass headlessly with `total > 0`, `failed = 0`, and the runner output is recorded in `status.md` Artifacts
- [ ] The negative (zero-test) check is shown to fail the script
- [ ] KB doc updated
- [ ] Changes committed on `task/foundations/phase-1/task-01-test-infrastructure` (after the owner's review)
- [ ] `status.md` updated

## Kill Criteria

- Batchmode cannot produce a results XML with `total > 0` after the KB doc's checks (license, lock file, assemblies). Stop and raise plan kill criterion 2.

## Risks, Open Questions, Decisions Needed

- Risk: the batchmode license works only when the Hub has signed in recently (community reports). Mitigation: record what happened in the KB.
- Risk: the PlayMode run with the Android build target imports slowly or behaves differently. Mitigation: keep the smoke test free of XR and platform code.
- Open: should `ProductVersion` treat `Preview` suffixes as lower than releases (semver-like)? Provisional: yes, documented in the type and tested.
- Decision needed: none.
