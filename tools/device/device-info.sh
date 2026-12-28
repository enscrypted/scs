#!/bin/sh
# Prints the device facts DEV_SETUP.md section 11 asks to record with every test. Read-only: it runs
# only getprop, dumpsys package and ip over adb, and changes nothing on the phone.
# See docs/ai-knowledge/development/build-and-deploy.md.
#
# Usage: tools/device/device-info.sh [-s <serial>]
#   Without -s it uses ANDROID_SERIAL, or the only connected device.
# Exit: 0 printed, 2 no single device or bad arguments
set -u

SCS_PACKAGE=io.github.enscrypted.scs
CONTROL_GLASSES_PACKAGE=com.xreal.glassescontrol

usage() {
  echo "usage: $0 [-s <serial>]" >&2
  exit 2
}

serial=${ANDROID_SERIAL:-}
while [ $# -gt 0 ]; do
  case $1 in
    -s) [ $# -ge 2 ] && [ -n "$2" ] || usage; serial=$2; shift 2 ;;
    *) usage ;;
  esac
done

command -v adb >/dev/null 2>&1 || { echo "error: adb is not on PATH" >&2; exit 2; }
# Two adb binaries (Homebrew and Unity's SDK) restart each other's server; show which one runs.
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

sh_adb() {
  adb -s "$serial" shell "$@" 2>/dev/null | tr -d '\r'
}

version_of() {
  info=$(sh_adb dumpsys package "$1")
  name=$(printf '%s\n' "$info" | sed -n 's/^ *versionName=//p' | head -n 1)
  code=$(printf '%s\n' "$info" | sed -n 's/^ *versionCode=\([0-9]*\).*/\1/p' | head -n 1)
  if [ -z "$name" ]; then
    echo "not installed"
  else
    echo "versionName $name, versionCode ${code:-?}"
  fi
}

echo "device: $serial"
echo "model: $(sh_adb getprop ro.product.model) ($(sh_adb getprop ro.product.manufacturer))"
echo "fingerprint: $(sh_adb getprop ro.build.fingerprint)"
echo "android: $(sh_adb getprop ro.build.version.release) (SDK $(sh_adb getprop ro.build.version.sdk)), security patch $(sh_adb getprop ro.build.version.security_patch)"
echo "Control Glasses ($CONTROL_GLASSES_PACKAGE): $(version_of "$CONTROL_GLASSES_PACKAGE")"
echo "SCS ($SCS_PACKAGE): $(version_of "$SCS_PACKAGE")"
link=$(sh_adb ip -4 addr show eth0)
if [ -n "$link" ]; then
  echo "glasses link (eth0):"
  printf '%s\n' "$link" | sed 's/^/  /'
else
  echo "glasses link (eth0): none (glasses not plugged in?)"
fi
echo "glasses firmware: not readable over adb; read it on the glasses (double-click the X button > Others > Version) and record it by hand"
