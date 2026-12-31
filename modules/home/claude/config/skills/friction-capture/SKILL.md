---
name: friction-capture
description: Use the moment something costs time in a way that will recur — an instruction repeated because an earlier correction did not take, an assumption that was wrong and expensive, a command blocked by a rule nobody had written down, a workaround discovered the hard way, a check that reported success while doing nothing. Not for a bug in product code (use investigate), and not for session-level preferences or memory upkeep (use /reflect).
---

# Friction Capture

One `friction`-labelled bd issue in the dotfiles store, filed while the friction is
fresh. Friction that was absorbed rather than caught reads as a clean run, so nothing
else will record it.

## When to use

- A correction had to be given twice
- An assumption turned out wrong after work was built on it
- A command was refused, and the reason was a rule not written anywhere
- A workaround was found by trial rather than by reading
- A check passed vacuously: empty input, wrong flag, unobserved exit code
- A tool or document was read in full only to be discounted

Smooth work gets no issue. Do not manufacture one.

## Rules for the text

- **The store syncs to a public GitHub repo.** Describe work friction by its class: the
  tool, the command shape, the misleading symptom. Leave out employer, customer and
  product names, internal systems, private repo names, business rules, and quoted work
  code or data.
- **Findings attach to documents, tools and code, never to a person's judgment.**
- **Quote in full or do not quote.** A trimmed quote can reverse what was said.
- **Mark unverified claims `unverified:`.** Re-derive counts; observe exit codes.

## 1. Look for an existing issue

Every `bd` call here needs `BEADS_DIR`, and it does not carry over between Bash calls. Search titles and descriptions, closed issues
included:

```bash
export BEADS_DIR="$HOME/dotfiles/main/.beads"
bd list --label friction --all --limit 0 --title-contains "<term>"
bd list --label friction --all --limit 0 --desc-contains "<term>"
```

| Found                   | Do                                                                                                              |
| ----------------------- | --------------------------------------------------------------------------------------------------------------- |
| Open, same friction     | `bd update <id> --append-notes "<date>, session $CLAUDE_CODE_SESSION_ID: <what recurred>"`                      |
| Closed, same friction   | `bd reopen <id> --reason "recurred <date>, session $CLAUDE_CODE_SESSION_ID"`, then append the details as a note |
| Only a related friction | File a new issue. A note inside another issue disappears when that one closes                                   |

## 2. File it

```bash
BEADS_DIR="$HOME/dotfiles/main/.beads" bd create "<the friction, not the fix>" -l friction -d "session $CLAUDE_CODE_SESSION_ID. <body>"
```

The title names the symptom a future session would meet first. The body, under 120 words,
says what happened and what it cost, the evidence (file:line, commit or command output),
and what changed or is proposed in response.

## 3. Hand back

One line: the issue ID and title. Fixing it is separate work, so do not start it here.
