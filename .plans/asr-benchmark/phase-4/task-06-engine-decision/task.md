# Task: Engine and model decision (D6)

**Plan**: Streaming offline ASR benchmark on the S25 CPU (asr-benchmark)
**Phase**: 4
**Task ID (phase-local)**: task-06
**Task Path**: phase-4/task-06-engine-decision
**Depends On**: phase-3/task-05-sustained-thermal-runs
**Issue**: none
**Milestone**: [M1 One speaker, quiet room](../../../ROADMAP.md#1-product-goal-and-milestones)
**Verification rung required**: documentation + owner decision (every number traceable to a result file; no new measurements)
**Revisit before executing**: none (this task consumes the results)

## Objective

Write the decision report for D6 (engine and model for M1), record the decision and its reasons in the overview, RESEARCH.md and a new KB doc, consolidate the phase-2 license records into RESEARCH.md, and hand `asr-integration` everything it needs (integration route, native library notes, desktop availability for D9, VAD notes for D7).

## Why it matters

`asr-integration` builds the whole speech path on this choice. A traceable decision — numbers from result files, licenses checked, integration risks named — prevents re-litigating it and makes it easy to revisit if later measurements (in-app load test, NPU track) disagree.

## Concepts you will learn

- **Multi-criteria decisions with measured evidence**: list criteria and their order of importance with the owner *before* reading the comparison table (accuracy on glasses speech, first-partial and finalization latency tails, sustained behavior, memory/APK size, license, integration effort), then compare. Ties and trade-offs are written down, not hidden.
- **Integration risks in Unity/IL2CPP**: native libraries in AARs, duplicate `libc++_shared.so` and ONNX Runtime copies across plugins (Unity needs exactly one `libc++_shared.so`, SCS-Unity-Project/AGENTS.md), and IL2CPP's inability to marshal closure-capturing native callbacks (prefer polling or static callbacks).
  - https://k2-fsa.github.io/sherpa/onnx/android/index.html
  - https://moonshine-voice.readthedocs.io/en/latest/quickstart/
- **Licenses in a GPL-3.0 app**: Apache-2.0 and MIT code/models are GPL-3.0-compatible; model cards can carry extra terms; the demo APK will be distributed (roadmap D13), so every shipped artifact needs its license and attribution recorded now.
  - https://www.gnu.org/licenses/license-list.html

## Context

- Inputs: `docs/measurements/asr-bench-sherpa-*.md`, `asr-bench-moonshine-*.md`, `asr-bench-sustained-*.md`; `tools/asr-bench/licenses/*.md`; the owner's WER threshold (task-01 status Artifacts / README).
- Decision D6 in ROADMAP section 5; this task also informs D7 (VAD: engine-provided Silero vs own energy VAD, `audio-capture` task-04) and D9 (Editor ASR backend: sherpa-onnx v2.0.4 ships macOS arm64 Java natives; Moonshine lists macOS support — record what each offers for a Unity Editor on Apple silicon).
- If a plan-level kill criterion tripped, this task records it (`Tripped: … — {date}` under Kill Criteria via `transition-plan` rules) and the report becomes the input to the owner's decision instead of a choice.

## Before You Start

- [ ] Every task in `Depends On` is `complete` or `adapted` with review `passed` or `waived` on the plan branch (merged)
- [ ] This task's `status.md` is not already `in-progress` or `complete` (if it is, investigate first)
- [ ] Read ROADMAP section 7; licensing is a risk area (both reviewers + re-review)
- [ ] Agree the criteria order with the owner before opening the comparison

## Scope

**In**: decision report, overview Decisions rows (WER threshold copied from task-01, D6 result), RESEARCH.md updates (decision snapshot row for ASR, stack table rows consolidated from `tools/asr-bench/licenses/`, any version changes), TECHNICAL_DESIGN update only if the design statement changes, new KB doc, KB index update, link from `tools/asr-bench/README.md` to `android/README.md`.

**Out**: new measurements (if data is missing, add a defect or a follow-up run, do not estimate); Unity integration.

## File Ownership

| File | Action | Notes |
|------|--------|-------|
| `docs/measurements/asr-decision-{YYYY-MM-DD}.md` | create | Decision report |
| `.plans/asr-benchmark/overview.md` | modify | Decisions table rows only (single writer at this point) |
| `RESEARCH.md` | modify | Decision snapshot, stack table, license rows |
| `TECHNICAL_DESIGN.md` | modify | Only if the ASR statement changes |
| `docs/ai-knowledge/integrations/asr-engine.md` | create | KB doc (frontmatter, Context keywords) |
| `docs/ai-knowledge/README.md` | modify | Index row via `check-kb-index` |
| `tools/asr-bench/README.md` | modify | Link to `android/README.md`, pointer to results |

### Do NOT Modify

- Result files from earlier tasks (they are evidence; corrections go in a new dated file)
- `SCS-Unity-Project/**`

## Implementation Steps

### Step 1: Criteria and comparison table
Record the agreed criteria order. Build a comparison table where every cell cites a result file (subset, n, median, p95). Include APK size delta, native libraries added, desktop availability, license per artifact. Explain how to read tails versus medians for captioning.

### Step 2: Recommendation and owner decision
Write the recommendation with reasons and the runner-up (kept as the fallback), then stop for the owner's decision. Record it in the overview Decisions table (with the WER threshold from task-01) and RESEARCH.md decision snapshot.

### Step 3: Records and hand-off
Consolidate license records into RESEARCH.md (stack table, check dates). Write `docs/ai-knowledge/integrations/asr-engine.md`: chosen engine/model/version, config, how it was measured (links to result files), integration route for Unity (AAR, threading, polling, model provisioning from StreamingAssets to `persistentDataPath`), native library notes (ORT copy, `libc++_shared.so`), desktop/Editor option for D9, VAD notes for D7, known failure modes. Run `check-kb-index`.

## Testing

- [ ] Every number in the report and KB doc traces to a committed result file (reviewer check)
- [ ] `check-kb-index` passes; `pre-commit-check` passes

## Documentation / KB Updates

- [ ] `docs/ai-knowledge/integrations/asr-engine.md` created; index updated with `check-kb-index`
- [ ] RESEARCH.md and (if needed) TECHNICAL_DESIGN updated

## Owner Review Checklist

- [ ] The criteria order was set before the comparison
- [ ] The decision cites measured numbers with n and tails, and names the fallback
- [ ] Every shipped artifact has a recorded, GPL-compatible license
- [ ] Questions you should be able to answer: Why this engine and model over the runner-up? Which measurement would make you revisit the choice (e.g. the in-app load test)? What native-library conflicts must `asr-integration` handle? Can the Editor run this engine for replay tests?

## Completion Criteria

- [ ] D6 decided by the owner and recorded in the overview, RESEARCH.md and the KB doc
- [ ] Licenses consolidated in RESEARCH.md
- [ ] Documentation / KB updates done
- [ ] Changes committed on `task/asr-benchmark/phase-4/task-06-engine-decision`
- [ ] `status.md` updated

## Kill Criteria

None at block level (plan-level criteria are evaluated from task-03/04/05 results and recorded here if tripped).

## Risks, Open Questions, Decisions Needed

- Decision needed: D6 (owner).
- Risk: results are close and noisy — prefer the option with the better latency tail and simpler integration; record the margin and n so a later re-run can overturn it.
- Open: should both engines stay behind the recognizer interface in `asr-integration`? — provisional: integrate only the chosen one; keep the runner-up documented as the fallback.
