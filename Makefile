.PHONY: help rebuild generations switch-gen cleanup fmt fmt-check lint check \
	hooks airgap-image uptime-image uptime-switch friction-remote work

# Hostname or IP of the uptime-kuma Pi Zero, used by uptime-switch.
UPTIME_HOST ?= uptime

# Host whose issues `work` lists; override to plan for another machine.
WORK_HOST ?= $(shell hostname -s)

# The friction log's checkout and the ssh alias that reaches it with the agenix
# deploy key rather than the Yubikey. Both restate
# modules/home/claude/friction-log/default.nix — `services.git-sync` cannot set
# either one: its `uri` is consulted only when cloning a missing directory, and
# on Darwin not at all, since the launchd agent just runs `git-sync` in a
# WorkingDirectory that must already exist.
FRICTION_ROOT ?= $(HOME)/claude-friction
FRICTION_URI ?= git@claude-friction.github.com:entorenee/claude-friction.git

## Rebuild and switch the system configuration (auto-detects OS and host by hostname)
rebuild:
	@bash -euo pipefail modules/home/dotfiles/scripts/dot-use.sh "$(CURDIR)"
	@# nixos-rebuild --sudo, not sudo nixos-rebuild: eval must run as the user,
	@# whose agent and ~/.cache/nix/gitv3 the private fonts fetchGit needs.
	@host="$$(hostname -s)"; \
	if [ "$$(uname)" = "Darwin" ]; then \
		sudo darwin-rebuild switch --flake ".#$$host"; \
	elif [ -e /etc/NIXOS ]; then \
		nixos-rebuild switch --sudo --flake ".#$$host"; \
	else \
		nix run home-manager -- --extra-experimental-features 'nix-command flakes' \
			switch -b hm-backup --flake ".#$$host"; \
	fi
	@# Plugin trouble is not a failed rebuild: warn, and leave the exit status alone.
	@rc=0; dot-sync || rc=$$?; \
	if [ "$$rc" -ne 0 ]; then \
		echo "warning: dot-sync failed (exit $$rc); plugins were not restored. Rerun dot-sync once the cause is fixed." >&2; \
	fi

## View previous generations (system profile on Darwin and NixOS, home-manager elsewhere)
generations:
	@if [ "$$(uname)" = "Darwin" ]; then \
		sudo darwin-rebuild --list-generations; \
	elif [ -e /etc/NIXOS ]; then \
		nixos-rebuild list-generations; \
	else \
		nix run home-manager -- generations; \
	fi

## Switch to a different generation (system profile on Darwin and NixOS, home-manager elsewhere)
switch-gen:
	@read -p "Enter generation number: " gen; \
	if [ "$$(uname)" = "Darwin" ]; then \
		sudo darwin-rebuild --switch-generation "$$gen"; \
	elif [ -e /etc/NIXOS ]; then \
		sudo nix-env -p /nix/var/nix/profiles/system --switch-generation "$$gen" && \
		sudo /nix/var/nix/profiles/system/bin/switch-to-configuration switch; \
	else \
		"$$HOME/.local/state/nix/profiles/home-manager-$$gen-link/activate"; \
	fi

## Cleanup generations older than 7 days (user + system profiles on Darwin and NixOS)
cleanup:
	nix-collect-garbage --delete-older-than 7d
	@if [ "$$(uname)" = "Darwin" ] || [ -e /etc/NIXOS ]; then \
		sudo nix-collect-garbage --delete-older-than 7d; \
	fi

# --- Formatting and linting -------------------------------------------------

# Two lists because the linters are devShell-only, while the formatters are also
# on PATH via roles/home/base.nix. `nix develop` provides both.
FMT_TOOLS = alejandra yamlfmt shfmt stylua taplo prettier
LINT_TOOLS = statix deadnix actionlint shellcheck

# Fail once with the fix, rather than with a "command not found" per tool.
define require_tools
@missing=""; \
for t in $(1); do \
	command -v "$$t" >/dev/null 2>&1 || missing="$$missing $$t"; \
done; \
if [ -n "$$missing" ]; then \
	echo "Missing tooling:$$missing"; \
	echo "Run 'nix develop' for a shell with all of it, or 'make rebuild' for the formatters."; \
	exit 1; \
fi
endef

# Tracked files only, matching what a flake can actually see. A bare '*.sh'
# would miss the extensionless scripts, hence SH_FILES' three pathspecs.
# Every script is bash or sh: shfmt and shellcheck both hard-error on zsh, so
# a zsh script would fail `make check` rather than be skipped. There is no
# .json list for an unrelated reason: Karabiner, OrcaSlicer and Obsidian
# rewrite theirs.
#
# Markdown has no variable here on purpose. These lists are word-split, and
# templates/obsidian/sample-vault/Templates/ holds nine filenames with spaces —
# a make variable cannot carry those, so the markdown recipes pipe `git ls-files
# -z` into `xargs -0` instead. Everything else is space-free and stays a list.
NIX_FILES := $(shell git ls-files '*.nix')
YAML_FILES := $(shell git ls-files '*.yml' '*.yaml')
LUA_FILES := $(shell git ls-files '*.lua')
TOML_FILES := $(shell git ls-files '*.toml')
SH_FILES := $(shell git ls-files '*.sh' '.githooks/*')

# yamlfmt's own lookup ends at ~/.config/yamlfmt/.yamlfmt, which exists only
# where home-manager deployed it — so unnamed, CI formats at yamlfmt's defaults
# (blank lines stripped, folded scalars unfolded) and disagrees with every
# developer machine. Name the repo's copy rather than duplicating it at the root.
YAMLFMT_CONF := modules/home/yamlfmt/config/.yamlfmt

# Recipes are silenced because each file list runs to seventy-odd paths.

## Format every tracked file in place
fmt:
	$(call require_tools,$(FMT_TOOLS))
	@alejandra --quiet $(NIX_FILES)
	@yamlfmt -conf $(YAMLFMT_CONF) $(YAML_FILES)
	@shfmt -w $(SH_FILES)
	@stylua $(LUA_FILES)
	@taplo fmt $(TOML_FILES)
	@git ls-files -z '*.md' | xargs -0 prettier --write --log-level warn

## Check formatting without writing (what CI and the pre-commit hook run)
fmt-check:
	$(call require_tools,$(FMT_TOOLS))
	@alejandra --check $(NIX_FILES)
	@yamlfmt -lint -conf $(YAMLFMT_CONF) $(YAML_FILES)
	@shfmt -d $(SH_FILES)
	@stylua --check $(LUA_FILES)
	@taplo fmt --check $(TOML_FILES)
	@git ls-files -z '*.md' | xargs -0 prettier --check --log-level warn

## Lint Nix sources, shell scripts and GitHub workflows (needs `nix develop`)
lint:
	$(call require_tools,$(LINT_TOOLS))
	@statix check .
	@deadnix --fail $(NIX_FILES)
	@# writeShellApplication bodies have no shebang; each declares its shell with
	@# a `# shellcheck shell=bash` directive instead.
	@shellcheck -S warning $(SH_FILES)
	@# actionlint hard-errors rather than no-opping when there is nothing to lint.
	@if [ -d .github/workflows ]; then actionlint; fi

## Run every check CI runs
check: fmt-check lint

## Point git at .githooks so the pre-commit check runs (one-time, per clone)
hooks:
	git config core.hooksPath .githooks
	@echo "core.hooksPath = .githooks — pre-commit will now check staged files."

## Build a flashable SD image for the airgapped Pi Zero (run on the hub)
airgap-image:
	nix build ".#nixosConfigurations.airgap.config.system.build.sdImage" --out-link result-airgap-image

## Build a flashable SD image for the uptime-kuma Pi Zero (run on the hub)
uptime-image:
	nix build ".#nixosConfigurations.uptime.config.system.build.sdImage" --out-link result-uptime-image

## Deploy the uptime host (run on the hub; the Zero cannot rebuild itself)
uptime-switch:
	nixos-rebuild switch --flake ".#uptime" --target-host "uptime@$(UPTIME_HOST)" --sudo

## Clone the friction log, or re-point an existing checkout at the deploy-key alias
friction-remote:
	@if [ -d "$(FRICTION_ROOT)/.git" ]; then \
		git -C "$(FRICTION_ROOT)" remote set-url origin "$(FRICTION_URI)"; \
	else \
		git clone "$(FRICTION_URI)" "$(FRICTION_ROOT)"; \
	fi
	@echo "origin -> $$(git -C "$(FRICTION_ROOT)" remote get-url origin)"

## List bd issues in progress on any host, then those ready on this one (override WORK_HOST)
work:
	@# bd ready omits in_progress issues, which hides work awaiting a check on another host.
	@active="$$(bd list --status=in_progress --limit 0 --json)" && \
	ready="$$(bd ready --limit 0 --json)" || exit 1; \
	fmt='def hosts: [(.labels // [])[] | select(startswith("host:")) | ltrimstr("host:")];'; \
	fmt="$$fmt"' def row: "  P\(.priority)  \(.id)  [\(hosts | if . == [] then "any" else join(", ") end)]  \(.title)"; '; \
	echo "In progress (all hosts):"; \
	printf '%s' "$$active" | jq -r "$$fmt"'.[] | row'; \
	echo; \
	echo "Ready on $(WORK_HOST):"; \
	printf '%s' "$$ready" | jq -r --arg host "$(WORK_HOST)" \
		"$$fmt"'.[] | select(hosts | . == [] or index($$host) != null) | row'

help:
	@awk '/^## / \
        { if (c) {print c}; c=substr($$0, 4); next } \
         c && /(^[[:alpha:]][[:alnum:]_-]+:)/ \
        {print $$1, "\t", c; c=0} \
         END { print c }' $(MAKEFILE_LIST)
