# Spatial Captioning System

Spatial Captioning System (SCS) is a proposed **offline, wearable captioning app** for in-person conversation. The intended experience is readable subtitles near the people speaking, with a stable caption panel when a speaker is outside the camera view or attribution is uncertain. The glasses experience is the purpose of the project; a phone-only build is a development stage.

**Status (December 2026): research and project skeleton.** This repository contains no working captioning app, validated latency results, or committed vendor SDK. The previous generated implementation and performance claims were removed because they did not establish feasibility.

## Target experience

- English captions and speaker placement are the first priorities. Translation comes later.
- In an ordinary room, follow two or three visible speakers with separate, stable captions.
- For the Open Sauce 2027 demo, let the wearer face one speaker roughly two feet away in a loud hall and prioritize that speaker. A demo must show real offline processing, including failure behavior, rather than silently switching to a cloud service or prerecorded transcript.
- Keep text legible and timely during normal conversation. Never attach words to a person when the evidence is weak; use the stable panel or indicate that the speaker is unknown.
- Run speech recognition and speaker matching on device. No cloud dependency is allowed for the intended product.

## Working hardware plan

| Stage | Hardware | What it establishes |
| --- | --- | --- |
| Phone development | Used or refurbished **Samsung Galaxy S25+**, built-in rear camera and microphones | Offline speech, visual speaker activity, caption UX, profiling. The phone is held with the rear camera facing speakers. |
| Wearable development | **XREAL One Pro + XREAL Eye** connected to the phone | Head-perspective camera, head pose, in-glasses display, and a candidate two-channel audio input. |

The S25+ is the **planning baseline**, not a verified minimum or a guarantee of full-load performance. S24 variants may suffice and S26 variants may offer more headroom; neither changes the need for on-device measurements. The planned glasses purchase is conditional on the [hardware gates](RESEARCH.md#purchase-gates), especially whether the captured stereo channels contain useful independent directional information. There is no assumed extra microphone, hub, or shoulder-mounted mic in the baseline setup.

The phone budget is **up to US $650** for a high-grade used/refurbished unit; the glasses budget is **up to US $600 before tax and shipping**. Dated new and used price examples, including an in-budget One Pro + Eye offer, are in [RESEARCH.md](RESEARCH.md). Auction opening bids are not purchase prices.

## Repository guide

- [TECHNICAL_DESIGN.md](TECHNICAL_DESIGN.md): proposed signal flow, interaction rules, and technical constraints.
- [RESEARCH.md](RESEARCH.md): source-backed hardware and SDK findings, alternatives, and purchase gates.
- [TODO.md](TODO.md): milestones and acceptance checks through the July 2027 demo.
- [DEV_SETUP.md](DEV_SETUP.md): how to open the minimal Unity project and add vendor packages locally when needed.
- [SCS-Unity-Project](SCS-Unity-Project): minimal Unity project shell. It intentionally has no gameplay scene, app scripts, models, or vendor binaries yet.

## License

Repository content is under [GPL-3.0](LICENSE). The XREAL SDK and model assets are separate third-party materials; their licenses and redistribution terms must be checked before they are included in any release.
