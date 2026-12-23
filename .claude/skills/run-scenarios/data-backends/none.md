# Data Backend: None (run-scenarios)

This file provides the no-op data backend instructions for the `run-scenarios`
skill's pre-flight data verification phase (SKILL.md Step 4b). This backend
does not scope data; ignore `data-scope`.

---

## Step 4b: Pre-flight Data Verification (None)

### 4b-1 — Read the Data Setup section

```bash
# {scenario-file} is the per-ticket file returned by SKILL.md Step 2,
# i.e. .qa/features/{area}/{TICKET-ID}-scenarios.md
grep -n "## Data Setup" {scenario-file}
```

If a `## Data Setup` section exists with a `Backend: none` annotation, read
the Registry table. No Check or Create commands will be present.

If no `## Data Setup` section exists, proceed with all scenarios marked by
their `**Data**:` line — Ready or Needs manual setup.

### 4b-2 — Feature flags

Not checked by this backend. If the Data Setup lists flags, remind the user
to confirm them manually; do not block on them.

### 4b-3 — Check: Ready vs. Needs manual setup

Scan every scenario's `**Data**:` line:
- `Ready` — proceed; data was confirmed present when scenarios were written
- `Needs manual setup` — ask the user once, listing these scenarios, whether
  the setup in their Preconditions has been done. If confirmed, run them. If
  not, mark them **SKIP** (never BLOCKED) with the message:
  `"Needs manual setup — see scenario Preconditions for step-by-step instructions."`

### 4b-4 — No Create step

There are no automated Create commands. MISSING states cannot be automatically
recovered. If a previously Ready scenario now shows an absent record (e.g.
the environment was reset), mark it **BLOCKED** (the run tried and could not
observe):
`"Data no longer present. Re-run write-scenarios {TICKET-ID} against the current
environment to regenerate the scenarios."`

### 4b-5 — Live Registry (none backend)

The live Registry is taken directly from the scenario file's Registry table.
No creation IDs are generated. If IDs differ from what was recorded at write
time, re-run `write-scenarios` to refresh.

### 4b-6 — Report pre-flight result

```
Pre-flight data check (backend: none):
  ✓ {N} scenarios — Ready (confirmed at write time)
  – {N} scenarios — SKIP (Needs manual setup — see Preconditions)
  ✗ {N} scenarios — BLOCKED (data no longer present)
```
