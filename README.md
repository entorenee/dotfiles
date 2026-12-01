# Skyler Lemay dotfiles

This repository contains dotfiles shared across multiple computer systems — macOS laptops, a Linux desktop, and several Raspberry Pi hosts. Each machine names the roles it wants (a capability tier such as `cli` or `gui`, plus an identity such as personal or work) rather than selecting a profile; package installation and configuration follow from that. Key tools used:

- **[Nix](https://nixos.org/)** — package management and system configuration across all platforms
- **[Home Manager](https://github.com/nix-community/home-manager)** — user-space configuration management; used standalone on Linux and in conjunction with Nix Darwin on macOS
- **[Nix Darwin](https://github.com/nix-darwin/nix-darwin)** — macOS-specific system configuration

Secrets are managed with age — only the machines named as recipients can open them. The ciphertext is what gets committed and what lands in the Nix store; each machine decrypts it at activation into a ramfs, so the plaintext never reaches the store and doesn't survive a reboot. Additional information can be found in the Secrets section of [CONVENTIONS.md](CONVENTIONS.md). Paid fonts are the one thing that couldn't take that route: encryption doesn't cure a license that forbids redistribution, so they sit in a separate private repository instead. `modules/home/fonts/default.nix` fetches it directly with `builtins.fetchGit` pinned to an explicit revision, deliberately _not_ as a flake input, so only the hosts that import the fonts module ever authenticate. See [PRIVATE-ASSETS.md](PRIVATE-ASSETS.md) for why that shape was chosen and when to reverse it. If you fork this, note that the fetch is not optional at evaluation time: any host importing `roles/home/gui.nix` will fail to evaluate without access to that repository, so drop the fonts module from `gui.nix` or point it at your own. Hosts on the `cli` or `minimal` tiers are unaffected, which is the whole reason the fetch lives in the module rather than in `flake.nix`.

This configuration is highly opinionated and tailored to my preferences. Various aspects of it can be broken out into separate flows and scripts. This is not a plug and play solution for other engineers, though aspects of it may be used and adjusted to fit your needs. Strong preferences include:

- The use of Oh my ZSH for shell configuration
- The use of Nix for package management and system configuration, including a hybrid approach with Homebrew, discussed below.
- A strong preference for assymetric encryption utilizing GPG for encryption, signing, and authentication
- The use of Yubikey as a hardware security key eliminating the storage of private keys on a networked computer
- The use of Neovim as a code editor solution with plugins managed via Lazyvim.

## Setup

Feel free to clone or fork the repo. Clone it to `~/dotfiles/main`: `~/dotfiles` is a container for the primary checkout and its worktrees, and mutable config links expect the primary there.

```
$ git clone https://github.com/entorenee/dotfiles ~/dotfiles/main
```

### Install Nix

Install Nix using the Determinate Systems installer:

```
curl --proto '=https' --tlsv1.2 -sSf -L https://install.determinate.systems/nix | sh -s -- install
```

### macOS

Install nix-darwin to manage system configuration:

```
nix run nix-darwin -- switch --flake ~/dotfiles/main#[fw-skyler|lyra-silvertongue]
```

### NixOS

On NixOS (`alice-liddell`, and the `hub` Pi), Home Manager runs as a NixOS module. The first switch on a fresh install names the host explicitly, so it does not depend on whatever hostname the installer set:

```
nixos-rebuild switch --sudo --flake ~/dotfiles/main#alice-liddell
```

After that, `make rebuild` detects NixOS through `/etc/NIXOS` and runs `nixos-rebuild switch` for the current hostname.

### Other Linux

On a non-NixOS distribution, Home Manager is used standalone. Apply the configuration with:

```
make rebuild
```

This targets the `hester-prynne` flake configuration using Home Manager directly.

### Maintenance scripts

Several Makefile commands have been created to help manage the Nix configuration after the initial install:

- **rebuild**: Rebuild and switch this machine's configuration. Auto-detects Darwin vs Linux and picks the flake attribute from `hostname -s`.
- **update**: This updates the `flake.lock` file which corresponds to the Nix package inputs. The lock file can be committed, and a rebuild should be run after the lock file changes.
- **generations**: Nix creates generations each time there is a change in configuration. This is great in the aspect that it allows Nix to rollback to a previous version of the configuration for debugging or temporarily unblocking a broken step. This comman lists the generations of builds available on the machine.
- **cleanup**: This will perform Nix's garbage collection and delete all generations which are older than 7 days. Keeping old generations around when they are no longer necessary results in extra storage space being utilized.

## Managing Packages with Nix and Homebrew

Overall, Nix is preferred for package installation whenever possible. For MacOS GUI applications, however, Homebrew casks remain the better fit, so this repo takes a hybrid approach. Three reasons, none of them about where the app file lands:

- **App Management permissions.** A process running out of `/nix/store` has no code-signing identifier, so MacOS treats it as `InvalidCode` and will not prompt for the App Management permission. Home-Manager's app-copy activation probes for that permission by running `tccutil reset SystemPolicyAppBundles`, which **wipes every existing App Management grant** on the machine and can abort activation outright. Granting the terminal emulator the permission does not help — only Terminal.app holds the private entitlement that makes prompting work. This is why `targets.darwin.copyApps.enable` is turned off explicitly in `roles/home/gui.nix` rather than left at its default.
- **No self-update.** Cask apps update themselves, or via `brew upgrade`. A Nix-installed GUI app can only move when the flake input moves, which for desktop software is usually the wrong cadence.
- **Hardcoded `/Applications` paths.** `system.defaults.dock.persistent-apps` and the launchd agents both name `/Applications/*.app` directly. Nix puts its copies elsewhere, so moving an app to Nix means fixing up every one of those references.

Note that the old objection — Nix symlinking apps into `~/Applications` where Spotlight would not index them — no longer applies. Both nix-darwin and Home-Manager switched from symlinks to real copies in late 2025, and those copies **are** indexed. Plain symlinks still are not; the mechanism changed, not MacOS.

The general principles of the hybrid approach are:

- If a package can be installed with Nix and Home-Manager without negative side effects that is preferred.
- Homebrew is installed via Nix and can be used to install additional apps for Mac targets. Nix is cross-platform including Linux, but Homebrew will only work on MacOS targets.
- Nix is the source of truth for what packages are installed via Homebrew. **NOTE:** If a package is installed via the `brew` CLI it will be uninstalled the next time Nix is rebuilt. This is an opinionated approach to force the convention of setting packages for machines in config.
- However, Nix is only responsible for determining which packages are installed via Homebrew. Managing the versions, and potential compatability or breaking changes of a package, are the responsibility of the end user through the typical `brew update|outdated|upgrade` commands.

TLDR: Nix determines what Homebrew installs, and the end user manages the upgrade maintenances of the binaries on the host computer.

If the repository is forked, or updated for a different use case the Homebrew cleanup can be altered within `modules/darwin/homebrew/default.nix` in the `onActivation.cleanup` setting. Allowed settings are:

- `none`: Nix does nothing to manage Homebrew outside of brews and casks it has installed. Ie removing a brew from the Nix configuration will uninstall it. However, items installed via the brew CLI directly will not be uninstalled.
- `uninstall`: This is the current setting which uninstalls anything not specified in the Nix Homebrew configuration. This is the moderate setting.
- `zap`: This setting is more aggressive than uninstall. It will also delete all settings associated with the app for the most aggressive cleanup. This can result in user data loss from accidentally forgetting to install via Nix and I have opted out of that setting.

## Tmuxinator

This repository also ships with [tmuxinator](https://github.com/tmuxinator/tmuxinator) for quick templating of different tmux sessions. The blog template really only makes sense for myself. Hopefully seeing that and the generic code example give some insight into how this tool can be used. I separately have private encrypted project configs that I can quickly spin up all of the commands to work in private repositories I commonly work in. A quick highlight of the usage (see the referenced repository above for more detailed docs):

- Run `tmux start code [workspace=~/project-path]`. This will spin up a tmux session with a `main-vertical` pane arrangement. Neovim will be open in the main pane and two terminal windows are horizontally split for the second vertical section.
  - `workspace` is an optional settings variable in the template. Setting it will dictate the working directory the tmux session is initiated with. If it is omitted, it will fall back to `~/`.
  - Optionally include `-n [name]` to provide a distinct name for the session on creation.
- There is also an alias `tx` configured to abbreviate typing out `tmuxinator` because ADHD.
- You can create your own configuration by typing `tx new [project-name]` using the name you want to reference with `tmux start` as mentioned above.
- Set the configuration as you would like and save for future use.

## Claude Code

Claude Code configuration is declaratively managed via the `modules/home/claude/` module. Settings, hooks, skills, and agents are version-controlled and symlinked into `~/.claude/`.

- **Settings**: declared as Nix options under `programs.claude-code.settings`, with the base in `modules/home/claude/default.nix` and identity additions in `roles/home/personal-claude.nix` or `hosts/darwin/fw-skyler/claude.nix`. There are no `settings-*.json` files and no profile string — a host imports the identity file it wants. The generated `settings.json` is read-only (a Nix store symlink), so edit the Nix and rebuild.
- **Hooks**: Stored in `modules/home/claude/config/hooks/` and symlinked to `~/.claude/hooks/`.
- **Skills, commands & agents**: Stored under `modules/home/claude/config/` and symlinked into `~/.claude/`. Adding a skill or command also needs it git-tracked before the rebuild — the permission entry is derived from the flake source, which cannot see untracked files.

**Quit all Claude Code sessions before `make rebuild`.** A rebuild that changes `settings.json` while a session is live deletes it. `make rebuild` refuses when it detects one; `make claude-sessions` lists them.

### Linux note

[RTK](https://github.com/rtk-ai/rtk) (Rust Token Killer) is installed via Homebrew on macOS but must be installed manually on Linux:

```bash
cargo install --git https://github.com/rtk-ai/rtk
# or
curl -fsSL https://raw.githubusercontent.com/rtk-ai/rtk/master/install.sh | sh
```

## Optional App Templates

Not all apps allow global configuration 😔. Template configuration for these apps are namespaced under the `templates/*` folder. Depending on the use case, these can either be copied into the appropriate locations, or manually symlinked in certain cases. Specific instructions for each template live in their respective READMEs.
