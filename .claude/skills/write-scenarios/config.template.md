---
driver: playwright
data-backend: none
base-url: http://localhost:3000
# app-id: com.example.tasktracker   # appium-ios (bundle id) / unity-android (Android package)
# data-scope: {scope}               # only if your data backend scopes data (see below)
# api-key-env: QA_API_KEY           # uncomment when data-backend: external-api
---

# .qa/config.md — QA Automation Configuration

Copy this file to `.qa/config.md` in your repo and edit the front matter
above. The `write-scenarios` and `run-scenarios` skills read only the front
matter; this prose is for humans. (The front matter must stay first in the
file so strict YAML front-matter parsers accept it.)

## Drivers

| `driver` | Use for | Drives the app through |
|---|---|---|
| `playwright` (default) | Web apps | `@playwright/mcp` browser tools |
| `appium-ios` | Native iOS apps on a simulator | The Appium server's W3C WebDriver REST API (`127.0.0.1:4723`), or Appium MCP tools if your harness has them |
| `unity-android` | Unity apps on an Android device | AltTester Unity SDK (in-scene objects) + `adb` (screenshots, logs, device state); Appium UiAutomator2 only for system dialogs |

## Data backends

| `data-backend` | Bootstraps QA data by |
|---|---|
| `none` (default) | Nothing automated — uses existing or manually seeded data |
| `external-api` | HTTP calls to your app's API with an API key header (good for dev/staging without console access). Set `api-key-env`. |
| `rails-runner` | An example backend for Rails apps with local console access (`bin/rails runner`); customize it for your models and for data scoping |

## Fields

- `base-url` — used by the `playwright` driver and the `external-api` backend.
- `app-id` — the app the device drivers launch and check.
- `data-scope` — **optional.** Only for apps that partition data (per account,
  workspace, organization or tenant) and only read by a backend whose
  CUSTOMIZE block says it is scoped. Leave it out otherwise.
- `api-key-env` — names an environment variable holding the API key for
  `external-api`. Never write the key itself here. See
  `data-backends/external-api.md` for the CUSTOMIZE instructions (base path,
  auth header name).

Credentials and per-environment values (`QA_{TARGET}_BASE_URL`,
`QA_{TARGET}_USER`, …) live in `.qa/.env`, which must be gitignored — see
`references/shared-steps-credential-resolution.md`. Add `.qa/evidence/` to
`.gitignore` too.
