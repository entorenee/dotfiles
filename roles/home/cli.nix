{
  # Terminal workstation tooling, on top of the baseline. Everything a machine
  # that is actually developed on wants, whether or not it has a display.
  imports = [
    ./base.nix

    ../../modules/home/cli-pkgs.nix
    ../../modules/home/beads
    ../../modules/home/claude
    ../../modules/home/docker
    ../../modules/home/gh
    ../../modules/home/gh-dash
    ../../modules/home/lazygit
    ../../modules/home/lsp-tools
    ../../modules/home/navi
    ../../modules/home/node
    ../../modules/home/rtk
    ../../modules/home/smug
    ../../modules/home/tmux
    ../../modules/home/tmuxinator
    ../../modules/home/typos
    ../../modules/home/worktrunk
  ];
}
