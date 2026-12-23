# Spatial Captioning System

Spatial Captioning System (SCS) is a proposed **offline, wearable captioning app** for in-person conversation. The intended experience is readable subtitles near the people speaking, shown in XREAL glasses driven by an Android phone, with a stable caption panel when a speaker is outside the camera view or attribution is uncertain. The glasses experience is the purpose of the project, and development targets the phone and glasses together from the start.

**Status (December 2026): hardware in hand, agentic development framework set up, no app code yet.** This repository contains no working captioning app, no measured latency or accuracy results, and no committed vendor SDK. The previous generated implementation and performance claims were removed because they did not establish feasibility. The first hardware validation gate (wireless adb from the development machine) has passed; the glasses have not yet been tested with the XREAL SDK.

## Target experience

- English captions and speaker placement are the first priorities. Translation comes later.
- In an ordinary room, follow two or three visible speakers with separate, stable captions.
- For the Open Sauce 2027 demo, let the wearer face one speaker roughly two feet away in a loud hall and prioritize that speaker. A demo must show real offline processing, including failure behavior, rather than silently switching to a cloud service or prerecorded transcript.
- Keep text legible and timely during normal conversation. Never attach words to a person when the evidence is weak; use the stable panel or indicate that the speaker is unknown.
- Run speech recognition and speaker matching on device. No cloud dependency is allowed for the intended product.

## Hardware

| Role | Hardware | Notes |
| --- | --- | --- |
| Phone (host) | **Samsung Galaxy S25** (SM-S931U1, Snapdragon 8 Elite for Galaxy), Android 17 / One UI 9 | Runs the Unity app, speech recognition and speaker matching. XREAL names the S25 as a supported phone, but only on Android 15; Android 17 is unverified by XREAL. |
| Glasses | **XREAL One Pro + XREAL Eye** | Head-perspective RGB camera (Eye), head pose, in-glasses display, and a candidate two-channel microphone stream. Tethered to the phone's only USB-C port. |
| Development machine | Apple-silicon Mac | Unity editor and Android tooling on an external drive; the phone is reached over wireless adb because the glasses occupy its USB-C port. |

The S25 is the reference device, not a verified minimum or a guarantee of full-load performance; every performance statement needs an on-device measurement. There is no assumed extra microphone, hub, or shoulder-mounted mic. Whether the glasses' two audio channels carry useful directional information, and whether the XREAL SDK works on Android 17, are open questions tracked as [hardware validation gates](RESEARCH.md#hardware-validation-gates).

## Repository guide

- [TECHNICAL_DESIGN.md](TECHNICAL_DESIGN.md): proposed signal flow, interaction rules, and technical constraints.
- [RESEARCH.md](RESEARCH.md): source-backed hardware, SDK and software-stack findings, licenses, and hardware validation gates.
- [TODO.md](TODO.md): milestones and acceptance checks through the July 2027 demo.
- [DEV_SETUP.md](DEV_SETUP.md): macOS toolchain, external dev drive, Unity, XREAL SDK, phone and glasses setup.
- [SCS-Unity-Project](SCS-Unity-Project): minimal Unity project shell. It intentionally has no scene, app scripts, models, or vendor binaries yet.
- [AGENTS.md](AGENTS.md) and [docs/ai-knowledge](docs/ai-knowledge/README.md): instructions and knowledge base for AI coding agents. The agent tooling itself is a git submodule at `.agent-harness/`; it is not needed to open or build the Unity project.

## License

Repository content is under [GPL-3.0](LICENSE). The XREAL SDK, any Qualcomm runtime libraries, and model assets are separate third-party materials that are not committed here; their licenses, redistribution terms, and compatibility with GPL-3.0 must be resolved before they are included in any release (see [RESEARCH.md](RESEARCH.md#licensing)).
