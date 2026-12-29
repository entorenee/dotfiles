#!/usr/bin/env bash
#
# bd-timer-gates.sh — close expired bd timer gates at session start, so the
# issues they block reach `bd ready`. bd has no watcher: an expired timer gate
# stays open until something runs `bd gate check`.
#
# `--type=timer` never touches a human gate, which is the user's sign-off.
#
# Prints one line only when a gate resolved; silent without bd, outside a beads
# repo, or past the bound. Kept apart from beads-prime.sh so neither eats the
# other's time budget. Same LIMIT and plain-bash watchdog as beads-prime.sh;
# its header has the reasons.

set -uo pipefail

if [ -n "${1:-}" ] && [ "$1" != --selftest ]; then
  echo "unknown argument: $1 (the only flag is --selftest)" >&2
  exit 2
fi

LIMIT=3
# Overridable for the selftest's stub; nothing else sets it.
BD="${BD_TIMER_GATES_BD:-bd}"

if [ "${1:-}" = --selftest ]; then
  SELF=$(cd "$(dirname "$0")" && pwd)/$(basename "$0")
  TMP=""
  for base in "${TMPDIR:-}" /tmp /private/tmp; do
    [ -n "$base" ] && [ -d "$base" ] || continue
    TMP=$(mktemp -d "$base/bd-timer-gates-XXXXXX" 2>/dev/null) && break
  done
  [ -n "$TMP" ] || {
    echo "selftest: no writable temp directory" >&2
    exit 1
  }
  trap 'rm -r "$TMP"' EXIT

  mkdir -p "$TMP/bin" "$TMP/plain"
  cat >"$TMP/bin/bd" <<'STUB'
#!/usr/bin/env bash
case "$1" in
gate)
  [ "${STUB_RC:-0}" -eq 0 ] || exit "$STUB_RC"
  [ "$2 $3 $4" = "check --type=timer --json" ] || exit 9
  [ -n "${STUB_SLEEP:-}" ] && exec sleep "$STUB_SLEEP"
  # Real bd prints these text lines to stdout ahead of the JSON.
  printf '○ fx-1: pending - expires in 1h0m0s\n\n'
  printf 'Checked 2 gates: %s resolved, 0 escalated, 0 errors\n' "${STUB_RESOLVED:-0}"
  printf '{\n  "checked": 2,\n  "resolved": %s,\n  "schema_version": 1\n}\n' "${STUB_RESOLVED:-0}"
  ;;
esac
STUB
  chmod +x "$TMP/bin/bd"
  git init -q "$TMP/repo"

  pass=0 fail=0
  # $1 desc, $2 dir, $3 expected stdout ("" = silence), then env assignments.
  check() {
    local desc="$1" dir="$2" want="$3" out rc
    shift 3
    out=$(cd "$dir" && env BD_TIMER_GATES_BD="$TMP/bin/bd" "$@" \
      bash "$SELF" 2>/dev/null)
    rc=$?
    if [ "$out" = "$want" ] && [ "$rc" -eq 0 ]; then
      pass=$((pass + 1))
      printf '  ok    %s\n' "$desc"
    else
      fail=$((fail + 1))
      printf '  FAIL  %s (exit %s, expected "%s", got "%s")\n' "$desc" "$rc" "$want" "$out"
    fi
  }

  check "no-bd: silent" "$TMP/repo" "" BD_TIMER_GATES_BD=/nonexistent/bd
  check "not a git repo: silent" "$TMP/plain" ""
  check "no beads database: silent" "$TMP/repo" "" STUB_RC=1
  check "nothing expired: silent" "$TMP/repo" ""
  check "one expired: reported" "$TMP/repo" \
    "bd: 1 expired timer gate(s) closed; their issues are now in bd ready." STUB_RESOLVED=1

  start=$SECONDS
  check "timeout: silent" "$TMP/repo" "" STUB_SLEEP=10
  took=$((SECONDS - start))
  if [ "$took" -le $((LIMIT + 1)) ]; then
    pass=$((pass + 1))
    printf '  ok    %s\n' "timeout: returned within the bound + 1 s (${took} s)"
  else
    fail=$((fail + 1))
    printf '  FAIL  %s\n' "timeout: took ${took} s, bound is $((LIMIT + 1)) s"
  fi

  if bash "$SELF" --nonsense >/dev/null 2>&1; then
    fail=$((fail + 1))
    printf '  FAIL  %s\n' "an unknown flag is rejected"
  else
    pass=$((pass + 1))
    printf '  ok    %s\n' "an unknown flag is rejected"
  fi

  printf '\n%d passed, %d failed\n' "$pass" "$fail"
  [ "$fail" -eq 0 ]
  exit $?
fi

command -v "$BD" >/dev/null 2>&1 || exit 0
command -v jq >/dev/null 2>&1 || exit 0
git rev-parse --show-toplevel >/dev/null 2>&1 || exit 0

out=$(mktemp "${TMPDIR:-/tmp}/bd-timer-gates.XXXXXX" 2>/dev/null) || exit 0
trap 'rm -f "$out"' EXIT

# Exits non-zero where there is no beads database, so no separate probe.
"$BD" gate check --type=timer --json </dev/null >"$out" 2>/dev/null &
job=$!
(
  sleep "$LIMIT"
  kill -TERM "$job"
) </dev/null >/dev/null 2>&1 &
dog=$!

if wait "$job"; then
  kill "$dog" 2>/dev/null
  # Even with --json, bd prints text lines before the JSON object.
  n=$(sed -n '/^{/,$p' "$out" | jq -r '.resolved // 0' 2>/dev/null)
  if [ "${n:-0}" -gt 0 ] 2>/dev/null; then
    echo "bd: $n expired timer gate(s) closed; their issues are now in bd ready."
  fi
else
  kill "$dog" 2>/dev/null
fi
exit 0
