# Plan Source Fallback

This reference is invoked by `write-scenarios` SKILL.md Step 2 when no plan
file is found in this repo's `.plans/`. It
describes how to fall back to an issue or the developer's description as the
plan source, then check the implementation is complete. Sections run in
order: 2c → 2d → 2e → 2f.

Use the `BASE_BRANCH` and `MERGE_BASE` resolved in SKILL.md Steps 1 and 3
(user → AGENTS.md `Main branch` row → `origin/HEAD`); never assume a branch
name. All tracker access below is **STRICTLY READ-ONLY** — no edits,
transitions, comments, label changes, or closes, ever.

---

## Step 2c: GitHub Issue

If the ticket ID is a GitHub issue (`#123`, `GH-123`, or a bare number) and
the repo has a GitHub remote, read it with the GitHub CLI:

```bash
gh issue view 123 --json number,title,body,labels,state,url
```

- **Found** → extract the plan fields (below) and go to **Step 2f**.
- **`gh` missing, not authenticated, or the repo is not on GitHub** → go to
  Step 2d (do not stop; the issue tracker is optional).
- **Not found** → go to Step 2e.

## Step 2d: Other Issue Tracker (optional provider)

<!-- CUSTOMIZE: your tracker's read-only lookup, if you use one -->
If the repo's AGENTS.md names an issue tracker and the ticket ID matches its
key format (e.g. `PROJ-123`), read the ticket with that tracker's CLI or MCP
read tool. Record here which tool to call and which fields hold the
description and acceptance criteria. Leave this block empty if you only use
GitHub Issues or plans.
<!-- end CUSTOMIZE -->

- **No provider configured, or the tool is unavailable / unauthenticated** →
  tell the user which provider failed and go to Step 2e. Do not ask them to
  reconfigure their tools mid-run; the developer description is a valid
  source.
- **Found** → extract the plan fields (below) and go to **Step 2f**.
- **Not found** → go to Step 2e.

### Plan fields to extract (2c or 2d)

- **Feature area** — infer from labels, components, or the title
- **What was built** — the description / acceptance criteria
- **Success criteria** — any `- [ ]` checklist items or acceptance criteria
- **URLs / screens / scenes affected** — any paths or screen names mentioned
- **Edge cases** — anything listed under "Out of Scope" or negative criteria

---

## Step 2e: Developer Description Fallback

**Trigger**: no plan file and no readable issue for this ticket ID.

First confirm there is something to test:

```bash
git diff --name-only "$MERGE_BASE"...HEAD
git diff --name-only HEAD
git log --oneline "$MERGE_BASE"..HEAD | grep -iF "{TICKET-ID}"
```

- **No diff and no matching commits** → STOP:
  ```
  STOPPED: No plan or issue found for {TICKET-ID}, and no changes or commits
  on this branch. Commit your changes or check the ticket ID before re-running.
  ```

Otherwise:

1. Show the developer the changed files so they have context.

2. Ask the developer:
   ```
   No plan or issue was found for {TICKET-ID}. I can see changes on this branch.
   Please describe what you fixed or built so I can write the right scenarios.
   Include:
   - What changed and why
   - What the expected behaviour is after the change
   - Any edge cases or negative cases to verify
   ```

3. Use their response as the plan source, extracting:
   - **Feature area** — infer from the diff file paths and description
   - **What was built / fixed** — from description
   - **Success criteria** — from description ("the fix should ensure X", "user
     should see Y")
   - **Edge cases** — from description or inferred from diff content
   - **Slug** — use the ticket ID argument or the branch name if no ID was given

4. Set `PRELIMINARY_TESTS_PRESENT = false`.

5. Skip the completeness STOP gate in Step 2f (no formal checklist to compare
   against — trust the developer's description reflects what was built) and
   proceed directly to **Step 2b** in SKILL.md.

---

## Step 2f: Completeness Check

Before writing any scenarios, verify that the implementation matches the full
scope of the issue. Use whichever signal is available:

**Signal A — the branch has changes:**

```bash
git diff --name-only "$MERGE_BASE"...HEAD
git diff --name-only HEAD
git ls-files --others --exclude-standard
```

Compare the changed files and their diff content against every acceptance
criterion / success criterion extracted from the issue.

- **Fully complete** (every criterion has a corresponding code change) →
  continue to Step 2b in SKILL.md.
- **Partially complete** (one or more criteria have no matching code change) →
  STOP immediately and report which criteria are unimplemented:
  ```
  STOPPED: Implementation appears incomplete for {TICKET-ID}.
  Unimplemented criteria:
  - {criterion 1}
  - {criterion 2}
  Re-run write-scenarios once all changes are in place.
  ```

**Signal B — no changes on the branch:**

Check commit messages on the current branch for the ticket ID:

```bash
git log --oneline "$MERGE_BASE"..HEAD | grep -iF "{TICKET-ID}"
```

- **Commits found** — read their messages and compare covered scope against
  the issue criteria. Apply the same fully-complete / partially-complete
  decision above.
- **No commits found** — STOP and report:
  ```
  STOPPED: No changes and no commits referencing {TICKET-ID} found on this
  branch. Ensure your changes are committed (or staged) before running
  write-scenarios.
  ```
