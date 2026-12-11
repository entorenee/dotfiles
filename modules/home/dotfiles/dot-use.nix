{pkgs, ...}: let
  # A sibling of default.nix rather than part of it: default.nix is imported by
  # `minimal`, which must not assume a ~/dotfiles checkout, so dot-use is
  # imported one tier up by roles/home/base.nix.
  dotUse = pkgs.writeShellApplication {
    name = "dot-use";
    runtimeInputs = [pkgs.git pkgs.coreutils];
    text = builtins.readFile ./scripts/dot-use.sh;
  };
in {
  home.packages = [dotUse];
}
