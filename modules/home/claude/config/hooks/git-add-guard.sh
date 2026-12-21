#!/usr/bin/env bash
# git-add-guard.sh — Staging is the user's review marker, so `git add` is
# theirs. One exception: in the dotfiles repo, `git add -N <paths>` marks a new
# file intent-to-add, which makes it visible to flake eval while staging none
# of its content. A hook, not a deny glob: `permissions.deny` cannot be scoped
# to one repo, and deny would also beat any allow for the -N form.
# `--selftest` asserts the decisions.

if ! command -v jq &>/dev/null; then
  exit 0
fi

if [ -n "${1:-}" ] && [ "$1" != --selftest ]; then
  echo "unknown argument: $1 (the only flag is --selftest)" >&2
  exit 2
fi

DOTFILES_GIT="${DOTFILES_GIT:-$HOME/dotfiles/main/.git}"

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

# `git add` starting a segment, env prefixes allowed.
ADD_RE='(^|[;&|(])[[:space:]]*([A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*[[:space:]]+)*git[[:space:]]+add([[:space:]]|$)'
# `git add` behind global options (-C, -c, --git-dir, …), which this guard
# does not parse.
OPT_ADD_RE='(^|[;&|(])[[:space:]]*([A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*[[:space:]]+)*git[[:space:]]+-[^;&|]*[[:space:]]add([[:space:]]|$)'

STAGE_REASON="git add is the user's: a staged file marks work they have reviewed. Leave the edit unstaged and report it; hand over \`! git add <path>\` if staging is needed. The one exception is \`git add -N <explicit paths>\`, run bare from the dotfiles repo, for a new file eval must see."

# Decide for a masked, single-line command, with $2 the session cwd.
decide() {
  local cmd="$1" cwd="$2" common seg tok intent paths
  printf '%s' "$cmd" | grep -qE "$OPT_ADD_RE" && deny "$STAGE_REASON"
  printf '%s' "$cmd" | grep -qE "$ADD_RE" || return 0

  common=$(git -C "$cwd" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)
  [ "$common" = "$DOTFILES_GIT" ] || deny "$STAGE_REASON"
  # The repo check reads the session cwd, which a `cd` in the command would bypass.
  printf '%s' "$cmd" | grep -qE '(^|[;&|(])[[:space:]]*(cd|pushd)[[:space:]]' && deny "$STAGE_REASON"

  while IFS= read -r seg; do
    intent=0
    paths=0
    set -f
    # shellcheck disable=SC2086 # split the segment into words on purpose
    set -- $seg
    set +f
    while [ "$#" -gt 0 ] && [ "$1" != add ]; do shift; done
    shift
    for tok in "$@"; do
      case "$tok" in
      -N | --intent-to-add) intent=1 ;;
      --) ;;
      -* | . | ./ | :* | *'*'* | *'?'* | *Q*) deny "$STAGE_REASON" ;;
      *) paths=$((paths + 1)) ;;
      esac
    done
    [ "$intent" -eq 1 ] && [ "$paths" -gt 0 ] || deny "$STAGE_REASON"
  done < <(printf '%s' "$cmd" | grep -oE "${ADD_RE}[^;&|)]*")
}

# Probes are literal command text, never expanded.
# shellcheck disable=SC2016
if [ "${1:-}" = --selftest ]; then
  SELF=$(cd "$(dirname "$0")" && pwd)/$(basename "$0")
  T=$(mktemp -d)
  trap 'rm -r "$T"' EXIT
  git init -q "$T/dot" && git init -q "$T/other"

  pass=0
  fail=0
  check() {
    local desc="$1" expect="$2" cwd="$3" cmd="$4" out got
    out=$(jq -n --arg c "$cmd" --arg d "$cwd" '{tool_input:{command:$c},cwd:$d}' |
      DOTFILES_GIT="$T/dot/.git" bash "$SELF" 2>/dev/null)
    if [ -z "$out" ]; then got=allow; else
      got=$(printf '%s' "$out" | jq -r '.hookSpecificOutput.permissionDecision // "malformed"')
    fi
    if [ "$got" = "$expect" ]; then
      pass=$((pass + 1))
      printf '  ok    %s\n' "$desc"
    else
      fail=$((fail + 1))
      printf '  FAIL  %s (expected %s, got %s)\n' "$desc" "$expect" "$got"
    fi
  }

  echo "Intent-to-add in the dotfiles repo (allow):"
  check "short flag" allow "$T/dot" 'git add -N modules/home/x/default.nix'
  check "long flag, two paths" allow "$T/dot" 'git add --intent-to-add a.nix b/c.sh'
  check "with -- separator" allow "$T/dot" 'git add -N -- a.nix'
  check "then an eval" allow "$T/dot" 'git add -N a.nix && nix eval .#x'

  echo "Everything else that stages (deny):"
  check "plain add" deny "$T/dot" 'git add a.nix'
  check "intent-to-add of everything" deny "$T/dot" 'git add -N .'
  check "-A alongside -N" deny "$T/dot" 'git add -N -A'
  check "glob pathspec" deny "$T/dot" 'git add -N modules/*.nix'
  check "quoted path" deny "$T/dot" 'git add -N "a b.nix"'
  check "no paths" deny "$T/dot" 'git add -N'
  check "another repo" deny "$T/other" 'git add -N a.nix'
  check "cd elsewhere first" deny "$T/dot" 'cd /tmp && git add -N a.nix'
  check "git -C" deny "$T/dot" 'git -C /tmp add -N a.nix'
  check "second add stages" deny "$T/dot" 'git add -N a.nix; git add b.nix'
  check "behind an env prefix" deny "$T/dot" 'GIT_DIR=x git add a.nix'

  echo "Not git add (allow):"
  check "git status" allow "$T/other" 'git status'
  check "named in text" allow "$T/other" 'grep -rn "git add" modules/'
  check "git mv" allow "$T/other" 'git mv a b'

  printf '\n%s passed, %s failed\n' "$pass" "$fail"
  [ "$fail" -eq 0 ] || exit 1
  exit 0
fi

INPUT=$(cat)
CMD=$(echo "$INPUT" | jq -r '.tool_input.command // empty')
[ -z "$CMD" ] && exit 0
CWD=$(echo "$INPUT" | jq -r '.cwd // empty')

decide "$(printf '%s\n' "$CMD" | mask | tr '\n' ' ')" "${CWD:-$PWD}"
exit 0
