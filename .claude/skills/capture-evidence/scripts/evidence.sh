#!/bin/sh
# evidence.sh - local evidence capture for the capture-evidence skill (agent-harness).
# Run every subcommand from inside the repository (any worktree). Nothing is uploaded anywhere.
#
#   init   <plan-slug> <task-path> [issue-ref] [--driver auto|android|ios-sim|desktop|web] [--serial S] [--udid U]
#                                      create the evidence store for one task and remember it for this worktree
#   note   "<text>"                    append a UTC-timestamped line to notes.log (write it BEFORE the trigger)
#   shot   <name> [--driver X] [--window APP [--title T]]
#                                      screenshot -> <name>.png (driver decides how; desktop can capture one window)
#   rec    <name> [--max-seconds N] [--driver X] [--window APP [--title T]]
#                                      start a BOUNDED background recording -> <name>.mp4/.mov (default 60 s, cap 180 s)
#                                      --driver overrides the store's driver for one command (two surfaces at once)
#   stop                               stop only the recordings this script started, then collect the files
#   logs   <name> [--driver X] [args...]  dump recent device/system logs -> <name>.log (args pass to the log tool;
#                                      android: e.g. -s MyTag:* ; ios-sim/desktop: e.g. --predicate '...')
#   add    <file> [name]               copy a file produced elsewhere (browser screenshot, API JSON) into the store
#   stitch <name>                      ffmpeg side-by-side of <name>-a.* (left) and <name>-b.* (right) -> <name>-combined.mp4
#   index                              print the status.md Artifacts entry (repo-relative store path, scenarios, files)
#   status                             show the active store, driver, files, and running recorders
#   help                               print this help
#
# Store: <main checkout>/.qa/evidence/<plan>/<task>/  (must be gitignored; init refuses otherwise).
#        Always the MAIN checkout, even when run from a linked worktree: removing a task worktree
#        deletes its ignored files, and evidence must outlive the worktree.
# State: $(git rev-parse --git-dir)/agent-harness-evidence.env  (per worktree, inside .git, never committable)
# Env:   AGENT_HARNESS_EVIDENCE_DRIVER  default driver for init (default: auto)
#        ANDROID_SERIAL                 adb device to use (or init --serial)
#        AGENT_HARNESS_EVIDENCE_LOG_WINDOW  how far back ios-sim/desktop logs go (default 5m)
# Privacy: captures can contain bystanders and personal data. They stay in the local store; never commit,
#          upload, or send them to a remote model without explicit consent (see SKILL.md).
set -u

die() { printf 'evidence.sh: %s\n' "$*" >&2; exit 1; }
warn() { printf 'evidence.sh: %s\n' "$*" >&2; }
ts() { date -u +%Y-%m-%dT%H:%M:%SZ; }

usage() {
  awk 'NR == 1 { next } /^#/ { sub(/^# ?/, ""); print; next } { exit }' "$0"
}

GIT_DIR_ABS=$(git rev-parse --absolute-git-dir 2>/dev/null) || GIT_DIR_ABS=""
STATE=${GIT_DIR_ABS:+$GIT_DIR_ABS/agent-harness-evidence.env}
PIDS=${GIT_DIR_ABS:+$GIT_DIR_ABS/agent-harness-evidence.pids}

need_repo() { [ -n "$GIT_DIR_ABS" ] || die "run inside a git repository"; }

# Read one KEY=VALUE from the state file without executing it.
get() { [ -f "$STATE" ] && sed -n "s/^$1=//p" "$STATE" | head -n 1; }

load() {
  need_repo
  [ -f "$STATE" ] || die "no active evidence store; run 'evidence.sh init <plan-slug> <task-path>' first"
  DIR=$(get DIR); PLAN=$(get PLAN); TASK=$(get TASK); ISSUE=$(get ISSUE)
  DRIVER=$(get DRIVER); SERIAL=$(get SERIAL); UDID=$(get UDID); REL=$(get REL)
  [ -n "$DIR" ] && [ -d "$DIR" ] || die "evidence store missing: re-run init"
}

valid_name() {
  case "$1" in
    ''|*[!A-Za-z0-9._-]*) die "name '$1' must use only letters, digits, '.', '_' or '-'";;
  esac
}

log_note() { printf '%s %s\n' "$(ts)" "$*" >> "$DIR/notes.log"; }

# Root of the main checkout (not a linked worktree). Falls back to the current top level when the
# common git dir is not a '.git' directory (submodule or unusual layout).
main_root() {
  common=$(git rev-parse --git-common-dir 2>/dev/null) || common=""
  if [ -n "$common" ]; then
    common=$(cd "$common" 2>/dev/null && pwd -P) || common=""
  fi
  case "$common" in
    */.git) dirname "$common";;
    *) git rev-parse --show-toplevel;;
  esac
}

adb_cmd() {
  if [ -n "${SERIAL:-}" ]; then adb -s "$SERIAL" "$@"; else adb "$@"; fi
}

detect_driver() {
  if command -v adb >/dev/null 2>&1 && [ "$(adb_cmd get-state 2>/dev/null)" = "device" ]; then
    echo android; return
  fi
  if command -v xcrun >/dev/null 2>&1 && xcrun simctl list devices booted 2>/dev/null | grep -q Booted; then
    echo ios-sim; return
  fi
  echo desktop
}

udid() { printf '%s' "${UDID:-booted}"; }

# Build (once) the CoreGraphics window lister and print "<id>" for APP/TITLE.
window_id() {
  app=$1; title=${2:-}
  [ "$(uname -s)" = Darwin ] || die "--window is supported on macOS only"
  command -v swiftc >/dev/null 2>&1 || die "--window needs swiftc (Xcode command line tools)"
  bin="${TMPDIR:-/tmp}/agent-harness-winfo"; src="$(dirname "$0")/winfo.swift"
  if [ ! -x "$bin" ] || [ "$src" -nt "$bin" ]; then
    swiftc -O -o "$bin" "$src" >/dev/null 2>&1 || die "could not compile winfo.swift"
  fi
  wid=$("$bin" "$app" "$title" | head -n 1 | cut -f1)
  [ -n "$wid" ] || die "no on-screen window for app \"$app\"${title:+ with title containing \"$title\"}"
  printf '%s' "$wid"
}

# Start a command in the background with SIGINT restored to its default. A non-interactive
# shell starts background jobs with SIGINT ignored, which would make 'stop' unable to end
# recorders that rely on the default action. The command travels in argv, never in source.
bg_run() {
  if command -v python3 >/dev/null 2>&1; then
    python3 -c 'import os, signal, sys; signal.signal(signal.SIGINT, signal.SIG_DFL); os.execvp(sys.argv[1], sys.argv[1:])' "$@" &
  else
    "$@" &
  fi
}

remember_pid() { printf '%s %s %s %s\n' "$1" "$2" "$3" "${4:--}" >> "$PIDS"; }

cmd_init() {
  need_repo
  [ $# -ge 2 ] || die "usage: init <plan-slug> <task-path> [issue-ref] [--driver X] [--serial S] [--udid U]"
  plan=$1; task=$2; shift 2
  issue=""; driver=${AGENT_HARNESS_EVIDENCE_DRIVER:-auto}; SERIAL=${ANDROID_SERIAL:-}; UDID=""
  while [ $# -gt 0 ]; do
    case "$1" in
      --driver) [ $# -ge 2 ] || die "--driver needs a value"; driver=$2; shift 2;;
      --serial) [ $# -ge 2 ] || die "--serial needs a value"; SERIAL=$2; shift 2;;
      --udid) [ $# -ge 2 ] || die "--udid needs a value"; UDID=$2; shift 2;;
      -*) die "unknown option $1";;
      *) [ -z "$issue" ] || die "unexpected argument $1"; issue=$1; shift;;
    esac
  done
  case "$plan$task" in *..*|/*) die "plan slug and task path must be relative names";; esac
  if [ -s "$PIDS" ]; then
    while read -r pid _rest; do
      kill -0 "$pid" 2>/dev/null && die "a recording started by this script is still running; run 'evidence.sh stop' first"
    done < "$PIDS"
  fi
  [ "$driver" = auto ] && driver=$(detect_driver)
  case "$driver" in android|ios-sim|desktop|web) ;; *) die "unknown driver '$driver'";; esac
  root=$(main_root) || die "cannot resolve the repository root"
  git -C "$root" check-ignore -q ".qa/evidence/$plan/$task/probe.png" ||
    die ".qa/evidence/ is not gitignored in $root. Add the line '.qa/evidence/' to .gitignore (the agent-harness managed block has it), then re-run init. Captures must never be committable."
  rel=".qa/evidence/$plan/$task"
  DIR="$root/$rel"
  mkdir -p "$DIR" || die "cannot create $rel"
  {
    printf 'DIR=%s\nPLAN=%s\nTASK=%s\nISSUE=%s\nDRIVER=%s\nSERIAL=%s\nUDID=%s\nREL=%s\n' \
      "$DIR" "$plan" "$task" "$issue" "$driver" "$SERIAL" "$UDID" "$rel"
  } > "$STATE"
  : > "$PIDS"
  : >> "$DIR/notes.log"
  log_note "init plan=$plan task=$task driver=$driver${issue:+ issue=$issue}"
  echo "evidence store (gitignored, main checkout): $rel"
  echo "driver: $driver${issue:+  issue: $issue}"
}

cmd_note() { load; [ $# -ge 1 ] || die "usage: note \"<text>\""; log_note "$*"; echo "noted"; }

parse_window_opts() {
  WIN_APP=""; WIN_TITLE=""; MAXS=60
  while [ $# -gt 0 ]; do
    case "$1" in
      --window) [ $# -ge 2 ] || die "--window needs an app name"; WIN_APP=$2; shift 2;;
      --title) [ $# -ge 2 ] || die "--title needs a value"; WIN_TITLE=$2; shift 2;;
      --max-seconds) [ $# -ge 2 ] || die "--max-seconds needs a value"; MAXS=$2; shift 2;;
      --driver) [ $# -ge 2 ] || die "--driver needs a value"; DRIVER=$2; shift 2;;
      *) die "unknown option $1";;
    esac
  done
  case "$MAXS" in ''|*[!0-9]*) die "--max-seconds must be a whole number";; esac
  [ "$MAXS" -ge 1 ] || MAXS=1
  [ "$MAXS" -le 180 ] || { warn "capping recording at 180 s"; MAXS=180; }
  case "$DRIVER" in android|ios-sim|desktop|web) ;; *) die "unknown driver '$DRIVER'";; esac
}

cmd_shot() {
  load; [ $# -ge 1 ] || die "usage: shot <name> [--window APP [--title T]]"
  name=$1; shift; valid_name "$name"; parse_window_opts "$@"
  out="$DIR/$name.png"
  case "$DRIVER" in
    android) adb_cmd exec-out screencap -p > "$out" || die "adb screencap failed";;
    ios-sim) xcrun simctl io "$(udid)" screenshot "$out" >/dev/null 2>&1 || die "simctl screenshot failed";;
    desktop)
      case "$(uname -s)" in
        Darwin)
          if [ -n "$WIN_APP" ]; then screencapture -x -l "$(window_id "$WIN_APP" "$WIN_TITLE")" "$out"
          else screencapture -x "$out"; fi || die "screencapture failed";;
        Linux)
          if [ -n "${WAYLAND_DISPLAY:-}" ] && command -v grim >/dev/null 2>&1; then grim "$out"
          elif command -v import >/dev/null 2>&1; then import -window root "$out"
          else die "no screenshot tool (install grim or ImageMagick import)"; fi || die "screenshot failed";;
        *) die "desktop screenshots unsupported on $(uname -s)";;
      esac;;
    web) die "web driver: take the screenshot with the browser tool, then 'evidence.sh add <file> $name.png'";;
  esac
  [ -s "$out" ] || die "screenshot is empty: $name.png"
  log_note "shot $name.png"; echo "saved $name.png"
}

cmd_rec() {
  load; [ $# -ge 1 ] || die "usage: rec <name> [--max-seconds N] [--window APP [--title T]]"
  name=$1; shift; valid_name "$name"; parse_window_opts "$@"
  case "$DRIVER" in
    android)
      remote="/data/local/tmp/agent-harness-$name.mp4"
      if [ -n "${SERIAL:-}" ]; then set -- adb -s "$SERIAL"; else set -- adb; fi
      bg_run "$@" shell screenrecord --time-limit "$MAXS" "$remote" >/dev/null 2>&1
      remember_pid "$!" android "$name" "$remote";;
    ios-sim)
      bg_run xcrun simctl io "$(udid)" recordVideo --codec h264 --force "$DIR/$name.mp4" >/dev/null 2>&1
      rp=$!; remember_pid "$rp" ios-sim "$name"
      ( sleep "$MAXS"; kill -INT "$rp" 2>/dev/null ) >/dev/null 2>&1 &
      remember_pid "$!" timer "$name";;
    desktop)
      case "$(uname -s)" in
        Darwin)
          if [ -n "$WIN_APP" ]; then
            wid=$(window_id "$WIN_APP" "$WIN_TITLE") || exit 1
            bg_run screencapture -x -v -V "$MAXS" -l "$wid" "$DIR/$name.mov" >/dev/null 2>&1
          else
            bg_run screencapture -x -v -V "$MAXS" "$DIR/$name.mov" >/dev/null 2>&1
          fi
          remember_pid "$!" desktop "$name";;
        Linux)
          command -v ffmpeg >/dev/null 2>&1 || die "desktop recording on Linux needs ffmpeg"
          [ -n "${DISPLAY:-}" ] || die "no X11 DISPLAY (Wayland recording is not supported by this helper)"
          bg_run ffmpeg -loglevel error -y -f x11grab -t "$MAXS" -i "$DISPLAY" -pix_fmt yuv420p "$DIR/$name.mp4" </dev/null >/dev/null 2>&1
          remember_pid "$!" desktop "$name";;
        *) die "desktop recording unsupported on $(uname -s)";;
      esac;;
    web) die "web driver: record with the browser tool or switch to --driver desktop for a screen recording";;
  esac
  log_note "rec start $name (max ${MAXS}s, driver $DRIVER)"
  echo "recording $name (stops by itself after ${MAXS}s; run 'evidence.sh stop' sooner)"
}

wait_pid() { n=0; while kill -0 "$1" 2>/dev/null && [ "$n" -lt "$2" ]; do sleep 1; n=$((n + 1)); done; }

# SIGINT lets recorders finalize their files; escalate to SIGTERM only for our own PID.
end_pid() {
  kill -INT "$1" 2>/dev/null || return 0
  wait_pid "$1" 10
  if kill -0 "$1" 2>/dev/null; then
    warn "pid $1 ($2) ignored SIGINT; sending SIGTERM (its file may be incomplete)"
    kill -TERM "$1" 2>/dev/null || true
    wait_pid "$1" 3
  fi
}

cmd_stop() {
  load
  [ -s "$PIDS" ] || { echo "no recordings started by this script"; return 0; }
  while read -r pid kind name remote; do
    [ -n "$pid" ] || continue
    case "$kind" in
      timer) kill "$pid" 2>/dev/null || true;;
      android)
        # Scoped to the unique temp file name; never kill screenrecord by process name alone.
        adb_cmd shell "pkill -INT -f agent-harness-$name.mp4" >/dev/null 2>&1 || true
        end_pid "$pid" "$name"; sleep 1
        if adb_cmd pull "$remote" "$DIR/$name.mp4" >/dev/null 2>&1; then
          adb_cmd shell rm -f "$remote" >/dev/null 2>&1 || true
          echo "collected $name.mp4"
        else
          warn "could not pull $remote (recording may not have started)"
        fi;;
      *)
        end_pid "$pid" "$name"
        echo "stopped $name";;
    esac
  done < "$PIDS"
  : > "$PIDS"
  log_note "rec stop"
}

cmd_logs() {
  load; [ $# -ge 1 ] || die "usage: logs <name> [args...]"
  name=$1; shift; valid_name "$name"; out="$DIR/$name.log"
  if [ "${1:-}" = --driver ]; then [ $# -ge 2 ] || die "--driver needs a value"; DRIVER=$2; shift 2; fi
  win=${AGENT_HARNESS_EVIDENCE_LOG_WINDOW:-5m}
  case "$DRIVER" in
    android) adb_cmd logcat -d -v threadtime "$@" > "$out" || die "adb logcat failed";;
    ios-sim) xcrun simctl spawn "$(udid)" log show --last "$win" --style compact "$@" > "$out" || die "simctl log show failed";;
    desktop)
      [ "$(uname -s)" = Darwin ] || die "desktop logs: save the log yourself and use 'evidence.sh add <file>'"
      log show --last "$win" --style compact "$@" > "$out" || die "log show failed";;
    web) die "web driver: save server or console logs to a file and use 'evidence.sh add <file>'";;
  esac
  log_note "logs $name.log ($(wc -l < "$out" | tr -d ' ') lines)"
  echo "saved $name.log ($(wc -l < "$out" | tr -d ' ') lines)"
}

cmd_add() {
  load; [ $# -ge 1 ] || die "usage: add <file> [name]"
  [ -f "$1" ] || die "no such file: $1"
  name=${2:-$(basename "$1")}; valid_name "$name"
  cp "$1" "$DIR/$name" || die "copy failed"
  log_note "add $name"; echo "added $name"
}

dur() { ffprobe -v error -show_entries format=duration -of csv=p=0 "$1" 2>/dev/null; }

cmd_stitch() {
  load; [ $# -eq 1 ] || die "usage: stitch <name>"
  name=$1; valid_name "$name"
  if ! command -v ffmpeg >/dev/null 2>&1 || ! command -v ffprobe >/dev/null 2>&1; then
    die "stitch needs ffmpeg and ffprobe"
  fi
  a=""; b=""
  for f in "$DIR/$name"-a.*; do [ -f "$f" ] && { a=$f; break; }; done
  for f in "$DIR/$name"-b.*; do [ -f "$f" ] && { b=$f; break; }; done
  [ -n "$a" ] && [ -n "$b" ] || die "need $name-a.<ext> (left) and $name-b.<ext> (right) in the store"
  pads=$(awk -v x="$(dur "$a")" -v y="$(dur "$b")" 'BEGIN { x += 0; y += 0; m = (x > y) ? x : y; printf "%.3f %.3f %.3f", m - x, m - y, m }')
  pa=${pads%% *}; rest=${pads#* }; pb=${rest%% *}; total=${rest#* }
  ffmpeg -loglevel error -y -i "$a" -i "$b" -filter_complex \
    "[0:v]fps=30,scale=-2:1080:flags=lanczos,tpad=stop_mode=clone:stop_duration=${pa}[l];[1:v]fps=30,scale=-2:1080:flags=lanczos,tpad=stop_mode=clone:stop_duration=${pb}[r];[l][r]hstack=inputs=2,pad=ceil(iw/2)*2:ceil(ih/2)*2" \
    -c:v libx264 -preset veryfast -crf 26 -pix_fmt yuv420p -an "$DIR/$name-combined.mp4" || die "ffmpeg failed"
  log_note "stitch $name-combined.mp4 (${total}s)"; echo "saved $name-combined.mp4 (${total}s)"
}

# Every spelling of the main checkout root that README.md may contain, longest first: the
# physical path, the logical one this shell sees (e.g. /tmp vs /private/tmp on macOS, a
# symlinked home or workspace), and a '/private'-less form when it is the same directory.
root_spellings() {
  r=$1
  {
    printf '%s\n' "$r"
    lp=$PWD; pp=$(pwd -P)
    # Drop the shared trailing components; what is left maps a physical prefix to a logical one.
    while [ -n "$lp" ] && [ -n "$pp" ] && [ "${lp##*/}" = "${pp##*/}" ]; do
      lp=${lp%/*}; pp=${pp%/*}
    done
    if [ "$lp" != "$pp" ]; then
      case "$r" in "$pp"/*) printf '%s\n' "$lp${r#"$pp"}";; esac
    fi
    case "$r" in
      /private/*)
        [ "$(cd "${r#/private}" 2>/dev/null && pwd -P)" = "$r" ] && printf '%s\n' "${r#/private}";;
    esac
  } | awk 'length($0) > 1 && !seen[$0]++ { print length($0) "\t" $0 }' | sort -rn | cut -f2-
}

cmd_index() {
  load
  src="$DIR/README.md"
  if [ ! -f "$src" ]; then
    echo "evidence.sh: no README.md in the store yet; write the scenario table first (SKILL.md Step 4)." >&2
    return 1
  fi
  rel=$REL
  root=${DIR%/"$rel"}
  spellings=$(root_spellings "$root")
  # Printed for the task's status.md Artifacts; nothing is written to tracked files.
  # Literal (non-regex) replacement of local paths so no machine path reaches git. Values
  # travel through ENVIRON, not -v, so backslashes and spaces in paths survive untouched.
  out=$(
    printf -- '- Evidence: `%s/` (local, gitignored, never committed)%s\n' "$rel" "${ISSUE:+; issue $ISSUE}"
    EV_ROOTS=$spellings EV_HOME=${HOME:-/nonexistent-home} awk '
      function rep(s, from, to,   out, i) {
        if (from == "") return s
        out = ""
        while ((i = index(s, from)) > 0) { out = out substr(s, 1, i - 1) to; s = substr(s, i + length(from)) }
        return out s
      }
      BEGIN { n = split(ENVIRON["EV_ROOTS"], roots, "\n"); h = ENVIRON["EV_HOME"] }
      /^\|/ {
        line = $0
        # Longest spelling first, so /private/tmp/x is not half-replaced by /tmp/x.
        for (k = 1; k <= n; k++) line = rep(line, roots[k] "/", "")
        # Any other absolute spelling of a store without spaces (another clone) -> relative.
        gsub(/[^ |`(\[]*\/\.qa\/evidence\//, ".qa/evidence/", line)
        line = rep(line, h, "~"); print "  " line
      }' "$src"
    files=""
    for f in "$DIR"/*; do
      [ -f "$f" ] || continue
      b=$(basename "$f"); [ "$b" = README.md ] && continue
      files="${files:+$files, }$b"
    done
    printf -- '- Evidence files: %s\n' "${files:-none}"
  )
  printf '%s\n' "$out"
  leftover=""
  printf '%s\n' "$out" | EV_ROOTS=$spellings awk '
    BEGIN { n = split(ENVIRON["EV_ROOTS"], roots, "\n") }
    { for (k = 1; k <= n; k++) if (index($0, roots[k])) bad = 1 }
    # Absolute machine paths under the usual roots, and a store path left half-rewritten.
    /(^|[ |`(\[<"'"'"'=])(\/(Users|home|private|tmp|var|Volumes|mnt|root)\/|~\/|[A-Za-z]:\\)/ { bad = 1 }
    /[^ |`(\[]\.qa\/evidence\// { bad = 1 }
    END { exit bad ? 0 : 1 }' && leftover=1
  if [ -n "${HOME:-}" ] && printf '%s\n' "$out" | grep -F -e "$HOME/" >/dev/null 2>&1; then leftover=1; fi
  [ -z "$leftover" ] || warn "the entry still contains a local path; edit it before committing status.md"
  log_note "index printed"
}

cmd_status() {
  load
  echo "store:  $REL (gitignored)"
  echo "plan:   $PLAN/$TASK${ISSUE:+  issue: $ISSUE}"
  echo "driver: $DRIVER${SERIAL:+  serial: $SERIAL}${UDID:+  udid: $UDID}"
  echo "files:"; for f in "$DIR"/*; do [ -f "$f" ] && echo "  $(basename "$f")"; done
  if [ -s "$PIDS" ]; then
    echo "recorders started by this script:"
    while read -r pid kind name remote; do
      if kill -0 "$pid" 2>/dev/null; then st=running; else st=exited; fi
      echo "  $kind $name pid $pid ($st)"
    done < "$PIDS"
  fi
}

cmd=${1:-help}; [ $# -gt 0 ] && shift
case "$cmd" in
  init) cmd_init "$@";;
  note) cmd_note "$@";;
  shot) cmd_shot "$@";;
  rec) cmd_rec "$@";;
  stop) cmd_stop "$@";;
  logs) cmd_logs "$@";;
  add) cmd_add "$@";;
  stitch) cmd_stitch "$@";;
  index) cmd_index "$@";;
  status) cmd_status "$@";;
  help|-h|--help) usage;;
  *) usage; exit 1;;
esac
