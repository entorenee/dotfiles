# Dotfiles

Nix flake for four Macs/desktops and three Raspberry Pis. Three layers: `hosts/` says which
machine this is, `roles/` says which class of machine or which job wants a set of modules, and
`modules/` says how a tool is configured. Architecture (the three-way divergence rule, tiers,
identity roles, overlays, secrets) lives in `CONVENTIONS.md`; answer structural questions there.

## Nix rules

- Prefer native home-manager/nix-darwin modules and options over activation scripts or hand-edited
  config files.
- Never suggest Homebrew for CLI tools; macOS GUI apps (casks) are the exception.
- **Eval does not verify a built script.** An edit that adds or changes one
  (`writeShellApplication`, `writeShellScriptBin`, anything with a build-time check such as
  shellcheck) needs a build. First run `shellcheck -s bash <file>` on any script kept in its own
  file (`modules/home/*/scripts/*.sh`); it works in the sandbox, so the build confirms a clean
  script instead of discovering the failure. Then hand over `! make rebuild`, which builds the
  same derivations for the host it runs on; never name a flake attribute, and never retry with
  the sandbox disabled. `nix build` stays out of `sandbox.excludedCommands` on purpose, so builds
  are the user's to run.
- **Never gate on a profile string; there isn't one.** A module states the mechanism
  unconditionally; an identity role file states who wants it.

| Kind                        | Mechanism                                                                                                    |
| --------------------------- | ------------------------------------------------------------------------------------------------------------ |
| Platform truth              | `pkgs.stdenv.hostPlatform.isDarwin` / `isLinux`                                                              |
| Capability                  | a `my.*` option in `modules/options.nix` — `config.my.gui`, never `isLinux`, for "has a GUI"                 |
| Identity (work vs personal) | an import: `roles/home/personal*.nix`, `roles/darwin/personal.nix`, or files under `hosts/darwin/fw-skyler/` |

### `lib.mkDefault`

Works on leaf values and on structured types (submodules, `listOf`). On a freeform JSON option
(`programs.claude-code.settings`) a `mkDefault` around the whole attrset makes it one opaque value
that a higher-priority definition replaces instead of merging, so apply it only to the leaves that
need overriding. That leaf case works even nested inside a freeform option, because priority
filtering runs per attribute path before the type's merge.

**When a list won't concatenate, use base-default + host-replacement.** `types.anything` options
(`programs.ssh.settings`) throw on two list definitions. State the common case in the module as
`lib.mkDefault [...]` and let the one host that needs more replace the whole list:
`modules/home/ssh/default.nix` sets `settings."github.com".IdentityFile`, and
`hosts/darwin/fw-skyler/home.nix` replaces it.

List options from a module and a role/host (`home.packages`, `homebrew.casks`,
`permissions.allow`) concatenate in **no guaranteed order**. Add nothing order-sensitive; hook
arrays are defined only in `modules/home/claude/default.nix` for this reason.

### Adding a home-manager module

A module is not live until exactly one tier role imports it: `roles/home/{minimal,base,cli,gui}.nix`,
which stack `gui` → `cli` → `base` → `minimal`. Pick the lowest honest tier (table in
`CONVENTIONS.md`). Reach: the four desktops take `gui`, `hub` takes `cli`, `uptime` takes
`minimal`. `uptime` is a 512MB Zero 2W with no `~/dotfiles` checkout, so nothing in `minimal` may
assume memory headroom or a local checkout; `airgap` has no home-manager at all. A module only one
job wants goes in that identity's role file (`personal-desktop.nix` for GUI-only personal tools),
not a tier.

A host states `{username, system, homeImports, darwinImports ? [], overlays ? []}` and names its own
tier role first in `homeImports`; nothing is spliced onto the lists. Identity role files sit flat
beside the tiers in `roles/home/`, not in a subdirectory. Work has one machine, so it has no
`roles/` file and lives under `hosts/darwin/fw-skyler/`.

### Overlays

One overlay per file in `overlays/`, named on the host's `overlays` list (opt-in per host;
`flake.nix`'s `baseOverlays` is the small universal set). Never set `nixpkgs.overlays` or
`nixpkgs.config` inside a home-manager module: with `useGlobalPkgs = true` it is a no-op or an
error.

### Never make a private, auth-requiring repo a flake input

Stock Nix (the Pis) fetches every locked input before evaluating, so a `git+ssh://` input makes
every host authenticate, even ones that never use it; `mkIf` and role imports do not help. Fetch it
with `builtins.fetchGit` pinned to a `rev` in the module that consumes it, as
`modules/home/fonts/default.nix` does (its header comment has the why). See `PRIVATE-ASSETS.md`.

## Management commands

`make rebuild` picks the flake attribute from `hostname -s` and dispatches on platform:
`darwin-rebuild` on Darwin, `nixos-rebuild` where `/etc/NIXOS` exists (`alice-liddell`, `hub`),
standalone home-manager on other Linux (`hester-prynne`). The Pi Zeros cannot rebuild themselves.

| To                          | Run                                  |
| --------------------------- | ------------------------------------ |
| Make a worktree live, fully | `make rebuild` from inside it        |
| Swap only the mutable links | `dot-use <path or name>`, no rebuild |
| Go back to the primary      | `dot-use main`                       |
| See which checkout is live  | `dot-use`, which exits 1 if dangling |

`dot-use` alone moves only the mutable links; packages and `settings.json` stay at the last
rebuild. Removing the live worktree resets the pointer to `main` (worktrunk `pre-remove` hook).

**Every Darwin host sets `networking.hostName` equal to its `darwinConfigurations` attribute.**
Unset, macOS takes the hostname from DHCP/reverse DNS and `make rebuild` looks up a flake attribute
that does not exist (`darwinConfigurations.Mac`). Set it on the host, never in a role. A machine
that already lost it needs a one-time `! sudo scutil --set HostName <attr-name>`.

**Do not re-enable `targets.darwin.copyApps.enable` or add a GUI `.app` to `home.packages` on a
Mac.** The copy step wipes every App Management grant; see `README.md`.

## Worktree or main

Overrides the global worktree rule, in this repo only. Edit `main` directly when all three hold;
otherwise propose a worktree:

- It is one commit, and the approach is already clear.
- It can be checked without a rebuild, or a bad rebuild is harmless and easy to roll back.
- `main` has no uncommitted changes in the files it touches.

Always use a worktree for hooks, permissions, sandbox, secrets, login/boot config, and
`feature-plan` work. Say which one applies in one line, then proceed; do not ask.

## Formatting and linting

| Task                            | Command                                             |
| ------------------------------- | --------------------------------------------------- |
| Format the tree in place        | `make fmt` (or `nix fmt`, which is alejandra alone) |
| Check formatting, write nothing | `make fmt-check`                                    |
| Lint Nix sources and workflows  | `make lint` (needs `nix develop`)                   |
| Both, as CI runs them           | `make check`                                        |
| Install the pre-commit hook     | `make hooks` — once per clone                       |

The pre-commit hook runs formatters only. CI evaluates only the Pi hosts (`hub`, `airgap`,
`uptime`); the desktops need SSH for the private fonts repo, so do not describe CI as validating
every host. `make fmt-check` reads `git ls-files`, so it does not see an untracked file. In a JS
project use `pnpm exec prettier`, not bare `prettier`. Each formatter config file explains itself
in a header comment.

## NixOS hosts

Each `hosts/nixos/<name>/` holds `default.nix` (the host attrset) and `configuration.nix`.
`alice-liddell` is an `x86_64-linux` GNOME workstation on `roles/nixos/desktop.nix`; the three
`aarch64-linux` Pis take `roles/nixos/pi.nix`. Both roles import `roles/nixos/base.nix`.

| Task                        | Command                                       | Run from |
| --------------------------- | --------------------------------------------- | -------- |
| Build the airgap Zero image | `make airgap-image`                           | hub      |
| Build the uptime image      | `make uptime-image`                           | hub      |
| Deploy to the uptime Zero   | `make uptime-switch` (override `UPTIME_HOST`) | hub      |
| Rebuild the hub itself      | `make rebuild`                                | hub      |

| Host            | home-manager       | Notes                                             |
| --------------- | ------------------ | ------------------------------------------------- |
| `alice-liddell` | yes, user `skyler` | `gui` tier; Dell Optiplex, LUKS root              |
| `hub`           | yes, user `skyler` | `cli` tier; always-on Pi 4, installed in place    |
| `airgap`        | no, permanently    | air-gapped Yubikey appliance                      |
| `uptime`        | yes, user `uptime` | `minimal` tier; 512MB Zero 2W running uptime-kuma |

- A host without `username` also gets no overlays and no `allowUnfree` (`lib/nixos.nix`); that is
  intended.
- Never import `nixos-hardware` into an sd-image host: it boots to 7 LED flashes. `hub` is the
  exception; the comments at each import say why.
- A Zero cannot rebuild itself (evaluation alone exceeds 512MB); deploy from `hub`.
- The uptime tunnel's config and credentials are seeded by hand in `/etc/cloudflared`; see the
  comments in `hosts/nixos/uptime/configuration.nix`.

## Claude Code module

`modules/home/claude/` deploys `~/.claude/` (CLAUDE.md, settings.json, hooks, skills, agents,
commands) from the Nix store. **Every edit under `config/`, hook scripts included, needs a rebuild.**

| Change               | Where to edit                                                                                                                                                                                                                                          | Then run                                         |
| -------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | ------------------------------------------------ |
| Add MCP server       | `hosts/darwin/fw-skyler/claude.nix` or `roles/home/personal-claude.nix`                                                                                                                                                                                | `make rebuild`                                   |
| Add hook             | Create script in `modules/home/claude/config/hooks/`, add to `default.nix` settings                                                                                                                                                                    | Rebuild                                          |
| Add skill            | Add to `modules/home/claude/config/skills/`                                                                                                                                                                                                            | Track it (`git add -N`; see below), then rebuild |
| Add agent            | Add to `modules/home/claude/config/agents/`                                                                                                                                                                                                            | Rebuild                                          |
| Change plugin        | Edit `enabledPlugins` in `modules/home/claude/default.nix`                                                                                                                                                                                             | Rebuild                                          |
| Change permissions   | Edit `permissions` in `modules/home/claude/default.nix` (base), `hosts/darwin/fw-skyler/claude.nix` (work), or `roles/home/personal-claude.nix` (personal)                                                                                             | Rebuild                                          |
| Change sandbox paths | `sandbox.filesystem.allowRead`/`allowWrite` are not set per host. Common paths: `modules/home/agents/boundary.nix`; a host's project roots: `my.agents.workspaces` in its identity file (`roles/home/personal.nix`, `hosts/darwin/fw-skyler/home.nix`) | Rebuild                                          |
| Change setting       | Edit `modules/home/claude/default.nix` (base), `hosts/darwin/fw-skyler/claude.nix` (work), or `roles/home/personal-claude.nix` (personal)                                                                                                              | Rebuild                                          |

- **Skills and commands must be git-tracked.** `Skill(<name>)` allow entries are derived from
  `readDir` of the flake source, which sees only tracked files, so never add one by hand. Claude
  tracks a new file it created with `git add -N <paths>` before reporting back;
  `hooks/git-add-guard.sh` permits that form in this repo only and denies every other `git add`.
- **A repo's `.claude/settings.local.json` overrides the Nix config**, and the `/sandbox` panel
  writes to it. Check it before concluding a settings-level feature (especially the sandbox) is
  broken; it is gitignored, so it is per-machine. A failed sandbox startup degrades to no sandbox
  with only a warning.
- **MCP servers** declared in Nix land in the plugin's `.mcp.json`, not `~/.claude.json`, with tool
  prefix `mcp__plugin_claude-code-home-manager_<name>__`. A confidential OAuth client (Asana)
  cannot be Nix-declared; the comments in `hosts/darwin/fw-skyler/claude.nix` cover the cases.
- **`Read(**/x)` rules are project-relative**, not filesystem-wide; `//path` is absolute.
- Sandbox filesystem grants come only from `modules/home/agents/boundary.nix` and
  `my.agents.workspaces`; never add `sandbox.filesystem.*` in an identity file.

## GitHub CLI

| Task            | Command                                                                                                 |
| --------------- | ------------------------------------------------------------------------------------------------------- |
| Create a PR     | `gh pr create --draft --title "..." --body-file <f>` (`--draft` is required by the allow pattern)       |
| Create an issue | Nothing runs: `gh issue create` and every `gh api` write are denied. Draft it and hand the command over |

Run network `gh` bare: piped or chained `gh` runs sandboxed and dies on the proxy.
