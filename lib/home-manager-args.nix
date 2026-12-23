{
  lib,
  navi-cheatsheets,
  tmux-powerkit,
}: system: username: {
  inherit lib username tmux-powerkit;
  navi-cheatsheets = navi-cheatsheets.packages.${system}.default;
}
