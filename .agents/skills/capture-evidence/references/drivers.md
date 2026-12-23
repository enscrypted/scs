# Capture drivers

`evidence.sh init ... --driver <name>` picks one driver per evidence store (default
`AGENT_HARNESS_EVIDENCE_DRIVER`, else `auto`). `auto` probes in this order: an authorized adb device →
a booted iOS simulator → the desktop. `web` never captures by itself; it only files what the browser
tool produced. For a scenario that crosses two surfaces at once (a device plus the desktop), pass
`--driver <other>` to that one `shot`, `rec` or `logs` command; files land in the same store.

Every recording is **bounded** (`--max-seconds`, default 60, capped at 180) and `stop` only signals
processes this script started (their PIDs live next to the state file inside `.git/`). Nothing is
uploaded.

## android (adb)

| Action | Command the helper runs |
|---|---|
| Probe | `adb get-state` → `device` (unauthorized or offline devices fail the probe) |
| Select device | `--serial <id>` on init, or `ANDROID_SERIAL` |
| Screenshot | `adb exec-out screencap -p > <name>.png` |
| Record | `adb shell screenrecord --time-limit <N> /data/local/tmp/agent-harness-<name>.mp4` (background) |
| Stop | `adb shell pkill -INT -f agent-harness-<name>.mp4`, SIGINT the local adb PID, `adb pull`, then `adb shell rm -f` of that one temp file |
| Logs | `adb logcat -d -v threadtime <filter>` (a dump, not a stream) |

- `screenrecord` caps a single recording at 180 s and records no audio. Split longer flows into
  scenarios.
- Some screens are protected (`FLAG_SECURE`, DRM video, some camera previews) and record black.
- Filter logs by tag (`-s MyApp:* AndroidRuntime:E`). Verbose app logs can contain speech-to-text
  output, tokens or personal data; never dump unfiltered logs from a session with real people in it.
- For engine-based apps (Unity, Unreal, games) the game view is still captured by `screencap`, but UI
  automation needs an in-app driver; see the scenario skills' drivers.
- Wireless debugging (`adb pair`, `adb connect`) frees the USB port when a peripheral needs it.

## ios-sim (xcrun simctl)

| Action | Command the helper runs |
|---|---|
| Probe | `xcrun simctl list devices booted` |
| Select device | `--udid <id>` on init; default `booted` |
| Screenshot | `xcrun simctl io <udid> screenshot <name>.png` |
| Record | `xcrun simctl io <udid> recordVideo --codec h264 --force <name>.mp4` + a timer that SIGINTs that PID |
| Logs | `xcrun simctl spawn <udid> log show --last <window> --style compact [--predicate ...]` |

- The helper respects your active developer directory (`xcode-select -p` or `DEVELOPER_DIR`). It
  never hard-codes an Xcode path.
- Log window: `AGENT_HARNESS_EVIDENCE_LOG_WINDOW` (default `5m`). Always pass a predicate such as
  `--predicate 'subsystem == "com.example.tasktracker"'`.
- Physical iOS devices are out of scope for this helper; use Xcode or QuickTime and `add` the file.

## desktop

| Platform | Screenshot | Recording |
|---|---|---|
| macOS | `screencapture -x` (whole screen) or `-l <window-id>` with `--window APP [--title T]` | `screencapture -x -v -V <N>` (optionally `-l <window-id>`) |
| Linux, Wayland | `grim` | not supported by the helper; record with your compositor tool and `add` |
| Linux, X11 | `import -window root` (ImageMagick) | `ffmpeg -f x11grab -t <N> -i $DISPLAY` |
| Other | unsupported; capture manually and `add` | same |

- Window-only capture compiles `scripts/winfo.swift` once into `${TMPDIR:-/tmp}/agent-harness-winfo`
  (needs the Swift toolchain). It lists on-screen windows by owner app and title substring.
- Whole-screen captures pick up notifications, chat windows and anything else open. Prefer window
  capture, and close unrelated windows first.

## web

Use the browser automation tool's own capture (for example the Playwright MCP
`browser_take_screenshot` tool, or a test runner's screenshot/trace on failure), then:

```sh
sh <skill-dir>/scripts/evidence.sh add <saved-file> <scenario>-result.png
```

Save API bodies the same way: `curl -sS --fail ... | python3 -m json.tool > /tmp/api.json` and
`evidence.sh add /tmp/api.json api-01-create-task.json`. Redact tokens and cookies first.

## Side-by-side clips

`evidence.sh stitch <name>` puts `<name>-a.*` on the left and `<name>-b.*` on the right, scales both
to 1080 px high, pads the shorter one with its last frame, and writes `<name>-combined.mp4`. Record
the two surfaces as `<name>-a` and `<name>-b` (for example the device and a narrated terminal, see
`terminal-surface.md`). Needs `ffmpeg` and `ffprobe`.
