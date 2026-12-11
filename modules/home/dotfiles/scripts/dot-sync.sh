# shellcheck shell=bash
# Restore lazy.nvim plugins to the committed lazy-lock.json, but only when it
# changed since the last successful sync. `make rebuild` runs this after the
# switch. LAZY_RUN is set by the Nix wrapper.

usage() {
  echo "usage: dot-sync [--force]" >&2
  exit 64
}

force=0
case "${1-}" in
"") ;;
--force) force=1 ;;
*) usage ;;
esac
[ $# -le 1 ] || usage

lockfile="${XDG_CONFIG_HOME:-$HOME/.config}/nvim/lazy-lock.json"
stamp="${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles/lazy-lock.sha256"

# No nvim config on this host (minimal tier): nothing to sync.
[ -e "$lockfile" ] || exit 0

hash="$(sha256sum <"$lockfile" | cut -d' ' -f1)"
if [ "$force" -eq 0 ] && [ -r "$stamp" ] && [ "$(cat "$stamp")" = "$hash" ]; then
  exit 0
fi

if ! command -v nvim >/dev/null; then
  echo "dot-sync: $lockfile exists but nvim is not on PATH" >&2
  exit 1
fi

# Lazy rewrites the lockfile from what is checked out even when the restore
# fails, which on a writable config would revert committed pins.
backup="$(mktemp)"
trap 'rm -f "$backup"' EXIT
cp "$lockfile" "$backup"

# stdin from /dev/null: a startup error otherwise waits for Enter forever.
rc=0
DOT_LAZY_MODE=restore nvim --headless -c "luafile $LAZY_RUN" </dev/null >/dev/null || rc=$?

if [ "$rc" -ne 0 ]; then
  if [ -w "$lockfile" ] && ! cmp -s "$lockfile" "$backup"; then
    cp "$backup" "$lockfile"
    echo "dot-sync: put back $lockfile, which Lazy rewrote during the failed restore" >&2
  fi
  echo "dot-sync: restore failed (exit $rc); will retry on the next run" >&2
  exit "$rc"
fi

mkdir -p "$(dirname "$stamp")"
printf '%s\n' "$hash" >"$stamp"
echo "dot-sync: lazy.nvim plugins restored to lazy-lock.json"
