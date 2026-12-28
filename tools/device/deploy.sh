#!/bin/sh
# Installs the newest SCS APK that tools/unity/build.sh passed, over wireless adb, only after an
# explicit "y" (root AGENTS.md constraint 12: agents ask the owner before any install). It never runs
# adb tcpip or adb usb (both restart adbd and drop the wireless link) and never pre-grants
# permissions (-g): the app asks for them itself. It installs only; launch from Control Glasses.
# See docs/ai-knowledge/development/build-and-deploy.md.
#
# Usage: tools/device/deploy.sh [-s <serial>] dev|release
#   Picks the newest artifacts/builds/scs-{profile}-*.apk that has the {apk}.sha256 pass record
#   build.sh writes only on PASS, and checks the APK still matches it. APKs from failed runs, or
#   from anywhere else, are never offered.
#   Without -s it uses ANDROID_SERIAL, or the only connected device.
# Exit: 0 installed, 1 install failed or declined, 2 bad arguments, no passed APK or no single device
set -u

SCS_PACKAGE=io.github.enscrypted.scs

usage() {
  echo "usage: $0 [-s <serial>] dev|release" >&2
  exit 2
}

SCS_ROOT=$(CDPATH='' cd -- "$(dirname -- "$0")/../.." && pwd) || exit 2

serial=${ANDROID_SERIAL:-}
profile=
while [ $# -gt 0 ]; do
  case $1 in
    -s) [ $# -ge 2 ] && [ -n "$2" ] || usage; serial=$2; shift 2 ;;
    dev|release) [ -z "$profile" ] || usage; profile=$1; shift ;;
    *) usage ;;
  esac
done
[ -n "$profile" ] || usage

sha256_of() {
  if command -v shasum >/dev/null 2>&1; then
    shasum -a 256 "$1" | cut -d ' ' -f 1
  else
    sha256sum "$1" | cut -d ' ' -f 1
  fi
}

# Run names start with a UTC timestamp, so reverse name order is newest first.
apk=$(ls "$SCS_ROOT"/artifacts/builds/scs-"$profile"-*.apk 2>/dev/null | sort -r |
  while IFS= read -r candidate; do
    if [ -s "$candidate.sha256" ]; then
      printf '%s\n' "$candidate"
      break
    fi
  done)
if [ -z "$apk" ]; then
  echo "error: no $profile APK that tools/unity/build.sh passed in artifacts/builds/; run build.sh $profile" >&2
  exit 2
fi
is_sha256() {
  case $1 in
    *[!0-9a-f]*|'') return 1 ;;
  esac
  [ ${#1} -eq 64 ]
}
sha=$(sha256_of "$apk")
recorded=$(cut -d ' ' -f 1 "$apk.sha256")
if ! is_sha256 "$sha" || ! is_sha256 "$recorded" || [ "$sha" != "$recorded" ]; then
  echo "error: $apk no longer matches its pass record ($apk.sha256); rebuild it" >&2
  exit 2
fi

# The run name carries the build time (scs-{profile}-{YYYYMMDDTHHMMSSZ}-{pid}.apk).
built=$(basename "$apk" | sed -n 's/^scs-[a-z]*-\([0-9]\{4\}\)\([0-9]\{2\}\)\([0-9]\{2\}\)T\([0-9]\{2\}\)\([0-9]\{2\}\)\([0-9]\{2\}\)Z-.*/\1-\2-\3 \4:\5:\6 UTC/p')
newest=$(ls "$SCS_ROOT"/artifacts/builds/scs-"$profile"-*.apk 2>/dev/null | sort -r | head -n 1)

command -v adb >/dev/null 2>&1 || { echo "error: adb is not on PATH" >&2; exit 2; }
echo "adb: $(command -v adb) ($(adb version | sed -n 's/^Version //p' | head -n 1))"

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

model=$(adb -s "$serial" shell getprop ro.product.model 2>/dev/null | tr -d '\r')
installed=$(adb -s "$serial" shell dumpsys package "$SCS_PACKAGE" 2>/dev/null | tr -d '\r' | sed -n 's/^ *versionName=//p' | head -n 1)

echo "device:  $serial (${model:-model unknown})"
echo "package: $SCS_PACKAGE (installed now: ${installed:-not installed})"
echo "apk:     $apk"
echo "         $(wc -c < "$apk" | tr -d ' ') bytes, sha256 $sha (matches its build.sh pass record)"
echo "built:   ${built:-unknown}"
if [ "$newest" != "$apk" ]; then
  echo "note:    a newer $profile build has no pass record (it failed or is incomplete): $newest"
fi
printf 'Install this APK on this device (adb install -r)? [y/N] '
read -r answer || answer=
case $answer in
  y|Y) ;;
  *) echo "Not installed."; exit 1 ;;
esac

adb -s "$serial" install -r "$apk" || exit 1
echo "Installed. Launch SCS from Control Glasses (an adb launch into the glasses session is unverified)."
