# shellcheck shell=bash
# Move every lockfile-backed pin in the active checkout forward and leave the
# diff for review: flake.lock and lazy-lock.json. Never stages or commits.
# LAZY_RUN is set by the Nix wrapper.

if [ $# -ne 0 ]; then
  echo "usage: dot-bump" >&2
  exit 64
fi

nvim_config="${XDG_CONFIG_HOME:-$HOME/.config}/nvim"
pointer="${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles/active"

# Read-only config: Lazy writes its state-dir copy, so the bump never lands.
if [ ! -w "$nvim_config" ]; then
  echo "dot-bump: $nvim_config is not writable, so lazy-lock.json cannot be bumped here" >&2
  exit 1
fi
if ! cd "$pointer" 2>/dev/null || ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  echo "dot-bump: $pointer does not resolve to a git checkout" >&2
  exit 1
fi

rc=0

echo "dot-bump: updating flake.lock"
nix flake update --flake . || rc=1

echo "dot-bump: updating lazy.nvim plugins and treesitter parsers, then Mason tools (local-only upkeep; Mason has no lockfile)"
# stdin from /dev/null: a startup error otherwise waits for Enter forever.
lazy_rc=0
DOT_LAZY_MODE=update DOT_MASON=1 nvim --headless -c "luafile $LAZY_RUN" </dev/null >/dev/null || lazy_rc=$?
if [ "$lazy_rc" -ne 0 ]; then
  echo "dot-bump: nvim update failed (exit $lazy_rc)" >&2
  [ "$rc" -ne 0 ] || rc=$lazy_rc
fi

# Mason's last progress line has no trailing newline.
echo
echo "dot-bump: lockfile changes in $(pwd -P), left for review:"
git status --short -- flake.lock modules/home/nvim/config/lazy-lock.json
exit "$rc"
