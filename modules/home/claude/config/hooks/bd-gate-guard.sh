#!/usr/bin/env bash
# bd-gate-guard.sh — Deny Claude resolving, closing, claiming, re-statusing or
# deleting a bd human gate. A human gate is the user's sign-off; bd records the
# git user as actor either way, so only a refusal here keeps the two apart.
# Timer and other machine gates stay agent-fixable. Gate IDs look like any other
# issue ID, which is why this is a hook and not a deny glob.
# `--selftest` asserts the decisions against a stub bd.

command -v jq &>/dev/null || exit 0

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

mask() {
  sed -e "s/'[^']*'/Q/g" -e 's/"[^"]*"/Q/g'
}

# A bd invocation starting a segment, env prefixes allowed.
SEG='(^|[;&|(])[[:space:]]*([A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*[[:space:]]+)*bd[[:space:]]+'
# Molecule and wisp IDs carry a second hyphen (dotfiles-mol-8r5).
ID_RE='[A-Za-z0-9_]+(-[A-Za-z0-9]+)+(\.[0-9]+)*'

# shellcheck disable=SC2016
if [ "${1:-}" = --selftest ]; then
  SELF=$(cd "$(dirname "$0")" && pwd)/$(basename "$0")
  STUB=$(mktemp -d "${TMPDIR:-/tmp}/gate-guard-XXXXXX") || exit 1
  trap 'rm -rf "$STUB"' EXIT
  # Any ID containing "gate" is a gate; a timer one if it also has
  # "timer", untyped if it has "untyped", human otherwise.
  cat >"$STUB/bd" <<'EOF'
#!/usr/bin/env bash
[ "$1" = show ] || exit 1
shift
for a in "$@"; do case "$a" in --*) ;; *) printf '%s\n' "$a" ;; esac; done |
  jq -R '{id: ., issue_type: (if test("gate") then "gate" else "task" end),
    await_type: (if test("timer") then "timer" elif test("untyped") then null
      elif test("gate") then "human" else null end)}' | jq -s .
EOF
  chmod +x "$STUB/bd"

  pass=0
  fail=0
  check() {
    local desc="$1" expect="$2" cmd="$3" out got
    out=$(jq -n --arg c "$cmd" --arg d "$STUB" '{tool_input:{command:$c}, cwd:$d}' |
      PATH="$STUB:$PATH" bash "$SELF" 2>/dev/null)
    got=$(printf '%s' "$out" | jq -r '.hookSpecificOutput.permissionDecision // empty' 2>/dev/null)
    [ -n "$got" ] || got=allow
    if [ "$got" = "$expect" ]; then
      pass=$((pass + 1))
      printf '  ok    %s\n' "$desc"
    else
      fail=$((fail + 1))
      printf '  FAIL  %s (expected %s, got %s)\n' "$desc" "$expect" "$got"
    fi
  }

  echo "Human gates (deny):"
  check "gate resolve" deny 'bd gate resolve dotfiles-gate1'
  check "close a gate" deny 'bd close dotfiles-gate1'
  check "close a gate with no await_type" deny 'bd close dotfiles-untypedgate1'
  check "close a molecule gate" deny 'bd close dotfiles-mol-gate9'
  check "close a gate among tasks" deny 'bd close dotfiles-a dotfiles-gate1 --reason "done"'
  check "claim a gate" deny 'bd update dotfiles-gate1 --claim'
  check "re-status a gate" deny 'bd update dotfiles-gate1 --status=closed'
  check "delete a gate" deny 'bd delete dotfiles-gate1 --force'
  check "after a cd" deny 'cd /x && bd close dotfiles-gate1'
  check "behind an env prefix" deny 'BEADS_DIR=/x bd close dotfiles-gate1'
  check "batch closing a gate" deny 'bd batch <<EOF
close dotfiles-gate1 ok
EOF'

  echo "Everything else (allow):"
  check "gate resolve, timer gate" allow 'bd gate resolve dotfiles-timergate1'
  check "close a timer gate" allow 'bd close dotfiles-timergate1'
  check "delete a timer gate" allow 'bd delete dotfiles-timergate1 --force'
  check "close a task" allow 'bd close dotfiles-a dotfiles-b.2'
  check "claim a task" allow 'bd update dotfiles-a --claim'
  check "notes on a gate" allow 'bd update dotfiles-gate1 --append-notes "context"'
  check "create a gate" allow 'bd gate create --type=human --blocks dotfiles-a'
  check "list gates" allow 'bd gate list'
  check "gate ID only inside quoted text" allow 'bd close dotfiles-a --reason "unblocks dotfiles-gate1"'
  check "batch on tasks" allow 'bd batch <<EOF
close dotfiles-a ok
EOF'

  printf '\n%s passed, %s failed\n' "$pass" "$fail"
  [ "$fail" -eq 0 ] || exit 1
  exit 0
fi

INPUT=$(cat)
CMD=$(printf '%s' "$INPUT" | jq -r '.tool_input.command // empty')
CWD=$(printf '%s' "$INPUT" | jq -r '.cwd // "."')
[ -z "$CMD" ] && exit 0

MASKED=$(printf '%s\n' "$CMD" | mask)
FLAT=$(printf '%s' "$MASKED" | tr '\n' ' ')

REASON="This would close or change a bd human gate, which records the user's own sign-off. Do not hand it over or retry another way; tell the user the gate is waiting on them."

# Candidate IDs: positional args of gate resolve and close/delete, update with
# --claim/--status, and every ID in a batch (its commands may arrive in a heredoc).
IDS=$(
  printf '%s' "$FLAT" | grep -oE "${SEG}gate[[:space:]]+resolve([[:space:]]+[^;&|[:space:]]+)*" |
    grep -oE "$ID_RE"
  printf '%s' "$FLAT" | grep -oE "${SEG}(close|delete)([[:space:]]+[^;&|[:space:]]+)*" |
    grep -oE "$ID_RE"
  printf '%s' "$FLAT" | grep -oE "${SEG}update([[:space:]]+[^;&|[:space:]]+)*" |
    grep -E -- '--(claim|status)' | grep -oE "$ID_RE"
  printf '%s' "$FLAT" | grep -qE "${SEG}batch" && printf '%s' "$MASKED" | grep -oE "$ID_RE"
)
IDS=$(printf '%s\n' "$IDS" | grep -vE '^(bd|BEADS_DIR)$' | sort -u)
[ -n "$IDS" ] || exit 0

# shellcheck disable=SC2086
GATES=$(cd "$CWD" 2>/dev/null && bd show $IDS --json 2>/dev/null |
  jq -r '(if type == "array" then .[] else . end)
    | select(.issue_type == "gate" and (.await_type // "human") == "human") | .id' 2>/dev/null)
[ -n "$GATES" ] && deny "$REASON ($(printf '%s' "$GATES" | tr '\n' ' '))"

exit 0
