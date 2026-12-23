# Credential Resolution Reference

This file describes the **Credential Resolution** protocol used by
`write-scenarios` and `run-scenarios`. Consumer repos implement this
protocol in their `.qa/shared-steps.md` file under a `## Credential
Resolution` section.

---

## Purpose

Both skills resolve `BASE_URL`, role-specific login credentials and — only
for backends that scope data — `DATA_SCOPE` from a `.qa/.env` file when it
exists. The protocol ensures:

- Data is created and verified where the UI under test can see it (wrong
  partition = silent data corruption)
- Credentials are never hard-coded in scenario files, results files, or chat
- Role-specific blank credentials BLOCK affected scenarios explicitly rather
  than silently proceeding with wrong credentials

---

## The `.qa/.env` File

A repo's `.qa/.env` file holds environment-specific values keyed by a
`{TARGET}` qualifier — the environment name, e.g. `LOCAL` or `STAGING`.
Example layout:

```bash
# .qa/.env — NOT committed to version control
# Add .qa/.env to .gitignore

QA_{TARGET}_BASE_URL=http://localhost:3000
# QA_{TARGET}_SCOPE=   # only if your data backend scopes data (account/workspace/tenant)

# Admin (default role — no prefix)
QA_{TARGET}_USER=admin@example.com
QA_{TARGET}_PASS=

# Member role
QA_{TARGET}_MEMBER_USER=member@example.com
QA_{TARGET}_MEMBER_PASS=
```

`{TARGET}` is whatever environment name the consuming repo uses for its
`.qa/.env` keys. The write-scenarios and run-scenarios skills derive it from
the shared-steps.md Credential Resolution section.

---

## Resolution Priority

| Variable | Priority 1 | Priority 2 | Blank rule |
|---|---|---|---|
| `DATA_SCOPE` (scoped backends only) | `QA_{TARGET}_SCOPE` from `.qa/.env` | `data-scope` from `.qa/config.md` | **HARD STOP** if the backend is scoped, `.qa/.env` exists and `QA_{TARGET}_SCOPE` is blank — do NOT fall through. Unscoped backends never read it. |
| `BASE_URL` | `QA_{TARGET}_BASE_URL` from `.qa/.env` | `base-url` from `.qa/config.md` | Ask user if both are blank |
| `USER`/`PASS` (default role) | `QA_{TARGET}_USER` / `QA_{TARGET}_PASS` | Interactive ask | **BLOCK** affected scenarios if `.qa/.env` exists but pair is blank; never substitute another role |
| `USER`/`PASS` (other roles) | `QA_{TARGET}_{PREFIX}USER` / `QA_{TARGET}_{PREFIX}PASS` | Resolve only if a scenario needs this role | **BLOCK** affected scenarios if blank |

**Key rules:**
- If `.qa/.env` does NOT exist at all: fall back fully to interactive or
  `.qa/config.md` for everything — this is the "no env file" mode.
- If `.qa/.env` EXISTS but a value is blank: that is a misconfiguration,
  not a fallback signal. Hard stop (for a required `DATA_SCOPE`) or BLOCK the
  affected scenario (for credentials).
- **Never print a resolved password** into chat, a results file, or any
  scenario file.

---

## Role Env Prefix Table

Roles are defined by each app; the skills never assume a role name. Example:

| Role | `{PREFIX}` | Variables |
|---|---|---|
| Admin (default — first row) | _(empty)_ | `QA_{TARGET}_USER`, `QA_{TARGET}_PASS` |
| Member | `MEMBER_` | `QA_{TARGET}_MEMBER_USER`, `QA_{TARGET}_MEMBER_PASS` |
| Guest | `GUEST_` | `QA_{TARGET}_GUEST_USER`, `QA_{TARGET}_GUEST_PASS` |

Replace these rows with your app's actual roles, following the same
`QA_{TARGET}_{PREFIX}USER` / `QA_{TARGET}_{PREFIX}PASS` naming pattern. The
first row is the default role the skills log in as.

---

## BLOCKED message format

When a credential pair is blank in `.qa/.env`, every scenario requiring that
role is marked BLOCKED with:

```
QA_{TARGET}_{PREFIX}PASS is blank in .qa/.env — fill it in and re-run.
```

The exact `.qa/.env` variable name is always included so the developer knows
which line to fill without guessing.

---

## Consumer implementation note

The consuming repo's `.qa/shared-steps.md` should include a
`## Credential Resolution` section that:

1. Names the `{TARGET}` value used in this repo's `.qa/.env`
2. Lists the roles and their `{PREFIX}` values (the table above, adapted to
   the app's actual roles)
3. Documents how shared login steps reference credentials
   (e.g. a "Login as Admin" link to the `#shared-login-as-admin` heading in
   `.qa/shared-steps.md`)

The harness does not ship a repo-specific `shared-steps.md` — that file
lives in each consuming repo's `.qa/` directory and is CUSTOMIZE territory.
