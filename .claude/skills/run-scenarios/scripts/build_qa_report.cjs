#!/usr/bin/env node
'use strict';

/**
 * Builds a self-contained HTML report (screenshots embedded) from a run-scenarios results file.
 *
 * Nothing in the report is typed by hand. Statuses, assertions and the checker outcome come from
 * check_qa_results.cjs (parseResults / checkFile). Screenshots are the image files each
 * scenario lists under `### Evidence` (`.png`, `.jpg`, `.jpeg`, `.webp`, in backticks); the last one
 * listed is shown beside the scenario's final assertion and the rest are "supporting". A scenario
 * with no image shows its first listed text evidence file verbatim instead, and the report counts it
 * as missing a screenshot.
 *
 * Usage:
 *   node <skill-dir>/scripts/build_qa_report.cjs <results.md> [--out <file.html>] [--title "<heading>"] [--copy-to <dir>]
 *
 *   --out      default: .qa/evidence/{results-basename}-report.html in the results file's repo
 *   --title    page heading; default: the results file's "# Test Results: …" line
 *   --copy-to  also copy the finished report into this directory (e.g. ~/Downloads)
 *
 * Evidence paths resolve against the results file's repo root, then the current directory
 * (the same lookup the checker uses), so a run whose browser evidence lives in another checkout
 * works when the script is run from that checkout.
 */

const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const checker = require('./check_qa_results.cjs');

const IMAGE_RE = /\.(png|jpe?g|webp)$/i;
const TEXT_RE = /\.(txt|json|log|ya?ml|md|csv|xml)$/i;
const MIME = { png: 'image/png', jpg: 'image/jpeg', jpeg: 'image/jpeg', webp: 'image/webp' };
const MAX_TEXT = 6000;

function repoRootOf(file) {
  let dir = path.dirname(path.resolve(file));
  for (;;) {
    if (fs.existsSync(path.join(dir, '.qa'))) return dir;
    const up = path.dirname(dir);
    if (up === dir) return path.dirname(path.resolve(file));
    dir = up;
  }
}

function resolver(resultsFile) {
  const roots = [...new Set([repoRootOf(resultsFile), process.cwd()])];
  return (p) => {
    const candidates = path.isAbsolute(p) ? [p] : roots.map((r) => path.join(r, p));
    return candidates.find((c) => fs.existsSync(c) && fs.statSync(c).isFile()) || null;
  };
}

/** Header fields (`**Name**: value`, continuation lines joined) above the first `## ` heading. */
function parseHeader(md) {
  const header = {};
  let lastKey = null;
  for (const line of md.split(/\r?\n/)) {
    if (/^## /.test(line)) break;
    const title = line.match(/^# (.+)$/);
    if (title) header._title = title[1].trim();
    const m = line.match(/^\*\*([^*]+)\*\*:\s*(.*)$/);
    if (m) {
      header[m[1]] = m[2];
      lastKey = m[1];
    } else if (line.trim() && lastKey) {
      header[lastKey] += ` ${line.trim()}`;
    } else {
      lastKey = null;
    }
  }
  return header;
}

/**
 * Every `code`-quoted file under each scenario's `### Evidence`, in order, with the rest of its
 * line as a caption. Returned per scenario, in the same order parseResults returns scenarios.
 *
 * Scenario headings are recognised with exactly the rule check_qa_results.cjs parseResults uses:
 * a heading at ANY level whose text starts with "Scenario" or "S<n>" opens a scenario; a later
 * heading at the same or a shallower level closes it; deeper headings are its sub-sections.
 * Keeping the two rules identical keeps evidence aligned with the checker's scenario list.
 */
function parseEvidence(md) {
  const out = [];
  let current = null;
  let currentLevel = 0;
  let inEvidence = false;
  for (const line of md.split(/\r?\n/)) {
    const heading = line.match(/^(#{1,6})\s+(.*?)\s*$/);
    if (heading) {
      const level = heading[1].length;
      if (current && level <= currentLevel) {
        current = null;
        inEvidence = false;
      }
      if (/^(scenario\b|S\d+\b)/i.test(heading[2])) {
        current = [];
        currentLevel = level;
        out.push(current);
        inEvidence = false;
      } else if (current) {
        inEvidence = /^evidence\b/i.test(heading[2]);
      }
      continue;
    }
    if (!current || !inEvidence) continue;
    const files = [...line.matchAll(/`([^`\s]+)`/g)].map((m) => m[1]).filter((p) => IMAGE_RE.test(p) || TEXT_RE.test(p));
    if (files.length === 0) continue;
    const caption = line
      .replace(/^\s*[-*]\s*/, '')
      .replace(/`[^`]+`/g, (q) => (files.includes(q.slice(1, -1)) ? '' : q))
      .replace(/^[\s—–:-]+/, '')
      .replace(/`/g, '')
      .trim();
    for (const f of files) current.push({ path: f, caption, image: IMAGE_RE.test(f) });
  }
  return out;
}

const esc = (s) => String(s == null ? '' : s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
// Markdown cell -> HTML: unescape \|, render `code` and **bold**; everything else escaped.
const cell = (s) =>
  String(s == null ? '' : s)
    .replace(/\\\|/g, '|')
    .split(/(`[^`]+`)/)
    .map((part) => (/^`[^`]+`$/.test(part) ? `<code>${esc(part.slice(1, -1))}</code>` : esc(part).replace(/\*\*([^*]+)\*\*/g, '<strong>$1</strong>')))
    .join('');
const chip = (st) => `<span class="chip chip-${esc(String(st || '').toLowerCase().split(/\s/)[0])}">${esc(st)}</span>`;

function buildReport(resultsFile, { title } = {}) {
  const md = fs.readFileSync(resultsFile, 'utf8');
  const parsed = checker.parseResults(md);
  const check = checker.checkFile(resultsFile, 'v2', { requireEvidence: true });
  const header = parseHeader(md);
  const evidence = parseEvidence(md);
  const find = resolver(resultsFile);
  const missingFiles = [];

  const figure = (ev, kind) => {
    const file = find(ev.path);
    if (!file) {
      missingFiles.push(ev.path);
      return `<figure class="shot"><div class="shot-kind">${esc(kind)}</div><p class="gate-bad pad">Missing file: ${esc(ev.path)}</p></figure>`;
    }
    const caption = `${ev.caption ? `${esc(ev.caption)}` : ''}<span class="shot-file">${esc(path.basename(ev.path))}</span>`;
    if (ev.image) {
      const ext = path.extname(file).slice(1).toLowerCase();
      const data = fs.readFileSync(file).toString('base64');
      return `<figure class="shot"><div class="shot-kind">${esc(kind)}</div><img alt="${esc(ev.caption || ev.path)}" src="data:${MIME[ext]};base64,${data}"><figcaption>${caption}</figcaption></figure>`;
    }
    let text = fs.readFileSync(file, 'utf8');
    if (text.length > MAX_TEXT) text = `${text.slice(0, MAX_TEXT)}\n… (${text.length - MAX_TEXT} more characters in the file)`;
    return `<figure class="shot"><div class="shot-kind">${esc(kind)}</div><pre>${esc(text)}</pre><figcaption>${caption}</figcaption></figure>`;
  };

  const scenarios = parsed.scenarios.map((s, i) => {
    const table = s.assertions && s.assertions.table;
    const col = (n) => (table ? table.header.indexOf(n) : -1);
    const [ci, ei, ai, ri] = ['criterion', 'expected', 'actual', 'result'].map(col);
    const rows = table
      ? table.rows.map((r) => ({ criterion: r.cells[ci], expected: r.cells[ei], actual: r.cells[ai], result: String(r.cells[ri] || '').replace(/\*/g, '').trim().toUpperCase() }))
      : [];
    const ev = evidence[i] || [];
    const images = ev.filter((e) => e.image);
    const texts = ev.filter((e) => !e.image);
    return {
      n: i + 1,
      title: s.title,
      status: s.status || 'TBD',
      type: s.type,
      rows,
      final: images.length ? [images[images.length - 1]] : [],
      supporting: images.slice(0, -1),
      // The first text file is the scenario's own oracle; shared files (oracle, preflight) are usually listed after it.
      fallbackText: images.length === 0 && texts.length ? texts[0] : null,
    };
  });

  const count = (pred) => scenarios.reduce((a, s) => a + s.rows.filter(pred).length, 0);
  const statusCounts = scenarios.reduce((a, s) => ((a[s.status] = (a[s.status] || 0) + 1), a), {});
  const totalAssertions = count(() => true);
  const missingShots = scenarios.filter((s) => s.final.length === 0).map((s) => s.n);
  const heading = title || header._title || path.basename(resultsFile, '.md');

  const scenarioHtml = scenarios
    .map((s) => {
      const last = s.rows[s.rows.length - 1];
      const tally = ['PASS', 'FAIL', 'NOT VERIFIED'].map((r) => [r, s.rows.filter((x) => x.result === r).length]).filter(([, n]) => n).map(([r, n]) => `${n} ${r}`).join(', ');
      const rowsHtml = s.rows
        .map((r, idx) => `<tr class="${idx === s.rows.length - 1 ? 'final-row' : ''}"><td class="num">${idx + 1}</td><td>${cell(r.criterion)}</td><td>${cell(r.expected)}</td><td>${cell(r.actual)}</td><td>${chip(r.result)}</td></tr>`)
        .join('');
      const shots = s.final.length
        ? s.final.map((e) => figure(e, 'screenshot')).join('')
        : `<p class="gate-bad">No screenshot listed under ### Evidence for this scenario.</p>${s.fallbackText ? figure(s.fallbackText, 'saved raw output') : ''}`;
      return `<section class="scenario" id="s${s.n}">
  <div class="scenario-head"><h2><span class="sn">${s.n}</span>${esc(s.title)}</h2>${chip(s.status)}</div>
  ${s.type ? `<p class="type">Type: ${cell(s.type)}</p>` : ''}
  <p class="muted">${s.rows.length} assertion${s.rows.length === 1 ? '' : 's'}${tally ? ` — ${tally}` : ''}</p>
  <div class="final">
    <h3>Final assertion ${last ? `#${s.rows.length} ${chip(last.result)}` : ''}</h3>
    ${last ? `<dl><dt>Criterion</dt><dd>${cell(last.criterion)}</dd><dt>Expected</dt><dd>${cell(last.expected)}</dd><dt>Actual</dt><dd>${cell(last.actual)}</dd></dl>` : '<p>No assertion recorded.</p>'}
    <div class="shots">${shots}</div>
  </div>
  <details><summary>All ${s.rows.length} assertions</summary><div class="table-wrap"><table><thead><tr><th>#</th><th>Criterion</th><th>Expected</th><th>Actual</th><th>Result</th></tr></thead><tbody>${rowsHtml}</tbody></table></div></details>
  ${s.supporting.length ? `<details><summary>Supporting screenshots (${s.supporting.length})</summary><div class="shots">${s.supporting.map((e) => figure(e, 'screenshot')).join('')}</div></details>` : ''}
</section>`;
    })
    .join('\n');

  const checkerLines = [`[${check.outcome}] ${path.basename(resultsFile)} — ${Object.entries(check.counts).map(([k, v]) => `${v} ${k}`).join(' · ')}`]
    .concat(check.errors.map((e) => `  line ${e.line}: ${e.msg}`))
    .concat(check.warnings.map((w) => `  warning, line ${w.line}: ${w.msg}`));
  const meta = ['Branch', 'Commit', 'Runner', 'Driver', 'Data bootstrap', 'Repair round', 'Build note', 'Corrected by']
    .filter((k) => header[k])
    .map((k) => `<dt>${esc(k)}</dt><dd>${cell(header[k])}</dd>`)
    .join('');

  const html = `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>${esc(heading)}</title>
<style>
:root { --bg:#f6f7f9; --card:#fff; --ink:#1c2430; --muted:#5b6675; --line:#dde2e8; --code:#eef1f5;
  --pass:#1f7a3f; --pass-bg:#e3f4e9; --fail:#b42318; --fail-bg:#fde7e6; --warn:#8a5a00; --warn-bg:#fff3d6; --accent:#3b4cca; }
@media (prefers-color-scheme: dark) { :root:not([data-theme="light"]) { --bg:#12161c; --card:#1b2129; --ink:#e6eaf0; --muted:#9aa5b4; --line:#2c3440; --code:#262e39;
  --pass:#5fd38a; --pass-bg:#173525; --fail:#ff8a80; --fail-bg:#3d1c1a; --warn:#ffcc66; --warn-bg:#3a2e12; --accent:#8b97ff; } }
:root[data-theme="dark"] { --bg:#12161c; --card:#1b2129; --ink:#e6eaf0; --muted:#9aa5b4; --line:#2c3440; --code:#262e39;
  --pass:#5fd38a; --pass-bg:#173525; --fail:#ff8a80; --fail-bg:#3d1c1a; --warn:#ffcc66; --warn-bg:#3a2e12; --accent:#8b97ff; }
* { box-sizing:border-box; }
body { margin:0; background:var(--bg); color:var(--ink); font:15px/1.5 system-ui,-apple-system,"Segoe UI",Roboto,sans-serif; }
main { max-width:1180px; margin:0 auto; padding:24px 16px 64px; }
h1 { font-size:1.6rem; margin:0 0 4px; } h2 { font-size:1.1rem; margin:0; } h3 { font-size:1rem; margin:0 0 8px; display:flex; gap:8px; align-items:center; }
.sub, .muted { color:var(--muted); } .sub { margin:0 0 20px; } .muted { font-size:.9rem; margin:8px 0; } .type { margin:8px 0 0; font-size:.9rem; }
.card, .scenario { background:var(--card); border:1px solid var(--line); border-radius:10px; padding:16px; margin:0 0 16px; }
.verdict { display:flex; flex-wrap:wrap; gap:16px; align-items:center; } .big { font-size:1.4rem; font-weight:700; }
.kpis { display:grid; grid-template-columns:repeat(auto-fit,minmax(150px,1fr)); gap:10px; margin-top:14px; }
.kpi { border:1px solid var(--line); border-radius:8px; padding:10px; } .kpi b { display:block; font-size:1.3rem; } .kpi span { color:var(--muted); font-size:.85rem; }
.meta, .final dl { display:grid; grid-template-columns:max-content 1fr; gap:4px 14px; font-size:.88rem; } .meta { margin-top:12px; }
.meta dt, .final dt { color:var(--muted); } .meta dd, .final dd { margin:0; overflow-wrap:anywhere; } .final dl { margin:0 0 12px; }
.chip { display:inline-block; font-size:.75rem; font-weight:700; padding:2px 9px; border-radius:999px; white-space:nowrap; }
.chip-pass { color:var(--pass); background:var(--pass-bg); } .chip-fail, .chip-invalid { color:var(--fail); background:var(--fail-bg); }
.chip-blocked, .chip-skip, .chip-not, .chip-tbd, .chip-incomplete { color:var(--warn); background:var(--warn-bg); }
.overview { width:100%; border-collapse:collapse; font-size:.9rem; } .overview td, .overview th { padding:7px 8px; border-bottom:1px solid var(--line); text-align:left; vertical-align:top; }
a { color:var(--accent); text-decoration:none; }
.scenario-head { display:flex; justify-content:space-between; gap:12px; align-items:flex-start; }
.sn { display:inline-block; min-width:26px; height:26px; line-height:26px; text-align:center; border-radius:6px; background:var(--code); margin-right:8px; font-size:.9rem; }
.gate-bad { color:var(--fail); font-weight:600; } .pad { padding:10px; margin:0; }
.final { border-left:3px solid var(--accent); padding:4px 0 4px 12px; margin:12px 0; }
code { background:var(--code); padding:1px 5px; border-radius:4px; font-size:.84em; font-family:ui-monospace,SFMono-Regular,Consolas,monospace; overflow-wrap:anywhere; }
.shots { display:grid; grid-template-columns:repeat(auto-fit,minmax(min(100%,460px),1fr)); gap:12px; }
.shot { margin:0; border:1px solid var(--line); border-radius:8px; overflow:hidden; background:var(--bg); }
.shot img { display:block; width:100%; height:auto; background:#fff; }
.shot pre { margin:0; border-radius:0; max-height:420px; overflow:auto; }
.shot-kind { font-size:.72rem; text-transform:uppercase; letter-spacing:.06em; color:var(--muted); padding:6px 10px; border-bottom:1px solid var(--line); }
.shot figcaption { padding:8px 10px; font-size:.84rem; } .shot-file { display:block; color:var(--muted); font-size:.75rem; margin-top:2px; overflow-wrap:anywhere; }
details { margin-top:10px; } summary { cursor:pointer; color:var(--accent); font-weight:600; font-size:.9rem; }
.table-wrap { overflow-x:auto; margin-top:8px; }
.table-wrap table { border-collapse:collapse; width:100%; font-size:.84rem; min-width:720px; }
.table-wrap th, .table-wrap td { border-bottom:1px solid var(--line); padding:6px 8px; text-align:left; vertical-align:top; }
.table-wrap th { color:var(--muted); font-weight:600; } td.num { white-space:nowrap; }
tr.final-row td { background:color-mix(in srgb, var(--accent) 7%, transparent); }
pre { background:var(--code); padding:10px; border-radius:6px; overflow-x:auto; font-size:.8rem; margin:8px 0 0; white-space:pre-wrap; overflow-wrap:anywhere; }
</style>
</head>
<body>
<main>
  <h1>${esc(heading)}</h1>
  <p class="sub">${esc(path.basename(resultsFile, '.md'))} · ${esc(header.Date || '')} · ${esc(header['Base URL / App'] || '')}</p>
  <section class="card">
    <div class="verdict"><span class="big">Verdict</span> ${chip((header.Verdict || 'TBD').split(/\s/)[0])} <span>Checker: ${chip(check.outcome)}</span></div>
    <div class="kpis">
      <div class="kpi"><b>${scenarios.length}</b><span>scenarios</span></div>
      <div class="kpi"><b>${['PASS', 'FAIL', 'BLOCKED', 'SKIP'].map((k) => statusCounts[k] || 0).join(' / ')}</b><span>PASS / FAIL / BLOCKED / SKIP</span></div>
      <div class="kpi"><b>${totalAssertions}</b><span>assertions</span></div>
      <div class="kpi"><b>${count((r) => r.result === 'PASS')} / ${count((r) => r.result === 'FAIL')} / ${count((r) => r.result === 'NOT VERIFIED')}</b><span>assertions PASS / FAIL / NOT VERIFIED</span></div>
      <div class="kpi"><b>${scenarios.length - missingShots.length} / ${scenarios.length}</b><span>scenarios with a screenshot</span></div>
    </div>
    <dl class="meta">${meta}</dl>
    <details><summary>Results checker output (check_qa_results.cjs --require-evidence)</summary><pre>${esc(checkerLines.join('\n'))}</pre></details>
  </section>
  <section class="card"><div class="table-wrap"><table class="overview"><thead><tr><th>#</th><th>Scenario</th><th>Assertions</th><th>Status</th></tr></thead><tbody>
    ${scenarios.map((s) => `<tr><td>${s.n}</td><td><a href="#s${s.n}">${esc(s.title)}</a></td><td>${s.rows.length}</td><td>${chip(s.status)}</td></tr>`).join('')}
  </tbody></table></div></section>
  ${scenarioHtml}
  <section class="card muted">Statuses, assertions and counts are read from the results file with the checker's own parser, and the checker outcome is computed when this page is built. Screenshots are the image files each scenario lists under <code>### Evidence</code>; the last one listed is shown with the final assertion.</section>
</main>
</body>
</html>
`;
  return { html, scenarios: scenarios.length, assertions: totalAssertions, outcome: check.outcome, missingShots, missingFiles };
}

function parseArgs(args) {
  const opts = { file: null, out: null, title: null, copyTo: null };
  for (let i = 0; i < args.length; i++) {
    const a = args[i];
    if (a === '--out' || a === '--title' || a === '--copy-to') {
      if (i + 1 >= args.length) throw new Error(`${a} needs a value`);
      opts[{ '--out': 'out', '--title': 'title', '--copy-to': 'copyTo' }[a]] = args[++i];
    } else if (a.startsWith('--')) {
      throw new Error(`unknown option ${a}`);
    } else if (opts.file) {
      throw new Error('give exactly one results file');
    } else {
      opts.file = a;
    }
  }
  if (!opts.file) throw new Error('usage: node <skill-dir>/scripts/build_qa_report.cjs <results.md> [--out <file.html>] [--title "<heading>"] [--copy-to <dir>]');
  return opts;
}

const expandHome = (p) => (p && p.startsWith('~') ? path.join(os.homedir(), p.slice(1)) : p);

function main(argv) {
  let opts;
  try {
    opts = parseArgs(argv.slice(2));
  } catch (e) {
    console.error(e.message);
    return 2;
  }
  if (!fs.existsSync(opts.file)) {
    console.error(`results file not found: ${opts.file}`);
    return 2;
  }
  const base = path.basename(opts.file, '.md');
  const out = expandHome(opts.out) || path.join(repoRootOf(opts.file), '.qa', 'evidence', `${base}-report.html`);
  const r = buildReport(opts.file, { title: opts.title });
  fs.mkdirSync(path.dirname(path.resolve(out)), { recursive: true });
  fs.writeFileSync(out, r.html);
  console.log(
    `wrote ${out} (${(Buffer.byteLength(r.html) / 1024 / 1024).toFixed(2)} MB): ${r.scenarios} scenarios, ${r.assertions} assertions, checker ${r.outcome}, ` +
      `scenarios without a screenshot: ${r.missingShots.join(', ') || 'none'}${r.missingFiles.length ? `, missing evidence files: ${r.missingFiles.join(', ')}` : ''}`,
  );
  if (opts.copyTo) {
    const dir = expandHome(opts.copyTo);
    fs.mkdirSync(dir, { recursive: true });
    const copy = path.join(dir, path.basename(out));
    fs.copyFileSync(out, copy);
    console.log(`copied to ${copy}`);
  }
  return 0;
}

if (require.main === module) {
  process.exitCode = main(process.argv);
}

// Exported for tests/qa-scenario-scripts/build_qa_report.test.js.
module.exports = { buildReport, parseEvidence, parseHeader, parseArgs, main };
