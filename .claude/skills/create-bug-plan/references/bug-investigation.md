# Investigation: [BUG TITLE]

**Date**: [YYYY-MM-DD]
**Investigator**: [agent role / harness, or "you"]
**Issue**: [PROJ-123 / #123 or "none"]
**Status**: confirmed | disproved | partial

## Severity Assessment

**Severity**: P0 | P1 | P2 | P3
**Reach**: [N users / installs, or "unknown — needs {log, metric, query}"]
**Data Corruption**: Yes / No — [if yes, which data and how]
**Workaround Available**: Yes / No — [if yes, describe]
**Justification**: [1-2 sentences]

## Original Hypothesis

[What the reporter believed was the cause]

## Investigation Summary

[2-3 sentences: what was found, and whether the hypothesis was confirmed,
partly right, or wrong]

## Findings

### Finding 1: [Title]

**File**: `[path]` (lines [N-M])
**Severity**: Critical | High | Medium | Low

[What this code does, what it should do, and why it is broken]

```[language]
// Relevant snippet
```

## Root Cause

**Root Cause Confidence**: High | Medium | Low
<!-- High (>85%): code path confirmed, evidence aligns
     Medium (50-85%): likely, with named uncertainty
     Low (<50%): disproved or competing causes — DO NOT create tasks -->

[A clear statement of the root cause, referencing the findings above]

### What Would Raise Confidence
<!-- Medium or Low only; delete when High. -->
- [e.g., "Server logs for the failing requests on {date}"]
- [e.g., "Access to {repo} to confirm how the client parses the response"]
- [e.g., "A reproduction on a device with {setting}"]

## Origin Analysis

<!-- MANDATORY. git blame / git log -L / git log -S on the affected lines.
     Reference commits, PRs and issues — never people. -->

### How It Was Introduced

**Commit**: [hash] ([date])
**PR**: [link or "N/A"]
**Related issue**: [link or "N/A"]

### Classification

<!-- Pick one. Neutral, system-focused language: every prior change was the
     best decision with the information available at the time. -->
- [ ] **Side effect of a prior change** — what that change was solving: [...]; how this bug resulted: [...]
- [ ] **Coverage gap** — a **missing case** (requirement existed) or an **edge case** (not anticipated): [...]
- [ ] **Evolved from a refactor** — commit [hash]; what changed: [...]
- [ ] **Pre-existing gap** — earliest relevant commit: [hash or "unknown"]
- [ ] **Configuration/data issue** — what needs adjusting: [...]

### How This Happened

<!-- The chain of causation, about the system.
     Good: "The change in PR #160 correctly moved scheduling into a background
     job; as part of that, the per-user time-zone lookup was dropped."
     Bad: "The developer forgot the time zone." -->

[Explanation]

## Feature History

<!-- MANDATORY except P0 (mark "deferred (P0)" and backfill after the fix).
     Follow PRs, issues, commit messages and plans backward from the origin. -->

### Original Requirement

**Source**: [issue / PR / plan / doc]
**Date**: [date]
**Requirement**: [quote or paraphrase — the source of truth for intended behavior]
**Still valid?**: Yes / No / Changed by [source]

### Timeline

| Date | Source (commit / PR / issue / plan) | What happened |
|------|-------------------------------------|---------------|
| [date] | [ref] | [requirement, implementation, fix, workaround] |

### Related Development Plans

| Location | Plan Slug | State | Relevance |
|----------|-----------|-------|-----------|
| .plans/ or git history | [slug] | active / archived | [what it reveals] |
<!-- Deleted plans: git log --all --diff-filter=D --name-only -- .plans/
     None found: say "No development plans found". -->

### Key Takeaways

- [e.g., "The requirement never changed — the fix restores intended behavior"]
- [e.g., "A workaround became permanent — this fix removes a workaround, not a spec"]
- [e.g., "An unanswered question in issue #88 affects task-02"]

### Parallel or Related Investigations

| Issue / Plan / Branch | Finding | State |
|-----------------------|---------|-------|
| [ref] | [what it found] | [open/closed] |

## Test Coverage Gap Analysis

<!-- MANDATORY: why existing tests did not catch this. -->

### Existing Tests

| Test File | What It Tests | Covers This Bug? |
|-----------|---------------|------------------|
| [path] | [description] | Yes / No / Partial |
<!-- None: "No existing tests found for [area]" -->

### Why Tests Didn't Catch It

- [ ] **No test coverage** for this path
- [ ] **Mocks hide the real behavior** — [which, what they hide]
- [ ] **Test data never triggers the case** — [what data would]
- [ ] **Tests assert the wrong thing** — [what vs. what they should]
- [ ] **Happy path only** — [missing path]
- [ ] **Integration gap** — unit tests pass; the bug is in the interaction
- [ ] **Test disabled or skipped** — [why]

### Recommended Regression Test

[Preconditions, the triggering action, the expected result, and why this test
would have caught the bug]

## Affected Systems

| System | Where (path, or "outside this repo") | How it's affected | Action |
|--------|-------|-------------------|--------|
| [System] | [path] | [Impact] | change / verify / none |

## Suspected Issues from the Report — Validation

| Suspected Issue | Status | Notes |
|-----------------|--------|-------|
| [Issue] | Confirmed / Disproved / Partial | [Explanation] |

## Proposed Fix

[The approach and why it is the right one]

## Risks

- [What could go wrong with the fix]
- [Regression concern]

## Summary for the Issue

<!-- Written in workflow Step 8. Paste-ready for any tracker; posted to a
     GitHub issue only after confirmation. Systems, not people. -->

**Root cause**: [...]
**How it happened**: [neutral origin framing]
**Original requirement**: [source — still valid?]
**Severity and reach**: [...]
**Test gap and new regression test**: [...]
**Fix plan**: [tasks]
**Open questions**: [...]
