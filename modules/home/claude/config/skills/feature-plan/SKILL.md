---
name: feature-plan
description: Use when a feature is about to be built from a ticket and the work will span more than one sitting or more than one commit — pours the mol-feature-kickoff molecule, writes the design onto a bd epic, cross-examines its premises, stops at human gates for design sign-off and for the commit chunks, then creates one phase task per commit with a human gate on every commit boundary, plus a risk-ordered QA checklist. Use it especially when the implementation looks obvious, since that is when wrong assumptions get built on. Not for bug fixes — use investigate.
---

# Feature Plan

## Overview

**The molecule is the sequence; this skill is the judgement inside each step.** Pouring
`mol-feature-kickoff` (deployed to `~/.beads/formulas/` by `modules/home/beads`) creates
six steps: intake, design, premises, breakdown, materialize, close-out. Its two human gates
keep `breakdown` and `materialize` out of `bd ready` until the user closes them, so the
sign-off stops hold in bd rather than in prose. The molecule is burned at close-out. The epic
and its phase tasks are what last.

| Field / issue            | Holds                                                                         |
| ------------------------ | ----------------------------------------------------------------------------- |
| Epic `--design`          | **Design** — approach, alternatives, files, edge cases, out of scope          |
| Epic notes               | Premise findings, then the preamble and phase list approved at the chunk gate |
| Epic `--acceptance`      | The risk-ordered QA checklist, checked off during testing                     |
| One child task per phase | That phase's steps, verification commands, and checkpoint                     |
| One human gate per phase | Blocks phase N+1 until the user has reviewed and committed phase N            |

No plan file is written. Artifact files stay on one machine; bd syncs.

Everything else this skill needs is already loaded, so it is not restated here:

| Subject                                           | Lives in                                                                               |
| ------------------------------------------------- | -------------------------------------------------------------------------------------- |
| One commit per phase, and why (the Yubikey touch) | `CLAUDE.md` § Plan Execution                                                           |
| Build/test/lint command discovery                 | `CLAUDE.md` § Project Command Discovery                                                |
| Never staging or committing                       | `CLAUDE.md` § Git                                                                      |
| Gate enforcement                                  | `hooks/bd-gate-guard.sh` denies Claude closing, claiming or resolving a human gate     |
| Executing the phases once created                 | `superpowers:executing-plans`, or `superpowers:subagent-driven-development` in-session |

## When to Use

- New feature work from a ticket (Asana, GitHub issue, Linear, bd) that needs more than one commit
- A non-trivial refactor or architectural change that needs alignment before code
- Mid-flight: the design was revised and the phases need regenerating — see "Revising mid-flight"
- User asks: "write a design doc", "design this", "plan this feature", "write the plan"

## When NOT to Use

- One-off scripts, chore work, pure documentation → go straight to a PR
- The work is one file and one commit — a plan is ceremony
- A bug, test failure, or unexpected behavior → `investigate`

**Not having a design is not a reason to refuse.** This skill writes the design. When the
approach is already settled, keep the design short and say so — a thin design that names the
files and the out of scope is worth more than a padded one. Do not manufacture alternatives.

## Start: beads, resume, pour

1. **Confirm a beads database.** `bd list --limit 1` must exit 0. If it fails, **stop**: hand
   over `! bd init` (init is the user's to run) and do nothing else.
2. **Check for a kickoff in progress.** `bd mol current`, and
   `bd list --all --desc-contains "<ticket>"` for an existing epic. If a `mol-feature-kickoff`
   molecule is open for this ticket, resume it at its current step instead of pouring another.
   An existing epic with no molecule is adopted: pour with `--var epic=<id>`.
3. **Pour.** `bd mol pour mol-feature-kickoff --var ticket=<ref>` (add `--var epic=<id>` to
   adopt one). Note the molecule root ID it prints.
4. **Work each step in order:** `bd update <step> --claim`, do what its description and the
   matching section below say, then `bd close <step>`. `bd mol current <root>` shows where you
   are; it also lists open gates as `[ready]`. Those are the user's, not work for you.

**Gates belong to the user.** Never close, claim or resolve one, and never hand over
`! bd gate resolve` — a pre-typed sign-off turns review into a reflex. Name the gate ID and
what it signs off, then stop the turn. When the user says it is resolved, re-check with
`bd mol current <root>` before continuing.

## Before the design: brainstorm if the space is open, and open the register always

**If the solution space is genuinely open, invoke `superpowers:brainstorming` first** and
let "Alternatives considered" capture its output. Skip it when the ticket names the approach
or the codebase already has the pattern to mirror — then say which alternatives went
unexplored, rather than letting the section imply it was exhaustive.

**Open the register unconditionally.** Invoke `domain-register`; its rules attach to the
epic. The design's real risk is not a missing alternative, it is a product rule the
repository does not contain. A rule you cannot settle is a `blocked` rule that **stops the
design** — it holds the epic, and so every phase, out of `bd ready` — not a sentence hedged
in a paragraph, which proceeds by default and is never read again.

## Intake (step `intake`)

Create or adopt the epic as the step says, `bd update <epic> --claim` (an unclaimed epic stays
in `bd ready` while its worktree exists), then resolve:

1. **Ticket** — fetch it via the relevant MCP, `gh`, or `bd show`. If there is no reference, ask.
2. **Branch + base branch** — from `git status` / `git remote`. Goes in the design header.
3. **Existing patterns to mirror** — `grep` for features that already exist. The design's
   strongest move is "we already do X for Y, mirror that here."
4. **Project commands** — per `CLAUDE.md` § Project Command Discovery, resolved now, because
   the phases quote them. Exact commands into the phases, never "run the tests."

## Design (step `design`)

Write these sections, in this order, to a scratchpad file, then
`bd update <epic> --design-file <file>`. Skip one only if it genuinely does not apply.

```markdown
**Repo:** <repo name>
**Branch:** `<branch>` · **Base:** `<base>`
**Ticket:** <link or ID>
**Domain rules:** `bd dep list <epic> --direction up -t discovered-from`

> Self-contained. Whatever conversation produced this is not available in the session
> that executes it. If no brainstorm informed it, say so here rather than letting the
> alternatives section imply one did.

## Background

Two paragraphs max. The _structural facts that shape the work_ — not a retelling of the
ticket. Name an existing pattern in the codebase this should mirror, with a path, or state
explicitly that there isn't one.

## Approach

One paragraph: the chosen approach.

### Alternatives considered and rejected

- **<alternative>** — one-line reason for rejection.

### User flow (if user-facing)

Numbered, 4–8 steps, from the user's perspective.

## Files

**Exhaustive, not representative** — the phases draw their scope from it, and
implementation touching a file outside it means the design needs revising rather than
silently expanding.

| Path     | State    | Purpose      |
| -------- | -------- | ------------ |
| `path/a` | new      | What it does |
| `path/b` | modified | What changes |

No other files change.

## <Per-component design sections>

One subsection per row above. Interface boundaries — signatures, `interface`s, JSX shape —
never full implementations.

## <Lifecycle / contract section if applicable>

A snippet for any non-obvious lifecycle: setup, cleanup, subscription, ordering.

### Edge cases

One sentence describing the case, one on the handling. Cover at minimum: the flow ends
mid-way, the app is backgrounded, a network blip, the parent unmounts, state rolls back
during a transient.

### Why we are not handling <X> in v1

A deferred-but-tempting feature gets its own subsection with the cost/benefit. Distinct
from Out of scope: this is _tempting and refused_, that is _never in frame_.

## Domain assumptions

Lift the epic's `domain-rule` issues. Every `assumed` rule appears here. An open (`blocked`)
rule means the design is not ready for sign-off.

## Telemetry (if observability matters)

Event names and sample payloads.

## Out of scope

Explicit non-goals. If a reviewer could ask "why didn't you do X?", X belongs here or in
"Why we are not handling X in v1".

## Open questions to resolve at implementation time

Each carries a known fallback, so a wrong answer does not block execution. A question with
no fallback is a research request, not a design.

1. **<question>** — fallback if unclear.
```

## Premises (step `premises`)

1. **List** every load-bearing premise in the design and mark it `verified` / `inferred` /
   `assumed`. Code and tool-behavior claims cite `file:line` or a named probe; a negative claim
   names the search that was run.
2. **Dispatch the `premise-reviewer` agent** with the project root, the ticket text, the numbered
   premises, and the titles and states of the epic's domain rules. Send the premises bare: no
   marks, no evidence, no design. It is there to disagree, and your reasoning would anchor it.
3. **Check what comes back.** Open the cited line before relying on a refutation, and run the
   probes you can. Domain questions go through `domain-register`, never settled here.
4. **Record** each premise that was refuted, unsettled, or missing in the epic's notes with
   `--append-notes`, under `## Premise findings`, one line each:
   `<#> — <status> — <evidence, reason or ticket> — changed the design: yes/no`

   | Status        | Means                                                                     |
   | ------------- | ------------------------------------------------------------------------- |
   | Fixed         | The design was corrected with `--design-file`, or a probe settled it      |
   | Superseded    | The design no longer rests on this premise                                |
   | Accepted      | The design keeps it anyway, with the reason                               |
   | Deferred      | Moved to a ticket; give the ID                                            |
   | Still present | Undecided. **Do not ask for sign-off while any finding is in this state** |

Then print a 3–5 bullet summary — approach, files affected, key edge cases, any `assumed` rules —
followed by every Accepted and Deferred finding with its reason, since the user is signing those
off too. Name the `breakdown` gate, and stop the turn.

## Breakdown (step `breakdown`, behind the design gate)

### Phase sizing

**A phase is a vertical slice a reviewer would want as one commit — roughly 2–5 files.**
"New hook + its tests" is one phase. "Wiring into parent + safety effect + integration test"
is one. A medium feature lands in 3–5. At 8+ you are over-fragmenting; consolidate. A phase
touching six files for a single conceptual change is worse than two touching three each.

### What to write

Append the preamble and the phase list to the epic with `--append-notes`:

```markdown
## Implementation

**Goal:** one sentence.
**Tech stack:** relevant libraries, with versions where they matter.
**Commands:** the exact typecheck, lint and test commands from the manifest.

### Constraints

- One bullet per constraint, including project-specific gotchas.
- **Git:** never `git add` or `git commit`. Report changed files and wait for the user.
- **Deviation:** if a step cannot be built as written, or something not in this plan looks
  worth adding, stop and ask before building it. Building it and disclosing it afterwards
  is not asking.

### Phases

1. **<Phase title>** — files: `a`, `b` — the checkpoint reviews <what>.
2. ...
```

Write the QA checklist (template below) to the epic with
`bd update <epic> --acceptance "$(cat <file>)"`.

Then list the phases in chat — files touched, what each checkpoint reviews — and ask: _"These
are the N commits I'll build. I stop after each for you to review and commit. Confirm or
adjust the boundaries."_ Negotiate granularity here. **Resolve every stop/continue question
now, never at execution time.** Name the `materialize` gate and stop the turn.

## Materialize (step `materialize`, behind the chunks gate)

Create each phase task with `bd create --parent <epic> --type=task --body-file <file>`, the
file holding that phase's body:

````markdown
One paragraph: what this phase delivers.

### Task N.1: <title>

**Files:** Modify/Create `path` — drawn from the design's Files table.

**Step 1: <Action>** — detail, with snippets where they help. Test-first encouraged; the
phase as a whole must have tests.

**Step 2: Verify**

```bash
<exact command from Commands>
```

Expected: no new errors.

### Checkpoint

**Suggested commit message:** `<message>`

**What to test:**

1. <check>

**What could go wrong:**

- <risk, and how to recover>
````

Then the QA task, the gates, and `check-gates.sh` as the step describes. The gate titles name
the phase they wait on, so `bd gate list` reads as a list of what the user owes.

## Close-out (step `close-out`)

As the step describes. **Do not start phase 1.** Wait for "execute" or similar.

## Executing the phases

`bd ready` surfaces one phase at a time. For each: `bd update <phase> --claim`, build it,
verify it, then hand back with the issue ID and the phase's checkpoint — files changed,
suggested commit message, what to test, what could go wrong — and `bd close <phase>`. Stop.
The next phase stays out of `bd ready` until the user commits and resolves its gate. If
`bd ready` shows no phase while the epic has open tasks, a gate is waiting: name it and stop.

## Revising mid-flight

A design change goes to `bd update <epic> --design-file <file>`, never to a new plan file.
Re-run the premises step on the new or changed premises only.
If it changes the phases, propose the new list in chat and get it approved before touching
tasks. Then close or re-scope the open phase tasks, create new ones with their gates the
same way materialize does, and re-run `~/.claude/skills/feature-plan/check-gates.sh <epic>`.

## The QA checklist

Stored in the epic's `--acceptance`, so it can be checked off while testing without the
design shifting underneath it.

```markdown
# <Feature Title> — Manual QA Checklist

**Branch:** `<branch>` · **Epic:** <epic ID> · **Ticket:** <link>

The only honest test of <user-facing feature> is a real <device> with a real <account>.

## Pre-flight setup

- [ ] <Build / deploy step>
- [ ] <Test account ready>

## Highest-risk checks (do these first)

These have hedges specified in the design; if one fails, the fix path is already known.

### A. <Risk name>

<Why this is risky>

- [ ] <Repro step>
- [ ] **Pass** = <expected>
- [ ] **Fail** = <failure mode>

If fail: <fix path from the design>.

## Happy path

- [ ] <Step>

## Exit paths

- [ ] **<Exit>** — <repro> → <expected>

## Regression spot-checks

- [ ] <Adjacent feature not affected>

## Screenshots for the PR

- [ ] **Before, <platform>** — <what to capture>
- [ ] **After, <platform>** — <what to capture>

## Decision after QA

- [ ] **Ship as-is**
- [ ] **Fix-now small** — minor issues resolved in this PR
- [ ] **Fix-now structural** — a high-risk check failed, code change needed
- [ ] **Punt** — known issues documented as follow-ups and called out in the PR
```

QA findings — platform, checklist item, what happened, fix-now / follow-up / wontfix — and
anything that deviated from the design go to the QA task with `--append-notes`.

## Quality Bar

| Section            | Bar                                                                                                  |
| ------------------ | ---------------------------------------------------------------------------------------------------- |
| Background         | Names an existing pattern to mirror, or states there isn't one                                       |
| Alternatives       | Two or more, each with a one-line rejection reason — or an explicit note that the space was not open |
| Files              | Exhaustive. If implementation deviates, the design is revised, not quietly widened                   |
| Edge cases         | The five minimum cases above, each with its handling                                                 |
| Premises           | Every load-bearing claim marked and reviewed by `premise-reviewer`; no finding Still present         |
| Domain assumptions | Every `assumed` rule surfaced; no `blocked` rule outstanding                                         |
| Out of scope       | Explicit, and distinguished from "why not X in v1"                                                   |
| Open questions     | Each has a fallback                                                                                  |
| Phases             | 3–5 commits, each a vertical slice of ~2–5 files, each with What to test and What could go wrong     |
| Gates              | `check-gates.sh <epic>` exits 0                                                                      |
| QA                 | Risk-ordered, fix paths inline, decision matrix at the end                                           |

## Common Mistakes

- **Writing the design during implementation.** The point is locking scope before code. If implementation has started, this is a postmortem.
- **A Files table that "covers most files."** Either exhaustive or wrong.
- **Open questions with no fallback.** A plan punts cleanly; a research request blocks.
- **Touching a gate.** Closing, claiming or resolving one — or handing over the command to — signs off on the user's behalf. Name it and stop.
- **Working around a held step.** If `bd ready` withholds the next step, a gate is open. Doing that step's work anyway is the same as closing the gate.
- **Skipping the register and hedging the rule in prose instead.** Prose proceeds by default. That is the whole failure a `blocked` rule exists to catch.
- **QA with the happy path first.** Risk-order it. The checklist earns its keep when something breaks.
- **Treating QA as test cases for QE.** It is a checklist for the engineer to walk on real devices, plus a deviation log.
- **Letting the design become a narrative.** It is a reference. Any one section should be readable without the rest.
