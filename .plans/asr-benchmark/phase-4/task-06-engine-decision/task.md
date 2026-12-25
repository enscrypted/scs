# Task: Engine and model decision (D6)

**Plan**: Streaming offline ASR benchmark on the S25 CPU (asr-benchmark)
**Phase**: 4
**Task ID (phase-local)**: task-06
**Task Path**: phase-4/task-06-engine-decision
**Depends On**: phase-3/task-05-sustained-thermal-runs
**Issue**: none
**Milestone**: [M1 One speaker, quiet room](../../../ROADMAP.md#1-product-goal-and-milestones)
**Verification rung required**: none on the Unity ladder (ROADMAP convention 15). Evidence: `pytest: N passed` for `compare.py`, which regenerates the comparison table from the committed result files and pulled JSONL so every number in the report is reproducible, plus the owner's decision; no new measurements
**Revisit before executing**: none (this task consumes the results)

## Objective

Build `tools/asr-bench/compare.py`, which regenerates the comparison table from the result data, then write the decision report for D6 (engine and model for M1), record the decision and its reasons in the overview, RESEARCH.md and a new KB doc, check that RESEARCH.md's license rows (written by phase-1/task-02-bench-app-skeleton) match exactly what was used, and hand `asr-integration` everything it needs (integration route, native library notes, desktop availability for D9, VAD notes for D7).

Why a separate block rather than folding this into task-05: task-05 is a set of long device sessions; this block is Mac-side analysis with a tested script and an owner decision. Together they would not fit one reviewable sitting, and the decision needs all sustained results in hand.

## Why it matters

`asr-integration` builds the whole speech path on this choice. A traceable decision — numbers from result files, licenses checked, integration risks named — prevents re-litigating it and makes it easy to revisit if later measurements (in-app load test, NPU track) disagree.

## Concepts you will learn

- **Reproducible analysis**: a table typed by hand drifts from its data; a small script that reads the result files and prints the table (tested with fixture files) makes every cell traceable and lets a later re-run overturn the decision mechanically.
  - https://docs.pytest.org/
- **Multi-criteria decisions with measured evidence**: list criteria and their order of importance with the owner *before* reading the comparison table (accuracy on glasses speech, first-partial and finalization latency tails, sustained behavior, memory/APK size, license, integration effort), then compare. Ties and trade-offs are written down, not hidden.
- **Integration risks in Unity/IL2CPP**: native libraries in AARs, duplicate `libc++_shared.so` and ONNX Runtime copies across plugins (Unity needs exactly one `libc++_shared.so`, SCS-Unity-Project/AGENTS.md), and IL2CPP's inability to marshal closure-capturing native callbacks (prefer polling or static callbacks).
  - https://k2-fsa.github.io/sherpa/onnx/android/index.html
  - https://moonshine-voice.readthedocs.io/en/latest/quickstart/
- **Licenses in a GPL-3.0 app**: Apache-2.0 and MIT code/models are GPL-3.0-compatible; model cards can carry extra terms; the demo APK will be distributed (roadmap D13), so every shipped artifact needs its license and attribution recorded now.
  - https://www.gnu.org/licenses/license-list.html

## Context

- Inputs: `docs/measurements/asr-bench-sherpa-*.md`, `asr-bench-moonshine-*.md`, `asr-bench-sustained-*.md`, the pulled per-run JSONL under `artifacts/asr-bench/` (local, gitignored); RESEARCH.md license rows (task-02) and any license notes in task-03/04 `status.md`; the owner's WER threshold (task-01 status Artifacts / `tools/asr-bench/README.md`).
- `compare.py` uses `scs_eval` (`stats.py`, `wer.py`, `latency.py`) and is invoked as `tools/eval/.venv/bin/python tools/asr-bench/compare.py --results <dir> --out <md>`.
- Decision D6 in ROADMAP section 5; this task also informs D7 (VAD: engine-provided Silero vs own energy VAD, `audio-capture` `task-04-levels-and-vad`) and D9 (Editor ASR backend: sherpa-onnx v2.0.4 ships macOS arm64 Java natives; Moonshine lists macOS support — record what each offers for a Unity Editor on Apple silicon).
- If a plan-level kill criterion tripped, stop and ask the owner; the report becomes the input to the owner's decision instead of a choice. Recording `Tripped: {criterion} — {date}` under the overview's Kill Criteria happens on the plan branch (plan-lifecycle section 3): through `transition-plan --to cancelled` if the owner cancels, or as an owner-approved plan edit if the owner continues with a changed scope.

## Before You Start

- [ ] Every task in `Depends On` is `complete` or `adapted` with review `passed` or `waived` on the plan branch (merged)
- [ ] This task's `status.md` is not already `in-progress` or `complete` (if it is, investigate first)
- [ ] Read ROADMAP section 7; licensing is a risk area (both reviewers + re-review)
- [ ] Agree the criteria order with the owner before opening the comparison

## Scope

**In**: `compare.py` and its tests, decision report, overview Decisions rows (WER threshold copied from task-01, D6 result), RESEARCH.md updates (decision snapshot row for ASR; check the stack-table license rows written by task-02 against what was actually fetched, add task-03/04 license notes, record any dataset-license difference task-01 noted, any version changes), TECHNICAL_DESIGN update only if the design statement changes, new KB doc, KB index update, link from `tools/asr-bench/README.md` to `android/README.md`.

**Out**: new measurements (if data is missing, add a defect or a follow-up run, do not estimate); Unity integration.

## File Ownership

| File | Action | Notes |
|------|--------|-------|
| `tools/asr-bench/compare.py` | create | Reads result files/JSONL, prints the comparison table (Markdown) with n, median, p90, p95, max per cell |
| `tools/asr-bench/tests/test_compare.py` | create | pytest with small fixture result files (synthetic) |
| `docs/measurements/asr-decision-{YYYY-MM-DD}.md` | create | Decision report; its table is `compare.py` output |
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

### Step 1: Criteria and the comparison script
Record the agreed criteria order. Write `compare.py` test-first: fixture result files with known numbers → expected table. Then run it on the real results to build the comparison table, where every cell cites a result file (subset, n, median, p95). Include APK size delta, native libraries added, desktop availability, license per artifact. Explain how to read tails versus medians for captioning.

### Step 2: Recommendation and owner decision
Write the recommendation with reasons and the runner-up (kept as the fallback), then stop for the owner's decision. Record it in the overview Decisions table (with the WER threshold from task-01) and RESEARCH.md decision snapshot.

### Step 3: Records and hand-off
Check that RESEARCH.md's license rows match the artifacts actually fetched (names, versions, SHA-256 in the engine manifests) and add the notes from task-03/04 `status.md`. Write `docs/ai-knowledge/integrations/asr-engine.md`: chosen engine/model/version, config, how it was measured (links to result files), integration route for Unity (AAR, threading, polling, model provisioning from StreamingAssets to `persistentDataPath`), native library notes (ORT copy, `libc++_shared.so`), desktop/Editor option for D9, VAD notes for D7, known failure modes. Run `check-kb-index`.

## Testing

- [ ] `tools/eval/.venv/bin/python -m pytest -c tools/eval/pyproject.toml tools/asr-bench/tests` passes (the explicit `-c` makes these tests use the same pytest configuration as the `scs_eval` package, which `timebase-replay` `phase-2/task-03-clock-domain-probe` installs editable); report `pytest: N passed, M failed`
- [ ] The report's table is exactly `compare.py` output on the result data (re-run and diff)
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
- [ ] `compare.py` and tests pass; the report table regenerates from data
- [ ] RESEARCH.md license rows checked against what was used
- [ ] Documentation / KB updates done
- [ ] Changes committed on `task/asr-benchmark/phase-4/task-06-engine-decision`
- [ ] `status.md` updated

## Kill Criteria

None at block level (plan-level criteria are evaluated from task-03/04/05 results and recorded here if tripped).

## Risks, Open Questions, Decisions Needed

- Decision needed: D6 (owner).
- Risk: results are close and noisy — prefer the option with the better latency tail and simpler integration; record the margin and n so a later re-run can overturn it.
- Open: should both engines stay behind the recognizer interface in `asr-integration`? — provisional: integrate only the chosen one; keep the runner-up documented as the fallback.
