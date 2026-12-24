---
last_updated: 2026-12-24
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
| [TECHNICAL_DESIGN](../../TECHNICAL_DESIGN.md) | Signal flow, acquisition mode, timebase, speaker association, acceptance metrics (root doc, not copied here) | Dec 2026 |
| [Unity project context](../../SCS-Unity-Project/AGENTS.md) | Planned assembly layout, packages, first-open settings, XREAL runtime facts | Dec 2026 |

### Development

| Document | When to Read | Last Updated |
|----------|--------------|--------------|
| [headless-verification](./development/headless-verification.md) | Batchmode compile, EditMode/PlayMode tests, exit codes and the zero-test trap, Editor lock, offline APK check, YAML merge driver | Dec 2026 |
| [device-debugging](./development/device-debugging.md) | Wireless adb pairing and mDNS, logcat, scrcpy, Unity Profiler over adb, Control Glasses launch, Android 17 glasses-link diagnosis (SCS.NetBind, run-as ping), firmware | Dec 2026 |
| [DEV_SETUP](../../DEV_SETUP.md) | Mac toolchain, external dev drive, Unity/Android/XREAL install, phone and glasses setup (root doc) | Dec 2026 |

### Features

| Document | When to Read | Last Updated |
|----------|--------------|--------------|
| [ROADMAP](../../.plans/ROADMAP.md) | Milestones M0–M3 and the demo release, the component plans and their order, decision points, risks, learning-mode block execution (not a plan; lives beside them) | 2026-12-24 |
| [plans-system](./features/plans-system.md) | Creating or executing development plans, the `.plans/` layout, plan skills | Dec 2026 |
| [TODO](../../TODO.md) | Milestones, hardware validation gates and acceptance checks (root doc; turn a milestone into a `.plans/` plan only when work starts) | Dec 2026 |

### Integrations

| Document | When to Read | Last Updated |
|----------|--------------|--------------|
| [RESEARCH](../../RESEARCH.md) | XREAL SDK and hardware evidence, Android 17 field results and workarounds, ASR/vision/audio options and licenses, Mac-host limits (root doc) | Dec 2026 |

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
| [Caption presentation](../../TECHNICAL_DESIGN.md#caption-presentation) | Caption placement, stable panel, abstain/unknown-speaker rules (root doc section) | Dec 2026 |

### AI Patterns

| Document | When to Read | Last Updated |
|----------|--------------|--------------|
| [mistake-log](./ai-patterns/mistake-log.md) | Session start: the index of recurring agent mistakes; open only matching categories | Dec 2026 |
| [working-lessons](./ai-patterns/working-lessons.md) | Generic agent failure modes (scope, evidence, review, shipped defaults) | Dec 2026 |
| Mistake-log categories | [testing](./ai-patterns/mistake-log/testing.md) · [git-and-prs](./ai-patterns/mistake-log/git-and-prs.md) · [conventions](./ai-patterns/mistake-log/conventions.md) · [data-and-migrations](./ai-patterns/mistake-log/data-and-migrations.md) · [tooling-and-env](./ai-patterns/mistake-log/tooling-and-env.md) · [communication](./ai-patterns/mistake-log/communication.md) · [other](./ai-patterns/mistake-log/other.md) | Dec 2026 |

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
