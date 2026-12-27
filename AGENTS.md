# AGENTS.md - AI Agent Instructions

Codex and Cursor read this file directly; Claude Code reads it through `CLAUDE.md` (`@AGENTS.md`). Windsurf, Copilot and Antigravity read it too (frozen support).

---

## QUICK TRIGGERS (Memorize These)

| When | Run automatically, without being asked |
|---|---|
| Session start | Read `docs/ai-knowledge/ai-patterns/mistake-log.md` (the index); open only the matching `mistake-log/<category>.md` tables. Suggest `review-mistakes` once if `Last reviewed` is 30+ days old (or `never` with 5+ entries) or a category has ~25+ rows |
| User says "commit", "stage", "git add" | `pre-commit-check`, before any git write |
| User corrects a real error a future agent would repeat ("that's wrong", "actually...", "you missed...") | `log-mistake`. Clarifications ("also...", "note that...") only update the work |
| KB lookup failed, then you solved it from code | `document-solution` |
| Any `docs/ai-knowledge/` file changed | `check-kb-index` |
| User ends the session ("done", "thanks", "bye") | `session-end-checklist` |
| Before any batchmode run | Confirm the Editor does not have this project open (`SCS-Unity-Project/Temp/UnityLockfile`); batchmode fails on a locked project |

## Project Context

**Spatial Captioning System (SCS)**: an offline, wearable captioning app: readable captions near the person speaking, shown in XREAL glasses driven by an Android phone. Personal, public, solo, GPL-3.0 project. Status: research and an empty Unity shell; **no app code, nothing measured yet**. Source-of-truth docs: `README.md`, `TECHNICAL_DESIGN.md`, `RESEARCH.md`, `TODO.md`, `DEV_SETUP.md`; read the relevant one before designing anything.

| Aspect | Value |
|--------|-------|
| Unity | 6000.0.85f2 (6.0 LTS; the only line XREAL lists). 6000.3 LTS is evaluated at the first XREAL test build (`DEV_SETUP.md`) |
| Unity project path | `SCS-Unity-Project` (Unity specifics: `SCS-Unity-Project/AGENTS.md`) |
| C# | C# 9, .NET Standard 2.1 |
| Pipeline / backend | Not chosen yet / IL2CPP, ARM64 (XREAL requirement); graphics OpenGL ES3 (XREAL requirement) |
| Targets | Android: Galaxy S25 (SM-S931U1) on Android 17 / One UI 9. No phone-only product stage |
| XR / input | XREAL SDK 3.1.x (provisioned locally, never committed) + XREAL One Pro glasses + XREAL Eye camera; Control Glasses app on the phone |
| Native code | None yet. Kotlin/Java/AAR in `Assets/Plugins/Android/`; C/C++ (NDK r27c, CMake) in `SCS-Unity-Project/Native/` only when justified |
| Evidence capture | `.qa/evidence/` only (gitignored, never committed); agents open captured media only with the owner's per-case permission; camera/mic only from synthetic or consenting sources |
| Main branch | `master` |
| Max parallel tasks | 2 (each worktree re-imports `Library/`; the Editor locks an open project; split by assembly, avoid shared scenes/prefabs) |

**Key commands** (no wrapper scripts or tests exist yet; details, exit codes and the XML check: `docs/ai-knowledge/development/headless-verification.md`):
```bash
UNITY="<Hub installs location>/6000.0.85f2/Unity.app/Contents/MacOS/Unity"; P="$PWD/SCS-Unity-Project"
"$UNITY" -batchmode -nographics -quit -projectPath "$P" -logFile artifacts/import.log     # import + compile
"$UNITY" -batchmode -nographics -projectPath "$P" -runTests -testPlatform EditMode -testResults "$PWD/artifacts/editmode.xml" -logFile artifacts/editmode.log   # never add -quit
# Always parse the results XML; <test-run total="0"> is a failure even when the exit code is 0
adb devices -l; adb logcat -s Unity      # device link is wireless adb: docs/ai-knowledge/development/device-debugging.md
```

## Knowledge Base

Index: `docs/ai-knowledge/README.md`. Load only the docs that match the task, never the whole KB.

**KB-First Rule**: before exploring code in an area, check the index. If a doc covers it, read the doc before any grep/read of that code, and re-check the index when you move to another subsystem mid-task. If you explored code and found a reusable pattern, run `document-solution`. If you change behavior a KB doc describes, update the doc.

**Writing KB docs**: also write one when a fix took 3+ files or 5+ exchanges. Use kebab-case names, a `last_updated` date from `date` (never guessed) and a "Context" line with search keywords; run `check-kb-index` after any KB change. KB docs link to the root docs instead of copying them. Mistake log: add a `platform-and-build` or `native-interop` category when an entry fits no starter category.

## Critical Constraints

1. **Offline runtime** - All processing stays on the device: no cloud ASR, analytics, crash upload, Unity Services or ML Kit telemetry. The `INTERNET` permission is allowed (the XREAL SDK reaches the glasses over a USB-Ethernet socket), but the app sends no traffic except on the glasses link (check with an airplane-mode run and a per-UID `dumpsys netstats` record). Dev-time tools may use the network; user audio/video never leaves the device
2. **Measurements are evidence, never estimates** - Never invent, extrapolate or round up a number. Every latency, accuracy, thermal or battery figure names device, Android build, glasses firmware, SDK and Control Glasses versions, editor, model, conditions, sample count, and median plus tail. Otherwise write "not measured". Editor or emulator numbers never stand in for device numbers
3. **Privacy (bystanders)** - Agents work from text (logs, metrics) by default and open screenshots, recordings, camera frames or audio only with the owner's permission for that case; opening media in a hosted agent sends it to that model provider, so never for recordings with non-consenting bystanders, and prefer scripts that output text. Never log bystander transcripts verbosely. Recordings need explicit consent, live in gitignored folders, and are not sent to remote models except as just described. Test fixtures are synthetic or licensed with attribution
4. **Licensing** - Never commit or copy XREAL SDK code or binaries, Qualcomm runtime libraries, or model weights; provision them locally (`DEV_SETUP.md`). Before adding any dependency or model, record its license and check GPL-3.0 compatibility (`RESEARCH.md`); no external GPL/copyleft code or non-commercial/unlicensed weights without the owner's approval. Proprietary-linking questions go to the owner
5. **Product rule** - Abstain rather than mis-attribute: uncertain speech goes to the stable panel. All stages carry one monotonic capture timebase
6. **`.meta` pairs** - Every asset and folder under `Assets/` (and embedded packages) is committed with its `.meta`. Never write, copy, edit or delete a `.meta` by hand; let an import create it, then stage the pair. Move with `git mv` on both. No empty folders. Exception: generated build artifacts (`Assets/Scenes/` with the generated bootstrap scene, `Assets/SCS/Generated/`) are gitignored together with their `.meta` files and never committed
7. **Serialized assets** - Force Text serialization. Change scenes, prefabs and ScriptableObjects through Editor scripts (`-executeMethod`), not by editing YAML. On a merge conflict in `.unity`/`.prefab`/`.asset`, stop and ask
8. **Assemblies** - Code lives in `.asmdef` assemblies, not `Assembly-CSharp`. Platform code behind `#if UNITY_ANDROID && !UNITY_EDITOR` with an Editor stub; XREAL code gated with `versionDefines` so clones without the SDK still compile
9. **C# 9 only** - No file-scoped namespaces, global usings, `required`, raw strings or init-only setters; no records in serialized types
10. **Main thread and hot paths** - Unity APIs are main-thread only; marshal native/`AndroidJavaProxy` callbacks back. No allocations, `GetComponent`/`Find*`, LINQ or closures in `Update`-family methods. No `?.`/`??` on `UnityEngine.Object`. Reflection/JNI targets need `link.xml` or `[Preserve]`
11. **Repo hygiene** - Never commit `Library/ Temp/ Obj/ Logs/ UserSettings/ Build*/`, APKs, recordings, traces or models. Git LFS is not in use; ask before adding large binaries. Never read, print or commit `.env`, keystores or signing passwords
12. **Devices** - Read-only adb (`devices`, `logcat`, `getprop`, `dumpsys`) is fine. Ask before `install`, `uninstall`, `pm clear`, `rm`, `reboot`, `settings`, `tcpip`/`usb` (they drop the wireless link), and never change Samsung DeX, Auto Blocker or XREAL/Control Glasses settings, or glasses firmware, without asking
13. **Tests required** - EditMode tests for logic, PlayMode tests for behavior; sensor-dependent logic is tested by replaying recorded or synthetic sessions (below)
14. **Evidence before "done"** - Report the commands you ran and the highest verification rung reached; never claim more than the evidence shows

## Verification Ladder

Agents cannot press Play, see the Game view, wear the glasses or judge readability. Every completion report names the highest rung reached and asks the user for the rest.
1. Batchmode import/compile with a clean log
2. EditMode tests (results XML parsed, total > 0)
3. PlayMode tests in the Editor, including replay of recorded/synthetic sessions
4. Device build installs over wireless adb and launches from Control Glasses; no errors in `adb logcat -s Unity`
5. **Human on device**: glasses view, caption readability, comfort; measurements recorded per constraint 2

## Testing Approach: Record and Replay

The Editor has no XREAL Eye camera, glasses microphone or real 6DoF (the SDK compiles them out). Code reads sensors only through small interfaces (frames, audio, pose; each sample timestamped on one monotonic clock). Device implementations wrap the XREAL SDK; Editor/test implementations read recorded sessions (frames, PCM, pose JSONL, a manifest of device/firmware/SDK versions). A dev-build-only recorder captures consenting or synthetic sessions to app storage; pull them with `adb pull` into a gitignored folder. Golden sessions live outside git; re-record after any firmware, SDK or Control Glasses change.

## Known Risks

- **Android 17**: XREAL lists it as unverified. The SDK works on the S25 only with workarounds: a local, never-distributed Control Glasses patch, the app's glasses-network binding and a Gradle flag (`DEV_SETUP.md` section 8a). Recheck after any SDK, Control Glasses, firmware or Android update
- The glasses' 2-channel mic stream carries one processed signal (no direction cues, 2026-12-24 probe), so speaker attribution must come from vision and voice continuity (`RESEARCH.md`)

## Things to Avoid

1. **Repeating past proposal errors** (`RESEARCH.md`): fixed-millisecond targets, assumed NPU/Whisper performance, depth mesh or spatial anchors on this hardware, "stereo" treated as "spatial", model tiers from phone names
2. **Unasked upgrades** - Unity, XREAL SDK, packages, `ProjectVersion.txt` or `packages-lock.json`; no preview SDK bump without a pin; no "just in case" packages
3. **Silent `ProjectSettings/*` edits** - Call every change out in the report
4. **Touching generated files** - `.csproj`/`.sln`; reading or deleting `Library/` (ask: a reimport takes minutes)
5. **Over-engineering** - Only make directly requested changes; match existing patterns

## Working Agreement (learning project)

SCS is a hands-on learning project: the owner reviews every building block and must understand it.

- **Plan first**: work comes from `.plans/` (the roadmap `.plans/ROADMAP.md` plus component plans made of blocks; execution gates in its section 7). Implement only the block you were given; never start the next block without the owner's go-ahead.
- **In a block**: explain the concept, the approach and the alternatives you rejected before writing code. Write code in small steps; show each step with a plain-language explanation of what it does and why. Run its tests, then stop for the owner's review before committing.
- **Ask first for**: anything outside the block plan, plan changes, every commit, push, PR and merge, releases, and destructive git (force-push, `reset --hard`, `clean`, history rewrite).
- **Review**: every AI-authored change is reviewed by an agent that did not write it: a fresh-context `reviewer`, plus a cross-agent review (another harness or model family). At most 3 rounds, then stop and bring the open findings and options. Reviewed plan tasks merge locally into `plan/{slug}`; each plan ships as one PR.
- **Risk areas** (both reviews, then re-review): native interop, permissions, audio/camera capture, privacy and recordings, licensing of new dependencies/models, timebase and speaker attribution, serialization, signing, frame budget

## Skills & Agents

Skills: `.claude/skills/` (Claude) | `.agents/skills/` (Codex, Cursor). Agents: orchestrator, planner, implementer, reviewer, researcher, tester, test-writer, documenter. Full list: `list-skills` or `docs/ai-commands/TRIGGER-CHECKLIST.md`.

| Skill | When |
|---|---|
| `pre-commit-check` · `log-mistake` · `check-kb-index` · `session-end-checklist` | Mandatory triggers above |
| `document-solution` · `save-session` · `review-mistakes` | Capture a reusable fix · hand off a long session · prune the mistake log |
| `check-test-coverage` | After implementing a feature or fix |
| `grill` · `promptcraft` | Pressure-test an idea or plan · write an agent brief |
| `create-plan` · `create-bug-plan` · `add-defect` | Plan a feature (from `TODO.md` milestones) · plan a bug fix · log a defect against a plan |
| `execute-task` · `execute-plan` | Run one plan task · run the remaining tasks in waves |
| `manage-contracts` · `transition-plan` | Interfaces between parallel plan tasks · cancel, complete or archive a plan |
| `write-scenarios` · `run-scenarios` · `fix-scenarios` · `capture-evidence` | On-device scenarios (unity-android driver) and local adb evidence, text only per constraint 3 |
| `read-agent-session` · `framework-doctor` · `upgrade-framework` · `setup-repo` | Resume another harness's session · harness health · upgrade · install |
| `check-agent-drift` · `cleanup-sessions` · `harvest-skill` | Maintenance |

## Quick Reference

| Task | Command |
|------|---------|
| Is the Editor open? | `ls SCS-Unity-Project/Temp/UnityLockfile` (exists = open: close it first) |
| Device link | `adb devices -l` (wireless; pairing and mDNS: `device-debugging.md`) |
| App logs | `adb logcat -s Unity` |
| Harness health | `sh .agent-harness/scripts/doctor/run-doctor.sh .` |
| Fresh clone | `git submodule update --init` (agent tooling only; not needed to open or build the Unity project) |

## REMEMBER (End of File)

Before responding, check:
1. **Corrected?** Real error → `log-mistake`; clarification → just update the work
2. **Committing or staging?** → `pre-commit-check`
3. **Ending the session?** → `session-end-checklist`
4. **Solved something complex without a KB doc?** → `document-solution`
5. **Claiming done?** → name the verification rung reached, and never present an estimate as a measurement

Detect and execute automatically.
