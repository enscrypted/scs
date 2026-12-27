# Roadmap and acceptance checks

The target demo is [Open Sauce, July 17–18, 2027](https://www.opensauce.com/overview). Dates below are sequencing goals, not promises. The plan structure for this work (milestones M0–M3, component plans, decisions) is in [.plans/ROADMAP.md](.plans/ROADMAP.md); this file keeps the acceptance checks. Development runs on the owned phone and glasses from the start; there is no phone-only stage.

## 0. Hardware validation gates

Details and pass criteria: [RESEARCH.md](RESEARCH.md#hardware-validation-gates).

- [x] Hardware in hand: Galaxy S25 (SM-S931U1) on Android 17 / One UI 9, XREAL One Pro + XREAL Eye.
- [x] Wireless adb from the development machine: **PASS** (2026-12-23): pairing and mDNS discovery work.
- [x] Install the toolchain on the external dev drive ([DEV_SETUP.md](DEV_SETUP.md)) and open the project in Unity 6000.0.85f2; commit the reviewed first-open settings.
- [x] Android 17 + XREAL compatibility: **PASS with workarounds** (2026-12-23). Glasses firmware 15.1.03.714, SDK 3.1.9 Preview, Control Glasses 3.1.2 Preview: SDK init, stereo display (3840x1080) and HelloMR ran with Wi-Fi on and wireless adb connected, only with a local Control Glasses patch, the app's network binding and the Gradle flag ([DEV_SETUP.md](DEV_SETUP.md#8a-android-17-and-xreal)). A Wi-Fi-off run was not recorded.
- [x] 6DoF: **PASS** (2026-12-23): HelloMR content stayed world-locked while walking and looking away (visual check by the owner).
- [ ] Decide the Unity line at the first XREAL test build: stay on 6000.0.85f2 or move to 6000.3 LTS.
- [x] Eye camera access: **PASS** (2026-12-24): frames reach the app through the SDK at about 30 fps (3076 frames in 103 s, YUV default), each with an HMD timestamp. Still to record: resolution and timestamp jitter.
- [x] Two-channel audio probe: **FAIL for direction** (2026-12-24). The glasses expose their microphones to Android as a USB audio input (`USB-Audio - XREAL One Pro`, 2 ch, 48 kHz); the SDK capture (`XREALAudioCapture`, mic-only) records from it. With TV speech 2–3 m away and head yaw -85°/0°/+80° (6DoF and display running), the two channels were identical in every speech segment (correlation 1.0000, 0 dB level difference, zero lag, L-R/L+R -42 to -56 dB), so they carry no directional cue. In silence the channels were uncorrelated (r = 0.017), which suggests on-glasses processing duplicates one processed signal to both channels. The level facing the source was 10–16 dB higher than with the source at the side, a possible forward-directional pickup (hypothesis, not yet controlled). Consequence: speaker attribution relies on vision and voice continuity; directional audio is not available from the glasses as configured.
  - Follow-ups: ask XREAL whether a raw-microphone mode exists; the native runtime exposes audio algorithm/mode setters that the Unity SDK does not (undocumented); test the S25's built-in 4-channel microphone path as a body-mounted array; measure the forward-pickup hypothesis with a controlled source.
- [ ] SCS's own APK with the Android 17 workarounds (network binding plug-in, Gradle flag, lens dimming set to Clear) builds, starts the XREAL session and logs `SCS.NetBind` binding before XREAL init.

## 1. Capture and replay foundation

- [ ] Sensor interfaces for frames, audio and pose with timestamps on one monotonic clock; device implementations over the XREAL SDK and Android capture.
- [ ] A development-build recorder (frames, PCM, pose, session manifest with device/firmware/SDK versions) and Editor replay sources, so pipeline logic is testable in EditMode/PlayMode without the glasses. Recordings only from consenting participants or synthetic sources, kept out of git.
- [ ] A minimal Android capture probe that logs the actual input route, channel count, format, processing settings and timestamps; request camera/mic permission only when needed.
- [ ] Benchmark several local streaming ASR options on the S25 with conversational speech, accents, distance, and background noise (CPU first). Select a backend from measured latency, accuracy, sustained thermals, and license/deployment constraints.

## 2. Glasses captions and speaker association

- [ ] Integrate a pinned XREAL SDK and Control Glasses pair in Unity; verify camera frames, head pose, stereo render, and audio together on the S25.
- [ ] Track two or three visible people in Eye frames and estimate who is speaking from synchronized visual/audio evidence; record abstentions and wrong-person errors.
- [ ] Calibrate camera-to-head projection and audio/video timing. Confirm that caption positions follow **moving people** without drifting or covering faces.
- [ ] Measure both XREAL SDK audio capture and Android routed stereo capture. Keep the best path only if audio characteristics are suitable.
- [ ] Implement glasses captions for visible matched speakers and the stable panel for out-of-frame or uncertain turns, with stable partial/final text and a clear unknown-speaker state. Tune font, contrast, motion, and fit with actual wearers.

## 3. Everyday room mode

- [ ] Run live offline sessions with two or three visible speakers in ordinary rooms: turn taking, interruptions, occlusions, head movement, and people leaving frame.
- [ ] Measure first useful text, stable text, word error, attribution accuracy, false attribution, frame stability, battery, and thermal throttling as distributions over full sessions.
- [ ] Make recoverable failures visible: route changes, camera loss, low confidence, and offline model overload should degrade to a truthful panel instead of assigning fabricated certainty.

## 4. Noisy-hall demo mode

- [ ] Add an explicit focus mode that uses head aim/central camera region to choose one visible target at about two feet.
- [ ] Test with realistic hall noise and competing speech at several angles; evaluate acoustic enhancement only after stereo independence is validated.
- [ ] Rehearse a live fully offline demo, including a normal-room two/three-speaker segment and the focused hall segment. Show a fallback when the target is lost or cannot be heard clearly.
- [ ] Prepare a truthful demo description with measured conditions and limits. No cloud processing or prerecorded captions in the live path.

## Later

- [ ] Explore offline translation after English captioning and speaker placement are reliable, within measured thermal and latency headroom.
- [ ] Evaluate the NPU (power and thermals over long sessions) only after a CPU baseline is measured ([DEV_SETUP.md](DEV_SETUP.md#optional-local-npu-compile-path)).
- [ ] Investigate wider device support only after the reference phone and glasses are verified. S24 and S26 are benchmark candidates, not assumed tiers.

## Release threshold

A prototype can be compelling without being a dependable accessibility product. Before describing SCS as production-grade, validate across speakers, accents, lighting, rooms, overlapping speech, noisy venues, battery states, and wearers; document measured tail latency and wrong-person captions; and establish a privacy, model-license, and vendor-SDK distribution plan (including the GPL-3.0 linking question in [RESEARCH.md](RESEARCH.md#licensing)). No such validation is present in this repo today.
