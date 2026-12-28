#!/bin/sh
# Installs an SCS APK on the phone over wireless adb, only after an explicit "y" (root AGENTS.md
# constraint 12: agents ask the owner before any install). It never runs adb tcpip or adb usb (both
# restart adbd and drop the wireless link) and never pre-grants permissions (-g): the app asks for
# them itself. It installs only; launch from Control Glasses.
# See docs/ai-knowledge/development/build-and-deploy.md.
#
# Usage: tools/device/deploy.sh [-s <serial>] <apk | dev | release>
#   dev|release picks the newest artifacts/builds/scs-{profile}-*.apk made by tools/unity/build.sh.
#   Without -s it uses ANDROID_SERIAL, or the only connected device.
# Exit: 0 installed, 1 install failed or declined, 2 bad arguments, no APK or no single device
set -u

SCS_PACKAGE=io.github.enscrypted.scs

usage() {
  echo "usage: $0 [-s <serial>] <apk | dev | release>" >&2
  exit 2
}

SCS_ROOT=$(CDPATH='' cd -- "$(dirname -- "$0")/../.." && pwd) || exit 2

serial=${ANDROID_SERIAL:-}
target=
while [ $# -gt 0 ]; do
  case $1 in
    -s) [ $# -ge 2 ] && [ -n "$2" ] || usage; serial=$2; shift 2 ;;
    -*) usage ;;
    *) [ -z "$target" ] || usage; target=$1; shift ;;
  esac
done
[ -n "$target" ] || usage

case $target in
  dev|release)
    # Run names start with a UTC timestamp, so the last name in sort order is the newest build.
    apk=$(ls "$SCS_ROOT"/artifacts/builds/scs-"$target"-*.apk 2>/dev/null | sort | tail -n 1)
    if [ -z "$apk" ]; then
      echo "error: no $target APK in artifacts/builds/; run tools/unity/build.sh $target first" >&2
      exit 2
    fi
    ;;
  *) apk=$target ;;
esac
if [ ! -s "$apk" ]; then
  echo "error: not an APK file: $apk" >&2
  exit 2
fi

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
    echo "error: $count devices connected; pick one with -s:" >&2
    printf '  %s\n' $devices >&2
    exit 2
  fi
  serial=$devices
fi

model=$(adb -s "$serial" shell getprop ro.product.model 2>/dev/null | tr -d '\r')
installed=$(adb -s "$serial" shell dumpsys package "$SCS_PACKAGE" 2>/dev/null | tr -d '\r' | sed -n 's/^ *versionName=//p' | head -n 1)
if command -v shasum >/dev/null 2>&1; then
  sha=$(shasum -a 256 "$apk" | cut -d ' ' -f 1)
else
  sha=$(sha256sum "$apk" | cut -d ' ' -f 1)
fi

echo "device:  $serial ($model)"
echo "package: $SCS_PACKAGE (installed now: ${installed:-not installed})"
echo "apk:     $apk"
echo "         $(wc -c < "$apk" | tr -d ' ') bytes, sha256 $sha"
printf 'Install this APK on this device (adb install -r)? [y/N] '
read -r answer || answer=
case $answer in
  y|Y) ;;
  *) echo "Not installed."; exit 1 ;;
esac

adb -s "$serial" install -r "$apk" || exit 1
echo "Installed. Launch SCS from Control Glasses (an adb launch into the glasses session is unverified)."
