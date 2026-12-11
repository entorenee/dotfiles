---
description: Beads trial only — move a beads branch's plan into bd before the first edit, so every beads branch starts the same way and its spec syncs. Retire at the trial decision (2026-12-16).
argument-hint: [plan path — optional if the branch has exactly one plan]
---

# /beads-kickoff

Start a beads branch from its plan. Trial scaffolding: it defines how the beads arm begins,
so it runs the same steps on every beads branch and nothing else. After it, the epic is the
spec; no plan file remains on disk, because artifact files stay on one machine and bd syncs.

## 1. Confirm the arm — stop if it is not beads

Resolve the repo (`basename -s .git` of `git remote get-url origin`) and the branch
(`git symbolic-ref --short HEAD`).

- Repo is `dotfiles`: continue. It is always beads and has no arms row.
- Otherwise find this branch's row in `$MY_AGENT_ARTIFACTS_ROOT/dotfiles/beads-trial/arms.tsv`.
  Row says `beads`: continue.
- Anything else — `control`, no row, detached HEAD: **stop** and say which. Running this on a
  control branch contaminates the arm the trial compares against. Never add or change a row
  here; arms are set at `wt switch --create`.

## 2. Find the plan

Use `$ARGUMENTS` if given. Otherwise look in `$ARTIFACTS/plans/` (resolved per the global
`CLAUDE.md`) for the plan that names this branch or its ticket ID. One match: use it, plus its
`-qa.md` if one exists. None or several: list what you found and ask — do not guess.

## 3. Check for existing beads state

`bd search "<plan title>"` and `bd list --all --desc-contains "<ticket ID>"`. If an epic for this plan already exists,
report it, `bd update <epic> --claim` if it is unclaimed, and stop: this is a resume, so read
it with `bd show` instead.

## 4. Move the plan into bd — before any product edit

Pass every long field as `"$(cat <file>)"`, copying the section into the session scratchpad
first. Long inline text gets refused.

- One epic, titled from the plan:
  - `-d`: a short summary, the ticket ID, and the branch.
  - `--design`: the plan's Design half verbatim (everything above the Implementation phases).
  - `--acceptance`: the `-qa.md` checklist verbatim, if there is one.
- One child per phase (`--parent=<epic>`), titled from the phase heading, with the phase's
  steps, commit boundary and QA items in `-d`.
- `bd dep add` so each phase depends on the one before it.
- `bd update <epic> --claim`. An unclaimed epic stays in `bd ready` while its worktree exists.

Then compare each stored field with its source, byte for byte. Comparing lengths does not
work: `wc -c` counts bytes and jq counts characters, so any em dash reads as a mismatch.

```bash
cmp <(printf '%s' "$(cat <source>)") \
    <(printf '%s' "$(bd show <epic> --json | jq -r '(.[0] // .).design')")
```

Use `.acceptance_criteria` against the `-qa.md`. If both match, delete the plan and the `-qa.md`
file with a flagless `rm`. If either differs, keep both files and report it.

## 5. Hand back

Print the epic ID, the phase issue IDs in order, the deleted paths, and `bd ready`. Then state
the working rules for the rest of the branch:

- The epic is the spec. A design change replaces `--design` from a scratchpad file; no plan
  file comes back.
- Progress, decisions, deviations and QA results go in `bd update --append-notes`; finished
  phases get `bd close`. None of it goes in memory.
- `bd update <phase> --claim` when starting a phase.
- Phase boundaries are still commit stops; name the issue ID when handing back.

Stop there. Do not start the first phase.
