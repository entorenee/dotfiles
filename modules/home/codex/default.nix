{
  config,
  lib,
  ...
}: let
  boundary = import ../agents/boundary.nix {inherit config;};

  grant = value: paths: lib.genAttrs paths (_: value);

  # The root is passed explicitly: without it the script finds no arms.tsv and
  # primes every branch, control included.
  beadsHook = event: matcher: [
    ({
        hooks = [
          {
            type = "command";
            command = "env MY_AGENT_ARTIFACTS_ROOT=${boundary.artifactsRoot} bash ${../claude/config/hooks/beads-prime.sh} --codex ${event}";
          }
        ];
      }
      // lib.optionalAttrs (matcher != null) {inherit matcher;})
  ];
in {
  # Equivalent of `bd setup codex --global`'s hooks, routed through the trial gate.
  home.file.".codex/hooks.json".text = builtins.toJSON {
    hooks = {
      SessionStart = beadsHook "SessionStart" "startup|resume|clear";
      PreCompact = beadsHook "PreCompact" "manual|auto";
      PostCompact = beadsHook "PostCompact" "manual|auto";
      UserPromptSubmit = beadsHook "UserPromptSubmit" null;
    };
  };

  programs.codex = {
    enable = true;

    # A string, not a path or derivation: `context` branches on `lib.isPath`,
    # and a store-path string would deploy the path instead of the text.
    context = lib.concatStringsSep "\n" (map builtins.readFile [
      ../claude/config/CLAUDE.md
      ../agents/config/instructions/codex.md
    ]);

    settings = {
      features.hooks = true;
      model = "gpt-5.6-sol";
      model_reasoning_effort = "high";
      approval_policy = "on-request";
      # Codex appends every project AGENTS.md before applying this cap.
      project_doc_max_bytes = 65536;

      # Activates [permissions.*]. Legacy `sandbox_mode` keys lose to it
      # silently, so keep them absent.
      default_permissions = "workbench";

      permissions.workbench = {
        # An allowlist. Not `extends = ":workspace"`, which grants whole-disk read.
        filesystem =
          {
            ":minimal" = "read";
            glob_scan_max_depth = 4;
          }
          // grant "write" boundary.readWrite
          // grant "read" boundary.readOnly
          // grant "deny" [
            "~/**/.env"
            "~/**/.env.*"
            "~/**/*.pem"
          ];

        # A domains allowlist is ignored silently unless the network proxy
        # feature is on, so network stays off rather than half-allowed.
        network.enabled = false;
      };

      history = {
        persistence = "save-all";
        max_bytes = 10485760;
      };

      tui = {
        notifications = true;
        notification_condition = "unfocused";
      };

      # Codex scrubs the command environment.
      shell_environment_policy.set = {
        MY_AGENT_ARTIFACTS_ROOT = boundary.artifactsRoot;
        MY_CLAUDE_FRICTION_ROOT = boundary.frictionRoot;
      };
    };

    # `pattern` is a token-sequence prefix, not a set of alternatives.
    rules.baseline = ''
      prefix_rule(pattern = ["git", "commit"], decision = "forbidden")
      prefix_rule(pattern = ["git", "add"], decision = "forbidden")
      prefix_rule(pattern = ["rtk"], decision = "allow")
    '';
  };
}
