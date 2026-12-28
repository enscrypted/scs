#!/bin/sh
# Tag-filtered logcat for SCS: the glasses-network binder, Unity (which also carries the XREAL SDK's
# C# log lines) and crashes. Read-only. See docs/ai-knowledge/development/build-and-deploy.md.
#
# Usage: tools/device/logcat.sh [-s <serial>] [-d] [extra tag[:level] ...]
#   -d    dump the current buffer and exit (default: follow live)
#   extra tags are added to the filter, for example: tools/device/logcat.sh -d ActivityManager:I
#   Without -s it uses ANDROID_SERIAL, or the only connected device.
# Exit: adb's exit status, or 2 for no single device or bad arguments
set -u

usage() {
  echo "usage: $0 [-s <serial>] [-d] [extra tag[:level] ...]" >&2
  exit 2
}

# SCS.NetBind, Unity and AndroidRuntime are confirmed (DEV_SETUP.md section 8a). NRSDK and XREAL are
# assumed names for XREAL's native/Java tags, not yet seen on this phone: check in task-03.
TAGS="SCS.NetBind:V Unity:V AndroidRuntime:E NRSDK:V XREAL:V"

serial=${ANDROID_SERIAL:-}
dump=
while [ $# -gt 0 ]; do
  case $1 in
    -s) [ $# -ge 2 ] && [ -n "$2" ] || usage; serial=$2; shift 2 ;;
    -d) dump=-d; shift ;;
    -*) usage ;;
    # A '*' filter would be overridden by the trailing '*:S' and silently show nothing extra.
    \**) echo "error: '$1': wildcard filters are not supported; name the tags" >&2; exit 2 ;;
    *) TAGS="$TAGS $1"; shift ;;
  esac
done

command -v adb >/dev/null 2>&1 || { echo "error: adb is not on PATH" >&2; exit 2; }
echo "adb: $(command -v adb) ($(adb version | sed -n 's/^Version //p' | head -n 1))" >&2

if [ -z "$serial" ]; then
  devices=$(adb devices | awk 'NR > 1 && $2 == "device" { print $1 }')
  count=$(printf '%s\n' "$devices" | grep -c .)
  if [ "$count" -eq 0 ]; then
    echo "error: no device connected. Turn on Wireless debugging on the phone; if adb still lists" >&2
    echo "  nothing, use the dns-sd steps in docs/ai-knowledge/development/device-debugging.md." >&2
    exit 2
  fi
  if [ "$count" -gt 1 ]; then
    echo "error: $count devices connected (one phone can appear twice: mDNS name and ip:port); pick one with -s:" >&2
    printf '%s\n' "$devices" | sed 's/^/  /' >&2
    exit 2
  fi
  serial=$devices
fi
state=$(adb -s "$serial" get-state 2>/dev/null)
if [ "$state" != device ]; then
  echo "error: device $serial is not ready (state: ${state:-unreachable})" >&2
  exit 2
fi

echo "device: $serial; tags: $TAGS" >&2
# Word splitting of $TAGS is intended: one argument per tag filter; *:S silences everything else.
# shellcheck disable=SC2086
exec adb -s "$serial" logcat $dump -v threadtime $TAGS '*:S'
