# Shared helpers for the tools/unity scripts (POSIX sh). Source it after setting SCS_ROOT to the repo root:
#   . "$SCS_ROOT/tools/unity/unity-env.sh"
# The editor always comes from $UNITY; no machine path is hard-coded here.

SCS_PROJECT="$SCS_ROOT/SCS-Unity-Project"
SCS_ARTIFACTS="$SCS_ROOT/artifacts"   # gitignored: results XML and logs

# Fails unless $UNITY names an executable editor binary.
scs_require_unity() {
  if [ -z "${UNITY:-}" ]; then
    echo "error: UNITY is not set. Point it at the 6000.0.85f2 editor binary, for example:" >&2
    echo "  export UNITY=\"<Hub installs location>/6000.0.85f2/Unity.app/Contents/MacOS/Unity\"" >&2
    return 1
  fi
  if [ ! -x "$UNITY" ]; then
    echo "error: UNITY is not an executable file: $UNITY" >&2
    return 1
  fi
}

# Fails if the project's lock file exists: batchmode cannot open a project the Editor has open.
scs_require_unlocked() {
  lockfile="$SCS_PROJECT/Temp/UnityLockfile"
  [ -e "$lockfile" ] || return 0
  echo "error: $lockfile exists." >&2
  if command -v lsof >/dev/null 2>&1 && [ -z "$(lsof -t -- "$lockfile" 2>/dev/null)" ]; then
    echo "  No process holds it, so it is probably stale: left by a crashed Editor or an aborted batchmode" >&2
    echo "  run (compile errors abort batchmode). Check that no Editor has this project open, then delete" >&2
    echo "  the file and run again." >&2
  else
    echo "  The Unity Editor has this project open. Close it and run again." >&2
  fi
  return 1
}

scs_make_artifacts_dir() {
  mkdir -p "$SCS_ARTIFACTS"
}
