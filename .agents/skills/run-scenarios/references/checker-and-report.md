# Results checker and HTML report (run-scenarios Steps 7b and 7c)

Both scripts ship in this skill's `scripts/` folder (`<skill-dir>` below is the
directory holding `SKILL.md`). They need Node 18 or newer and no dependencies.
Both are CommonJS and use the `.cjs` extension so they run in repos whose
`package.json` sets `"type": "module"`.

## Screenshots (Step 5 item 6)

Screenshot the final assertion. When the screen shows the state that decides the
scenario's last Pass Criterion, take a screenshot and save it as
`.qa/evidence/{results-basename}-s{N}-{what}.png`. List it under the scenario's
`### Evidence`, after any other screenshots of that scenario: the Step 7c report
shows the last image listed beside the final assertion and the others as
supporting screenshots. Do this for PASS and FAIL alike. Before each screenshot,
mask the signed-in user's email address on the page (replace it with
`[signed-in user]`), and never capture a password. If the screen can show
people who did not consent (a live camera feed, microphone captions), follow
the driver's privacy rule: withhold the screenshot and note it under
`### Evidence`. When the last criterion is
observed outside the UI (a backend query, PDF text, an HTTP body, a log),
screenshot the screen that leads to it if there is one; otherwise the report
shows that scenario's first text evidence file instead and counts it as missing
a screenshot.

`.qa/evidence/` holds raw run evidence and is local: add it to the repo's
`.gitignore` and commit only the results file. Every driver writes its
screenshots here; a screenshot saved anywhere else is invisible to the report. <!-- CUSTOMIZE: evidence directory (default `.qa/evidence/`) -->

## Step 7b: what the checker verifies

`--report` saves the checker's output to a file next to the run's screenshots
(`.qa/evidence/` is gitignored), named after this run's results file so a
re-run never overwrites an earlier run's report.

The checker re-derives every scenario status and the verdict from the
Assertions tables and step marks, and reports `[PASS]`, `[FAIL]`,
`[INCOMPLETE]`, `[NOT RUN]` or `[INVALID]` (the file contradicts itself — e.g. a PASS with a
FAILed or NOT VERIFIED assertion, a failed step, a qualified PASS, or a Summary
row that disagrees with its block).

It also holds each PASS row to three references outside the runner's own
judgement, and reports `[INVALID]` when one disagrees:
- **its Expected** — Actual must quote every value Expected quotes (`<…>`, `…`
  and date formats such as `MM/DD/YYYY` match anything);
- **the scenario file** named by `**Scenario file**:` — every scenario has a
  block, every `— expected:` criterion has a row under its own name, and the
  row's Expected keeps every value the criterion quotes;
- **the evidence** listed under `### Evidence` — every value Actual quotes is in
  one of those files. `--require-evidence` makes a PASS scenario with no
  evidence file, or a listed file that is missing, an error.

These catch a value left out, weakened or never observed. They cannot catch a
false value written into both Actual and an evidence file —
`references/assess-criteria.md` rule 2a (raw tool output only) is what prevents that.

## Step 7c: the HTML report

Build a self-contained HTML report for this run's results file. It embeds
every screenshot, so it opens offline and can be shared as one file:

```bash
node <skill-dir>/scripts/build_qa_report.cjs .qa/features/{area}/results/{results-basename}.md \
  --title "{TICKET-ID} — {feature in a few words}"
```

It writes `.qa/evidence/{results-basename}-report.html` (gitignored; it embeds
the screenshots, so never commit or upload it). Run it from the checkout that
holds the run's evidence: paths resolve against the
results file's repo, then the current directory. Each run builds its own report, so a `fix-scenarios` re-run gets a
new `-run{N}` report and the earlier one is kept.

The report is generated, never hand-written: statuses, assertions and the
checker outcome come from `check_qa_results.cjs`, and the screenshots
are the image files listed under each scenario's `### Evidence` (Step 5 item
6). Read the script's last output line. When it lists
`scenarios without a screenshot` or `missing evidence files`, say so in
Step 8. Do not add screenshots afterwards to fill the gap: the results file
records what this run captured.

## How both scripts find scenario blocks

A heading at any level (`##`, `###`, …) whose text starts with `Scenario` or
`S<n>` opens a scenario block; the next heading at the same or a shallower
level closes it, and deeper headings (`### Assertions`, `### Evidence`) are its
sections. `check_qa_results.cjs` and `build_qa_report.cjs` use this same rule,
so evidence in the report always lines up with the checker's scenario list.
The `references/result-block.md` layout (`## Scenario:` with `###` sections) is
the recommended form.
