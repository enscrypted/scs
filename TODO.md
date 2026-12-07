# Roadmap and acceptance checks

The target demo is [Open Sauce, July 17–18, 2027](https://www.opensauce.com/overview). Dates below are sequencing goals, not promises. The phone-only stage should produce reusable speech, tracking, and UX work; the wearable stage is the project objective.

## 0. Resolve hardware gates

- [ ] Acquire a returnable S25+ within the $650 phone budget and record its exact model, Android build, storage, and battery condition.
- [ ] Test phone built-in audio input modes, rear-camera capture, capture timestamps, and sustained offline workload before committing to a model/backend.
- [ ] Check One Pro + Eye total price, fit/IPD and text legibility, return terms, and current phone/SDK compatibility before buying the single glasses pair.
- [ ] Run the [two-channel audio and simultaneous-function probes](RESEARCH.md#purchase-gates) promptly after glasses arrive, within any available return window. Stop treating no-peripheral speaker localization as proven until the waveform experiment passes.

## 1. Phone-only foundation

- [ ] Build a minimal Android/Unity capture interface that logs actual input route and timestamps; request camera/mic permission only when needed.
- [ ] Benchmark several local streaming ASR options with conversational speech, accents, distance, and background noise. Select a backend from measured latency, accuracy, sustained thermals, and license/deployment constraints.
- [ ] Build a phone-screen caption prototype with stable partial/final text, readable controls, and a clear unknown-speaker state.
- [ ] Track two or three visible people in the rear camera and estimate who is speaking using synchronized visual/audio evidence; record abstentions and wrong-person errors.

## 2. Wearable integration

- [ ] Integrate a pinned XREAL SDK and Control Glasses pair in Unity; verify camera frames, head pose, stereo render, and audio together on the S25+.
- [ ] Calibrate camera-to-head projection and audio/video timing. Confirm that caption positions follow **moving people** without drifting or covering faces.
- [ ] Measure both XREAL SDK callback and Android routed stereo capture. Keep the best path only if audio characteristics are suitable.
- [ ] Implement glasses captions for visible matched speakers and the stable panel for out-of-frame or uncertain turns. Tune font, contrast, motion, and fit with actual wearers.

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
- [ ] Investigate wider device support only after the reference phone and glasses are verified. S24 and S26 are benchmark candidates, not assumed tiers.

## Release threshold

A prototype can be compelling without being a dependable accessibility product. Before describing SCS as production-grade, validate across speakers, accents, lighting, rooms, overlapping speech, noisy venues, battery states, and wearers; document measured tail latency and wrong-person captions; and establish a privacy, model-license, and vendor-SDK distribution plan. No such validation is present in this repo today.
