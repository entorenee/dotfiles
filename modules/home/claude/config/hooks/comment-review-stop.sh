#!/usr/bin/env bash
# comment-review-stop.sh — Stop hook. When the uncommitted diff adds more than
# THRESHOLD full-line comments, block the stop once and ask for a comment-review
# pass. Each evaluation appends a JSONL line so the hook can be judged.
# `--selftest` asserts the decisions.

set -uo pipefail

command -v jq &>/dev/null || exit 0

if [ -n "${1:-}" ] && [ "$1" != --selftest ]; then
  echo "unknown argument: $1 (the only flag is --selftest)" >&2
  exit 2
fi

THRESHOLD=10

# Full-line comments only; a trailing comment after code is not counted.
# Extensionless files are treated as scripts (e.g. .githooks/pre-commit).
CLASSIFY='
function kind(f,  base) {
  base = f; sub(/.*\//, "", base)
  if (base ~ /\.(md|json|lock|txt)$/) return ""
  if (base ~ /\.(sh|bash|zsh|nix|py|toml|ya?ml|rb|cfg|conf|mk)$/ || base == "Makefile") return "hash"
  if (base ~ /\.(jsx?|tsx?|mjs|cjs|go|rs|c|h|cpp|java|kt|swift|jsonc)$/) return "slash"
  if (base ~ /\.(lua|sql|hs)$/) return "dash"
  if (base ~ /\./) return ""
  return "hash"
}
{
  i = index($0, "\t"); f = substr($0, 1, i - 1); l = substr($0, i + 1); k = kind(f)
  if ((k == "hash"  && l ~ /^[[:space:]]*#([^!]|$)/) ||
      (k == "slash" && l ~ /^[[:space:]]*(\/\/|\/\*|\*)/) ||
      (k == "dash"  && l ~ /^[[:space:]]*--/)) n[f]++
}
END { for (f in n) print n[f], f }'

# Prints "<count> <file>" per file with added comment lines, uncommitted vs HEAD
# plus untracked files.
count_added() {
  local root="$1" f
  {
    git -C "$root" diff HEAD --unified=0 --no-color --no-ext-diff 2>/dev/null |
      awk '/^\+\+\+ b\//{f=substr($0,7); next} /^\+\+\+ /{f=""; next}
           /^\+/ && f!="" {print f "\t" substr($0,2)}'
    git -C "$root" ls-files --others --exclude-standard -z 2>/dev/null |
      while IFS= read -r -d '' f; do
        [ -f "$root/$f" ] || continue
        # Binary files would print garbage lines; grep -I skips them.
        grep -Iq . "$root/$f" 2>/dev/null || continue
        awk -v f="$f" '{print f "\t" $0}' "$root/$f"
      done
  } | awk "$CLASSIFY"
}

log_dir() {
  printf '%s' "${MY_AGENT_ARTIFACTS_ROOT:-${XDG_DATA_HOME:-$HOME/.local/share}/agents/artifacts}/hooks"
}

if [ "${1:-}" = --selftest ]; then
  SELF=$(cd "$(dirname "$0")" && pwd)/$(basename "$0")
  TMP=""
  for base in "${TMPDIR:-}" /tmp /private/tmp; do
    [ -n "$base" ] && [ -d "$base" ] || continue
    TMP=$(mktemp -d "$base/comment-stop-XXXXXX" 2>/dev/null) && break
  done
  [ -n "$TMP" ] || {
    echo "selftest: no writable temp directory" >&2
    exit 1
  }
  trap 'rm -rf "$TMP"' EXIT
  R="$TMP/repo"
  mkdir -p "$R"
  git -C "$R" init -q
  git -C "$R" config core.excludesFile /dev/null
  printf '# old comment\necho hi\n' >"$R/a.sh"
  git -C "$R" add -A
  # Throwaway repo: a HEAD is needed for `git diff HEAD`, and gpgsign is off
  # because the global signing key needs a physical touch.
  git -C "$R" -c user.email=t@t -c user.name=t -c commit.gpgsign=false \
    commit -qm base 2>/dev/null || {
    echo "selftest setup failed: no baseline commit" >&2
    exit 1
  }

  pass=0
  fail=0
  run() {
    jq -n --arg c "$R" --arg s "$2" --argjson a "$1" \
      '{session_id:$s, cwd:$c, stop_hook_active:$a, hook_event_name:"Stop"}' |
      MY_AGENT_ARTIFACTS_ROOT="$TMP/artifacts" bash "$SELF" 2>/dev/null
  }
  check() {
    local desc="$1" expect="$2" out="$3" got
    got=$(printf '%s' "$out" | jq -r '.decision // empty' 2>/dev/null)
    [ -n "$got" ] || got=allow
    if [ "$got" = "$expect" ]; then
      pass=$((pass + 1))
      printf '  ok    %s\n' "$desc"
    else
      fail=$((fail + 1))
      printf '  FAIL  %s (expected %s, got %s)\n' "$desc" "$expect" "$got"
    fi
  }
  comments() { for i in $(seq 1 "$1"); do printf '# c%s\n' "$i"; done; }
  LOG="$TMP/artifacts/hooks/comment-review-stop.jsonl"

  check "clean tree" allow "$(run false s1)"
  comments 4 >>"$R/a.sh"
  check "4 added comments stays under" allow "$(run false s1)"
  comments 8 >"$R/new.sh"
  check "4 tracked + 8 untracked blocks" block "$(run false s1)"
  check "follow-up stop never blocks" allow "$(run true s1)"
  check "same count after review does not re-fire" allow "$(run false s1)"
  comments 11 >"$R/more.nix"
  check "growth past threshold since review fires again" block "$(run false s1)"
  check "another session has no baseline" block "$(run false s2)"
  seq 1 30 | sed 's/^/x /' >"$R/notes.md"
  printf '#!/bin/sh\necho\n' >"$R/hook"
  rm "$R/more.nix"
  run true s1 >/dev/null
  check "markdown and shebangs are not comments" allow "$(run false s1)"
  printf '  %s log lines, last: %s\n' "$(wc -l <"$LOG" | tr -d ' ')" "$(tail -1 "$LOG")"
  jq -e . "$LOG" >/dev/null 2>&1 && pass=$((pass + 1)) && echo "  ok    log is valid JSONL" ||
    { fail=$((fail + 1)) && echo "  FAIL  log is not valid JSONL"; }

  printf '\n%s passed, %s failed\n' "$pass" "$fail"
  [ "$fail" -eq 0 ] || exit 1
  exit 0
fi

INPUT=$(cat)
CWD=$(printf '%s' "$INPUT" | jq -r '.cwd // empty')
SESSION=$(printf '%s' "$INPUT" | jq -r '.session_id // empty')
ACTIVE=$(printf '%s' "$INPUT" | jq -r '.stop_hook_active // false')
[ -n "$CWD" ] || exit 0
ROOT=$(git -C "$CWD" rev-parse --show-toplevel 2>/dev/null) || exit 0

PER_FILE=$(count_added "$ROOT")
COUNT=$(printf '%s\n' "$PER_FILE" | awk '{s += $1} END {print s + 0}')

LOG_DIR=$(log_dir)
LOG="$LOG_DIR/comment-review-stop.jsonl"
mkdir -p "$LOG_DIR" 2>/dev/null

# The count after the last review in this session and repo. Comments that
# survived a review are not re-reviewed; only growth past them fires.
BASE=$(jq -r --arg s "$SESSION" --arg r "$ROOT" \
  'select(.session == $s and .repo == $r and .followup) | .count' "$LOG" 2>/dev/null | tail -1)
BASE=${BASE:-0}

FIRED=false
[ "$ACTIVE" != true ] && [ $((COUNT - BASE)) -gt "$THRESHOLD" ] && FIRED=true

jq -cn --arg ts "$(date -u +%Y-%m-%dT%H:%M:%SZ)" --arg s "$SESSION" --arg r "$ROOT" \
  --argjson c "$COUNT" --argjson b "$BASE" --argjson f "$FIRED" --argjson fu "$ACTIVE" \
  '{ts:$ts, session:$s, repo:$r, count:$c, baseline:$b, fired:$f, followup:$fu}' \
  >>"$LOG" 2>/dev/null

[ "$FIRED" = true ] || exit 0

FILES=$(printf '%s\n' "$PER_FILE" | awk '{printf "%s%s (%s)", sep, $2, $1; sep=", "}')
jq -n --arg r "The uncommitted changes in $ROOT add $COUNT comment lines ($FILES). Before handing back, run the comment-review skill in diff-scoped mode on the comments added in this diff (git diff HEAD plus untracked files), apply its cuts, then finish your reply. Pre-existing comments are out of scope." \
  '{decision: "block", reason: $r}'
exit 0
