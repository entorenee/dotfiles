# shellcheck shell=bash

echo "switching to master or main branch.."
# Non-fatal: in a worktree the default branch is usually checked out
# elsewhere, and pruning should still run.
git branch | grep 'main\|master' | xargs -n 1 git checkout ||
  echo "could not check out main/master; pruning from the current branch"
echo "fetching with -p option..."
git fetch -p
echo "running pruning of local branches"
# awk, not grep: grep exits 1 on no match, which pipefail would turn into a
# failed run whenever there is nothing to prune.
git branch -vv | awk '/: gone]/ && !/^\*/ { print $1 }' | xargs -r git branch -D
