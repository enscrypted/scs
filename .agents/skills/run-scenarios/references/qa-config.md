# `.qa/config.md` and the optional data scope

Read by `run-scenarios` before any UI work (see SKILL.md, "Driver Selection").

## Reading .qa/config.md

```bash
cat .qa/config.md
```

The file must contain a YAML front-matter block (template:
`<write-scenarios-skill-dir>/config.template.md`):

```
---
driver: playwright            # playwright | appium-ios | unity-android
data-backend: none            # none | external-api | rails-runner
base-url: http://localhost:3000   # web apps and the external-api backend
# app-id: com.example.tasktracker # appium-ios (bundle id) / unity-android (package)
# data-scope: {scope}             # optional; only for backends that scope data (see below)
# api-key-env: QA_API_KEY         # external-api only
---
```

Extract `driver`, `data-backend`, `base-url`, and the optional `app-id`,
`data-scope`, and `api-key-env` fields.

**If `.qa/config.md` is missing:**
- Default `driver: playwright`
- Default `data-backend: none`
- Warn the user: "`.qa/config.md` not found — defaulting to `driver:
  playwright`, `data-backend: none`. Copy `config.template.md` from the
  write-scenarios skill directory to `.qa/config.md` and edit it to match your
  repo."

## Optional data scope

Some apps partition data (per account, workspace, organization, or tenant).
`data-scope` names the partition the QA data lives in. It is **optional** and
only read by a backend whose CUSTOMIZE block says it scopes data (the
`rails-runner` example does when configured). With `none`, `external-api`, or
an unscoped app, ignore it entirely.
