## Codex specifics

Everything above is the shared instruction body and applies unchanged. This section is the
Codex-only appendix — nothing in it is guaranteed true of another agent on this machine.

This installation is declaratively managed by Nix home-manager. `~/.codex/` config files are
read-only — never write `config.toml`, `AGENTS.md`, or the `rules/` tree directly. Point me at
the Nix source in `~/dotfiles` instead (`modules/home/codex/`).

### This file is concatenated, and it is capped

What you are reading is `$CODEX_HOME/AGENTS.md`. Codex concatenates it with every `AGENTS.md`
found from the repository root down to the working directory, and the combined result is capped
at `project_doc_max_bytes` (64 KiB here). A repository with its own long `AGENTS.md` can
therefore push the tail of this file out of your context. If a rule you expect to be here seems
absent, that is the likely reason — say so rather than assuming the rule was dropped.

### The permission model is not Claude's

Do not reason about your own boundary using Claude's vocabulary. There is no
`permissions.allow`/`permissions.deny` list here, and no per-call approval that can widen the
filesystem boundary.

| Concern              | Claude                                                 | Codex here                                                          |
| -------------------- | ------------------------------------------------------ | ------------------------------------------------------------------- |
| Filesystem boundary  | `sandbox.filesystem.allowRead`/`allowWrite`/`denyRead` | a named `[permissions.*]` profile selected by `default_permissions` |
| Per-command approval | `permissions.allow`/`deny` glob patterns               | `approval_policy`, plus `.rules` execpolicy files                   |
| Command rewriting    | the rtk `PreToolUse` hook                              | none — commands run as written                                      |

Three consequences worth holding onto:

- **The filesystem profile is an allowlist compiled into the macOS Seatbelt policy.** A path not
  named in it is unreadable, and the refusal comes from the kernel, not from a check inside
  Codex. Every command shape fails identically — `cat`, `sh -c`, a `cp`, a Python `open()`, a
  symlink pointing out of the workspace. There is no argv phrasing that gets around it, so do
  not go looking for one; report the denial instead.
- **A read denial cannot be escalated away.** While a denied read is in play, dropping the
  sandbox is refused outright rather than offered as an approval.
- **`.rules` govern commands, not paths.** `git commit` and `git add` are `forbidden` there, which
  hard-fails the call. That is the enforcement behind the two Git rules in the shared body above —
  but treat the shared rules as the reason and the execpolicy as the backstop, not the reverse.

### What the boundary does not cover

State these plainly rather than implying the boundary is total:

- **It is self-service to lift.** `--dangerously-bypass-approvals-and-sandbox` and
  `-s danger-full-access` deactivate the profile for that invocation. The honest description is
  "enforced unless deliberately bypassed", not "cannot be bypassed".
- **The Codex host process itself is not sandboxed.** Config loading, `AGENTS.md` discovery,
  `@`-file mentions, and MCP servers all run outside the policy. A denied path is protected from
  agent tool reads — not from a hostile MCP server.
- **`gh` write verbs are an instruction, not a control.** Claude blocks `-X POST`, `-f`, and
  `--field` with deny patterns; nothing here enforces the equivalent. The GitHub rule in the
  shared body is the whole of the protection, so follow it as a rule rather than expecting to be
  stopped.
- **Network is off, and that part is real.** The profile emits no network-allow rules, so
  outbound connections fail at the kernel. If something genuinely needs the network — a package
  install reaching a registry is the usual case — say so and stop; do not try to route around it.

### No subagents

Codex on this machine has no subagent mechanism. Any guidance written around fanning work out to
parallel agents — in the shared body above, in a skill, or in a plan written for Claude — does
not apply. Work through such steps inline, and say that you did so rather than silently skipping
the parallelism a plan asked for.

### Beads context arrives from a hook

A session hook runs `bd codex-hook` behind the same trial gate Claude uses: it primes dotfiles
and beads-arm branches, and stays silent on control branches and in repos without a beads
database. Silence is the gate working, so do not run `bd prime` by hand to fill it.
