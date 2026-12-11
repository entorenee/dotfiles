# shellcheck shell=bash
# `brew-upkeep`: the Homebrew update/upgrade/cleanup/doctor pass that
# nix-darwin activation leaves undone.

if [ $# -ne 0 ]; then
  echo "usage: brew-upkeep" >&2
  exit 64
fi
if ! command -v brew >/dev/null 2>&1; then
  echo "brew-upkeep: brew is not on PATH" >&2
  exit 1
fi

log_dir="${XDG_STATE_HOME:-$HOME/.local/state}/brew-upkeep"
mkdir -p "$log_dir"
log="$log_dir/$(date +%Y-%m-%d-%H%M%S).log"

# pipefail makes the pipeline's status brew's, not tee's.
step() {
  echo "brew-upkeep: $*" | tee -a "$log"
  "$@" 2>&1 | tee -a "$log"
}

rc=0

step brew update || rc=1

if ! outdated="$(brew outdated 2>>"$log")"; then
  echo "brew-upkeep: brew outdated failed" | tee -a "$log" >&2
  rc=1
fi

if [ -n "$outdated" ]; then
  printf 'brew-upkeep: outdated:\n%s\n' "$outdated" | tee -a "$log"
  # Not --greedy: casks that update themselves are left to their own updaters.
  step brew upgrade || rc=1
  step brew cleanup || rc=1
else
  echo "brew-upkeep: nothing outdated" | tee -a "$log"
fi

# doctor exits non-zero on any warning, which is advice, not a failed upkeep.
if ! step brew doctor; then
  echo "brew-upkeep: brew doctor reported warnings (above)" | tee -a "$log"
fi

echo "brew-upkeep: log at $log"
exit "$rc"
