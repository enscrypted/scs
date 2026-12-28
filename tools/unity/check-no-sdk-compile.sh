#!/bin/sh
# Proves that a clone without the XREAL SDK still compiles (root AGENTS.md constraint 8): copies the
# project without Library/ and without Packages/com.xreal.xr/ to a temporary directory outside the
# repo, imports it in batchmode for Android, and fails on compile errors. It also checks that the
# SDK-gated assemblies (SCS.XREAL, SCS.XREAL.Editor) dropped out, that SCS.Editor still built, and
# that the copy's packages-lock.json resolves the XR packages SCS needs as direct dependencies.
# The copy is deleted afterwards; the log is kept. A normal build cannot prove any of this, because
# the SDK is always present there. See docs/ai-knowledge/development/build-and-deploy.md.
#
# Usage: tools/unity/check-no-sdk-compile.sh
#   Needs UNITY (the 6000.0.85f2 editor binary). The source project may be open in the Editor.
#   Logs go to artifacts/no-sdk-runs/no-sdk-{UTC timestamp}-{pid}-{attempt}.log (never overwritten).
#   Unity's known analytics shutdown crash (exit 132 after a clean import) is re-run on the same copy,
#   up to 3 runs in total; every log is reported, and a crash on the last run fails the check.
# Exit: 0 PASS, 1 FAIL, 2 cannot run
set -u

SCS_ROOT=$(CDPATH='' cd -- "$(dirname -- "$0")/../.." && pwd) || exit 2
. "$SCS_ROOT/tools/unity/unity-env.sh"

[ $# -eq 0 ] || { echo "usage: $0" >&2; exit 2; }
scs_require_unity || exit 2
scs_make_artifacts_dir || exit 2
command -v rsync >/dev/null 2>&1 || { echo "error: rsync is not on PATH" >&2; exit 2; }

runs_dir="$SCS_ARTIFACTS/no-sdk-runs"
mkdir -p "$runs_dir" || exit 2
run_id="$(date -u +%Y%m%dT%H%M%SZ)-$$"

tmp=$(mktemp -d "${TMPDIR:-/tmp}/scs-no-sdk.XXXXXX") || exit 2
cleanup() {
  # Delete only the directory mktemp created.
  case $tmp in
    */scs-no-sdk.*) rm -rf -- "$tmp" ;;
  esac
}
trap cleanup EXIT
trap 'exit 2' INT TERM

copy="$tmp/SCS-Unity-Project"
echo "Copying the project without Library/ and the XREAL SDK to $copy"
rsync -a \
  --exclude '/Library/' --exclude '/Temp/' --exclude '/Logs/' --exclude '/UserSettings/' \
  --exclude '/obj/' --exclude '/Obj/' --exclude '/Build/' --exclude '/Builds/' \
  --exclude '/Assets/Scenes/' --exclude '/Assets/Scenes.meta' \
  --exclude '/Packages/com.xreal.xr/' \
  "$SCS_PROJECT/" "$copy/" || exit 2
if [ -e "$copy/Packages/com.xreal.xr" ]; then
  echo "error: the XREAL SDK is still in the copy" >&2
  exit 2
fi

# Another attempt only after Unity's known analytics shutdown crash, which comes after a clean import
# (see scs_is_analytics_shutdown_crash), up to SCS_SHUTDOWN_CRASH_MAX_ATTEMPTS. Every log is kept and reported.
attempt=1
crashed_logs=
while :; do
  log="$runs_dir/no-sdk-$run_id-$attempt.log"
  [ ! -e "$log" ] || { echo "error: $log already exists" >&2; exit 2; }
  echo "Importing the copy (attempt $attempt); log: $log"
  "$UNITY" -batchmode -nographics -quit -projectPath "$copy" -buildTarget Android -logFile "$log"
  unity_exit=$?
  if [ "$attempt" -lt "$SCS_SHUTDOWN_CRASH_MAX_ATTEMPTS" ] && scs_is_analytics_shutdown_crash "$unity_exit" "$log"; then
    echo "NOTE: attempt $attempt imported cleanly, then hit Unity's analytics shutdown crash (exit 132; see"
    echo "  headless-verification.md, \"Shutdown crash: root cause\"). Re-running on the same copy."
    crashed_logs="$crashed_logs $log"
    rm -f -- "$copy/Temp/UnityLockfile"
    attempt=$((attempt + 1))
    continue
  fi
  break
done
retry_note=
[ -n "$crashed_logs" ] && retry_note=" after re-runs for the analytics shutdown crash (crashed logs:$crashed_logs)"

if [ ! -s "$log" ]; then
  echo "FAIL: no import log at $log (Unity exit $unity_exit)"
  exit 1
fi
compile_errors=$(grep -c 'error CS' "$log")
if [ "$compile_errors" -gt 0 ] || grep -q 'Scripts have compiler errors' "$log"; then
  echo "FAIL: $compile_errors compile error line(s) without the XREAL SDK (Unity exit $unity_exit). First ones:"
  grep 'error CS' "$log" | head -n 5
  exit 1
fi

assemblies="$copy/Library/ScriptAssemblies"
problems=
[ -f "$assemblies/SCS.Editor.dll" ] || problems="$problems SCS.Editor.dll-missing"
[ -f "$assemblies/SCS.Runtime.dll" ] || problems="$problems SCS.Runtime.dll-missing"
for gated in SCS.XREAL SCS.XREAL.Editor; do
  [ ! -f "$assemblies/$gated.dll" ] || problems="$problems $gated.dll-present"
done

# Each XR package SCS uses must be a direct dependency (depth 0) once the SDK no longer pulls it in.
lock="$copy/Packages/packages-lock.json"
for package in com.unity.xr.core-utils com.unity.xr.management com.unity.xr.legacyinputhelpers; do
  depth=$(sed -n "/\"$package\": {/,/}/s/.*\"depth\": *\([0-9]*\).*/\1/p" "$lock" | head -n 1)
  [ "$depth" = 0 ] || problems="$problems $package-depth=${depth:-missing}"
done
if grep -q '"com.xreal.xr"' "$lock"; then
  problems="$problems com.xreal.xr-still-in-lock"
fi

if [ -n "$problems" ]; then
  echo "FAIL: compiled, but:$problems (Unity exit $unity_exit; see $log)"
  exit 1
fi
if [ "$unity_exit" -ne 0 ]; then
  echo "FAIL: no compile errors, but Unity exited $unity_exit (see $log and the shutdown-crash note in"
  echo "  docs/ai-knowledge/development/headless-verification.md)"
  exit 1
fi
echo "PASS: compiles without the XREAL SDK (0 compile errors; SCS.XREAL and SCS.XREAL.Editor absent;"
echo "  XR packages resolved as direct dependencies; Unity exit 0)$retry_note. Log: $log"
