# Driver: Playwright (Web)

This file provides Playwright-specific instructions for the `write-scenarios`
skill. The generic workflow lives in `../SKILL.md`; this file fills in the
platform details for Steps 0, 3 (source reading), and 4a–4f (live UI
verification). Execution-side vocabulary:
`../../run-scenarios/drivers/playwright.md`.

## STRICT: Playwright MCP Only

This driver uses **only** the `@playwright/mcp` browser tools:
`browser_navigate`, `browser_snapshot`, `browser_click`, `browser_type`,
`browser_fill_form`, `browser_select_option`, `browser_hover`,
`browser_press_key`, `browser_evaluate`, `browser_wait_for`,
`browser_take_screenshot`.

Element-targeting tools take a `target` argument (the element reference from
the latest `browser_snapshot`, e.g. `e12`, or a unique selector) — checked
against the `@playwright/mcp` README, December 2026, version 0.0.88. Older
server versions called it `ref`. There is no `browser_fill`,
`browser_check` or `browser_uncheck` MCP tool: use `browser_type` or
`browser_fill_form` (which also sets checkboxes and radios).

**NEVER use any other browser automation — even if available:** browser
extensions that drive your own browser profile, other browser MCP servers, or
ad-hoc scripts. There is **no fallback**. If Playwright MCP is not available,
stop and report the error (see Step 0 below).

---

## Step 0: Verify Playwright MCP is Available

**This must run before any data work or browser work. Do not skip.**

Call `browser_snapshot` with no page loaded yet as a connectivity probe.

If the call **succeeds** (even returning an empty tree): Playwright MCP is
active — continue with `../SKILL.md` Step 1b.

If the call **fails** with a tool-not-found error, an MCP connection error, or
any error indicating the tool does not exist, **STOP immediately**. Do not
attempt any other browser tool. Output the error block from
`../../run-scenarios/drivers/playwright.md` Step 0 (it shows the pinned MCP
config for Claude Code, Cursor and Codex), ending with "re-run
write-scenarios" instead of "re-run run-scenarios".

---

## Step 3: Source Reading (Web-Specific Selector Extraction)

<!-- CUSTOMIZE: where your views, components and locale files live -->
For each changed view, component, controller/route, and locale file (for a
Rails app: `app/views/`, `app/javascript/`, `app/controllers/`,
`config/locales/`; for a SPA: `src/`, `public/locales/`):

**Server-rendered templates (ERB, Jinja, Blade, …):**
- Extract every translation call (`t('key')`) → resolve it from the locale files
- Extract form field IDs (Rails `f.text_field :title` → `#task_title`), button
  text, link text
- Extract flash/notice keys and their locale values
- Note any `id=` or `class=` attributes on key containers

**React / TypeScript (or other component) files:**
- Extract `name`, `id`, `aria-label`, `label` props on inputs and buttons
- Extract text rendered in JSX (button children, heading text, placeholder text)
- Note `data-*` attributes and container IDs your component library sets
- Check locale calls: `t('filters.assignee')` → resolve the key in locale files

**Constants / config files:**
- Extract cache keys, enum values, URL constants

Build a **selector candidate list** from this step — labels, IDs, roles, and
container IDs that should appear in the DOM.

---

## Steps 4a–4f: Live Browser Verification

### Step 4a — Login

```
browser_navigate  → {base_url}/login
browser_snapshot  → find email field ref, password field ref, Login button ref
browser_fill_form → fields: email (textbox) = {email}, password (textbox) = {password}
browser_click     → target: Login button ref
browser_snapshot  → confirm URL no longer contains /login (app loaded)
```

### Step 4b — Navigate to each affected URL

For each URL identified in the plan (Step 2) and code reading (Step 3):
```
browser_navigate → {base_url}{path}   (e.g. {base_url}/projects/512/tasks)
browser_snapshot → capture full accessibility tree
```

### Step 4c — Cross-check selector candidates against the snapshot

For each item in the selector candidate list from Step 3:
- Search the accessibility tree for the expected role + name
- If found: record the confirmed selector and the element's role/name as it
  actually appears
- If NOT found: note the discrepancy — the element may be hidden, inside a
  component-library wrapper, or rendered differently than the source suggests

**If PRELIMINARY_TESTS_PRESENT:** For each seed, use the live snapshot to judge
whether the UI state the seed describes can actually be reached. If a seed
refers to a UI element or state that doesn't exist in the rendered DOM, flag it
for REMOVAL in Step 6.

### Step 4d — Discover component-library structure

Rich widgets (multi-selects, custom dropdowns, data grids, date pickers) often
render nested DOM that differs from the source. For each one identified in
Step 3:
```
browser_snapshot → examine the accessibility tree for the widget's container
browser_evaluate → function: "() => document.querySelector('[name=\"{field}\"]')?.closest('[role]')?.getAttribute('role')"
```

Use this to write selectors that target what Playwright actually sees, not
what the source suggests. Record the findings in the Component-Library Quirks
block below.

### Step 4e — Take reference screenshots

```
browser_take_screenshot → filename: .qa/evidence/{TICKET-ID}-write-{what}.png (gitignored; evidence that the page loaded)
```

### Step 4f — Build the verified selector map

After all navigations, produce a map of: `element description → verified selector`

Examples:
```
Assignee filter label  → role=text "Assignee" inside region "Filters" ✓ confirmed in snapshot
Reset button           → role=button name="Reset" inside region "Filters" ✓ confirmed
Status filter          → role=combobox name="Status" ✓ confirmed
Saved filter state     → browser_evaluate localStorage.getItem('tasks/index/filters')
```

Flag any selector from Step 3 that could NOT be confirmed in the live DOM —
note why and how to find it (hidden, wrong page state, requires data first).

---

## Scenario Step Annotations (Playwright Tool Vocabulary)

Each scenario step must be annotated with the Playwright MCP tool. Examples:

```markdown
1. `browser_evaluate` — `() => localStorage.removeItem('{cache_key}')` _(clear stale state)_
2. `browser_navigate` — `{base_url}/{path}`
3. `browser_snapshot` — assert: page loaded, confirm `{landmark or heading}` present
4. `browser_click` — target: button with role=button name="{exact label}"
5. `browser_type` — target: textbox name="{field label}", text: "{test value}"
6. `browser_fill_form` — fields: "Done" (checkbox) = "true"
7. `browser_snapshot` — assert: "{expected text}" visible in accessibility tree
8. `browser_evaluate` — `() => window.location.href` — assert: URL contains `/{path}`
9. `browser_take_screenshot` — filename: `.qa/evidence/{results-basename}-s{N}-{what}.png`
```

---

## Component-Library Quirks

<!-- CUSTOMIZE: rules learned from live observation of your component library -->
Record rules like these once they are confirmed in a live snapshot:

- Custom dropdowns render a wrapper around a hidden input and a popup list —
  click the wrapper, not the input, then snapshot to find the list items
- Multi-select / tag inputs: click the input area, snapshot to find popup
  items, then click the item reference
- Data grids: rows appear as `role=row` under `role=grid` — use
  `browser_snapshot` filtered to the grid region
- For elements with ambiguous names, `browser_evaluate` with
  `() => document.querySelector('{css}').click()` is a last-resort fallback
- Never use CSS selectors that rely on generated class names (e.g.
  `.list-item-0`, hashed CSS-module classes) — these change between renders;
  use role + name instead
<!-- end CUSTOMIZE -->
