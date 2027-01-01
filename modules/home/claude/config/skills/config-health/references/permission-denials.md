# Permission Denials

How to turn recorded denials into findings. The Step 3 denial subagent reads all of it. Step 4
reads "Before proposing a rule" before proposing any `permissions.allow` entry.

## What the transcripts record

- **Every denial is recorded**, on a `user` entry's `.toolDenialKind`: `permission-rule`,
  `user-rejected`, `automode-blocked`, `automode-unavailable` or `interrupted`.
- **An approved prompt leaves no trace.** How often something prompted is always an inference
  from rule matching, never a count.
- **Never find denials by searching result text.** Hook denials use their own wording, so a
  text search misses them, and it matches transcripts that only quote a denial. Hook denials
  are exactly the ones that must never be allowlisted.

## Buckets and their remedies

`signals.sh --denials` assigns these buckets. Use them as printed; do not reclassify by hand.

- **`allowlist-gap`**: a candidate only. An explicit `permissions.deny` match lands here too, so
  check the deny list first, then "Before proposing a rule".
- **`hook-deny`**: the denial is the intervention. Never allowlist it.
- **`sandbox-deny`**: no allow rule can bypass it. Changing the boundary is a hardening decision,
  made in `modules/home/agents/boundary.nix` or `my.agents.workspaces`.
- **`user-rejected`**: not a permission problem. The next command in that session shows what
  satisfied the user.
- **`automode-blocked`**: the auto-mode check judged the action unsafe. Report the action; do not
  propose an allow rule to get around the check.
- **`automode-unavailable`**: the check gave no verdict, which says nothing about safety. Read the
  reason in the text. "A hook changed this call's input" points at a rewriting hook such as
  `rtk-rewrite.sh`, not at a missing rule.

## Find the segment that caused it

**A denial is recorded against the whole Bash call, so a command shape in the census did not
necessarily cause it.** In `rm -f x; rmdir y`, the deny rule on `rm -f` also counts against
`rmdir`. Before calling a shape a gap, print the full text behind it and name the segment that
tripped a rule or hook:

```bash
cd "$HOME/.claude/projects" && find . -name '*.jsonl' -print0 | xargs -0 cat 2>/dev/null \
  | jq -r --arg shape 'rmdir' 'select(.toolDenialKind != null)
      | select((.toolUseResult | tostring) | test($shape))
      | "\(.timestamp[0:10])\t\(.toolDenialKind)\t\((.toolUseResult | tostring)[0:400])"'
```

## Pair a denial with what replaced it

List the denials, then find the next `Bash` call in the same session. What was accepted instead
is better evidence than rule analysis:

```bash
cd "$HOME/.claude/projects" && find . -name '*.jsonl' -print0 | xargs -0 cat 2>/dev/null \
  | jq -r 'select(.toolDenialKind != null)
      | "\(.sessionId)\t\(.timestamp)\t\(.toolDenialKind)"'
```

## Before proposing a rule

**Check both halves of a Bash command.** The `rtk-rewrite.sh` hook runs each command through
`rtk rewrite`, and the exit code decides what the permission lists see:

- **`0`**: rewritten and allowed, bypassing both lists. A proposed allow rule is dead on arrival.
- **`3`**: rewritten but undecided, so the lists match the **rewritten** `rtk …` form.
  `Bash(rtk *)` already covers it, so a proposed allow rule is dead on arrival. A proposed deny
  rule must cover the `rtk …` form.
- **`1`**: passed through unchanged. Only this exit can be a real gap.
- **`2`**: passed through unchanged because a deny rule matched.

So check each segment against `permissions.allow` and `permissions.deny`, **and** run
`rtk rewrite "<cmd>"`. Either half alone has produced a wrong answer.

**"No matching rule" does not mean "prompts".** Built-in auto-allows are broader than the docs
list. Require a recorded denial, or run a harmless variant and see whether it prompts.

**Propose MCP allows by verb, not by tool.** Read tools share prefixes (`get_`, `list_`,
`search_`, `find_`, `whoami`), and so do write tools (`create_`, `delete_`, `edit_`, `update_`,
`add_`, `remove_`). Propose one glob per read prefix (`mcp__asana__get_*`); write tools stay
unmatched. When a server mixes verbs (Expo's `build_info` reads, `build_run` writes), glob the
read suffix instead (`*_info`, `*_list`, `*_logs`).
