---
name: domain-register
description: Shared substrate defining the domain-assumption register — the three-state format for product rules a repository does not contain, how each rule persists as a domain-rule bd issue linked to the issue being worked, how the rules are read on resume and diffed at PR time, and the graduation drain. Invoked BY investigate and feature-plan; NOT used directly and NOT a target for direct user requests.
---

# Domain Register

## Overview

The largest class of correction on this codebase is not a code error. The code
reasoning is usually right; the **business rule is nowhere in the source**, so it
cannot be read and gets assumed instead. Recorded instances: field agents can supply
jobs outside the industry, so counting them is a false positive; every class had
already moved to async, so a missing email was only ever orientation's; a column that
looked like the obvious join key was "not the right case" and a hardcoded map was
wanted.

None of that is discoverable from the repository. A register is where such a rule is
written down the first time it is needed, so the second session does not rediscover it
and the reviewer can see what the work rests on.

**This file defines the format and the rules. It does not do anything on its own.**
Consumers invoke it, then follow it.

## When NOT to Use

- **Directly.** This is substrate. If a user asks for "a register," they want the
  entry point that produces one — `investigate` for a bug, `feature-plan` for a
  feature.
- For a fact that _is_ in the repository. A rule readable from the source is not a
  register rule; cite the source and move on.
- For session-level preferences or harness drift → `/reflect`.
- For friction encountered while working → `friction-capture`.

## Where a rule lives

**Each rule is its own bd issue, labelled `domain-rule`, linked to the issue being worked
by a `discovered-from` dependency (rule → work).** The register for that issue is the set
of rules linked to it. The title is the rule, stated as a claim; the state is the issue's
shape:

| State     | Issue shape                                                                                            |
| --------- | ------------------------------------------------------------------------------------------------------ |
| blocked   | open, labels `domain-rule,human`, and the work issue depends on it (`bd dep add <work> <rule>`)        |
| verified  | closed, `--reason "verified: <path:line>"` or `--reason "verified: <person>, <date>"`                  |
| assumed   | closed, `--reason "assumed — <why this reading>"`                                                      |
| graduated | a closed rule with `bd update <rule> --add-label graduated --append-notes "graduated: <test>"` applied |

**The work issue is the one this session claimed** — not the branch, not "whatever is in
progress." If no issue is claimed yet, create and claim one first. A rule that also bears
on a second issue gets a second `discovered-from` dep to it: one rule, two readers.

```bash
WORK=<the issue this session claimed>

# Read the register
bd dep list "$WORK" --direction up -t discovered-from --json \
  | jq -r '.[] | select(.labels | index("domain-rule")) | "\(.status)\t\(.close_reason // "")\t\(.title)"'

# Add a verified or assumed rule
R=$(bd create --silent -l domain-rule "<rule as a claim>") && bd dep add "$R" "$WORK" -t discovered-from \
  && bd close "$R" --reason "verified: <path:line>"

# Add a blocked rule — the body file holds the BLOCKED block below
R=$(bd create --silent -l domain-rule,human --body-file <file> "<rule as a claim>") \
  && bd dep add "$R" "$WORK" -t discovered-from && bd dep add "$WORK" "$R"
```

The open blocker withholds the work issue, and every child phase of it, from `bd ready`
until it is closed. That is the stop, held in bd rather than in this prose.

**An open `human`-labelled `domain-rule` in `bd ready` is the user's question, not work to
claim.** Close one only to record an answer the user gave:
`bd close <rule> --reason "verified: <person>, <date>"`, then
`bd update <rule> --remove-label human`.

**No beads database** (`bd list --limit 1` fails): nothing is persisted. `blocked` still
stops in chat and every `assumed` rule still goes in the hand-back.

## The three states

The rule is stated as a **claim about intended behavior**, not as a question and not as
a task.

| State        | Close reason                                                                    | Behavior                                                                                                                     |
| ------------ | ------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------- |
| **verified** | `verified: <path:line>` — or `verified: <person>, <date>` when a human answered | Proceed. The citation is mandatory; `verified` with nothing after it is an `assumed` rule wearing the wrong label.           |
| **assumed**  | `assumed` — optionally `assumed — <why this reading>`                           | Proceed, **and state it in the hand-back.** An assumption the reviewer never sees is indistinguishable from one nobody made. |
| **blocked**  | none — the issue stays open, naming who can answer                              | **Stop.** Do not proceed on this rule.                                                                                       |

What the read snippet prints (status, close reason, rule):

```
open                                                    A supplied job outside the industry still counts toward the placement total
closed  verified: mailers/orientation.rb:44             Orientation is the only class that still sends a synchronous email
closed  verified: user, 2026-08-20                      The legacy reference column is unique per carrier, not globally
closed  assumed — only the create path has a hook       Invoices are re-checked on edit, not only on create
```

### `blocked` is the state that does work

`verified` and `assumed` already existed, informally, in `investigate` step 4. The
problem with that pair is that **both proceed**. A load-bearing assumption and a
verified fact took the same path, so the only thing separating them was whether anyone
happened to read the hand-back.

`blocked` is the third state, and it stops the run. Use it when the rule is
load-bearing — a different answer changes what gets built — **and** no artifact in the
repository can settle it.

When you create a `blocked` rule, its description is this block, and you stop and post it:

```
BLOCKED — <the rule, as a question that has a yes/no or a value as its answer>
Who can answer: <a named person or a named role>
What changes on each answer: <the fork, concretely>
Everything else that can proceed without this: <list, or "nothing">
```

**Name a person or a role, never "the team" or "stakeholders."** An unaddressed
question is not a blocker, it is a note. And do the work that does not depend on the
answer before stopping — blocking the whole task on one rule is a scope decision the
user did not make.

**Do not resolve a `blocked` rule by picking the likelier reading and closing it
`assumed`.** That is the failure this state exists to prevent, and it is invisible
afterward.

## Read on resume, diff at PR time

A register that is only written is a scratchpad. Two obligations make it a register:

**On resume — read it before doing anything else.** Context does not survive
compaction or a session boundary, and per-feature domain truth has no other home. Run
the read snippet against the claimed issue first; an open rule is still live until
someone answered it, regardless of what the conversation remembers.

**At PR time — diff intent against outcome.** Walk every rule and check it still holds
against the code as built:

| Found at PR time                                          | Do                                                                                         |
| --------------------------------------------------------- | ------------------------------------------------------------------------------------------ |
| An `assumed` rule that the implementation depends on      | Surface it in the PR description. The reviewer is the last person who can catch it.        |
| A `blocked` rule still open                               | The PR is not ready. Say so rather than shipping around it.                                |
| A `verified` rule whose citation no longer resolves       | Re-verify. A moved line is not a wrong rule, but an unresolvable citation is not evidence. |
| A rule the work relied on that has no `domain-rule` issue | Create it, and note that the register missed it — that is the register's own failure mode. |

## The graduation drain

**A confirmed rule that can be expressed as a test leaves the register and becomes
one.** Label it `graduated` and append the test's name to its notes in the same change
that adds the test, and name the test in the commit. The read snippet still shows it;
a `graduated` rule needs no further reading, because the test now holds it.

This is the part every append-only document in this system lacks. A register that only
grows becomes a document that must be read in full to be discounted, which has failed
at the moment it is consulted. The live register is **only what cannot be tested yet**.

Not every rule can graduate, and the ones that cannot are the register's real content: a
rule about intent that no assertion can capture ("this total is meant to include
supplied jobs"), or a rule still `blocked`. Do not manufacture a test to graduate a
rule — an assertion that restates the code proves nothing and now has to be maintained.

## For consuming skills

Invoke this, then:

1. Resolve the work issue — the one this session claimed — and run the read snippet.
2. Create a `domain-rule` issue for every product rule the work depends on that the
   repository does not contain. State the rule, not the question.
3. Any `blocked` rule — stop on it, per the format above. Do everything that does not
   depend on it first.
4. State every `assumed` rule in the hand-back, not only in bd.
5. Graduate what you can.

**The register is not a substitute for asking.** It records what was assumed so the
assumption is visible; it does not make assuming acceptable when someone could have
been asked cheaply.

## Quick reference

| Step    | Action                                                                                                                                        |
| ------- | --------------------------------------------------------------------------------------------------------------------------------------------- |
| Locate  | `domain-rule` issues linked `discovered-from` to the claimed work issue; read with `bd dep list "$WORK" --direction up -t discovered-from`    |
| States  | closed `verified: <path:line>` proceeds · closed `assumed` proceeds **and is stated in the hand-back** · open `human` + blocks work **stops** |
| Blocked | The description is the answerable question, a named person, the fork, and what can proceed without it                                         |
| Answer  | Only the user's answer: close `verified: <person>, <date>`, remove the `human` label                                                          |
| Resume  | Run the read first; an open rule is live until answered                                                                                       |
| PR time | Diff every rule against the code as built; surface `assumed` rules in the PR description                                                      |
| Drain   | A rule expressible as a test graduates — label `graduated`, append the test name                                                              |
| No bd   | Nothing persisted; blocked still stops in chat, assumed still goes in the hand-back                                                           |
