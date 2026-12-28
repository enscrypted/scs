#!/bin/sh
# Runs the project's Unity tests headlessly and judges the run from the NUnit results XML, never from
# Unity's exit code alone: the Test Framework also exits 0 when no test ran (a filter typo, a test
# assembly that did not compile into the run). See docs/ai-knowledge/development/headless-verification.md.
#
# Usage: tools/unity/run-tests.sh EditMode|PlayMode [--filter <testFilter>]
#   Needs UNITY (the 6000.0.85f2 editor binary) and a closed Editor.
#   Each run writes artifacts/test-runs/{editmode|playmode}-{UTC timestamp}-{pid}.{xml,log} at the
#   repo root (gitignored; never overwritten or deleted) and reads only its own XML, after checking that
#   the XML's start-time is not earlier than this run's launch.
# Exit: 0 PASS (total > 0, passed > 0, failed = 0, Unity exit 0)
#       1 FAIL (failures, no test executed, missing, foreign or unreadable XML, or a non-zero Unity exit)
#       2 cannot run (usage, UNITY unset, project locked)
set -u

usage() {
  echo "usage: $0 EditMode|PlayMode [--filter <testFilter>]" >&2
  exit 2
}

SCS_ROOT=$(CDPATH='' cd -- "$(dirname -- "$0")/../.." && pwd) || exit 2
. "$SCS_ROOT/tools/unity/unity-env.sh"

[ $# -ge 1 ] || usage
platform=$1
shift
case $platform in
  EditMode) name=editmode ;;
  PlayMode) name=playmode ;;
  *) usage ;;
esac

filter=
while [ $# -gt 0 ]; do
  case $1 in
    --filter)
      # An empty filter would be dropped from the Unity command and silently run the whole suite.
      if [ $# -lt 2 ] || [ -z "$2" ]; then
        usage
      fi
      filter=$2
      shift 2
      ;;
    *) usage ;;
  esac
done

scs_require_unity || exit 2
scs_require_unlocked || exit 2
scs_make_artifacts_dir || exit 2

# Every run writes its own results and log, never reused or deleted, so no other run's file can be
# mistaken for this one's. The UTC timestamp sorts the files; the PID separates runs in the same second.
runs_dir="$SCS_ARTIFACTS/test-runs"
mkdir -p "$runs_dir" || exit 2
run_id="$(date -u +%Y%m%dT%H%M%SZ)-$$"
xml="$runs_dir/$name-$run_id.xml"
log="$runs_dir/$name-$run_id.log"
if [ -e "$xml" ] || [ -e "$log" ]; then
  echo "error: results for run $run_id already exist in $runs_dir" >&2
  exit 2
fi
# Same format as the NUnit start-time attribute (UTC), so the two compare as plain text.
launched=$(date -u '+%Y-%m-%d %H:%M:%S')

# No -quit: with -runTests the runner exits by itself, and -quit can exit before the XML is written.
set -- -batchmode -projectPath "$SCS_PROJECT" -runTests -testPlatform "$platform" \
  -testResults "$xml" -logFile "$log"
# EditMode needs no GPU; PlayMode keeps graphics in case a test renders.
[ "$platform" = EditMode ] && set -- "$@" -nographics
[ -n "$filter" ] && set -- "$@" -testFilter "$filter"

echo "Running $platform tests${filter:+ (filter: $filter)}; log: $log"
"$UNITY" "$@"
unity_exit=$?

if [ ! -s "$xml" ]; then
  echo "FAIL: no results XML at $xml (Unity exit $unity_exit; see $log)"
  exit 1
fi

attr() {
  sed -n "s/.*<test-run [^>]*$1=\"\([^\"]*\)\".*/\1/p" "$xml" | head -n 1
}

# Provenance: the run must have started at or after this script launched Unity.
started=$(attr start-time | sed 's/Z$//')
earliest=$(printf '%s\n%s\n' "$launched" "$started" | sort | head -n 1)
if [ -z "$started" ] || [ "$earliest" != "$launched" ]; then
  echo "FAIL: $xml is not from this run (its start-time is '${started:-missing}', Unity was launched at $launched UTC)"
  exit 1
fi

total=$(attr total)
passed=$(attr passed)
failed=$(attr failed)
skipped=$(attr skipped)
counts="total=${total:-missing} passed=${passed:-missing} failed=${failed:-missing} skipped=${skipped:-missing}"

# Counts must be digits only; anything else is treated as unreadable.
case "$total$passed$failed" in
  *[!0-9]*) total=; passed=; failed= ;;
esac
if [ -z "$total" ] || [ -z "$passed" ] || [ -z "$failed" ]; then
  echo "FAIL: could not read the <test-run> counts from $xml ($counts; Unity exit $unity_exit)"
  exit 1
fi
if [ "$total" -eq 0 ] || [ "$passed" -eq 0 ]; then
  echo "FAIL: no test executed ($counts; Unity exit $unity_exit). Check the filter and the test assemblies."
  exit 1
fi
if [ "$failed" -gt 0 ]; then
  echo "FAIL: $counts (Unity exit $unity_exit; see $xml)"
  exit 1
fi
if [ "$unity_exit" -ne 0 ]; then
  echo "FAIL: the XML reports no failures but Unity exited $unity_exit ($counts; see $log, and the shutdown-crash note in docs/ai-knowledge/development/headless-verification.md)"
  exit 1
fi
echo "PASS: $total tests ($counts; Unity exit $unity_exit)"
