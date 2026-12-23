# {CONTRACT NAME}

<!-- Replace with a clear name describing the interface, e.g., "Task API Response Contract",
     "Sync Events Contract", "Webhook Payload Schema" -->

**Status**: draft
**Created**: {YYYY-MM-DD}
**Frozen**: N/A
**Last Updated**: {YYYY-MM-DD}
**Source of Truth**: {architecture doc path, or "this file"}
**Plan**: {plan name} ({plan-slug})
**Consumed By**: {task path or component (role)} -- e.g., "phase-1/task-02-sync-api (produces), phase-2/task-04-ui-flow (reads)"
**Reviewed by**: {consuming task paths that reviewed this contract, or "—"}

<!-- Status: draft | frozen | deprecated (plan-lifecycle.md section 4).
     draft: open for changes. frozen: locked for implementation. deprecated: superseded or plan archived.
     To freeze: Open Questions must be empty and every consuming task listed under Reviewed by. -->

---

## Overview

<!-- 1-3 sentences. What does this contract define? What boundary does it govern?
     A contract describes what one system promises to another at the boundary --
     not how either system works internally. -->
{Describe the interface this contract governs and why it exists.}

---

## Type Definitions

<!-- Use TypeScript interfaces for data structures (canonical even when the producer is
     not TypeScript). Use OpenAPI for REST endpoints. Use both if needed.
     Include inline comments explaining each field. -->

```typescript
/**
 * {Interface description}
 * Producer: {who creates this data}
 * Consumer: {who reads/validates this data}
 */
interface {InterfaceName} {
  field_one: string;      // {description}
  field_two: number;      // {description}
  optional_field?: {       // {description}
    nested: boolean;
  };
}
```

<!-- For OpenAPI contracts, use YAML format:

```yaml
paths:
  /api/v3/{resource}:
    post:
      summary: {description}
      responses:
        '200':
          content:
            application/json:
              schema:
                type: object
                properties:
                  field_one:
                    type: string
```
-->

---

## Behavioral Requirements

<!-- Requirements that type definitions cannot capture: sequencing, error handling,
     retry logic, timing constraints, validation rules. Use numbered lists and
     structured formats -- agents follow these more reliably than prose paragraphs. -->

1. {Behavioral requirement 1}
2. {Behavioral requirement 2}
3. {Error handling requirement}

---

## Examples

<!-- At least one happy-path and one edge-case example. Show the exact JSON/payload
     as it appears on the wire (after serialization). -->

### Happy Path

```json
{
  "field_one": "example_value",
  "field_two": 42
}
```

### Edge Case: {description}

```json
{
  "field_one": "edge_case_value",
  "field_two": 0
}
```

---

## Producer and Consumers

| Task or component | Role | Key Files |
|------|------|-----------|
| {task path or component} | Producer | {file paths that produce this data} |
| {task path or component} | Consumer | {file paths that consume this data} |

---

## Verification Approach

<!-- How compliance with this contract is verified. CI checks, integration tests,
     manual validation steps. -->

- {e.g., "TypeScript compilation against contract types in CI"}
- {e.g., "Integration test replays example payloads and validates response shape"}
- {e.g., "Review checklist: every required field present, types match"}

---

## Change Log

| Date | Change | Reason | Affected Consumers | Approved By |
|------|--------|--------|--------------------|-------------|
| {YYYY-MM-DD} | Initial draft | -- | -- | -- |

<!-- Append a row for every change. A change to a frozen contract follows the
     change protocol in plan-lifecycle.md section 4: identify -> record here with
     the reason -> update -> propagate to each consuming task's status.md
     Adaptations. manage-contracts runs it; Approved By is "self" unless you
     ask for a name. -->

---

## Open Questions

<!-- Unresolved ambiguities. MUST be empty before status moves to frozen.
     Unattended runs build only the settled surface of a draft, and only when a
     build-ahead decision is logged (plan-lifecycle.md section 4).
     Number each question for easy reference. -->

1. {Question about the interface}
2. {Another open item}

<!-- Delete entries as they are resolved. Record the resolution in the Change Log
     or inline in the relevant section above. -->
