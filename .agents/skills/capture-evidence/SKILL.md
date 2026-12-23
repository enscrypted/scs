---
name: capture-evidence
description: >-
  Captures local evidence that a plan task works end to end: screenshots,
  bounded screen recordings, filtered device logs and API responses from an
  Android device (adb), an iOS simulator, the desktop or a browser tool. Media
  stays in the repo's gitignored .qa/evidence/ folder and is never committed or
  uploaded; the task's status.md records only the path. Opt-in. Use when a task's completion
  criteria need a live run and the user wants recorded proof.
---

# Capture Evidence

## Context Required
MEDIUM-CONTEXT: the task's `task.md` (Completion Criteria), the plan `overview.md` (Success
Criteria), `.qa/config.md` if present, and the repo's `AGENTS.md` (device and privacy rules).

## Privacy (hard rule)

Screen, camera and microphone captures, and verbose device logs, can contain **bystanders, other
people's speech, notifications, and personal data**.

- Media stays in the local evidence store (`.qa/evidence/`, gitignored). **Never commit, upload,
  attach, or paste it anywhere.**
- **Do not open or read captured images or videos yourself** (reading them sends them to the model
  provider) unless the user explicitly consents for that specific capture. Report file names instead.
- Prefer text evidence you can read safely: tag-filtered logs, API JSON, test output.
- Camera and microphone scenarios use synthetic or consenting sources only. If a live session could
  capture people who have not agreed, stop and ask.
- Redact tokens, cookies and personal data from logs and API captures before writing them.
- The repo's `AGENTS.md` privacy or device rules take precedence when stricter.

## Triggers

### Automatic
- Only when the repo opts in: `execute-task`'s verification step calls this skill for criteria that
  need a live run **if** `.qa/config.md` front matter has `evidence: on`. Otherwise `execute-task`
  only mentions that the skill exists.

### Manual
- `/capture-evidence {plan-slug}/{task-path} [ISSUE-REF]`
- "record evidence for this task", "capture proof that this works on the device"

## Where things go

One location for all evidence, shared with `run-scenarios`:

```text
.qa/evidence/<plan-slug>/<task-path>/   (repo root of the main checkout; gitignored)
  README.md     scenario table you write (Step 4)
  notes.log     UTC trail written by the helper (init, notes, shots, recordings)
  *.png *.mp4 *.mov *.log *.json
```

`.qa/evidence/` must be gitignored (the agent-harness managed `.gitignore` block includes it); `init`
checks with `git check-ignore` and refuses otherwise — offer to add the line, never capture into a
committable path. The store is always under the **main** checkout, even when you run from a task
worktree: `git worktree remove` deletes a worktree's ignored files, and the evidence must outlive
it. Nothing under `.qa/evidence/` is committed; the task's `status.md` gets the repo-relative path.
The helper's state lives inside `.git/` (per worktree).

Helper: `sh <skill-dir>/scripts/evidence.sh help` (POSIX sh, run from inside the repo). Drivers and
their commands: `references/drivers.md`. Read `references/capture-gotchas.md` once before the
first run.

## Instructions

### Step 1: Decide the scenarios before touching anything
Read the task's Completion Criteria and the overview's Success Criteria. Write one scenario per
criterion a live run can prove, each with: the trigger you will perform, the log line or API
response that proves the code path ran, and what should be visible. Criteria only tests can prove
are not evidence; skip them. Check the Privacy rules against each scenario now.

### Step 2: Init
```sh
sh <skill-dir>/scripts/evidence.sh init {plan-slug} {task-path} [ISSUE-REF] [--driver auto|android|ios-sim|desktop|web]
```
`auto` probes for an authorized adb device, then a booted simulator, then the desktop. Use
`--serial` (adb) or `--udid` (simulator) when more than one is attached.

### Step 3: Run each scenario
1. `evidence.sh note "create task 'Write docs' in project Alpha"` **before** the trigger.
2. Start bounded recordings if the scenario needs video: `evidence.sh rec <scenario> --max-seconds 30`.
   For two surfaces at once, name them `<scenario>-a` and `<scenario>-b` and pass `--driver` for the
   second (`references/terminal-surface.md` shows a narrated terminal as the second surface).
3. Perform the trigger (UI automation, a runner script, or `curl` for an API).
4. Poll for the proof line in the log (`grep -c` in a loop with a timeout), never a fixed sleep.
   Then `evidence.sh shot <scenario>-result`.
5. `evidence.sh stop` (stops only recordings this helper started and collects the files). For a
   two-surface scenario, `evidence.sh stitch <scenario>` builds `<scenario>-combined.mp4`.
6. Save text evidence: `evidence.sh logs <scenario> <filter>` (always filter: `-s MyApp:*` on
   Android, `--predicate ...` on the simulator), and API bodies with `evidence.sh add <file> api-NN-<what>.json`.

### Step 4: Write the store README
In the evidence store (`evidence.sh status` prints its location), write `README.md`: one row per
scenario.

| Scenario | Trigger (UTC) | Proof in log / API | Result | Criterion proved | Files |
|---|---|---|---|---|---|

Take times from `notes.log`. Add **Known items** (anything observed that is not this task's defect)
and a **Cleanup state** line (test data left behind, devices left in a changed state). If any run
used shortened timings, flags or environment overrides, put a warning at the top listing the test
value and the real value side by side, and label every number in the table as a test value.

### Step 5: Record in status.md
```sh
sh <skill-dir>/scripts/evidence.sh index
```
This prints an Artifacts entry: the repo-relative store path (`.qa/evidence/{plan-slug}/{task-path}/`),
the scenario rows from the store README, and the file names. It rewrites absolute paths under the
repository (physical, symlinked, or spaced spellings) to repo-relative ones and warns on stderr if a
local path survives (fix that row by hand). Paste it under the task's `status.md`
Artifacts, add each scenario that could not run live with the reason, and commit `status.md` with
the task's next commit. Nothing else from the evidence store is committed.

## Completion Criteria
- [ ] Every live-provable completion criterion has a README row with evidence behind it
- [ ] Nothing under `.qa/evidence/` is committed or tracked; `status.md` holds no media, personal data, or absolute paths
- [ ] No captured media was opened by the agent or sent anywhere without the user's consent
- [ ] `status.md` Artifacts updated

## Exception Protocol
- Skip when the task's criteria are fully provable by automated tests; tests are the better evidence.
- Skip (and say why) when no device, simulator or display is available; do not fake a capture.
- Stop and ask when a capture could include people who have not consented, or when the repo's
  `AGENTS.md` forbids screen or camera capture for this project.
- Skip uploads entirely: if the user wants evidence in an issue or PR, they attach it themselves.

## Output
- `.qa/evidence/{plan-slug}/{task-path}/` (gitignored) with media, filtered logs, API captures, `notes.log` and `README.md`
- A `status.md` Artifacts entry with the repo-relative path, ready to commit with the task
- A short report listing files and any scenarios not run live

## Examples
```text
/capture-evidence task-sharing/phase-1/task-02-share-link PROJ-123
→ init --driver android; for "shared link opens the task read-only":
    note → rec share-link --max-seconds 30 → open link via adb intent → poll logcat for
    "TaskViewer: readOnly=true" → shot share-link-result → stop → logs share-link -s TaskViewer:*
→ README.md table (1 scenario) in .qa/evidence/task-sharing/phase-1/task-02-share-link/
→ index → Artifacts entry pasted into status.md
→ report: files share-link.mp4, share-link-result.png, share-link.log; media not opened by the agent
```
