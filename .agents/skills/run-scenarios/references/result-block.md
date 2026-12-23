# Result block (run-scenarios Step 6)

Write one block per scenario, after it runs:

```markdown
## Scenario: {Scenario Title}
**Status**: PASS | FAIL | BLOCKED | SKIP
**Type**: {Required when Status is FAIL — application-defect | plan-deviation | outdated-scenario}
**Executed**: {HH:MM}

### Assertions
| # | Criterion | Expected | Actual | Result |
|---|---|---|---|---|
| 1 | {Pass Criterion, verbatim} | {expected value, verbatim} | {value observed, quoting every `value` Expected quotes} | PASS |
| 2 | {Pass Criterion, verbatim} | {expected value, verbatim} | {value observed} | FAIL |
| 3 | {Pass Criterion, verbatim} | {expected value, verbatim} | — not reached: {why} | NOT VERIFIED |

### Steps
1. ✓ {step description} — {brief evidence}
2. ✓ {step description} — {brief evidence}
3. ✗ {step description} — FAILED: {what happened}

### Evidence
- `.qa/evidence/{results-basename}-s{N}-{what}.txt` — {raw output of which tool / command}
- `.qa/evidence/{results-basename}-s{N}-{what}.png` — {what the screenshot shows; the last image listed is the final-assertion screenshot}
- UI state at completion: {URL or screen name}
- {Any other relevant observation}

### Notes
{Empty if pass. Failure details if fail — include what was expected vs. what was seen.}
```
