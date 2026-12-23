#!/usr/bin/env node
'use strict';

/**
 * QA Results Checker
 *
 * Re-derives every scenario's status, and the run's verdict, from what a
 * `.qa/features/{area}/results/*.md` file records — instead of trusting the status the
 * runner wrote.
 *
 * Why: `run-scenarios` is executed by an AI agent that writes each `**Status**` itself,
 * and nothing mechanical tied that status to the evidence beneath it. An audit of the
 * committed results found scenarios marked PASS whose own step list
 * recorded a failed or never-run step, and Summary rows such as
 * "PASS (service layer) — DOM not verified" and "PASS (title criterion corrected)".
 * A reader skimming the Summary saw a pass for something that failed or was never
 * checked. This script is the missing link: a failed or unverified assertion can no
 * longer surface as PASS without the check failing.
 *
 * Self-consistency alone is not enough: a file can agree with itself and still hold a PASS
 * row whose Actual never showed the expected value, an Expected weakened from the scenario
 * file, or an Actual typed in rather than observed. So v2 also checks each PASS row against
 * three outside references:
 *   1. its own Expected — every value Expected quotes (`code` or "quoted") must appear in
 *      Actual. `<…>`, `…`, `...` and date formats such as MM/DD/YYYY match anything.
 *   2. the scenario file named by the `**Scenario file**:` header — every scenario has a
 *      block, every `— expected:` Pass Criterion has a row with the same Criterion name,
 *      and the row's Expected keeps every value the criterion quotes.
 *   3. saved evidence — text files listed in the scenario's `### Evidence` section (or a
 *      `**Evidence files**:` header line) must contain every value Actual quotes. Evidence
 *      is raw tool output saved during the run (`.qa/evidence/`, gitignored), so a missing
 *      file is a warning unless --require-evidence is passed.
 * These catch an omitted, changed or untraceable value. They cannot catch a runner who
 * writes a false value into both Actual and a hand-made evidence file.
 *
 * Two modes:
 *   v2      — the format run-scenarios writes now: a `**Verdict**:` header line and a
 *             per-scenario `### Assertions` table (Criterion | Expected | Actual | Result).
 *             Everything below is enforced.
 *   legacy  — files written before v2. Only contradictions are checked (PASS with a
 *             failed step, PASS qualified by "not verified"/"deferred"/..., Summary vs
 *             block mismatch), because those files have no Assertions table to derive from.
 *
 * Usage:
 *   node <skill-dir>/scripts/check_qa_results.cjs <results.md>...           # v2 rules
 *   node <skill-dir>/scripts/check_qa_results.cjs --legacy <results.md>...  # contradiction checks only
 *   --strict          also fail on an INCOMPLETE verdict (BLOCKED/SKIP/unrun scenarios)
 *   --require-evidence
 *                     a PASS scenario must list evidence files and they must exist
 *                     (run-scenarios passes this; without it those are warnings)
 *   --report <file>   also save the report (the same text printed to the console) to
 *                     <file>, e.g. .qa/evidence/PROJ-1234-checker.txt (.qa/evidence/ is
 *                     gitignored). Never an input results file.
 *
 * Read-only: the checker never changes the results files it checks.
 *
 * Exit: 1 when any file is INVALID (contradicts itself) or its verdict is FAIL
 *       (or INCOMPLETE with --strict); 2 on a usage error; otherwise 0.
 */

const fs = require('node:fs');
const path = require('node:path');

const ASSERTION_RESULTS = ['PASS', 'FAIL', 'NOT VERIFIED'];
const FAIL_TYPES = ['application-defect', 'plan-deviation', 'outdated-scenario'];

// A PASS qualified by any of these was not fully verified, or was passed against a
// criterion that was changed during the run.
const HEDGE_RE =
  /not (run|verified|exercised|reachable|confirmed|tested|executed|rendered)|unverified|unconfirmed|deferred|\bpartially\b|\bpartial (pass|coverage|verification|run)\b|\blimited\b|\bminor\b|cosmetic|caveat|with warnings|\blayer\b|corrected|premise|blocked|\bspec\b|author-verified|re-run to confirm|fixed during|after a fix|see note/i;

// An Expected/Actual cell that records no value.
const PLACEHOLDER_RE = /^(|-+|—|–|n\/a|na|tbd|\?|\{.*\}|as expected|matches|ok|see (notes?|evidence|above|below))$/i;

// A numbered or bulleted step line whose mark is a failure.
const FAILED_STEP_RE = /^\s*(?:\d+[.)]|[-*])\s*(?:\*\*)?\s*(?:✗|❌|✘)/;
// "✗ → ✓": failed, then fixed and re-run within the same run.
const FIXED_STEP_RE = /(?:✗|❌|✘)\s*(?:→|->)\s*(?:✓|✅)/;

// Parts of a quoted value that stand for "anything": <placeholders>, ellipses, date formats.
const WILDCARD_RE = /<[^<>]*>|…|\.\.\.|\b(?:MM\/DD\/YYYY|DD\/MM\/YYYY|YYYY-MM-DD|HH:MM(?::SS)?)\b/g;
// Evidence files are text the checker can read; screenshots are listed too but skipped.
const EVIDENCE_FILE_RE = /\.(txt|json|log|ya?ml|md|html?|csv|xml)$/i;
// Shorter quoted values ("0", "4", "[]") prove nothing about where they came from.
const MIN_EVIDENCE_VALUE = 3;

// Whitespace and double quotes differ between a PDF's text, JSON tool output (`"btn": []`)
// and a table cell (`btn: []`), so values are compared without either.
function squash(s) {
  return String(s == null ? '' : s)
    .replace(/\\\|/g, '|')
    .replace(/\\?"/g, '')
    .replace(/\s+/g, '');
}

// The values a cell quotes: `code spans`, then "double-quoted" text outside them.
function quotedValues(raw) {
  const text = String(raw == null ? '' : raw).replace(/\\\|/g, '|');
  const values = [];
  const rest = text.replace(/`([^`]+)`/g, (_, v) => {
    values.push(v);
    return ' ';
  });
  for (const m of rest.matchAll(/"([^"]+)"/g)) values.push(m[1]);
  return values.map((v) => v.trim()).filter((v) => squash(v.replace(WILDCARD_RE, '')) !== '');
}

// Does `haystack` contain `value`, with its wildcards matching anything?
function containsValue(haystack, value) {
  const parts = value.split(WILDCARD_RE).map((p) => squash(p).replace(/[.*+?^${}()|[\]\\]/g, '\\$&'));
  return new RegExp(parts.join('[\\s\\S]*?')).test(squash(haystack));
}

function quoteList(values) {
  return values.map((v) => `\`${short(v, 60)}\``).join(', ');
}

function stripMd(s) {
  return String(s == null ? '' : s)
    .replace(/\*\*/g, '')
    .replace(/`/g, '')
    .trim();
}

function splitRow(line) {
  return line
    .trim()
    .replace(/^\|/, '')
    .replace(/\|$/, '')
    .split(/(?<!\\)\|/)
    .map((c) => c.trim());
}

function isSeparatorRow(line) {
  return /^\s*\|?\s*:?-{2,}:?\s*(\|\s*:?-{2,}:?\s*)*\|?\s*$/.test(line || '');
}

// The first markdown table starting at `start` (blank lines skipped), or null.
function parseTableAt(lines, start) {
  let i = start;
  while (i < lines.length && lines[i].trim() === '') i++;
  if (i + 1 >= lines.length || !lines[i].trim().startsWith('|') || !isSeparatorRow(lines[i + 1])) {
    return null;
  }
  const header = splitRow(lines[i]).map((h) => stripMd(h).toLowerCase());
  const rows = [];
  for (let j = i + 2; j < lines.length && lines[j].trim().startsWith('|'); j++) {
    rows.push({ cells: splitRow(lines[j]), line: j + 1 });
  }
  return { header, rows };
}

// "**PASS** (service layer)" -> { status: 'PASS', rest: '(service layer)' }
function parseStatus(raw) {
  // Leading marks such as "✅ PASS" or "❌ FAIL" are decoration, not part of the status.
  const s = stripMd(raw).replace(/^[^A-Za-z]+/, '');
  const m = s.match(/^(PASS|FAIL|BLOCKED|SKIPPED|SKIP|PARTIAL|TBD)\b\s*(.*)$/i);
  if (!m) return { status: null, rest: s };
  const status = m[1].toUpperCase() === 'SKIPPED' ? 'SKIP' : m[1].toUpperCase();
  return { status, rest: m[2].trim() };
}

function parseResults(text) {
  const lines = text.split(/\r?\n/);
  const parsed = {
    verdict: null,
    verdictLine: null,
    summary: null,
    hasDefects: false,
    scenarioFile: null,
    scenarioFileLine: null,
    evidenceFiles: [],
    scenarios: [],
  };
  let current = null;

  for (let i = 0; i < lines.length; i++) {
    const line = lines[i];
    const heading = line.match(/^(#{1,6})\s+(.*?)\s*$/);

    if (heading) {
      const level = heading[1].length;
      const text = heading[2];
      if (current && level <= current.level) current = null;

      if (/^(scenario\b|S\d+\b)/i.test(text)) {
        // Pre-v2 files sometimes put the status in the heading: "## Scenario 1 — Title — ✅ PASS".
        const inHeading = text.match(/[—–-]\s*[^A-Za-z]*\b(PASS|FAIL|BLOCKED|SKIPPED|SKIP|PARTIAL)\b(.*)$/);
        current = {
          title: text.replace(/^scenario\s*\d*\s*[:.\-—]?\s*/i, '').trim() || text,
          level,
          line: i + 1,
          status: null,
          statusRest: '',
          statusLine: i + 1,
          type: null,
          failedSteps: [],
          assertions: null,
          evidenceFiles: [],
          section: null,
          headingStatus: inHeading ? parseStatus(`${inHeading[1]} ${inHeading[2]}`) : null,
        };
        parsed.scenarios.push(current);
      } else if (current) {
        current.section = /^evidence\b/i.test(text) ? 'evidence' : null;
        if (/^assertions\b/i.test(text)) current.assertions = { line: i + 1, table: parseTableAt(lines, i + 1) };
      } else if (/^summary\b/i.test(text)) {
        parsed.summary = { line: i + 1, table: parseTableAt(lines, i + 1) };
      } else if (!current && /^defects\b/i.test(text)) {
        parsed.hasDefects = true;
      }
      continue;
    }

    if (!current) {
      const verdict = line.match(/^\*\*Verdict\*\*:\s*(.*)$/);
      if (verdict && parsed.verdict === null) {
        parsed.verdict = stripMd(verdict[1]);
        parsed.verdictLine = i + 1;
      }
      const scenarioFile = line.match(/^\*\*Scenario file\*\*:\s*(.*)$/);
      if (scenarioFile && parsed.scenarioFile === null) {
        // "[PROJ-1-scenarios.md](../PROJ-1-scenarios.md)", or a bare path.
        const link = scenarioFile[1].match(/\]\(([^)]+)\)/);
        parsed.scenarioFile = link ? link[1].trim() : stripMd(scenarioFile[1]).split(/\s/)[0] || null;
        parsed.scenarioFileLine = i + 1;
      }
      if (/^\*\*Evidence files\*\*:/.test(line)) parsed.evidenceFiles.push(...evidencePaths(line));
      continue;
    }

    if (current.section === 'evidence') current.evidenceFiles.push(...evidencePaths(line));

    const status = line.match(/^\*\*Status:?\*\*:?\s*(.*)$/);
    if (status && current.status === null) {
      const { status: token, rest } = parseStatus(status[1]);
      current.status = token;
      current.statusRest = rest;
      current.statusLine = i + 1;
      continue;
    }
    const type = line.match(/^\*\*Type\*\*:\s*(.*)$/);
    if (type && current.type === null) {
      current.type = stripMd(type[1]);
      continue;
    }
    if (FAILED_STEP_RE.test(line)) {
      current.failedSteps.push({ text: line.trim(), line: i + 1, fixed: FIXED_STEP_RE.test(line) });
    }
  }
  return parsed;
}

// The `code-quoted` paths on a line that name readable evidence files.
function evidencePaths(line) {
  return [...line.matchAll(/`([^`]+)`/g)].map((m) => m[1].trim()).filter((p) => EVIDENCE_FILE_RE.test(p) && !/\s/.test(p));
}

function normTitle(s) {
  return stripMd(s)
    .replace(/^scenario\s*\d*\s*[:.\-—]?\s*/i, '')
    .replace(/\s+/g, ' ')
    .toLowerCase()
    .trim();
}

function normCriterion(s) {
  return stripMd(s).replace(/\s+/g, ' ').replace(/[\s:.]+$/, '').toLowerCase().trim();
}

// "{what} — expected: {value} — observe via: {source}" (write-scenarios' format). Older
// scenario files use free text; those criteria are `structured: false`.
function parseCriterion(text, line) {
  const m = text.match(/^(.*?)\s+[—–-]\s+expected:\s+([\s\S]*?)(?:\s+[—–-]\s+observe via:[\s\S]*)?$/i);
  return m ? { name: m[1].trim(), expected: m[2].trim(), structured: true, line } : { name: text.trim(), expected: null, structured: false, line };
}

// Scenario blocks of a `{TICKET-ID}-scenarios.md` file and their Pass Criteria bullets.
function parseScenarioFile(text) {
  const lines = text.split(/\r?\n/);
  const scenarios = [];
  let current = null;
  let inCriteria = false;
  let bullet = null;
  const flush = () => {
    if (bullet && current) current.criteria.push(parseCriterion(bullet.text, bullet.line));
    bullet = null;
  };
  for (let i = 0; i < lines.length; i++) {
    const line = lines[i];
    const heading = line.match(/^(#{1,6})\s+(.*?)\s*$/);
    if (heading) {
      flush();
      if (heading[1].length <= 2) {
        inCriteria = false;
        current = /^scenario\b/i.test(heading[2]) ? { title: heading[2], line: i + 1, criteria: [] } : null;
        if (current) scenarios.push(current);
      } else {
        inCriteria = Boolean(current) && /^pass criteria\b/i.test(heading[2]);
      }
      continue;
    }
    if (!inCriteria) continue;
    if (/^[-*]\s+/.test(line)) {
      flush();
      bullet = { text: line.replace(/^[-*]\s+/, ''), line: i + 1 };
    } else if (bullet && /^\s+\S/.test(line)) {
      bullet.text += ` ${line.trim()}`;
    } else {
      flush();
    }
  }
  flush();
  return scenarios;
}

function short(s, n = 110) {
  const t = String(s).replace(/\s+/g, ' ').trim();
  return t.length > n ? `${t.slice(0, n - 1)}…` : t;
}

function deriveVerdict(scenarios) {
  const statuses = scenarios.map((s) => s.status);
  if (statuses.length === 0 || statuses.includes('FAIL')) return 'FAIL';
  if (statuses.every((s) => s === 'PASS')) return 'PASS';
  return 'INCOMPLETE';
}

// The text of a scenario's readable evidence files (its own, then the header's), or null
// when none is listed or none could be read.
function loadEvidence(s, ctx, where) {
  const files = [...new Set([...s.evidenceFiles, ...ctx.headerEvidence])];
  if (files.length === 0) {
    if (s.status === 'PASS') {
      ctx.evidenceIssue(s.line, `${where}: no evidence file listed — save the raw tool output (page text, evaluate result, script or PDF text) to .qa/evidence/ and list it under ### Evidence, so Actual can be traced to it.`);
    }
    return null;
  }
  const texts = [];
  for (const f of files) {
    const text = ctx.readEvidence(f);
    if (text === null) ctx.evidenceIssue(s.line, `${where}: evidence file \`${f}\` not found.`);
    else texts.push(text);
  }
  return texts.length > 0 ? texts.join('\n') : null;
}

// A PASS row is held to its own Expected, to the scenario file, and to the saved evidence.
function checkPassRow(row, idx, cells, where, err, ctx) {
  const label = `${where}, row ${stripMd(row.cells[0]) || idx + 1}`;

  const missing = quotedValues(cells.expected).filter((v) => !containsValue(cells.actual.replace(/`/g, ''), v));
  if (missing.length > 0) {
    err(row.line, `${label}: PASS, but Actual does not show ${quoteList(missing)} from Expected — quote what was observed; if it differs, the row is FAIL.`);
  }

  if (ctx.evidence !== null && ctx.evidence !== undefined) {
    const untraced = quotedValues(cells.actual).filter(
      (v) => squash(v.replace(WILDCARD_RE, '')).length >= MIN_EVIDENCE_VALUE && !containsValue(ctx.evidence, v),
    );
    if (untraced.length > 0) {
      err(row.line, `${label}: Actual quotes ${quoteList(untraced)}, which no evidence file of this scenario contains — Actual must be copied from saved tool output.`);
    }
  }
}

// Each row's Criterion and Expected against the scenario file's Pass Criteria.
function checkAgainstCriteria(s, table, cols, where, err, docScenario) {
  const criteria = docScenario.criteria.filter((c) => c.structured);
  if (criteria.length === 0) return;
  // A row may drop a trailing "(…)" note from the criterion name, when that stays unambiguous.
  const bare = (s) => s.replace(/\s*\([^()]*\)$/, '').trim();
  const byName = new Map(criteria.map((c) => [normCriterion(c.name), c]));
  const byBareName = new Map();
  for (const c of criteria) {
    const key = bare(normCriterion(c.name));
    byBareName.set(key, byBareName.has(key) ? null : c);
  }
  const covered = new Set();
  for (const row of table.rows) {
    const name = normCriterion(row.cells[cols.ci]);
    const criterion = byName.get(name) || byBareName.get(bare(name)) || null;
    if (!criterion) {
      err(row.line, `${where}: Criterion "${short(stripMd(row.cells[cols.ci]), 60)}" is not one of this scenario's Pass Criteria in the scenario file — copy the criterion name verbatim.`);
      continue;
    }
    covered.add(normCriterion(criterion.name));
    const rowExpected = squash(String(row.cells[cols.ei]).replace(/`/g, ''));
    const expectedValues = quotedValues(criterion.expected);
    const dropped = expectedValues.length > 0
      ? expectedValues.filter((v) => !rowExpected.includes(squash(v)))
      : rowExpected.includes(squash(stripMd(criterion.expected))) ? [] : [stripMd(criterion.expected)];
    if (dropped.length > 0) {
      err(row.line, `${where}: Expected for "${short(criterion.name, 50)}" leaves out ${quoteList(dropped)} from the scenario file (line ${criterion.line}) — copy the criterion's expected value verbatim.`);
    }
  }
  const blockedOrSkipped = s.status === 'BLOCKED' || s.status === 'SKIP';
  for (const c of criteria) {
    if (!covered.has(normCriterion(c.name)) && !blockedOrSkipped) {
      err(s.assertions.line, `${where}: Pass Criterion "${short(c.name, 60)}" (scenario file line ${c.line}) has no Assertions row — every criterion needs a row, NOT VERIFIED if it could not be checked.`);
    }
  }
}

function checkAssertions(s, where, err, ctx = {}) {
  const table = s.assertions && s.assertions.table;
  const blockedOrSkipped = s.status === 'BLOCKED' || s.status === 'SKIP';

  if (!table) {
    // A scenario that could not start may have nothing to assert.
    if (!blockedOrSkipped) {
      err(s.line, `${where}: no "### Assertions" table (| # | Criterion | Expected | Actual | Result |) — its status cannot be derived from evidence.`);
    }
    return;
  }

  const col = (name) => table.header.indexOf(name);
  const [ci, ei, ai, ri] = [col('criterion'), col('expected'), col('actual'), col('result')];
  if ([ci, ei, ai, ri].some((x) => x < 0)) {
    err(s.assertions.line, `${where}: the Assertions table needs Criterion, Expected, Actual and Result columns.`);
    return;
  }
  if (table.rows.length === 0 && !blockedOrSkipped) {
    err(s.assertions.line, `${where}: the Assertions table has no rows.`);
    return;
  }

  const results = [];
  const evidence = ctx.readEvidence && s.status === 'PASS' ? loadEvidence(s, ctx, where) : null;
  table.rows.forEach((row, idx) => {
    const result = stripMd(row.cells[ri]).toUpperCase();
    if (!ASSERTION_RESULTS.includes(result)) {
      err(row.line, `${where}: assertion result "${stripMd(row.cells[ri])}" is not PASS, FAIL or NOT VERIFIED.`);
      return;
    }
    results.push(result);
    const expectedEmpty = PLACEHOLDER_RE.test(stripMd(row.cells[ei]));
    const actualEmpty = PLACEHOLDER_RE.test(stripMd(row.cells[ai]));
    if (expectedEmpty) {
      err(row.line, `${where}: Expected is empty — copy the expected value from the scenario's Pass Criteria.`);
    }
    if (result !== 'NOT VERIFIED' && actualEmpty) {
      err(row.line, `${where}: Actual is "${stripMd(row.cells[ai])}" — record the value actually observed, not a judgement.`);
    }
    if (result === 'PASS' && !expectedEmpty && !actualEmpty) {
      checkPassRow(row, idx, { expected: row.cells[ei] || '', actual: row.cells[ai] || '' }, where, err, { evidence });
    }
  });
  if (ctx.docScenario) checkAgainstCriteria(s, table, { ci, ei }, where, err, ctx.docScenario);

  const derived = results.includes('FAIL') ? 'FAIL' : results.includes('NOT VERIFIED') ? 'BLOCKED' : 'PASS';
  if (s.status === 'PASS' && derived !== 'PASS') {
    err(s.statusLine, `${where}: marked PASS but its assertions derive ${derived} (${results.join(', ')}).`);
  }
  if (blockedOrSkipped && derived === 'FAIL') {
    err(s.statusLine, `${where}: marked ${s.status} but an assertion FAILed — a failed assertion makes the scenario FAIL.`);
  }
  // A failed step counts only through the rows it affects (run-scenarios Step 5a): the app
  // contradicting a criterion is a FAIL row; a step that stopped observation leaves rows
  // NOT VERIFIED, which is BLOCKED. So a FAIL with no FAIL row hides what actually failed.
  if (s.status === 'FAIL' && derived !== 'FAIL') {
    const hasFailedStep = s.failedSteps.some((f) => !f.fixed);
    const hint = hasFailedStep
      ? 'a failed step alone is not a FAIL: if the app contradicted a criterion, record that row as FAIL with the step output as Actual; if the step only stopped observation, the scenario is BLOCKED'
      : 'record the failing assertion';
    err(s.statusLine, `${where}: marked FAIL but no assertion FAILed — ${hint}.`);
  }
}

/**
 * @param {ReturnType<typeof parseResults>} parsed
 * @param {{
 *   mode: 'v2' | 'legacy',
 *   scenarioDoc?: { path: string, scenarios: ReturnType<typeof parseScenarioFile> } | null,
 *   scenarioDocError?: string | null,
 *   readEvidence?: ((file: string) => string | null) | null,
 *   requireEvidence?: boolean,
 * }} opts
 *   scenarioDoc — the parsed scenario file the header names (checkFile loads it);
 *   readEvidence — returns an evidence file's text, or null when it does not exist.
 *   Without them, the scenario-file and evidence checks are skipped.
 */
function checkResults(parsed, { mode, scenarioDoc = null, scenarioDocError = null, readEvidence = null, requireEvidence = false }) {
  const v2 = mode === 'v2';
  const errors = [];
  const warnings = [];
  const err = (line, msg) => errors.push({ line, msg });
  const warn = (line, msg) => warnings.push({ line, msg });
  const strictOrWarn = v2 ? err : warn;
  const { scenarios } = parsed;
  const evidenceCtx = {
    readEvidence,
    headerEvidence: parsed.evidenceFiles,
    evidenceIssue: requireEvidence ? err : warn,
  };

  if (v2 && scenarioDocError) err(parsed.scenarioFileLine || 1, scenarioDocError);
  const docByTitle = new Map((scenarioDoc ? scenarioDoc.scenarios : []).map((d) => [normTitle(d.title), d]));
  if (scenarioDoc && scenarioDoc.scenarios.some((d) => d.criteria.length > 0 && d.criteria.every((c) => !c.structured))) {
    warn(parsed.scenarioFileLine || 1, `Some Pass Criteria in ${scenarioDoc.path} predate the "— expected: … — observe via: …" format; their rows' Expected was not compared with the scenario file.`);
  }

  if (scenarios.length === 0) {
    // A pre-v2 file in a layout this parser does not read is reported, not failed.
    strictOrWarn(
      1,
      v2
        ? 'No scenario blocks found — a run that executed nothing cannot pass.'
        : 'No "## Scenario" blocks this checker can read (pre-v2 layout) — contradictions not checked.',
    );
  }

  const allTbd = scenarios.length > 0 && scenarios.every((s) => s.status === 'TBD');

  for (const s of scenarios) {
    const where = `Scenario "${short(s.title, 70)}"`;

    if (!v2 && s.status === null && s.headingStatus) {
      s.status = s.headingStatus.status;
      s.statusRest = s.headingStatus.rest;
    }
    if (s.status === null) {
      strictOrWarn(s.line, `${where}: no **Status** line holding PASS, FAIL, BLOCKED or SKIP.`);
      continue;
    }
    if (s.status === 'TBD') {
      if (!allTbd) strictOrWarn(s.statusLine, `${where}: still TBD — it was never executed.`);
      continue;
    }
    if (s.status === 'PARTIAL') {
      strictOrWarn(s.statusLine, `${where}: PARTIAL is not a status — use FAIL (something failed) or BLOCKED (something could not be verified).`);
    }
    if (v2 && s.statusRest) {
      err(s.statusLine, `${where}: the Status line must hold only the status, found "${short(s.statusRest, 60)}". Put the reason in Notes and the Summary row.`);
    } else if (s.status === 'PASS' && HEDGE_RE.test(s.statusRest)) {
      err(s.statusLine, `${where}: PASS is qualified ("${short(s.statusRest, 60)}"). A scenario with an unverified, deferred or failed part is BLOCKED or FAIL, not PASS.`);
    }

    if (s.status === 'PASS') {
      for (const f of s.failedSteps.filter((x) => !x.fixed)) {
        err(f.line, `${where}: marked PASS but this step failed or did not run: "${short(f.text)}"`);
      }
      const fixed = s.failedSteps.find((x) => x.fixed);
      if (fixed && !parsed.hasDefects) {
        strictOrWarn(fixed.line, `${where}: a step failed and was fixed during the run, but no "## Defects" entry records the first failure.`);
      }
    }

    if (s.status === 'FAIL') {
      const typeToken = s.type ? s.type.split(/[\s—(]/)[0] : null;
      if (!typeToken) {
        strictOrWarn(s.statusLine, `${where}: FAIL without **Type** (${FAIL_TYPES.join(' | ')}).`);
      } else if (!FAIL_TYPES.includes(typeToken)) {
        strictOrWarn(s.statusLine, `${where}: **Type** "${typeToken}" is not one of ${FAIL_TYPES.join(' | ')}.`);
      }
    }

    let docScenario = null;
    if (v2 && scenarioDoc) {
      docScenario = docByTitle.get(normTitle(s.title)) || null;
      if (!docScenario) {
        err(s.line, `${where}: no scenario with this title in ${scenarioDoc.path} — the results must run the scenarios as written, under their own titles.`);
      }
    }
    if (v2) checkAssertions(s, where, err, { ...evidenceCtx, docScenario });
  }

  if (v2 && scenarioDoc) {
    const run = new Set(scenarios.map((s) => normTitle(s.title)));
    for (const d of scenarioDoc.scenarios) {
      if (!run.has(normTitle(d.title))) {
        err(parsed.scenarioFileLine || 1, `"${short(stripMd(d.title), 70)}" (${scenarioDoc.path} line ${d.line}) has no block in this results file — every scenario must be recorded, as BLOCKED or SKIP if it did not run.`);
      }
    }
  }

  // Summary table: one row per scenario block, in order, with the same status.
  const summary = parsed.summary && parsed.summary.table;
  if (!summary) {
    strictOrWarn(parsed.summary ? parsed.summary.line : 1, 'No "## Summary" table.');
  } else {
    let si = summary.header.indexOf('status');
    if (si < 0) si = summary.header.length - 1;
    const sameCount = summary.rows.length === scenarios.length;
    if (!sameCount) {
      strictOrWarn(parsed.summary.line, `Summary has ${summary.rows.length} rows but the file has ${scenarios.length} scenario blocks.`);
    }
    summary.rows.forEach((row, idx) => {
      const label = `Summary row "${short(stripMd(row.cells[0]), 60)}"`;
      const { status, rest } = parseStatus(row.cells[si]);
      if (status === 'PASS' && (v2 ? rest !== '' : HEDGE_RE.test(rest))) {
        err(row.line, `${label}: PASS is qualified ("${short(rest, 60)}"). Only a fully verified scenario is PASS; otherwise BLOCKED or FAIL with the reason.`);
      }
      const block = scenarios[idx];
      if (sameCount && block && status && block.status && status !== block.status) {
        err(row.line, `${label}: says ${status} but scenario block ${idx + 1} says ${block.status}.`);
      }
    });
  }

  const executed = scenarios.filter((s) => s.status !== 'TBD');
  let derivedVerdict = allTbd ? 'NOT RUN' : deriveVerdict(executed);
  // An unexecuted scenario among executed ones keeps the run from being a PASS.
  if (derivedVerdict === 'PASS' && executed.length !== scenarios.length) derivedVerdict = 'INCOMPLETE';

  if (v2) {
    if (!parsed.verdict) {
      err(1, 'No **Verdict** line in the header (PASS | FAIL | INCOMPLETE).');
    } else {
      const token = stripMd(parsed.verdict).split(/[\s—(·-]/)[0].toUpperCase();
      const expected = derivedVerdict === 'NOT RUN' ? 'TBD' : derivedVerdict;
      if (token !== expected) {
        err(parsed.verdictLine, `Header Verdict is ${token || '(empty)'} but the scenario statuses derive ${derivedVerdict}.`);
      }
    }
    if (scenarios.some((s) => s.status === 'FAIL') && !parsed.hasDefects) {
      err(1, 'A scenario FAILed but there is no "## Defects" section listing it.');
    }
  }

  let outcome = derivedVerdict;
  if (errors.length > 0) outcome = 'INVALID';
  else if (!v2 && scenarios.length === 0) outcome = 'UNPARSED';
  const counts = scenarios.reduce((acc, s) => {
    const k = s.status || 'NO STATUS';
    acc[k] = (acc[k] || 0) + 1;
    return acc;
  }, {});
  return { errors, warnings, derivedVerdict, outcome, counts };
}

// The checkout a results file belongs to: the directory holding its `.qa/`.
function repoRootOf(file) {
  const abs = path.resolve(file);
  const marker = `${path.sep}.qa${path.sep}`;
  const at = abs.lastIndexOf(marker);
  return at >= 0 ? abs.slice(0, at) : path.dirname(abs);
}

// Evidence paths are written relative to the checkout (`.qa/evidence/…`). A worktree's run
// may save evidence in the main checkout, so the current directory is tried second.
function evidenceReader(resultsFile) {
  const roots = [...new Set([repoRootOf(resultsFile), process.cwd()])];
  return (p) => {
    const candidates = path.isAbsolute(p) ? [p] : roots.map((r) => path.join(r, p));
    const found = candidates.find((c) => fs.existsSync(c) && fs.statSync(c).isFile());
    return found ? fs.readFileSync(found, 'utf8') : null;
  };
}

function loadScenarioDoc(resultsFile, parsed) {
  if (!parsed.scenarioFile) return { scenarioDoc: null, scenarioDocError: null };
  const target = path.resolve(path.dirname(resultsFile), parsed.scenarioFile);
  if (!fs.existsSync(target)) {
    return { scenarioDoc: null, scenarioDocError: `**Scenario file** ${parsed.scenarioFile} does not exist (looked for ${target}).` };
  }
  const scenarios = parseScenarioFile(fs.readFileSync(target, 'utf8'));
  return { scenarioDoc: { path: path.basename(target), scenarios }, scenarioDocError: null };
}

function checkFile(file, mode, { requireEvidence = false } = {}) {
  const parsed = parseResults(fs.readFileSync(file, 'utf8'));
  const extra = mode === 'v2' ? { ...loadScenarioDoc(file, parsed), readEvidence: evidenceReader(file), requireEvidence } : {};
  const result = checkResults(parsed, { mode, ...extra });
  if (mode === 'v2' && !parsed.scenarioFile) {
    result.warnings.push({ line: 1, msg: 'No **Scenario file** header line — rows were not compared with the scenario\'s Pass Criteria.' });
  }
  return { file, mode, ...result };
}

const OPTIONS_WITH_VALUE = { '--report': 'report' };

function parseArgs(args) {
  const opts = { strict: false, legacy: false, requireEvidence: false, report: null, files: [] };
  for (let i = 0; i < args.length; i++) {
    const arg = args[i];
    if (arg === '--strict') opts.strict = true;
    else if (arg === '--legacy') opts.legacy = true;
    else if (arg === '--require-evidence') opts.requireEvidence = true;
    else if (OPTIONS_WITH_VALUE[arg]) {
      const value = args[i + 1];
      if (!value || value.startsWith('--')) throw new Error(`${arg} needs a value, e.g. --report .qa/evidence/checker-report.txt`);
      opts[OPTIONS_WITH_VALUE[arg]] = value;
      i++;
    } else if (arg.startsWith('--')) throw new Error(`Unknown option ${arg}`);
    else opts.files.push(arg);
  }
  return opts;
}

// Builds the human-readable report (`lines`, also what --report saves).
function formatReport(results, { strict }) {
  const lines = [];
  let failed = false;
  for (const r of results) {
    const counts = Object.entries(r.counts).map(([k, v]) => `${v} ${k}`).join(' · ') || 'no scenarios';
    lines.push(`[${r.outcome}] ${r.file} (${r.mode}) — ${counts}`);
    for (const e of r.errors) lines.push(`    line ${e.line}: ${e.msg}`);
    for (const w of r.warnings) lines.push(`    warning, line ${w.line}: ${w.msg}`);
    if (r.outcome === 'INVALID' || r.outcome === 'FAIL' || (strict && r.outcome !== 'PASS')) failed = true;
  }
  const tally = results.reduce((acc, r) => {
    acc[r.outcome] = (acc[r.outcome] || 0) + 1;
    return acc;
  }, {});
  lines.push('', `${results.length} file(s): ${Object.entries(tally).map(([k, v]) => `${v} ${k}`).join(' · ')}`);
  return { lines, failed };
}

// The report must never replace the results it describes, and must not be named like
// a results file, or it could be mistaken for one.
function assertSafeReportPath(reportPath, inputFiles) {
  const target = path.resolve(reportPath);
  if (inputFiles.some((f) => path.resolve(f) === target)) {
    throw new Error(`--report ${reportPath} is one of the results files being checked; choose another path.`);
  }
  if (/[\\/]results[\\/][^\\/]+\.md$/.test(target) && target.includes(`${path.sep}.qa${path.sep}features${path.sep}`)) {
    throw new Error(`--report ${reportPath} would look like a results file; save it elsewhere, e.g. .qa/evidence/.`);
  }
}

function writeReport(reportPath, argv, lines) {
  fs.mkdirSync(path.dirname(path.resolve(reportPath)), { recursive: true });
  const header = [
    `QA results check — ${new Date().toISOString()}`,
    `Command: node ${path.relative(process.cwd(), __filename)} ${argv.slice(2).join(' ')}`,
    '',
  ];
  fs.writeFileSync(reportPath, `${header.concat(lines).join('\n')}\n`);
}

function main(argv) {
  let opts;
  try {
    opts = parseArgs(argv.slice(2));
  } catch (e) {
    console.error(e.message);
    return 2;
  }

  const targets = opts.files.map((f) => ({ file: f, mode: opts.legacy ? 'legacy' : 'v2' }));

  if (opts.report) {
    try {
      assertSafeReportPath(opts.report, targets.map((t) => t.file));
    } catch (e) {
      console.error(e.message);
      return 2;
    }
  }

  let lines;
  let failed = false;
  if (targets.length === 0) {
    lines = ['No QA results files to check.'];
    console.log(lines[0]);
  } else {
    const results = targets.map(({ file, mode }) => checkFile(file, mode, { requireEvidence: opts.requireEvidence }));
    ({ lines, failed } = formatReport(results, { strict: opts.strict }));
    lines.forEach((l) => console.log(l));
  }

  if (opts.report) {
    writeReport(opts.report, argv, lines);
    console.log(`Report saved to ${opts.report}`);
  }
  return failed ? 1 : 0;
}

if (require.main === module) {
  process.exitCode = main(process.argv);
}

// Exported for tests/qa-scenario-scripts/check_qa_results.test.js.
module.exports = {
  parseResults,
  parseScenarioFile,
  checkResults,
  checkFile,
  quotedValues,
  containsValue,
  deriveVerdict,
  parseStatus,
  parseArgs,
  formatReport,
  assertSafeReportPath,
  main,
  HEDGE_RE,
};
