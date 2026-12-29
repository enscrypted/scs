#!/bin/sh
# Builds the SCS Android APK headlessly through SCS.Editor.Build.ScsBuild and judges the build from
# this run's own log (the ScsBuild summary line, compile errors) as well as Unity's exit code.
# See docs/ai-knowledge/development/build-and-deploy.md.
#
# Usage: tools/unity/build.sh dev|release
#   Needs UNITY (the 6000.0.85f2 editor binary), a closed Editor and the XREAL SDK embedded locally.
#   Each run writes artifacts/builds/scs-{profile}-{UTC timestamp}-{pid}.{apk,log} at the repo root
#   (gitignored; never overwritten or deleted). The APK counts only if this run's ScsBuild summary
#   names exactly that path and the file did not exist before the run. Only a PASS writes
#   {apk}.sha256, which tools/device/deploy.sh requires. Unity's known analytics shutdown crash
#   (exit 132 after the work finished) is re-run as a new run, up to 3 runs in total; every log is reported.
# Exit: 0 PASS (result=Succeeded for this run's APK, no compile errors, Unity exit 0)
#       1 FAIL (build failed, compile errors, missing or foreign APK, or a non-zero Unity exit)
#       2 cannot run (usage, UNITY unset, project locked)
set -u

usage() {
  echo "usage: $0 dev|release" >&2
  exit 2
}

SCS_ROOT=$(CDPATH='' cd -- "$(dirname -- "$0")/../.." && pwd) || exit 2
. "$SCS_ROOT/tools/unity/unity-env.sh"

[ $# -eq 1 ] || usage
profile=$1
case $profile in
  dev) method=BuildDevelopment ;;
  release) method=BuildRelease ;;
  *) usage ;;
esac

scs_require_unity || exit 2
scs_require_unlocked || exit 2
scs_make_artifacts_dir || exit 2

builds_dir="$SCS_ARTIFACTS/builds"
mkdir -p "$builds_dir" || exit 2
# Another attempt, with its own run id, only after Unity's known analytics shutdown crash (see
# scs_is_analytics_shutdown_crash), up to SCS_SHUTDOWN_CRASH_MAX_ATTEMPTS. Every log is kept and reported.
attempt=1
crashed_logs=
while :; do
  run_id="$(date -u +%Y%m%dT%H%M%SZ)-$$"
  apk="$builds_dir/scs-$profile-$run_id.apk"
  log="$builds_dir/scs-$profile-$run_id.log"
  if [ -e "$apk" ] || [ -e "$log" ]; then
    echo "error: output for run $run_id already exists in $builds_dir" >&2
    exit 2
  fi

  echo "Building $profile APK (attempt $attempt); log: $log"
  "$UNITY" -batchmode -nographics -quit -projectPath "$SCS_PROJECT" -buildTarget Android \
    -executeMethod "SCS.Editor.Build.ScsBuild.$method" -scsBuildOutput "$apk" -logFile "$log"
  unity_exit=$?
  if [ "$attempt" -lt "$SCS_SHUTDOWN_CRASH_MAX_ATTEMPTS" ] && scs_is_analytics_shutdown_crash "$unity_exit" "$log"; then
    echo "NOTE: attempt $attempt hit Unity's analytics shutdown crash (exit 132; see headless-verification.md,"
    echo "  \"Shutdown crash: root cause\"). Re-running as a new run; this run's APK is not used."
    crashed_logs="$crashed_logs $log"
    # The crashed Editor leaves its lock behind; remove it only when no process holds it.
    lockfile="$SCS_PROJECT/Temp/UnityLockfile"
    if [ -e "$lockfile" ] && [ -z "$(lsof -t -- "$lockfile" 2>/dev/null)" ]; then
      rm -f -- "$lockfile"
    fi
    scs_require_unlocked || exit 2
    sleep 1   # the next run id must differ from this one
    attempt=$((attempt + 1))
    continue
  fi
  break
done

if [ ! -s "$log" ]; then
  echo "FAIL: no build log at $log (Unity exit $unity_exit)"
  exit 1
fi

compile_errors=$(grep -c 'error CS' "$log")
if [ "$compile_errors" -gt 0 ] || grep -q 'Scripts have compiler errors' "$log"; then
  echo "FAIL: $compile_errors compile error line(s) (Unity exit $unity_exit). First ones:"
  grep 'error CS' "$log" | head -n 5
  exit 1
fi

# The last ScsBuild summary line of this run, for example:
# [SCS.Build] profile=dev result=Succeeded errors=0 warnings=3 reportedSize=123 duration=95s output=/abs/scs.apk
summary=$(grep '^\[SCS\.Build\] profile=' "$log" | tail -n 1)
if [ -z "$summary" ]; then
  echo "FAIL: no ScsBuild summary line in $log (Unity exit $unity_exit; did the build method run?)"
  exit 1
fi
field() {
  printf '%s\n' "$summary" | sed -n "s/.* $1=\([^ ]*\).*/\1/p"
}
result=$(field result)
# output= is the last field and the only one that could contain spaces.
reported=$(printf '%s\n' "$summary" | sed -n 's/.* output=//p')
echo "$summary"

if [ "$result" != Succeeded ]; then
  echo "FAIL: build result is '${result:-missing}' (Unity exit $unity_exit; see $log)"
  exit 1
fi
# Provenance: the APK path was unique to this run and did not exist before it, and this run's own
# BuildReport names it, so no older APK can be mistaken for this build.
if [ "$reported" != "$apk" ] || [ ! -s "$apk" ]; then
  echo "FAIL: the APK is not this run's: summary output '${reported:-missing}', expected '$apk'"
  exit 1
fi
if [ "$unity_exit" -ne 0 ]; then
  echo "FAIL: the build reports Succeeded but Unity exited $unity_exit; the APK is kept at $apk"
  echo "  (see $log and the shutdown-crash note in docs/ai-knowledge/development/headless-verification.md)"
  exit 1
fi

size=$(wc -c < "$apk" | tr -d ' ')
if command -v shasum >/dev/null 2>&1; then
  sha=$(shasum -a 256 "$apk" | cut -d ' ' -f 1)
else
  sha=$(sha256sum "$apk" | cut -d ' ' -f 1)
fi
# A failed hash command would leave an empty or partial value; never record that as a pass.
case $sha in
  *[!0-9a-f]*|'') echo "FAIL: could not compute the APK's SHA-256 (got '$sha')"; exit 1 ;;
esac
[ ${#sha} -eq 64 ] || { echo "FAIL: could not compute the APK's SHA-256 (got '$sha')"; exit 1; }
# The pass record: only a PASS writes it, and deploy.sh installs only APKs that have one.
printf '%s  %s\n' "$sha" "$(basename "$apk")" > "$apk.sha256" || exit 1
echo "PASS: $profile APK $apk"
[ -n "$crashed_logs" ] && echo "  after re-runs for the analytics shutdown crash (crashed logs:$crashed_logs)"
echo "  size: $size bytes"
echo "  sha256: $sha (recorded in $apk.sha256)"
