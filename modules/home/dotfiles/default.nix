{
  config,
  lib,
  pkgs,
  ...
}: let
  repoRoot = ../../..;
  # One indirection for every mutable link, so a rebuild from another checkout
  # (a worktree) repoints them all by moving this symlink. Eval stays pure: the
  # store only ever records this fixed path, never where it resolves.
  pointer = "${config.xdg.stateHome}/dotfiles/active";

  # nvim is deliberately not a runtimeInput: the scripts must drive the
  # configured editor on PATH, the one the lockfile belongs to.
  lazyRun = "${./scripts/lazy-run.lua}";

  # See scripts/dot-sync.sh; `make rebuild` runs it after the switch.
  dotSync = pkgs.writeShellApplication {
    name = "dot-sync";
    runtimeInputs = [pkgs.coreutils pkgs.diffutils];
    runtimeEnv.LAZY_RUN = lazyRun;
    text = builtins.readFile ./scripts/dot-sync.sh;
  };

  # See scripts/dot-bump.sh. nix is not pinned either: the bump should use the
  # host's own nix.
  dotBump = pkgs.writeShellApplication {
    name = "dot-bump";
    runtimeInputs = [pkgs.git pkgs.coreutils];
    runtimeEnv.LAZY_RUN = lazyRun;
    text = builtins.readFile ./scripts/dot-bump.sh;
  };
in {
  home.packages = [dotSync dotBump];

  # `link ./config` from any module in this repo: a live symlink through the
  # pointer where the machine has a checkout, a store copy where it does not.
  lib.dotfiles.link = path:
    if config.my.dotfiles.mutable
    then
      config.lib.file.mkOutOfStoreSymlink
      "${pointer}/${lib.removePrefix "./" (lib.path.removePrefix repoRoot path)}"
    else path;

  # Seed only — never overwrite. `make rebuild` owns repointing, so an
  # activation from a worktree does not silently snap the pointer back.
  home.activation.seedDotfilesPointer = lib.mkIf config.my.dotfiles.mutable (
    lib.hm.dag.entryBefore ["linkGeneration"] ''
      if [ ! -e ${lib.escapeShellArg pointer} ] && [ ! -L ${lib.escapeShellArg pointer} ]; then
        run mkdir -p ${lib.escapeShellArg (builtins.dirOf pointer)}
        run ln -s ${lib.escapeShellArg "${config.home.homeDirectory}/dotfiles/main"} ${lib.escapeShellArg pointer}
      fi
    ''
  );
}
