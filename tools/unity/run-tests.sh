#!/bin/sh
# Runs the project's Unity tests headlessly and judges the run from the NUnit results XML, never from
# Unity's exit code alone: the Test Framework also exits 0 when no test ran (a filter typo, a test
# assembly that did not compile into the run). See docs/ai-knowledge/development/headless-verification.md.
#
# Usage: tools/unity/run-tests.sh EditMode|PlayMode [--filter <testFilter>]
#   Needs UNITY (the 6000.0.85f2 editor binary) and a closed Editor.
#   Writes artifacts/editmode.{xml,log} or artifacts/playmode.{xml,log} at the repo root.
# Exit: 0 PASS (total > 0, passed > 0, failed = 0, Unity exit 0)
#       1 FAIL (failures, no test executed, missing or unreadable XML, or a non-zero Unity exit)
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
      [ $# -ge 2 ] || usage
      filter=$2
      shift 2
      ;;
    *) usage ;;
  esac
done

scs_require_unity || exit 2
scs_require_unlocked || exit 2
scs_make_artifacts_dir || exit 2

xml="$SCS_ARTIFACTS/$name.xml"
log="$SCS_ARTIFACTS/$name.log"
# A results file left by an earlier run must never be read as this run's result.
rm -f "$xml"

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
  sed -n "s/.*<test-run [^>]*$1=\"\([0-9]*\)\".*/\1/p" "$xml" | head -n 1
}
total=$(attr total)
passed=$(attr passed)
failed=$(attr failed)
skipped=$(attr skipped)
counts="total=${total:-missing} passed=${passed:-missing} failed=${failed:-missing} skipped=${skipped:-missing}"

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
  echo "FAIL: the XML reports no failures but Unity exited $unity_exit ($counts; see $log)"
  exit 1
fi
echo "PASS: $total tests ($counts; Unity exit $unity_exit)"
