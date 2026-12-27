# Technical design: candidate architecture

This is a design proposal, not an implementation report. Hardware access, model choice, accuracy, latency, thermals, and battery life require tests on the actual phone and glasses. The [research ledger](RESEARCH.md) separates observed SDK features from inferences.

## Product behavior

SCS should make speech readable without forcing the wearer to scan a detached transcript. A visible, confidently matched speaker gets a small caption region that follows them smoothly in the glasses view. A speaker who leaves the frame, is occluded, or cannot be matched gets text in a stable panel with an honest unknown/off-screen label. Captions need readable contrast, adjustable size and position, controlled line length, minimal visual motion, and, in development builds, a way to correct or dismiss a wrong speaker assignment (a tuning and evaluation tool, not a user-facing feature). The wearer's own speech is recognized and hidden when the evidence is confident; doubtful cases go to the stable panel, and wrongly hidden speech from others is measured.

The room mode aims to handle two or three visible speakers in turn-taking conversation. Overlap is a separate, harder condition: if speech separation or attribution fails, show only reliable text and signal uncertainty. The convention mode is a later tuning of the same system: head direction and central camera region prioritize one person roughly two feet away amid louder background speech. Head aim is a **selection cue**, not proof that the aimed-at person produced the audio.

## Acquisition

| Source | Video and pose | Audio | Display and limits |
| --- | --- | --- | --- |
| Glasses (the product) | XREAL Eye RGB frames plus XREAL head pose when available | Glasses microphone route via SDK capture or Android `AudioRecord`, subject to routing and channel validation | Unity stereo rendering in One Pro; camera/pose/display and audio must work simultaneously on the S25. |
| Recorded sessions (development) | Frames and pose recorded from the glasses, or synthetic | PCM recorded from the glasses, or licensed/synthetic | Editor and automated tests only. Proves pipeline logic, never device performance. |

A phone-sensor source (rear camera, built-in microphones) may exist behind the same interfaces as a degraded or debug source when the glasses are unavailable. It is not a product mode or development stage: its camera perspective and microphone geometry differ from the worn glasses, and its results do not count as glasses results.

Do not assume the phone and glasses microphones can be recorded simultaneously or synchronized by default. Do not assume every Android source mode preserves unprocessed channels. Explicitly log selected device, channel count, format, timestamps, route changes, and processing settings.

### Sensor interfaces and replay

The Unity Editor has no Eye camera, glasses microphone, or real 6DoF: the XREAL SDK compiles those paths out of Editor builds. Code therefore reads frames, audio, and pose through small interfaces whose samples carry capture timestamps on one monotonic clock. Device implementations wrap the XREAL SDK and Android capture; replay implementations read recorded sessions (frames, PCM, pose, and a manifest of device, firmware, SDK and Control Glasses versions) so speech, association, and layout logic can be tested headlessly. A development-build recorder captures sessions only from consenting participants or synthetic scenes; recordings stay out of git and are re-captured when firmware, SDK, or Control Glasses versions change.

## Proposed pipeline

```text
camera frames + camera calibration + head pose ──> people/face tracks ──> visual speech activity ─┐
                                                                                                 ├──> speaker association/confidence ──> caption layout
captured PCM ──> audio quality / VAD ──> streaming offline ASR ──> timed words/segments ─────────┤
            └──> channel cues + speaker embeddings / turn detection ──────────────────────────────┘
```

All stages must carry monotonic capture timestamps. Match audio and video in the same time base, account for camera and inference delay, and avoid using the latest visual frame as if it were simultaneous with an earlier audio chunk. Track people as dynamic targets; a fixed world anchor at a person's prior position is incorrect when they move. Use head pose and camera calibration to project tracks into the glasses view, then limit caption jitter and update rate. Stereo depth, exact metric distance, and durable world locking are not assumed from a single RGB camera.

### Audio and speech

Start by measuring capture: actual channel independence, sample format and rate, noise reduction behavior, clipping, acoustic delay, and capture latency. The One Pro has four physical microphones according to XREAL material, while available evidence identifies a **two-channel USB stream**, and the Unity SDK advertises a two-channel callback. Four discrete raw channels are **not** exposed by that evidence. The callback may contain processed or mixed audio; its stereo declaration alone does not prove spatially useful left/right channels.

If two independent channels survive, test inter-channel delay and level differences (for example GCC-PHAT/TDOA and ILD) as *probabilistic* direction cues. Validate front/back ambiguity, reflections, head movement, and firmware processing. Frequency or pitch can help distinguish voices over time, but two microphones hearing a louder pitch do not by themselves identify which visible person said it. Speaker embeddings and audiovisual synchronization can improve association in turn-taking; overlapping voices may require source separation and can still fail in noisy halls.

Compare candidate **streaming** offline ASR engines on actual device using word error, first useful partial, stable/final text delay, CPU/GPU/NPU use, memory, battery, and heat. Do not choose Whisper, a quantization, QNN, or an NPU backend solely from chipset marketing. Configuration should be driven by measurements rather than device-name tiers; a CPU baseline comes before any NPU work. Keep the ASR process outside Unity's render loop if profiling shows contention, using a native Android service/library or plugin with a small timestamped interface.

### Vision and speaker association

Detect people/faces, maintain track IDs across short occlusions, and estimate visual speaking activity from mouth motion and temporal context. Face landmarks are a cue, not lip reading and not a reliable absolute speech detector at distance or with masks, low light, or profile faces. Associate an audio turn with a visual track only when timing, track confidence, directional evidence (if validated), and voice continuity agree. Model a confidence threshold and an abstain state explicitly. A wrong caption above a person is more damaging than a correctly transcribed line in the panel.

For the convention mode, apply a central visual region and head direction to select a target, then enhance or separate audio *only if* captured channels and measured performance justify it. The expected user action is looking at the desired speaker. A single forward-facing camera cannot see someone outside its field of view; those turns belong in the stable panel.

### Caption presentation

Render partial text promptly and revise it without jumping the entire caption. Promote text to stable when the ASR has enough context. Keep each speaker's caption visually associated with their current position while constraining screen motion and avoiding faces. Use a stable panel for off-screen/unknown speakers, explicit uncertainty, and hard cases. Provide text size, contrast, color, and maximum density controls, and test with a range of vision needs. Fit and readable optical focus matter and must be checked with actual wearers; no prescription inserts are assumed.

## Performance and acceptance

There is no validated fixed millisecond target yet. Define a human-perception-oriented target from observed conversational use, then measure **speech onset to first useful text**, **speech onset to stable text**, **speaker assignment accuracy**, **wrong-person assignments**, **frame stability**, **continuous runtime**, and **thermal behavior**. Report distributions (median and tail), not a single best-case number. Test quiet rooms, turn taking, overlap, distance, and a recorded noisy-hall scenario; repeat with full camera + audio + ASR + tracking + stereo render load. The S25 qualifies as a production baseline only if that combined test remains fluid for a realistic session.

The app must work with wireless data disabled after setup. During normal use, process audio/video locally; store recordings only after explicit user action for testing. Avoid collecting bystander media by default. Translation is deferred until English captions and speaker placement are robust, then must also satisfy offline and latency requirements.

## Explicit non-claims

- The XREAL SDK provides camera and pose access; it does not provide this app's audiovisual speaker matching or guaranteed dynamic person anchors.
- A two-channel stream does not establish beamforming quality, source separation, raw mic access, or four-channel access.
- No claim is made that the S25 NPU runs a particular ASR model, that an external USB hub preserves glasses functions, or that a loud-hall two-foot speaker can always be isolated without a peripheral.
- Unity project files currently establish only an editor shell. No feature has been implemented or tested here.
