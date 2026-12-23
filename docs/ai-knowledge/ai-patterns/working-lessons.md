---
last_updated: 2026-12-23
owner: agent-harness
scope: Generic lessons about how agents go wrong, shipped with the harness as starting guidance
---

# Working Lessons

Context: general lessons about recurring agent failure modes, collected from
earlier harness use and written up so they apply to any repository. They are
not entries in this repo's mistake log (that starts empty). If one of these
happens here, log it with `log-mistake` so it gets a Count.

## Scope

- **Filter what you learn from other tools through the stated scope.** When
  surveying a neighboring tool or library, borrowing a mechanism is fine;
  importing its UI, workflow or feature set is scope drift. Once the user has
  stated the scope, don't re-derive it from what a code survey turned up.

## Claims and evidence

- **Check the source before writing a rule about it.** Before writing "do X to
  satisfy Y", find the mechanism in Y's own code or docs. Similar names across
  a toolchain are a trap, and an error seen earlier in the same session is not
  evidence that two things are linked.
- **Fast-moving tools: reconcile three sources.** For agent harnesses, CLIs and
  SDKs that change often, check the newest release notes, the installed
  version, and observed behavior before declaring something supported or
  unsupported. Treat vendor prompting advice as a hypothesis and test it before
  encoding it as a rule.

## Git and review

- **Check branch protection before prescribing a push.** Push a feature branch
  first to tell the two failures apart: "write access not granted" (no
  permission on the repository; fails for every ref) versus a protected-branch
  rejection (fails only for protected refs).
- **A commissioned review blocks the merge.** If you asked for a review, wait
  for it or cancel it explicitly before merging. An end-to-end test and a code
  review answer different questions; one does not replace the other.
- **Adversarial tests vary shape, not just content.** Include oversized,
  high-volume and malformed inputs, not only unusual values.

## Templates and generated copies

- **Changing a shipped value? Read the upgrade path, not just the install
  path.** "Copy if absent" and "merge if missing" never fix a value that is
  present but wrong in existing copies. Add drift detection, or a migration,
  whenever a default that downstream copies carry changes.

## Related

- [Mistake log index](./mistake-log.md)
