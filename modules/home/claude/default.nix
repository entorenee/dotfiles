{
  config,
  lib,
  pkgs,
  ...
}: let
  inherit (import ../agents/boundary.nix {inherit config;}) artifactsRoot readWrite readOnly;

  # `~/…`, not absolute: a leading `/` in a permission pattern is project-relative.
  artifactsGlob = "~${lib.removePrefix config.home.homeDirectory artifactsRoot}/**";

  # Not an xdg.* root: Claude Code hardcodes ~/.claude, so that is where
  # programs.claude-code deploys the skills tree.
  sweepDueScript = "${config.home.homeDirectory}/.claude/skills/skill-reviewer/sweep-due.sh";

  # This path is ours to pick, so it follows XDG. Only launchd needs it — a
  # systemd unit's stderr goes to the journal.
  sweepDueLog = "${config.xdg.stateHome}/claude/sweep-due.err";
  # inventory.sh exits non-zero without the artifacts root, and neither launchd
  # nor a systemd user unit inherits a login environment. PATH needs git and jq,
  # which live in the user profile.
  sweepDuePath = "${config.home.profileDirectory}/bin:/usr/bin:/bin:/usr/sbin:/sbin";

  keep = name: !(builtins.elem name config.my.claude.excluded);

  # Attrsets rather than the directory paths, so a host can drop entries.
  # Dot-names: a session started inside config/ drops an untracked `.claude/`
  # there, which a `path:` eval would otherwise deploy as a skill.
  skillDirs =
    builtins.filter (name: keep name && !lib.hasPrefix "." name)
    (builtins.attrNames (builtins.readDir ./config/skills));
  agentFiles = builtins.filter (f: keep (lib.removeSuffix ".md" f)) (builtins.attrNames
    (lib.filterAttrs (name: type: type == "regular" && lib.hasSuffix ".md" name)
      (builtins.readDir ./config/agents)));

  skillNames =
    skillDirs
    ++ map (lib.removeSuffix ".md")
    (builtins.attrNames
      (lib.filterAttrs (_: type: type == "regular") (builtins.readDir ./config/commands)));

  # Explicit hosts, never "*.example.com" — a subdomain wildcard trusts every
  # host anyone can stand up there (*.github.io = any GitHub user's page).
  # A WebFetch rule also pre-allows its host for the Bash sandbox, not the
  # reverse, so these are deliberately absent from allowedDomains below.
  webFetchHosts = [
    "github.com"
    "raw.githubusercontent.com"
    "www.npmjs.com"
    "registry.npmjs.org"
    "getstream.io" # Stream Chat docs, at /chat/docs
    "nikitabobko.github.io" # AeroSpace docs, at /AeroSpace/guide
    "nix-community.github.io" # nix-community project docs
    "home-manager-options.extranix.com" # home-manager option search
    "formulae.brew.sh" # Homebrew formula/cask metadata
    "docs.anthropic.com" # Claude Code and API docs
    "www.rtk-ai.app" # RTK docs
    "worktrunk.dev" # worktrunk docs
    "gh-dash.dev"
    "www.gh-dash.dev"
  ];
in {
  imports = [./friction-log ./excluded.nix ./agenix-deny.nix];

  programs.claude-code = {
    enable = true;
    context = ./config/CLAUDE.md;
    agents = builtins.listToAttrs (map (f: {
        name = lib.removeSuffix ".md" f;
        value = ./config/agents + "/${f}";
      })
      agentFiles);
    commandsDir = ./config/commands;
    hooksDir = ./config/hooks;
    skills = lib.genAttrs skillDirs (name: ./config/skills + "/${name}");
    settings = {
      hooks.PreToolUse = [
        {
          matcher = "Bash";
          hooks = [
            {
              type = "command";
              command = "~/.claude/hooks/pnpm-guard.sh";
            }
            # Runs before rtk-rewrite so it inspects the command as written,
            # not the rewritten `rtk ...` form.
            {
              type = "command";
              command = "~/.claude/hooks/exec-form-guard.sh";
            }
            {
              type = "command";
              command = "~/.claude/hooks/bd-notes-guard.sh";
            }
            {
              type = "command";
              command = "~/.claude/hooks/bd-gate-guard.sh";
            }
            {
              type = "command";
              command = "~/.claude/hooks/git-add-guard.sh";
            }
            {
              type = "command";
              command = "~/.claude/hooks/rtk-rewrite.sh";
            }
          ];
        }
      ];
      hooks.Stop = [
        {
          hooks = [
            {
              type = "command";
              command = "~/.claude/hooks/comment-review-stop.sh";
            }
          ];
        }
      ];
      hooks.Notification = [
        {
          matcher = "permission_prompt|idle_prompt";
          hooks = [
            {
              type = "command";
              command = "~/.claude/hooks/notify-attention.sh";
            }
          ];
        }
      ];
      # Second channel for an overdue sweep, so a missed Monday banner is not
      # the only one. Reads a record sweep-due.sh writes and decides nothing
      # itself; the script's header carries why.
      hooks.SessionStart = [
        {
          hooks = [
            {
              type = "command";
              command = "~/.claude/hooks/sweep-due-session.sh";
            }
          ];
        }
        # Primes sessions in a repo with a beads database, silent elsewhere. The
        # script bounds bd at 3 s itself; this timeout caps the whole hook.
        {
          hooks = [
            {
              type = "command";
              command = "~/.claude/hooks/beads-prime.sh";
              timeout = 5;
            }
          ];
        }
        # Closes expired bd timer gates; bd has no watcher of its own. Same 3 s
        # internal bound and 5 s cap as beads-prime.sh.
        {
          hooks = [
            {
              type = "command";
              command = "~/.claude/hooks/bd-timer-gates.sh";
              timeout = 5;
            }
          ];
        }
      ];
      enabledPlugins = {
        "typescript-lsp@claude-plugins-official" = true;
        "superpowers@claude-plugins-official" = true;
        "frontend-design@claude-plugins-official" = true;
        "lua-lsp@claude-plugins-official" = true;
        "pr-review-toolkit@claude-plugins-official" = true;
      };
      env = {
        DISABLE_AUTOUPDATER = "1";
        # The sandbox proxy binds 127.0.0.1 only; Node 18+ tries IPv6 first and
        # fails before falling back.
        NODE_OPTIONS = "--dns-result-order=ipv4first";
        MY_AGENT_ARTIFACTS_ROOT = artifactsRoot;
      };
      autoCompactWindow = "auto";
      sandbox.enabled = true;
      # Without this a sandbox that fails to start degrades to no sandbox at all
      # with only a warning, so every boundary below silently stops applying.
      sandbox.failIfUnavailable = true;
      # Only hosts Bash reaches that WebFetch never does; see webFetchHosts.
      sandbox.network.allowedDomains = [
        "api.github.com"
        "codeload.github.com"
        "objects.githubusercontent.com"
        "asanausercontent.com"
      ];
      # ~/.config/gh/hosts.yml is deliberately NOT denied: gh reads it to build
      # its root command, so denying it stops gh starting at all. On Darwin it
      # holds no secret — git_protocol and a username; the token lives in the
      # keychain, denied via ~/Library/Keychains. gh writes `oauth_token` here
      # when there is no keychain, so verify before trusting this on Linux.
      sandbox.filesystem.denyRead = [
        # The age identity decrypts every secret this machine is sent, so it
        # outranks any single credential the entries around it protect. The
        # decrypted secrets are denied in ./agenix-deny.nix.
        "~/.config/age"
      ];
      sandbox.filesystem.allowRead = readWrite ++ readOnly;
      sandbox.filesystem.allowWrite = readWrite;

      # Only a BARE invocation is excluded. A pipe, a redirect, an env prefix,
      # or a trailing `&& ...` each run sandboxed instead, whatever the pattern
      # says; a plain `2>&1` is tolerated. Do not reason out which shapes a
      # glob spares — the matching rule is undocumented and is NOT whole-string
      # globbing. Measured 2026-09-23: `nix eval X | cat` IS matched textually
      # by `nix eval *` below and still runs sandboxed, while `cd D && nix eval
      # X` was spared only by an explicit `*nix eval *` — tried, then removed,
      # because it bought that one shape and nothing else. Test a new shape
      # against the live config; never infer it.
      #
      # Registry-metadata reads run unsandboxed so they reuse the real ~/.npm
      # and pnpm caches.
      sandbox.excludedCommands = [
        "npm outdated*"
        "npm view *"
        "npm explain*"
        "npm audit*"
        "npx npm-check-updates*"
        "npx --yes npm-check-updates*"
        "npx ncu*"
        "npx --yes ncu*"
        "pnpm outdated*"
        "pnpm view *"
        "pnpm why *"
        "pnpm audit*"
        "pnpm dlx npm-check-updates*"
        "pnpm dlx ncu*"
        "pnpm exec ncu*"
        # Same IPv6-first problem as NODE_OPTIONS above, but Go has no knob: gh
        # dials the proxy at [::1] and every call fails with `proxyconnect`.
        # Safe because this governs only sandbox network/fs — permissions.deny
        # still blocks gh writes.
        "gh *"
        # The rtk-rewrite hook turns `gh ...` into `rtk gh ...` before the
        # sandbox decision, so `gh *` alone never matches. Both forms have to be
        # listed. Neither spares a non-bare gh (see the note above the list),
        # which runs sandboxed and works only because hosts.yml is readable
        # there — and then only for local subcommands, since anything touching
        # the network still dies on the IPv6 proxy.
        "rtk gh *"
        # Nix needs the daemon socket, which the sandbox blocks. Read-only
        # evaluation only: builds, rebuilds, and `nix run`/`develop`/`shell`/
        # `repl` are omitted so they stay sandboxed. rtk rewrites none of these.
        "nix eval *"
        "nix flake show*"
        "nix flake metadata*"
        "nix search*"
      ];
      statusLine = {
        type = "command";
        command = "~/.claude/statusline.sh";
      };
      model = "opus";
      tui = "fullscreen";
      effortLevel = "high";
      alwaysThinkingEnabled = true;
      cleanupPeriodDays = 90;
      permissions.defaultMode = "auto";
      permissions.allow =
        [
          # Read access for dotfiles (skills, agents, nix modules)
          "Read(~/dotfiles/**)"
          "Read(/nix/store/**)"
          "Read(${artifactsGlob})"
          "Edit(${artifactsGlob})"
          # Trusted skill namespaces (plugins explicitly enabled above)
          "Skill(superpowers:*)"
          "Skill(pr-review-toolkit:*)"
          "Skill(frontend-design:*)"
          # Custom skills and slash commands are appended below from skillNames.
          # gh cli read-only
          "Bash(gh issue list*)"
          "Bash(gh issue view*)"
          "Bash(gh pr list*)"
          "Bash(gh pr view*)"
          "Bash(gh pr status*)"
          "Bash(gh pr checks*)"
          "Bash(gh pr diff*)"
          # Draft only; a non-draft `gh pr create` falls through to a prompt.
          "Bash(gh pr create *--draft*)"
          "Bash(gh run list*)"
          "Bash(gh run view*)"
          "Bash(gh repo view*)"
          "Bash(gh release list*)"
          # gh api — broad allow; permissions.deny blocks all write verbs and -f/--field
          "Bash(gh api*)"
          # rtk wrapper — broad by design; deny blocks `rtk proxy`, its
          # arbitrary-command hatch.
          "Bash(rtk *)"
          # worktrunk (see CLAUDE.md). `wt remove`, `wt merge`, and `wt step` are
          # omitted — remove deletes the branch when merged, so they should
          # prompt. rtk has no equivalent for any of these (exit 1).
          "Bash(wt switch*)"
          "Bash(wt list*)"
          "Bash(wt --help*)"
          "Bash(wt --version*)"
          # beads — reads and local-database writes only. No `bd dolt push/pull`:
          # both need ~/.ssh, which the sandbox denies, and the user runs them by
          # hand so each Yubikey touch has a known cause. Also absent: `bd init`
          # (writes repo files) and `bd delete`. rtk has no equivalent for any
          # `bd` form (exit 1).
          "Bash(bd list*)"
          "Bash(bd show*)"
          "Bash(bd ready*)"
          "Bash(bd prime*)"
          "Bash(bd create*)"
          "Bash(bd update*)"
          "Bash(bd close*)"
          "Bash(bd dep*)"
          "Bash(bd version*)"
          # feature-plan's kickoff molecule. `bd mol burn` deletes issues, so it
          # prompts like `bd delete`; bd-gate-guard.sh covers resolving human gates.
          "Bash(bd mol pour*)"
          "Bash(bd mol current*)"
          "Bash(bd gate create*)"
          "Bash(bd gate list*)"
          "Bash(bd formula list*)"
          # Intent-to-add only; git-add-guard.sh limits it to the dotfiles repo.
          "Bash(git add -N *)"
          "Bash(git add --intent-to-add *)"
          # git read-only
          "Bash(git log*)"
          "Bash(git diff*)"
          "Bash(git show*)"
          "Bash(git branch*)"
          "Bash(git blame*)"
          "Bash(git stash list*)"
          "Bash(git worktree list*)"
          "Bash(git remote*)"
          "Bash(git rev-parse*)"
          "Bash(git merge-base*)"
          "Bash(git tag*)"
          "Bash(git describe*)"
          "Bash(git ls-files*)"
          "Bash(git --no-pager *)"
          # npm read-only
          "Bash(npm ls*)"
          "Bash(npm outdated*)"
          "Bash(npm explain*)"
          "Bash(npm view*)"
          "Bash(npm pkg get*)"
          "Bash(npm audit*)"
          "Bash(npm run --list*)"
          # npm-check-updates (read-only when --jsonUpgraded; mutates only with -u/--upgrade)
          "Bash(npx --yes npm-check-updates*)"
          "Bash(npx npm-check-updates*)"
          "Bash(npx --yes ncu*)"
          "Bash(npx ncu*)"
          "Bash(pnpm dlx npm-check-updates*)"
          "Bash(pnpm dlx ncu*)"
          "Bash(pnpm exec ncu*)"
          # npm build/test
          "Bash(npm test*)"
          "Bash(npm run test*)"
          "Bash(npm run lint*)"
          "Bash(npm run tsc*)"
          "Bash(npm run build*)"
          "Bash(npm run dev*)"
          "Bash(npm ci*)"
          "Bash(npm install*)"
          "Bash(pnpm --version*)"
          # pnpm read-only
          "Bash(pnpm ls*)"
          "Bash(pnpm list*)"
          "Bash(pnpm outdated*)"
          "Bash(pnpm view*)"
          "Bash(pnpm why *)"
          "Bash(pnpm audit*)"
          # pnpm build/test (both `pnpm <script>` and `pnpm run <script>` forms)
          "Bash(pnpm test*)"
          "Bash(pnpm jest*)"
          "Bash(pnpm typecheck*)"
          "Bash(pnpm lint*)"
          "Bash(pnpm build*)"
          "Bash(pnpm run test*)"
          "Bash(pnpm run lint*)"
          "Bash(pnpm run tsc*)"
          "Bash(pnpm run typecheck*)"
          "Bash(pnpm run build*)"
          "Bash(pnpm run dev*)"
          "Bash(pnpm install*)"
          "Bash(pnpm add*)"
          # pnpm exec — named binaries only; the bare form is a code-exec hatch.
          "Bash(pnpm exec eslint*)"
          "Bash(pnpm exec jest*)"
          "Bash(pnpm exec tsc*)"
          "Bash(pnpm exec vitest*)"
          # Monorepo filter; both orderings occur: `pnpm --filter <pkg> run <s>`
          # and `pnpm run --filter <pkg> exec <bin>`.
          "Bash(pnpm --filter*)"
          "Bash(pnpm run --filter*)"
          # turbo
          "Bash(pnpm turbo *)"
          "Bash(npx turbo *)"
          # typescript direct
          "Bash(npx tsc*)"
          "Bash(tsc *)"
          # test runner
          "Bash(npx vitest *)"
          # linter (read-only by default; --fix mutates)
          "Bash(npx eslint *)"
          # expo
          "Bash(npx expo *)"
          # nix read-only
          "Bash(nix eval *)"
          "Bash(nix flake show*)"
          "Bash(nix flake metadata*)"
          "Bash(darwin-rebuild switch*--dry-run*)"
          # aerospace read-only verbs. rtk has no equivalent (exit 1), so these
          # are not already covered by Bash(rtk *). Excludes focus /
          # move-node-to-workspace / reload-config, which mutate window state.
          "Bash(aerospace list-*)"
          "Bash(aerospace config --get*)"
        ]
        ++ map (name: "Skill(${name})") skillNames
        ++ map (host: "WebFetch(domain:${host})") webFetchHosts;
      permissions.deny = [
        "Bash(rm -rf *)"
        "Bash(rm -fr *)"
        "Bash(rm -r *)"
        "Bash(rm -f *)"
        "Bash(sudo *)"
        "Bash(mkfs *)"
        "Bash(dd *)"
        "Bash(wget *|bash*)"
        "Bash(wget *| bash*)"
        "Bash(curl *|bash*)"
        "Bash(curl *| bash*)"
        "Bash(curl *|sh*)"
        "Bash(curl *| sh*)"
        "Bash(chmod 777 *)"
        "Bash(git push --force*)"
        "Bash(git push *--force*)"
        "Bash(git push --force-with-lease*)"
        "Bash(git push *--force-with-lease*)"
        "Bash(git reset --hard*)"
        "Bash(git commit*)"
        # `git add` has no deny entry: deny would beat the intent-to-add allow,
        # and cannot be scoped to one repo. hooks/git-add-guard.sh enforces it;
        # hooks run in parallel on the original input, so rtk's rewrite to
        # `rtk git add` never reaches the guard.
        # No deny here needs an `rtk` twin: rtk reads these rules and leaves a
        # denied command unrewritten (exit 2, rtk 1.2.1).
        # rtk proxy is an arbitrary-command escape hatch
        "Bash(rtk proxy*)"
        # Beads sync and init are the user's: init auto-commits, and sync runs
        # at their session boundaries. rtk passes all three through (exit 1).
        "Bash(bd dolt push*)"
        "Bash(bd dolt pull*)"
        "Bash(bd init*)"
        # Worktrees go through worktrunk, and the user creates them.
        "Bash(git worktree add*)"
        "Bash(git worktree remove*)"
        "Bash(git worktree move*)"
        "Bash(wt switch --create*)"
        "Bash(wt switch -c*)"
        # pnpm exec sandbox escapes — block interpreters / shells / rm via pnpm exec
        "Bash(pnpm exec node*)"
        "Bash(pnpm exec sh*)"
        "Bash(pnpm exec bash*)"
        "Bash(pnpm exec rm*)"
        # accidental package publish guards
        "Bash(npm publish*)"
        "Bash(pnpm publish*)"
        # Block posting comments/reviews on GitHub on my behalf. `gh pr edit` is
        # deliberately absent — see permissions.ask below.
        "Bash(gh pr comment*)"
        "Bash(gh pr review*)"
        "Bash(gh pr close*)"
        "Bash(gh pr merge*)"
        "Bash(gh issue comment*)"
        "Bash(gh issue create*)"
        "Bash(gh issue close*)"
        "Bash(gh issue edit*)"
        "Bash(gh api *-f *)"
        "Bash(gh api *--field *)"
        "Bash(gh api *-X POST*)"
        "Bash(gh api *-X PATCH*)"
        "Bash(gh api *-X PUT*)"
        "Bash(gh api *-X DELETE*)"
        "Bash(gh api *--method POST*)"
        "Bash(gh api *--method PATCH*)"
        "Bash(gh api *--method PUT*)"
        "Bash(gh api *--method DELETE*)"
        "Edit(~/.bashrc)"
        "Edit(~/.zshrc)"
        "Edit(~/.ssh/**)"
        "Read(~/.ssh/**)"
        "Edit(~/.config/age/**)"
        "Read(~/.config/age/**)"
        "Read(~/.gnupg/**)"
        "Read(~/.aws/**)"
        "Read(~/.azure/**)"
        "Read(~/.config/gh/**)"
        "Read(~/.git-credentials)"
        "Read(~/.docker/config.json)"
        "Read(~/.kube/**)"
        "Read(~/.npmrc)"
        "Read(~/.npm/**)"
        # Project-level .npmrc may hold a registry _authToken. Same
        # project-relative scope as the .env rules below. Bash denies hold
        # because rtk reads these rules and leaves a denied command unrewritten.
        "Read(**/.npmrc)"
        "Bash(cat *.npmrc*)"
        "Bash(grep *.npmrc*)"
        "Bash(head *.npmrc*)"
        "Bash(tail *.npmrc*)"
        # Whole env family, .env.example included — usually a placeholder, not
        # guaranteed to be. `**/` is project-relative, so this guards the project
        # Claude is working in, not the filesystem.
        "Read(**/.env)"
        "Read(**/.env.*)"
        # Every Bash pattern needs a wildcard before the end: rtk reads a lone
        # trailing `*` as a word boundary, so `cat .env*` would miss
        # `.env.local` there and rtk would rewrite it past this rule. grep is
        # anchored on ` .env`/`/.env` so `process.env` patterns stay allowed.
        "Bash(cat *.env)"
        "Bash(cat *.env *)"
        "Bash(cat *.env.*)"
        "Bash(head *.env)"
        "Bash(head *.env *)"
        "Bash(head *.env.*)"
        "Bash(tail *.env)"
        "Bash(tail *.env *)"
        "Bash(tail *.env.*)"
        "Bash(grep * .env)"
        "Bash(grep * .env *)"
        "Bash(grep * .env.*)"
        "Bash(grep */.env)"
        "Bash(grep */.env *)"
        "Bash(grep */.env.*)"
        "Read(~/.pypirc)"
        "Read(~/.gem/credentials)"
        "Read(~/Library/Keychains/**)"
      ];
      permissions.ask = [
        # Editing my own PR's title/body is allowed "with explicit instruction"
        # (per global CLAUDE.md) — so confirm per-use rather than deny outright.
        # Catches reviewer/assignee edits too, which is the desired gate.
        # Only reachable because `gh pr edit` is in rtk's `exclude_commands`
        # (modules/home/rtk/config/config.toml). Drop it there and rtk rewrites
        # this to `rtk gh pr edit …`, which this rule cannot match and
        # `Bash(rtk *)` in allow can — the prompt then disappears silently.
        "Bash(gh pr edit*)"
        # Interpreter one-liners used as a file-inspection shortcut — the Read
        # tool is cheaper, so confirm per-use rather than reaching for these by
        # reflex. An ask rule prompts even in auto mode, and is
        # subcommand-anchored: it fires inside `&&` chains, `$( )`, subshells
        # and loop bodies, and past a leading env assignment, while a quoted
        # *argument* (`grep -rn "python3 -c" .`) is not a subcommand and does
        # not match. That is why this belongs here and not in a regex PreToolUse
        # hook, which cannot tell an argument from a subcommand and denied
        # exactly that grep. `rtk rewrite` exits 1 on every form below — no
        # equivalent, passed through unchanged — so hooks/rtk-rewrite.sh leaves
        # them in a shape these patterns still match; re-check that after
        # changing this list, since a rewritten command matches `Bash(rtk *)`
        # in allow instead.
        # Not a security boundary: per code.claude.com/docs/en/permissions such
        # a rule "covers the invocation Claude usually produces and isn't a
        # security boundary around the program." `sh -c`, `perl -e` and
        # `printf > f && python3 f` stay uncovered on purpose — widening to
        # catch them chases a boundary that cannot exist.
        "Bash(python -c *)"
        "Bash(python3 -c *)"
        # A glob, not a regex: `.` is literal and `*` is the wildcard, so this
        # is the `python3.12 -c …` spelling.
        "Bash(python3.* -c *)"
        "Bash(node -e *)"
        "Bash(node --eval *)"
        "Bash(node -p *)"
        "Bash(node --print *)"
      ];
    };
  };

  # Duplicated from settings.env deliberately: this copy is what lets the skill
  # scripts resolve the root when run outside a Claude session.
  home.sessionVariables.MY_AGENT_ARTIFACTS_ROOT = artifactsRoot;

  # The nixpkgs wrapper (>= 2.1.308) defaults this to "system", which fails
  # every API call on macOS with UNABLE_TO_GET_ISSUER_CERT_LOCALLY. Its
  # --set-default yields to an inherited value. settings.env is untested here:
  # it may be read after the cert store is chosen.
  home.sessionVariables.CLAUDE_CODE_CERT_STORE = "bundled";

  # typescript-lsp in enabledPlugins spawns this from PATH. modules/home/lsp-tools
  # installs it too, for nvim; this copy keeps the plugin working on its own.
  home.packages = [pkgs.typescript-language-server];

  programs.zsh.shellAliases = {
    claude-yolo = "claude --dangerously-skip-permissions";
  };

  # No matching programs.claude-code option, so these stay hand-wired.
  home.file = {
    ".claude/statusline.sh".source = ./config/statusline.sh;
  };

  # Notifies when the sweep is overdue; it does not run it.
  #
  # Two gates of different kinds: `my.gui` because a notifier needs somewhere to
  # notify (this module reaches headless `hub` via roles/home/cli.nix), and the
  # platform because launchd and systemd are not interchangeable.
  launchd.agents.claude-sweep-due = lib.mkIf (config.my.gui && pkgs.stdenv.hostPlatform.isDarwin) {
    enable = true;
    config = {
      ProgramArguments = [
        "${pkgs.bash}/bin/bash"
        "${config.home.homeDirectory}/.claude/skills/skill-reviewer/sweep-due.sh"
      ];
      # Fires on wake after a missed window, so a closed lid delays the check
      # rather than skipping the week. No catch-up logic needed.
      StartCalendarInterval = [
        {
          Weekday = 1;
          Hour = 9;
          Minute = 0;
        }
      ];
      EnvironmentVariables = {
        MY_AGENT_ARTIFACTS_ROOT = artifactsRoot;
        PATH = sweepDuePath;
      };
      StandardErrorPath = sweepDueLog;
      RunAtLoad = false;
    };
  };

  # No home-manager service abstracts "run a script on a schedule", so both
  # halves are hand-written and have to be changed together.
  systemd.user.services.claude-sweep-due = lib.mkIf (config.my.gui && pkgs.stdenv.hostPlatform.isLinux) {
    Unit.Description = "Notify when the Claude skill sweep is overdue";
    Service = {
      Type = "oneshot";
      ExecStart = "${pkgs.bash}/bin/bash ${sweepDueScript}";
      Environment = [
        "MY_AGENT_ARTIFACTS_ROOT=${artifactsRoot}"
        "PATH=${sweepDuePath}"
        # A user unit does not inherit the session bus from the login shell, and
        # without it the timer fires, the script runs, and no banner appears.
        # %t is XDG_RUNTIME_DIR.
        "DBUS_SESSION_BUS_ADDRESS=unix:path=%t/bus"
      ];
    };
  };

  # launchd creates the stderr file but not its parent directory, and logs
  # nothing at all if that directory is missing. Declaring the log itself would
  # be worse than useless: home-manager deploys a read-only store symlink, which
  # launchd cannot write to.
  xdg.stateFile."claude/.keep" = lib.mkIf (config.my.gui && pkgs.stdenv.hostPlatform.isDarwin) {
    text = "";
  };

  systemd.user.timers.claude-sweep-due = lib.mkIf (config.my.gui && pkgs.stdenv.hostPlatform.isLinux) {
    Unit.Description = "Weekly check for an overdue Claude skill sweep";
    Timer = {
      OnCalendar = "Mon 09:00";
      # Required for parity: launchd fires on wake after a missed window, a
      # systemd timer skips it unless Persistent is set.
      Persistent = true;
    };
    Install.WantedBy = ["timers.target"];
  };
}
