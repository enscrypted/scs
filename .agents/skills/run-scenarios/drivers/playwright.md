# Driver: Playwright (Web)

This file provides Playwright-specific instructions for the `run-scenarios`
skill. The generic workflow lives in `../SKILL.md`; this file fills in the
platform details for Step 0 (availability probe) and Step 5 (scenario
execution).

## STRICT: Playwright MCP Only

This driver uses **only** the `@playwright/mcp` browser tools:
`browser_navigate`, `browser_snapshot`, `browser_click`, `browser_type`,
`browser_fill_form`, `browser_select_option`, `browser_hover`,
`browser_press_key`, `browser_evaluate`, `browser_wait_for`,
`browser_take_screenshot`.

Tool names and arguments were checked against the `@playwright/mcp` README
(December 2026, package version 0.0.88). Element-targeting tools take a
`target` argument: the element reference from the latest `browser_snapshot`
(e.g. `e12`) or a unique selector, plus an optional human-readable `element`
description. Older server versions called that argument `ref`; if a call is
rejected for an unknown argument, check the tool schema your server reports
and use its name. There is no `browser_fill`, `browser_check` or
`browser_uncheck` MCP tool: fill text with `browser_type` or
`browser_fill_form`, and set checkboxes/radios with `browser_fill_form`
(`type: "checkbox"`, `value: "true"|"false"`).

**NEVER use any other browser automation — even if available:** browser
extensions that drive your own browser profile, other browser MCP servers, or
ad-hoc scripts. There is **no fallback**. If Playwright MCP is not available,
stop and report the error (see Step 0 below).

---

## Step 0: Verify Playwright MCP is Available

**This must run before any data work or browser work. Do not skip.**

Call `browser_snapshot` as a connectivity probe.

If the call **succeeds** (even returning an empty tree): Playwright MCP is
active — continue with `../SKILL.md` Step 4.

If the call **fails** with a tool-not-found error, an MCP connection error, or
any error indicating the tool does not exist:

**STOP immediately. Do not attempt any other browser tool. Output this error exactly:**

```
Playwright MCP is not available.

This skill requires the @playwright/mcp server to be active in this agent session.

To fix:
  1. Add the server to your harness's MCP config with a pinned version, e.g.
       Claude Code / Cursor (.mcp.json / .cursor/mcp.json):
         { "mcpServers": { "playwright": { "command": "npx",
           "args": ["--yes", "@playwright/mcp@0.0.88"] } } }
       Codex (.codex/config.toml):
         [mcp_servers.playwright]
         command = "npx"
         args = ["--yes", "@playwright/mcp@0.0.88"]
  2. Restart the agent session so the server starts
  3. Confirm the server is listed (Claude Code: /mcp; Codex: /mcp; Cursor: MCP settings)

Do NOT substitute another browser automation tool.
Please fix the Playwright MCP connection and re-run run-scenarios.
```

Look up the current version (`npm show @playwright/mcp version`) before
pinning; 0.0.88 was current when this file was written.

Do not proceed with any further steps until Playwright MCP is confirmed
available.

---

## Step 5 Tool Mapping (Playwright)

| Step type | Playwright MCP tool |
|---|---|
| Navigate to URL | `browser_navigate` with `url` — waits for `domcontentloaded`; use `browser_wait_for` when the page loads data afterwards |
| Read page state / find elements | `browser_snapshot` — returns the accessibility tree with a reference for every element; pass `filename` to save it as raw evidence |
| Click a button or link | `browser_click` — `target`: the element reference from the snapshot |
| Fill a text input | `browser_type` — `target` + `text` (`slowly: true` when the page needs per-key events, `submit: true` to press Enter) |
| Fill several fields, or set a checkbox / radio | `browser_fill_form` — `fields: [{ name, target, type: textbox\|checkbox\|radio\|combobox\|slider, value }]`; checkbox value is `"true"` or `"false"` |
| Select from a native `<select>` | `browser_select_option` — `target` of the `<select>` + `values: ["…"]` |
| Press a key | `browser_press_key` — e.g. `Escape`, `Enter` |
| Assert text or element visible | `browser_snapshot` — inspect the returned tree for the expected text or role |
| Assert or read the current URL | `browser_evaluate` with `function: "() => window.location.href"` |
| Execute arbitrary JavaScript | `browser_evaluate` — `function` string; `filename` saves the result as raw evidence |
| Take a screenshot for evidence | `browser_take_screenshot` with `filename: .qa/evidence/{results-basename}-s{N}-{what}.png` — for failures and for every scenario's final assertion (`../SKILL.md` Step 5 item 6); list it under `### Evidence` |
| Hover over an element | `browser_hover` — `target` from the snapshot |
| Wait for text or time | `browser_wait_for` — `text`, `textGone`, or `time` (seconds, max 30) |

`filename` paths are resolved against the MCP server's workspace root. Start
the agent from the repo root, or pass absolute paths, so evidence lands in the
repo's `.qa/evidence/`.

---

## Core Execution Loop (Playwright)

For every scenario step:
1. Call `browser_snapshot` to get the current accessibility tree
2. Find the target element by matching role + name from the scenario's
   "Verified Selectors" section against the snapshot
3. Execute the action (`browser_click`, `browser_type`, `browser_fill_form`,
   …) using the element's reference as `target`
4. Call `browser_snapshot` again to capture the resulting state as evidence
5. Check that the expected text, role, or element is present in the new
   snapshot, and record the observed value per `../SKILL.md` Step 5a
6. If a step fails: record the failure, call `browser_take_screenshot` for visual
   evidence, then continue to the next scenario — do not abort the whole run

Element references are only valid for the snapshot they came from. Take a new
snapshot after any navigation or re-render before targeting again.

---

## Login Shared Steps

Resolve login steps from `.qa/shared-steps.md` (for example
`#shared-login-as-admin`, or the anchor for the role the scenario names).

At the start of each scenario that needs a login:
```
browser_navigate  → {base_url}/login
browser_snapshot  → get email and password field refs, and Login button ref
browser_fill_form → fields: email (textbox) = {email}, password (textbox) = {password}
browser_click     → Login button ref
browser_snapshot  → confirm the app loaded (URL no longer contains /login)
```

Never echo the password in chat or write it to a results or evidence file.

---

## Component-Library Quirks

<!-- CUSTOMIZE: interaction notes for the UI component library your app uses -->
Rich component libraries often render a widget as nested DOM that differs from
the source markup. Record how to drive each one here, for example:

- Custom dropdowns that are not native `<select>` elements: `browser_click`
  the visible wrapper to open it, `browser_snapshot` to find the popup's list
  items, then `browser_click` the desired item's reference
- Multi-select / tag inputs: click the input area, type to filter with
  `browser_type`, then click the option reference from the popup snapshot
- Data grids: after `browser_snapshot`, look for `role=row` inside the
  `role=grid` region to target specific cells
- For elements with ambiguous accessible names, `browser_evaluate` with
  `function: "() => document.querySelector('{css}').click()"` is a last-resort
  fallback; note its use in the step's evidence
<!-- end CUSTOMIZE -->
