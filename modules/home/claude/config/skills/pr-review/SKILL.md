---
name: pr-review
description: Use when reviewing a GitHub pull request or a diff with multiple specialized review agents and you want every finding verified against the actual code before it is reported. Triggers on "review this PR", "kick off a PR review", pre-merge review requests — and equally on re-review requests once a PR has been reviewed before: "the PR has been updated", "there are new pushes", "review the changes against your previous concerns", "which of your findings are fixed".
---

# PR Review (grounded)

## Overview

Runs the `pr-review-toolkit:review-pr` plugin as the base engine, then adds a mandatory **code-grounding gate** and a fixed output/behavior contract. Core principle: **subagent findings are leads, not conclusions — nothing reaches the summary until it is tied to a real line of code.**

**REQUIRED BASE:** Use `pr-review-toolkit:review-pr` to determine applicable aspects and dispatch the specialized agents (code, tests, errors, types, comments). This skill layers on top of it — it does not replace it. If that plugin is unavailable, dispatch the equivalent review agents directly, then still apply the gate and contract below.

## Workflow

0. **Check for a prior review of this PR** in `$ARTIFACTS/reviews/` (the filename carries `pr<n>`). If one exists, take the re-review path below instead — the question is no longer "what is wrong with this PR."
1. **Fetch the PR/diff, and record the head SHA.** `gh pr view <n>` for metadata, `gh pr diff <n>` for the change. Save the diff to a temp file so agents can read the PR's actual changes (not the working tree). Record the SHA — it is what the next pass diffs from:

   ```bash
   HEAD_SHA=$(gh pr view <n> --json headRefOid -q .headRefOid)
   ```

   Read files at the PR head with `gh api -H "Accept: application/vnd.github.raw" "repos/<owner>/<repo>/contents/<path>?ref=$HEAD_SHA"`, not `git fetch` — a fetch can need interactive auth the run cannot supply, and the `gh` read works either way.

2. **Run the base.** Invoke `pr-review-toolkit:review-pr`. Dispatch the applicable agents **in parallel** against the saved diff. Tell each agent explicitly: review the diff, and read repo files only for context on unchanged helpers.
3. **Ground every finding in code (gate — BEFORE aggregating).** See below. Do not summarize a finding you have not personally verified.
4. **Aggregate** using the output contract below, naming the SHA reviewed. **Re-read the head before you report** — not only when it moved mid-run — and give the check status at that SHA. A review that silently describes a superseded diff is worse than no review.
5. **Write the review to a file** at `$ARTIFACTS/reviews/YYYY-MM-DD-pr<n>-<slug>-review.md`, with `Reviewed at <HEAD_SHA>` in its header, and print the absolute path. Do this as part of the run, not on request — the file is what the second pass reads. A review that exists only in chat scrollback cannot be diffed against later, which forces the whole re-review to be driven by hand.

   **Put the re-review contract in the file's own header**, one line, immediately after the SHA:

   > _Re-reviews update this file in place — refresh the SHA, mark resolved items, append new findings. Never renumber, never start a new file._

   **End the file with a `## Rulings` section**, empty until someone rules. When the user or the author decides a finding between passes ("accept 4", "defer 7 to ID-1234", "drop 2, the flag ships first"), write it there immediately, one line each: `<#> — <status> — <reason or ticket> (<date>, <who ruled>)`. Use only the re-review statuses below. "Dropped", "no action", "won't fix" and "product answered" are **Accepted** with that reason, and moved-to-a-ticket is **Deferred**. A ruling that lives only in chat is lost to the next pass, which then re-verifies a finding someone already closed. The review file is the record, not a bd issue: each engineer runs these reviews on their own.

## Re-review — when a prior review file exists

The common case, and the one this workflow used to leave to the user: the review lands, the author pushes fixes, and what is wanted is **which flagged items are now resolved** — not another cold pass.

1. Read the prior file, its recorded SHA, and its `## Rulings`. A finding ruled Accepted or Deferred is carried forward with its ruling and not re-verified.
2. Isolate what moved between that SHA and the current head. Everything before it has already been reviewed.
3. **Report every prior finding** as one of:
   - **Fixed** — quote the line that resolves it. The grounding gate applies here too: an author saying it is fixed, or a commit message claiming it, is not evidence.
   - **Still present** — quote the line, unchanged.
   - **Superseded** — the code it described no longer exists in that form; say what replaced it.
   - **Accepted** — will not be fixed, with the reason (the user's or the author's). Terminal: do not re-verify it on later passes.
   - **Deferred** — moved to a ticket; give the pointer. Terminal on this PR.
4. Review the new commits for **regressions they introduce at 🟡 or above**, numbering them after the existing ones. 🟢 on fix lines does not open a new round.
5. Update the file in place — refresh the SHA, mark resolved items, append new ones. **Never renumber, and never start a fresh file.** Item numbers are how the user refers to findings across sessions ("fix items 2 and 3"), so they have to survive the second pass.
6. **Keep resolved items in their own section, ahead of the open ones.** A second pass is a status report, and what got fixed is the answer to the question that was asked. Ordering is in the output contract.

## The code-grounding gate

Agents overstate severity, misremember how a helper behaves, and assert root causes without opening the file. Verify each finding yourself:

- **Changed files → verify against the diff hunk.** Quote the exact `+`/`-` line. If the working tree is not on the PR branch (normal when reviewing someone else's PR), the working-tree copy does NOT reflect the PR — use `gh pr diff`.
- **Claims resting on unchanged code → read that file directly.** Logging/error-tracking wiring, a helper's return shape, a schema/type, framework validation behavior (e.g. does the event framework validate at emit?), an enum's allowed values. Never trust an agent's characterization of code it only described.
- **Establish the change's production exposure before grading severity, and state it in the header.** Live, behind a flag that is off, dark-launched, or reachable only by an internal cohort decides what is a blocker and what is pre-launch cleanup. Verify it in the repo — flag defaults, rollout gates, and whether a server-side path bypasses a client flag — rather than assuming either way.
- **Drop or mark what you can't ground.** Anything not tied to a specific line is dropped or explicitly labeled unverified/hypothesis.
- **Correct the agent — and your own relayed claims.** Fix severity to match what is literally present. Separate **live bugs** (a real caller can trigger today) from **defensive/hardening** suggestions (no current caller can, but the boundary is loose). If grounding shows the framing was wrong even after you wrote it up, restate it precisely.

## Output contract

The full table is the review file (step 5). **Chat gets a rendering of it, and the rendering is where this contract is most often lost** — it is the surface the next request comes from.

- **Severity is what it asks for.** 🔴 blocks merge; 🟡 asks for a change in this PR; 🟢 is optional. A defensive/hardening finding with no live caller is 🟢 unless you name the caller that reaches it.
- **One consolidated findings table**, columns `# | Severity | Item | Location | Detail`. **A first pass sorts by descending severity** (🔴 Blocker → 🟡 Worth fixing → 🟢 Minor); **a re-review sorts by ascending item number** — once a pass has landed the numbers are how findings get referred to, so a severity sort scatters them, and a "highest first" heading on a second pass is the tell that it happened. Consolidate for information density but leave enough detail to act on.
- **Every finding carries `file:line` in `Location` — in chat as well as in the file.** A bare filename is not a location. Collapsing a range of 🟢 rows into one line is fine; **never collapse a 🔴, and never drop `Detail` from the chat rendering.**
- Follow the table with a short **"Verified sound (no action)"** line naming what was checked and cleared.
- Note which findings are **code-verified** vs. which rest on **operational config / environment you cannot see from the repo** (deploy env vars, infra) — attribute those rather than asserting them.
- Never label a finding **Critical/Blocker** unless the quoted line is itself what makes it one. If the severity depends on a deploy or release fact the repo does not state (publish source, rollout, infra) — recalled or inferred — it is 🟡 "confirm", with that premise named.
- **When findings are going to the PR author, render the paste-ready comment in chat inside a fenced block.** That is the deliverable — a printed path is not something that can be pasted. The same columns, `Severity` included, limited to 🔴 and 🟡 by default — name the 🟢 items left out in the map line, and include them only if asked — **ranked most-important-first and numbered 1..n**, with a one-line map back to the review's numbers at the bottom; the renumbering applies to the comment only, and the review file's numbers never change. Every row carries `file:line` and enough context for a reader who has not seen the review. A prose write-up is too long to post — the table is the postable form. Write it to its own file only if asked: a second `pr<n>` artifact is one more thing step 0 has to disambiguate.

## Behavior

- **Never post to GitHub** (comments, reviews, approvals). Surface everything in chat.
- **Surface decisions and forks as plain chat text**, not a modal picker.
