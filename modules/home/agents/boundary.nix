# The filesystem boundary every agent on this machine runs inside, stated once.
# Each agent module derives its own sandbox syntax from these lists.
{config}: rec {
  # Absolute, not `~/…`: these reach JSON and TOML, where nothing expands a tilde.
  artifactsRoot = "${config.xdg.dataHome}/agents/artifacts";
  frictionRoot = "${config.home.homeDirectory}/claude-friction";

  readWrite =
    [
      "${config.home.homeDirectory}/dotfiles"
      artifactsRoot
      frictionRoot
      "/tmp"
      "/private/tmp"
    ]
    ++ config.my.agents.workspaces;

  readOnly = [
    "/nix/store"
    "${config.home.homeDirectory}/.config/gh"
  ];
}
