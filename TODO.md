# Roadmap and acceptance checks

The target demo is [Open Sauce, July 17–18, 2027](https://www.opensauce.com/overview). Dates below are sequencing goals, not promises. Development runs on the owned phone and glasses from the start; there is no phone-only stage.

## 0. Hardware validation gates

Details and pass criteria: [RESEARCH.md](RESEARCH.md#hardware-validation-gates).

- [x] Hardware in hand: Galaxy S25 (SM-S931U1) on Android 17 / One UI 9, XREAL One Pro + XREAL Eye.
- [x] Wireless adb from the development machine: pairing and mDNS discovery work (2026-12-23).
- [ ] Install the toolchain on the external dev drive ([DEV_SETUP.md](DEV_SETUP.md)) and open the project in Unity 6000.0.85f2; commit the reviewed first-open settings.
- [ ] Android 17 + XREAL compatibility: update glasses firmware, install the Control Glasses version that matches the SDK, build an empty XREAL scene, and confirm SDK init, 6DoF and stereo display. Run it with Wi-Fi off and with Wi-Fi on (wireless adb connected).
- [ ] Decide the Unity line at the first XREAL test build: stay on 6000.0.85f2 or move to 6000.3 LTS.
- [ ] Eye camera access: frames reach the app through the SDK; record observed resolution, frame rate and timestamp behavior.
- [ ] Two-channel audio probe: test whether the glasses' two channels carry independent directional information while the camera, 6DoF and display run. Stop treating no-peripheral speaker localization as proven until this passes.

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
