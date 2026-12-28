---
last_updated: 2026-12-28
owner: agent-harness
scope: Index and operating rules for this repository's knowledge base
---

# AI Knowledge Base

Curated documentation for AI agents and developers working on this project.

## How to Use

1. **Check this index first** before exploring code.
2. **Load only relevant docs**; never load the whole KB.
3. **Update after discoveries**: if you solve something undocumented and
   reusable, write a doc with `document-solution`.

## Index

<!--
  Add documents with clickable relative links:
  | [doc-name](./category/doc-name.md) | When to read | Last Updated |
  check-kb-index keeps this index in sync with the files on disk.
-->

### Architecture

| Document | When to Read | Last Updated |
|----------|--------------|--------------|
| [TECHNICAL_DESIGN](../../TECHNICAL_DESIGN.md) | Signal flow, acquisition mode, timebase, speaker association, acceptance metrics (root doc, not copied here) | 2026-12-24 |
| [Unity project context](../../SCS-Unity-Project/AGENTS.md) | Planned assembly layout, packages, first-open settings, XREAL runtime facts | 2026-12-27 |

### Development

| Document | When to Read | Last Updated |
|----------|--------------|--------------|
| [headless-verification](./development/headless-verification.md) | Batchmode compile, `run-tests.sh` (EditMode/PlayMode, results XML, per-run files), exit codes and the zero-test trap, first-run facts (stale locks), the exit-132 shutdown crash root cause (Unity analytics + Pi-hole), Editor lock, offline APK check (INTERNET required), YAML merge driver | 2026-12-28 |
| [build-and-deploy](./development/build-and-deploy.md) | `build.sh dev\|release` and `ScsBuild`, the generated Bootstrap scene and `IBootstrapSceneContributor`, the SDK-less compile check, APK inspection with `aapt2` (permissions, provider order, debuggable), `deploy.sh`/`device-info.sh`/`logcat.sh` safety rules | 2026-12-28 |
| [device-debugging](./development/device-debugging.md) | Wireless adb pairing and mDNS, logcat, scrcpy, Unity Profiler over adb, Control Glasses launch, Android 17 glasses-link diagnosis (SCS.NetBind, run-as ping), firmware | 2026-12-24 |
| [DEV_SETUP](../../DEV_SETUP.md) | Mac toolchain, external dev drive, Unity/Android/XREAL install, phone and glasses setup (root doc) | 2026-12-24 |

### Features

| Document | When to Read | Last Updated |
|----------|--------------|--------------|
| [ROADMAP](../../.plans/ROADMAP.md) | Milestones M0–M3 and the demo release, the component plans and their order, decision points, risks, learning-mode block execution (not a plan; lives beside them) | 2026-12-24 |
| [plans-system](./features/plans-system.md) | Creating or executing development plans, the `.plans/` layout, plan skills | 2026-12-23 |
| [TODO](../../TODO.md) | Milestones, hardware validation gates and acceptance checks (root doc; turn a milestone into a `.plans/` plan only when work starts) | 2026-12-24 |

### Integrations

| Document | When to Read | Last Updated |
|----------|--------------|--------------|
| [RESEARCH](../../RESEARCH.md) | XREAL SDK and hardware evidence, Android 17 field results and workarounds, ASR/vision/audio options and licenses, Mac-host limits (root doc) | 2026-12-28 |

### API

| Document | When to Read | Last Updated |
|----------|--------------|--------------|
| *No documents yet* | | |

### Bug Fixes

| Document | When to Read | Last Updated |
|----------|--------------|--------------|
| *No documents yet* | | |

### Frontend

| Document | When to Read | Last Updated |
|----------|--------------|--------------|
| *No documents yet* | | |

### UI Patterns

| Document | When to Read | Last Updated |
|----------|--------------|--------------|
| [Caption presentation](../../TECHNICAL_DESIGN.md#caption-presentation) | Caption placement, stable panel, abstain/unknown-speaker rules (root doc section) | 2026-12-24 |

### AI Patterns

| Document | When to Read | Last Updated |
|----------|--------------|--------------|
| [mistake-log](./ai-patterns/mistake-log.md) | Session start: the index of recurring agent mistakes; open only matching categories | 2026-12-27 |
| [working-lessons](./ai-patterns/working-lessons.md) | Generic agent failure modes (scope, evidence, review, shipped defaults) | 2026-12-23 |

### Sessions

| Document | When to Read | Last Updated |
|----------|--------------|--------------|
| [sessions](./sessions/README.md) | Resuming earlier work: the index of `save-session` handoffs (session files are listed there, not here) | 2026-12-23 |

## Maintenance

The knowledge base is maintained through skills:

- **After KB changes**: `check-kb-index` updates this index.
- **Reusable solutions**: `document-solution` captures the pattern.
- **Corrections**: `log-mistake` records it in `ai-patterns/mistake-log/`;
  `review-mistakes` merges, retires and promotes entries.
- **Long sessions**: `save-session` writes a handoff to `sessions/`.

Every doc starts with `last_updated` / `owner` / `scope` frontmatter. Take the
date from `date`; never guess it.

---

**Last Updated**: December 2026
