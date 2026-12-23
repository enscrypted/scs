# Assessing Pass Criteria (run-scenarios Step 5a)

Binding rules for `SKILL.md` Step 5 onward. The scenario's status is decided by
its Pass Criteria, one at a time, under these rules. They exist because results
were committed as PASS while a step had failed, was never run, or was checked
against a criterion rewritten mid-run.

1. **Criteria are frozen.** Assess against the Pass Criteria exactly as written
   in the scenario file. Never edit the scenario file, reword a criterion, or
   "correct" an expected value or premise during a run. If a criterion looks
   wrong, the scenario is FAIL with Type `outdated-scenario`; `fix-scenarios`
   repairs it in place after the run (`SKILL.md` Step 7b), and the re-run is a new run.
2. **One Assertions row per criterion.** Criterion is the criterion's name and
   Expected its `expected:` value, both copied verbatim from the scenario file.
   Actual is what you observed, written as a value — quoted text, a count, a
   URL, a record id. "As expected", "looks right", "small" and "matches" are
   judgements, not observations. On a PASS row, Actual quotes (in backticks)
   every value Expected quotes, as the source showed it: write
   `` `Order Summary` on 13 of 13 pages ``, not "title on
   every page"; for a value that must be absent, quote it with its count
   (`` `Draft` 0 times ``). The checker rejects a PASS row whose Actual
   leaves out a quoted Expected value.
2a. **Save the evidence you quote.** Write each oracle's raw output to
   `.qa/evidence/{results-basename}-s{N}-{what}.txt` as the tool produced it:
   `browser_evaluate` / `browser_snapshot` with `filename`, a script or PDF-text
   command redirected with `>`, an HTTP body. Never type or edit an evidence
   file by hand. List the files in the scenario's `### Evidence` section in
   backticks; the checker requires every value a PASS row's Actual quotes
   (3+ characters) to appear in one of them.
3. **Use an independent oracle.** Actual comes from the source the criterion
   names: a page, an HTTP response, a query. The feature under test describing
   itself (a page saying "you have 17 open tasks", a toast saying "saved")
   is the thing being tested, not proof that it is right. A
   criterion with no oracle to compare against is NOT VERIFIED.
4. **Exact match or FAIL.** A row is PASS only when Actual satisfies Expected as
   written. Any mismatch is FAIL — including one you judge minor, cosmetic, a
   wording hedge, or "close enough". Add your opinion in Notes; it does not
   change the Result.
5. **Not exercised is NOT VERIFIED, never PASS.** If a criterion could not be
   exercised as written, its Result is NOT VERIFIED. That covers a step not
   run, a login or role not available, a control the driver could not operate,
   a premise that could not be induced (e.g. the error condition the scenario
   needs), and a check done at a lower layer (model, spec, SQL) when the
   criterion names the UI or the HTTP response.
6. **A relative check only passes a relative criterion.** "Fewer than the
   project total" or "not empty" cannot pass a criterion that names a number or
   a list. Compare against that number or list.

The status table (any FAIL row is FAIL, any NOT VERIFIED row without a FAIL is
BLOCKED, all rows PASS is PASS) is in `SKILL.md` Step 5a.

**A failed step (✗) counts only through the rows it affects:**
- **The app contradicted a criterion.** For example, an error page where the
  criterion expects a result, or a control the criterion requires is missing.
  That row is FAIL, with the step's output as Actual.
- **The run could not observe.** For example, a timeout, a driver error, or a
  login or data problem. The rows it left unreached are NOT VERIFIED, so the
  scenario is BLOCKED.
- **It touched no criterion.** Record it in Notes. The scenario still cannot be
  PASS while a ✗ step stands, so find the criterion it affects. If there truly
  is none, the scenario is BLOCKED and Notes explains why.

FAIL always needs a FAIL row.

**Fixing code during the run.** If you change application code to fix a
failure mid-run, the first attempt still happened: list it under `## Defects`
as `{title} — application-defect: {what failed} — fixed during this run
({files})`, then re-run the whole scenario. Its re-run assertions decide the
status, and `**Commit**` must name what actually ran (e.g. `abc1234 +
uncommitted fix in tasks.js`).

## Recording the status (Step 6)

The `**Status**` line holds the bare status and nothing else — no
"PASS (service layer)", "PASS with warnings" or "PASS — DOM not verified". If
you want to qualify a PASS, a criterion was not observed as written: set that
row to NOT VERIFIED (or FAIL) and let the status follow (Step 5a). A remark
that changes no row goes in Notes. Reasons go in Notes and in the Summary row
of a non-PASS scenario.

Mark the scenario **PASS** only when Step 5a derives PASS.
Mark **FAIL** if any required assertion fails during execution. Every FAIL
must also set **Type** to exactly one of:
- `application-defect` — the app is broken; behaviour contradicts the plan
  and nothing indicates the plan changed
- `plan-deviation` — the app intentionally behaves differently than the
  scenario's Pass Criteria (e.g. a DEFECT-FLAG scenario from
  write-scenarios, or a decision made after the plan was written)
- `outdated-scenario` — the scenario itself no longer matches the feature
  (element renamed, flow restructured); `fix-scenarios` repairs it in place

Mark **BLOCKED** if the scenario could not start — data creation failed, a
required feature flag is off, the driver could not reach the screen, or a
role's credentials are blank — or if it ran but any criterion is NOT VERIFIED
(rule 5 above). Include the exact reason and what the user must do to unblock.

Mark **SKIP** only for scenarios explicitly flagged `**Data**: Needs manual
setup` whose manual setup has not been done (the user has not confirmed it) —
never SKIP for data that could have been created, and never BLOCKED for this
case. A SKIP whose flow is not yet in `## Deferred / Manual QA` is handed to
`fix-scenarios` (`SKILL.md` Step 7b).
