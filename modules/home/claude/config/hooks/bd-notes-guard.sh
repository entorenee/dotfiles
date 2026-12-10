#!/usr/bin/env bash
# bd-notes-guard.sh — Redirect `bd update --notes` (replaces the field) to
# `--append-notes`. A hook, not a deny glob: only a hook can give Claude a
# reason to retry, and a glob also matches notes text naming the flag.
# --design stays unguarded: no append form, and `bd history` keeps old values.
# `--selftest` asserts the decisions.

if ! command -v jq &>/dev/null; then
  exit 0
fi

if [ -n "${1:-}" ] && [ "$1" != --selftest ]; then
  echo "unknown argument: $1 (the only flag is --selftest)" >&2
  exit 2
fi

deny() {
  jq -n --arg reason "$1" '{
    "hookSpecificOutput": {
      "hookEventName": "PreToolUse",
      "permissionDecision": "deny",
      "permissionDecisionReason": $reason
    }
  }'
  exit 0
}

# Collapse quoted spans so notes text can't match.
mask() {
  sed -e "s/'[^']*'/Q/g" -e 's/"[^"]*"/Q/g'
}

# `bd update` starting a segment (env prefixes allowed), then a whitespace-led
# `--notes`, which `--append-notes` cannot satisfy.
NOTES_RE='(^|[;&|(])[[:space:]]*([A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*[[:space:]]+)*bd[[:space:]]+update([[:space:]][^;&|]*)?[[:space:]]--notes([=[:space:]]|$)'

# Probes are literal command text, never expanded.
# shellcheck disable=SC2016
if [ "${1:-}" = --selftest ]; then
  SELF=$(cd "$(dirname "$0")" && pwd)/$(basename "$0")

  pass=0
  fail=0
  check() {
    local desc="$1" expect="$2" cmd="$3" out got reason
    out=$(jq -n --arg c "$cmd" '{tool_input:{command:$c}}' | bash "$SELF" 2>/dev/null)
    if [ -z "$out" ]; then
      got=allow
      reason=""
    else
      got=$(printf '%s' "$out" | jq -r '.hookSpecificOutput.permissionDecision // "malformed"' 2>/dev/null)
      reason=$(printf '%s' "$out" | jq -r '.hookSpecificOutput.permissionDecisionReason // empty' 2>/dev/null)
    fi
    if [ "$got" = "$expect" ] && { [ "$expect" = allow ] || case "$reason" in *--append-notes*) true ;; *) false ;; esac } then
      pass=$((pass + 1))
      printf '  ok    %s\n' "$desc"
    else
      fail=$((fail + 1))
      printf '  FAIL  %s (expected %s, got %s: %s)\n' "$desc" "$expect" "$got" "${reason:-<silence>}"
    fi
  }

  echo "Replacing notes (deny):"
  check "space form" deny 'bd update dotfiles-abc --notes "progress"'
  check "equals form" deny 'bd update dotfiles-abc --notes="progress"'
  check "after other flags" deny 'bd update dotfiles-abc --status in_progress --notes "x"'
  check "behind an env prefix" deny 'BEADS_DIR="$HOME/x" bd update dotfiles-abc --notes "x"'
  check "after a cd" deny 'cd /tmp && bd update dotfiles-abc --notes "x"'
  check "from a command substitution" deny 'bd update dotfiles-abc --notes "$(cat f)"'

  echo "Everything else (allow):"
  check "the append form" allow 'bd update dotfiles-abc --append-notes "progress"'
  check "append, equals form" allow 'bd update dotfiles-abc --append-notes="progress"'
  check "flag named inside the notes text" allow 'bd update dotfiles-abc --append-notes "never use --notes here"'
  check "create with --notes" allow 'bd create --title="t" --notes "initial"'
  check "grepping for the flag" allow 'grep -rn -- "--notes" modules/'
  check "help text" allow 'bd update --help'

  printf '\n%s passed, %s failed\n' "$pass" "$fail"
  [ "$fail" -eq 0 ] || exit 1
  exit 0
fi

INPUT=$(cat)
CMD=$(echo "$INPUT" | jq -r '.tool_input.command // empty')
[ -z "$CMD" ] && exit 0

if printf '%s\n' "$CMD" | mask | tr '\n' ' ' | grep -qE "$NOTES_RE"; then
  deny "bd update --notes replaces the issue's whole notes field. This is not a block to hand over: re-run the same command with --append-notes instead of --notes. Only if the user explicitly asked to replace the notes, hand the original command over for them to run."
fi

exit 0
