#!/usr/bin/env bash
# check-gates.sh <epic> — Verify the commit-boundary gates mol-feature-kickoff
# creates: the epic's tasks form one chain, and every task after the first is
# blocked by a human gate. Exit 0 when sound, 1 with one line per problem.
# `--selftest` runs the rules against fixtures, without a database.

set -uo pipefail

# Input: {"<task id>": [dep records from `bd dep list <id> --json`], ...}
RULES='
  . as $d | ($d | keys) as $ids
  | [ $ids[] | . as $id
      | { id: $id,
          sib: [ $d[$id][] | select(.dependency_type == "blocks" and (.id | IN($ids[]))) ],
          gate: [ $d[$id][] | select(.issue_type == "gate" and .await_type == "human") ] } ]
  | (map(select(.sib == [])) | map(.id)) as $roots
  | (if ($roots | length) != 1
       then ["expected exactly one first phase, found \($roots | length): \($roots | join(", "))"]
       else [] end)
    + [ .[] | select(.sib != [] and .gate == []) | "\(.id) has no human gate" ]
  | .[]'

if [ "${1:-}" = --selftest ]; then
  pass=0
  fail=0
  check() {
    local desc="$1" want="$2" fixture="$3" out
    out=$(printf '%s' "$fixture" | jq -r "$RULES" | tr '\n' '|')
    if [ "$out" = "$want" ]; then
      pass=$((pass + 1))
      printf '  ok    %s\n' "$desc"
    else
      fail=$((fail + 1))
      printf '  FAIL  %s (want "%s", got "%s")\n' "$desc" "$want" "$out"
    fi
  }
  blk() { printf '{"id":"%s","issue_type":"task","dependency_type":"blocks"}' "$1"; }
  gate='{"id":"g","issue_type":"gate","await_type":"human","dependency_type":"blocks"}'
  parent='{"id":"e","issue_type":"epic","dependency_type":"parent-child"}'

  check "gated chain is sound" "" \
    "{\"a\":[$parent],\"b\":[$parent,$(blk a),$gate],\"c\":[$(blk b),$gate]}"
  check "missing gate is named" "c has no human gate|" \
    "{\"a\":[],\"b\":[$(blk a),$gate],\"c\":[$(blk b)]}"
  check "two unchained tasks are reported" "expected exactly one first phase, found 2: a, b|" \
    "{\"a\":[],\"b\":[]}"
  check "a dep outside the epic does not chain" "expected exactly one first phase, found 2: a, b|" \
    "{\"a\":[],\"b\":[$(blk other)]}"
  check "a timer gate is not a human gate" "b has no human gate|" \
    "{\"a\":[],\"b\":[$(blk a),{\"id\":\"t\",\"issue_type\":\"gate\",\"await_type\":\"timer\"}]}"

  printf '\n%s passed, %s failed\n' "$pass" "$fail"
  [ "$fail" -eq 0 ] || exit 1
  exit 0
fi

EPIC="${1:?usage: check-gates.sh <epic-id> | --selftest}"

IDS=$(bd list --parent "$EPIC" --all --brief --json | jq -r '.[].id') || exit 2
[ -n "$IDS" ] || {
  echo "$EPIC has no child tasks"
  exit 1
}

# `bd dep list` with several IDs returns one flat array with no owner field, so
# each task is listed on its own.
DEPS='{}'
for id in $IDS; do
  DEPS=$(bd dep list "$id" --json | jq --arg id "$id" --argjson acc "$DEPS" '$acc + {($id): .}') || exit 2
done

PROBLEMS=$(printf '%s' "$DEPS" | jq -r "$RULES")
[ -z "$PROBLEMS" ] && {
  echo "ok: $(printf '%s\n' "$IDS" | wc -l | tr -d ' ') tasks, chained and gated"
  exit 0
}
printf '%s\n' "$PROBLEMS"
exit 1
