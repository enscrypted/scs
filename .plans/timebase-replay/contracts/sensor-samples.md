# Sensor Samples Contract

**Status**: draft
**Created**: 2026-12-24
**Frozen**: N/A
**Last Updated**: 2026-12-24
**Source of Truth**: this file until `timebase-replay` merges; then `SCS-Unity-Project/Assets/SCS/Core/Sensors/` and `docs/ai-knowledge/architecture/timebase.md`
**Plan**: Timebase and sensor interfaces with record and replay (timebase-replay)
**Consumed By**: phase-1/task-02-sample-types-and-buffers (defines), phase-3/task-05-xreal-device-sources (produces frames, pose), phase-4/task-06-replay-sources (produces all three), phase-4/task-07-session-recorder (reads all three); later plans: `audio-capture` `task-02-audio-source-bridge` (produces audio), `vision-face-tracking` `task-01-frame-preprocessing` (reads frames), `captions-anchoring` `task-02-face-to-world-anchoring` (reads pose; frame times)
**Reviewed by**: —

---

## Overview

Defines what a sensor source promises to its consumers: the sample types for camera frames, audio chunks and head pose, the timestamp rules (one monotonic capture clock), buffer ownership, and the pull/drain interfaces. It governs the boundary between device or replay sources and all logic code; logic code must not be able to tell which kind of source it has.

---

## Type Definitions

TypeScript notation is canonical for the shape; the C# implementation lives in the engine-free `SCS.Core` assembly (C# 9, `System.Numerics` for vectors — or own `Vec3`/`Quat` structs if task-02's compile check fails — structs or sealed classes chosen in task-02 to avoid per-sample allocation). These are in-memory types, so field names follow C#/TypeScript casing (camelCase here, PascalCase properties in C#); the on-disk forms (`session-format.md`) follow ROADMAP convention 4 (`snake_case`, nanoseconds as JSON integers). The timestamp-quality field has one name on every sample type: `timeQuality` here, `TimeQuality` in C#, `time_quality` on disk.

```typescript
/** Nanoseconds on CLOCK_BOOTTIME (same clock as SystemClock.elapsedRealtimeNanos()). C#: long. */
type CaptureTimeNs = number;

/**
 * One camera frame.
 * Producer: XrealFrameSource (device), ReplayFrameSource (replay)
 * Consumer: vision preprocessing, recorder, anchoring (via timestamp)
 */
interface FrameSample {
  sequence: number;            // +1 per frame this source produced; frames the source never saw (missed between polls)
                               // are not numbered, they show up as gaps in sourceTimestamp (see requirement 3)
  captureTimeNs: CaptureTimeNs;// frame capture time mapped onto the canonical clock
  sourceTimestamp: number;     // the producer's raw timestamp (XREAL "native units"), unmapped, for audit; 0 if none
  timeQuality: "mapped" | "arrival" | "synthetic"; // how captureTimeNs was obtained
  format: "I420" | "Y8" | "RGB24";
  width: number;
  height: number;
  planes: FramePlane[];        // I420: Y, U, V; Y8: Y; RGB24: one interleaved plane
  intrinsicsId?: number;       // reference to camera intrinsics recorded in the session/manifest (task-03)
}

interface FramePlane {
  buffer: Uint8Array;          // C#: byte[] rented from a pool owned by the source
  offset: number;
  rowStride: number;           // bytes per row (may exceed width)
  pixelStride: number;         // bytes between adjacent pixels in a row
  length: number;              // valid bytes from offset
}

/**
 * A block of consecutive PCM frames.
 * Producer: audio device source (audio-capture task-02-audio-source-bridge), ReplayAudioSource
 * Consumer: resampler/VAD/ASR, recorder
 */
interface AudioChunk {
  sequence: number;
  firstSampleTimeNs: CaptureTimeNs; // capture time of the first PCM frame in this chunk
  timeQuality: "device" | "estimated" | "synthetic";
  sampleRateHz: number;        // e.g. 48000 as delivered by the device; never assumed
  channels: number;            // as delivered; channel layout logged by the producer
  frameCount: number;          // PCM frames (samples per channel)
  samples: Float32Array;       // interleaved, normalized [-1, 1]; C#: float[] from a pool
  discontinuity: boolean;      // true on the first chunk after a gap, overrun, route change or restart:
                               // consumers (resampler, VAD, ASR) reset their streaming state here
}

/**
 * Head pose sample.
 * Producer: XrealPoseSource (device), ReplayPoseSource
 * Consumer: pose buffer / interpolation, anchoring, recorder
 */
interface PoseSample {
  timeNs: CaptureTimeNs;       // time the pose describes (not the time it was read)
  timeQuality: "sensor" | "predicted" | "read-time" | "synthetic";
  position: [number, number, number];        // metres, Unity world axes (left-handed, Y up)
  rotation: [number, number, number, number];// unit quaternion x, y, z, w
  trackingState: "none" | "rotationOnly" | "full";
}

/** Pull/drain source interfaces: the consumer calls Drain on the main thread (or its worker). */
interface ISampleSource<T> {
  readonly isRunning: boolean;
  start(): void;
  stop(): void;
  /** Copies up to max pending samples into dst; returns the count. Never blocks, never allocates. */
  drain(dst: T[], max: number): number;
  /** Returns a sample's pooled buffers to the source; required for FrameSample and AudioChunk. */
  release(sample: T): void;
  readonly droppedCount: number; // samples discarded because the consumer fell behind
}
type IFrameSource = ISampleSource<FrameSample>;
type IAudioSource = ISampleSource<AudioChunk>;
type IPoseSource  = ISampleSource<PoseSample>;
```

---

## Behavioral Requirements

1. **One clock.** Every `captureTimeNs`, `firstSampleTimeNs` and `timeNs` is on `CLOCK_BOOTTIME` in nanoseconds. Producers that receive another clock map it with `ClockMapper` (task-03) and keep the raw value in `sourceTimestamp` where the type has one.
2. **Capture time, not read time.** A timestamp describes when the sensor captured the data. If only arrival time is known, the producer sets the quality field accordingly (`arrival`, `estimated`, `read-time`) so consumers can widen their tolerances.
3. **Monotonic per source.** Within one source, timestamps never decrease and `sequence` increases by one per produced sample. Two kinds of loss are kept apart: samples the source produced but discarded because the consumer fell behind (counted in `droppedCount`; the consumer sees a `sequence` gap), and samples the source never saw (for example camera frames replaced between two polls). The second kind is detected from gaps in the producer's source timestamps (an interval beyond a stated multiple of the measured median) and reported by the producer's diagnostics, never hidden.
4. **No allocation in steady state.** Buffers come from pools sized at `start()`. `drain` and `release` never allocate. Consumers must `release` every frame and audio chunk exactly once; using a sample after release is a bug (tests check pool return).
5. **Threading.** Producers may fill internal queues on any thread; `drain` is safe to call from one consumer thread at a time. No Unity API calls inside Core types.
6. **Replay equivalence.** Replay sources produce byte-identical payloads and identical timestamps to what was recorded; only the delivery pacing (replay clock) differs.
7. **Discontinuities are explicit.** An audio producer sets `discontinuity: true` on the first chunk after any gap it detects (overrun, dropped chunk, route change, capture restart), and on the very first chunk of a stream. Consumers must not interpolate across it. Replay reproduces the flag from the session's audio index.
8. **Single consumer per source; record mode and pipeline mode are mutually exclusive.** A source instance has exactly one consumer, which releases every sample exactly once. In M1 the app runs either in record mode (the recorder drains the sources) or in pipeline mode (the caption pipeline drains them), never both at once (ROADMAP convention 13); there is no tee. A later need for both (recording while captioning) is a change to this contract, not an ad-hoc second consumer.
9. **Format honesty.** `sampleRateHz`, `channels`, `format`, `width`, `height` and strides report what was actually delivered, never the requested configuration.

---

## Examples

### Happy Path

```json
{ "sequence": 1201, "captureTimeNs": 183920114000123, "sourceTimestamp": 0, "timeQuality": "mapped",
  "format": "I420", "width": 0, "height": 0,
  "planes": [ { "offset": 0, "rowStride": 0, "pixelStride": 1, "length": 0 } ] }
```

Width, height and strides are deliberately zero here: the Eye resolution is not yet recorded (task-03 measures it). The JSON is illustrative only; samples are in-memory types, not a wire format (the on-disk form is `session-format.md`).

### Edge Case: dropped frames and arrival-time stamping

```json
{ "sequence": 1205, "captureTimeNs": 183920247400000, "sourceTimestamp": 0, "timeQuality": "arrival",
  "format": "Y8", "width": 0, "height": 0, "planes": [ { "offset": 0, "rowStride": 0, "pixelStride": 1, "length": 0 } ] }
```

`sequence` jumped from 1201 to 1205: the source dropped three frames because the consumer's queue was full, and `droppedCount` increased by three. (Frames the source never saw would not appear as a `sequence` gap; they show up as a gap in source timestamps in the producer's diagnostics.) The quality is `arrival` because the source fell back (kill-criterion path).

---

## Producer and Consumers

| Task or component | Role | Key Files |
|------|------|-----------|
| timebase-replay phase-1/task-02-sample-types-and-buffers | Defines types | `Assets/SCS/Core/Sensors/*.cs`, `Assets/SCS/Core/Buffers/*.cs` |
| timebase-replay phase-3/task-05-xreal-device-sources | Producer (frames, pose) | `Assets/SCS/XREAL/Runtime/Sensors/*.cs` |
| timebase-replay phase-4/task-06-replay-sources | Producer (all) | `Assets/SCS/Sensors/Replay/*.cs` |
| audio-capture task-02-audio-source-bridge | Producer (audio) | `Assets/SCS/Android/Audio/*.cs` |
| timebase-replay phase-4/task-07-session-recorder | Consumer | `Assets/SCS/Runtime/Recording/*.cs` |
| vision-face-tracking task-01-frame-preprocessing, captions-anchoring task-02-face-to-world-anchoring | Consumers | per those plans |

---

## Verification Approach

- EditMode tests in task-02: pool return, no allocation in `drain`/`release` (GC allocation check via the Test Framework's `Is.Not.AllocatingGCMemory()` constraint where usable), sequence and drop accounting, monotonic timestamps
- PlayMode replay test in task-06: replayed samples equal recorded samples (payload bytes and timestamps)
- Device run in task-05: monotonic counters and quality fields logged

---

## Change Log

| Date | Change | Reason | Affected Consumers | Approved By |
|------|--------|--------|--------------------|-------------|
| 2026-12-24 | Initial draft | -- | -- | -- |
| 2026-12-24 | Planning review: Open Question 3 resolved (no pose on `FrameSample`; add later through this change protocol if needed); Open Question 4 resolved (`discontinuity` flag on `AudioChunk`, mirrored in the session-format audio index) | Freeze at the end of task-02 needs no open questions (lifecycle section 4) | audio-capture task-02, timebase-replay task-04/06 | planning review |
| 2026-12-24 | Planning review round 2: one quality field name (`timeQuality` / `TimeQuality` / `time_quality`); dropped vs missed samples separated; single consumer and record-or-pipeline mode (requirement 8) | Review findings; ROADMAP convention 13 | all consumers | planning review |

---

## Open Questions

1. Structs or pooled sealed classes for `FrameSample`/`AudioChunk` in C# (copy cost vs allocation)? Decide in task-02.
2. Is `RGB24` needed, or do frames stay I420/Y8 until vision preprocessing? Decide in task-02 with `vision-face-tracking` `task-01-frame-preprocessing` in mind (provisional: keep `RGB24` in the enum, unused until needed).

Questions 3 (pose on `FrameSample`) and 4 (audio discontinuity flag) were resolved in the planning review; see the Change Log.
