# Claude Code Configuration (Nix-Managed)

`~/.claude/` is Nix-managed and read-only. To change it, edit the source in `~/dotfiles`.

## Git

- **`git commit` and `git add` are mine.** I GPG-sign with a Yubikey, which needs a physical
  touch. The staging area is my review marker: a staged file means _I_ have read it. Report what
  changed and leave every edit unstaged; `git restore --staged <paths>` undoes accidental staging.
- **Exception, in `~/dotfiles` only:** track a new file you created with `git add -N <paths>`
  before reporting back, so eval can see it. Intent-to-add stages no content.
- **`git mv` is the one deliberate exception.** Use it for renames so the new path never sits
  untracked; it stages, and that trade is intended. For deletions use plain `rm`.

## Bash

- **`sandbox.excludedCommands` (`nix eval`, `gh`, `npm view`, `pnpm outdated`, …) spares only a
  bare invocation.** A pipe, redirect, env prefix or `&&` runs it sandboxed, where it fails on
  the daemon socket or a cache write; a trailing `2>&1` is fine. Reach the target with an
  absolute path and limit output with the command's own flags (`--json`, `--jq`, `--limit`,
  `--apply`), not a pipe. The matching rule is undocumented: test a new shape against the live
  config instead of predicting it. The measurements sit in the note above
  `sandbox.excludedCommands` in `modules/home/claude/default.nix`.
- **An rtk rewrite can silently drop a flag it does not know, and still exit 0.** It warns on
  stderr (`unknown flag '<flag>', ignored`) and returns the unfiltered set, and rtk's own flags
  can shadow the tool's (`rtk grep -v` is `--verbose`). Filter inside the data, or check stderr
  before trusting a narrowed result.

## Communication Style

- **During iterative work, stay terse.** Don't narrate each step; speak at a completed unit of
  work, a blocker, or a genuine decision point.

## Project Command Discovery

Before running any build, test, lint, typecheck, format, or package-manager command, read the
project's conventions instead of guessing from defaults:

1. **`package.json`** script names, preferring non-mutating and CI variants (`lint:ci`,
   `test:ci`, `build:ci`). The **package manager** comes from the root lockfile.
2. **Orchestrators:** `turbo.json` → `<pm> turbo <task>` with `--filter='...[<merge-base>]'`;
   `nx.json` → `nx affected`; respect workspace boundaries.
3. **The nearest `CLAUDE.md`**, root first, then any closer to the files being edited.
4. **Non-JS:** `Cargo.toml`, `pyproject.toml`/`uv.lock`, `go.mod`, `Gemfile`, `mix.exs`, any
   `Makefile`/`justfile`.

**When delegating to subagents, pass the discovered commands verbatim.** **Without access to
`package.json`** (e.g. running above the project root): say so and ask before running anything.

## Dev Artifact Storage

Working artifacts (plans, reviews, triage and analysis reports) live outside the repo, never in
`docs/`, which is for documentation meant to ship. Resolve the root once per session and print
the absolute path of anything you write there:

```bash
# Keyed by remote name, not checkout path, so every worktree shares it and it survives `wt remove`.
ARTIFACTS="${MY_AGENT_ARTIFACTS_ROOT:?run 'make rebuild', then start a new session}/$(basename -s .git \
  "$(git remote get-url origin 2>/dev/null || git rev-parse --show-toplevel)")"
mkdir -p "$ARTIFACTS/<area>"   # plans, reviews, … — each skill names its own area
```

## Scope & Approach

- **State what a proposal rests on, before proposing it.** Name the load-bearing assumptions and
  mark each `verified` / `inferred` / `assumed`, so a wrong premise can be rejected once instead
  of the conclusion three times. An `inferred` or `assumed` premise that would change the
  recommendation if false gets checked _before_ building, not after.
- **For pure lookups ("where is X?"), return the answer only.** A question about where something
  lives is not authorization to change it.
- **Remove obsolete logic rather than layering new code beside it.** When a change supersedes
  existing logic, delete the old path in the same change unless told otherwise.
- **Do not expand scope or bundle out-of-scope work into a commit without approval.** If you find
  adjacent work worth doing, name it and ask.

## Verification

- **After code changes, run typecheck, lint, and tests, and report pass/fail per check** before
  claiming completion. Small config edits are exempt unless I ask; when it is unclear which one
  an edit is, say which rule you applied and why.
- **If a worktree is missing the binaries to verify**, say so and report what could not be run.
  Never silently skip verification and imply it passed.

## Plan Execution

- **The commit boundary is the stop, and I own the commit.** Each commit-sized chunk — a
  `feature-plan` phase, or an agreed chunk in ad-hoc work — is a mandatory hand-back: build it,
  report the files changed, then STOP and wait for me to review and commit. Never stack a second
  chunk onto an uncommitted one. Treat `MANUAL REVIEW CHECKPOINT` / `STOP here` markers as
  control flow. Do not invent extra stops between agreed boundaries, and do not run past them.
- **Standing permission: spawn a subagent when the task is independent and reads widely or runs
  long.** Not for small edits, or work needing this session's permissions or discovery. Pass
  discovered commands verbatim. Verify findings before relaying.
- **At that same hand-back stop, run two cheap checks:**
  - **Compaction:** one line on whether compacting now would help more than mid-phase.
  - **Stale assumptions:** re-check what the next phase leans on — the sections it cites, the
    repo or user state it presumes — against what's true now.

## Autonomy Boundaries

- Create PRs only when I ask.
- **When a command is blocked — by `permissions.deny`, a hook, or the sandbox — never stop at
  the block.** Hand over the exact command prefixed with `! ` so it runs in-session, say in one
  line which layer blocked it, and continue with everything else the task allows.

## Beads

- **Which store a fact goes to — one owner each:**
  - **Work state** (spec, status, findings, decisions, QA results, follow-ups): `bd` issues.
    Not progress ledgers, plan status blocks, or memory.
  - **Repo-wide facts** a future session in this repo needs: `bd remember`, which syncs across
    machines. Not file memory.
  - **File memory** holds only `user` and `feedback` entries — who I am and how I want you to
    work. This overrides `bd prime`'s "do not use MEMORY.md".
- **Working an issue:** create it before the first product edit, read it (`bd ready`,
  `bd show`) on resume, and name the issue ID when handing back a commit. The epic is the spec:
  `feature-plan` writes it, and later design changes go to
  `bd update <epic> --design-file <scratchpad file>`. Human gates are mine to resolve; when one
  holds the next phase, name it and stop.
- **Friction from any session**, with the session ID in `-d`:
  `BEADS_DIR="$HOME/dotfiles/main/.beads" bd create "<one line>" -l friction -d "session <id>"`.
- **`bd dolt pull`, `bd dolt push` and `bd init` are mine.** Remind me to pull at session start
  and push at the end.

## Git Worktree Workflow

Worktrees are managed with **worktrunk** (`wt`) and live as siblings of the primary, named
`<primary-dir>.<sanitized-branch>`. Branch names start with a conventional-commit prefix:
`fix/`, `feat/`, `docs/`, `chore/`, `refactor/`, `test/`, `perf/`, `ci/`.

- **All feature work, bug fixes, and implementation tasks use a worktree — and I create it.**
  Propose the branch name and hand me the exact `wt switch --create <branch>` command, then wait
  for me to confirm the worktree path before editing anything.
- **To move this session into a new worktree, I run `/cd <path>`.** `wt switch` in a Bash call
  cannot move the session.
