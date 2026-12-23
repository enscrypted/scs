# Capture gotchas

Generic lessons from real capture runs. Each one cost a retake. Read once before the first run.

## Timing

- **Write the note before the trigger, not after.** A note taken after an automation round-trip
  returns makes a slow path look fast. `evidence.sh note "..."` first, then act.
- **Poll for the proof line; never sleep a fixed time.** Loop on `grep -c '<proof>' <log>` with a
  timeout. Fixed sleeps either miss the event or pad every clip.
- **Transient UI disappears.** System banners and toasts dismiss themselves after a few seconds.
  Take the `shot` as soon as the proof line appears.
- **Automation sessions time out when idle.** Mobile/web automation servers often end a session
  after a minute of inactivity; configure the idle timeout before a long scenario.

## What the recorder actually sees

- **System UI lives outside the app.** Notification banners, permission dialogs and the status bar
  belong to the OS, not your app, so app-level automation cannot find them. Drive them by the
  platform's own tools, or record the whole screen for those scenarios.
- **A static screen may record as a single frame.** Some simulators and devices only emit frames on
  change. `stitch` pads the shorter input by cloning its last frame, so a quiet clip no longer
  collapses the side-by-side result.
- **Window bounds from accessibility scripting can be wrong** on scaled displays and capture
  neighbouring windows. Window-only capture uses CoreGraphics ids (`scripts/winfo.swift`) and
  records by window id, which captures only that window even when it is overlapped.
- **Browser automation screenshots may be sandboxed** to the tool's own output folder. Copy them in
  with `evidence.sh add`.
- **The first screen recording prompts for permission** (macOS Screen Recording, Android cast
  consent on some builds). Grant it once before the real run.

## Environment

- **One consumer per shared local queue.** If two worktrees share a local queue or broker, only one
  background worker may poll it, or the wrong branch's code processes the message.
- **Compiled-in hosts.** If the client app bakes the backend host and port into the build, you need
  one build per backend you test against.
- **Stale device registrations.** A device or simulator registered with a push or messaging service
  under an old account can leave deliveries queued forever. Record that the send succeeded and the
  delivery did not, rather than retaking.
- **Device logs are noisy and sensitive.** Filter by tag or predicate; verbose levels can include
  speech transcripts, tokens, or personal data.
