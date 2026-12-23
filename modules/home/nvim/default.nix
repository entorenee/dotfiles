{
  config,
  lib,
  pkgs,
  ...
}: {
  # The configured editor: LazyVim config plus the shell helpers that assume it.
  # The bare binary lives in ./package.nix, which roles/home/minimal.nix imports
  # on its own for hosts that must not fetch plugins — see the note there.
  imports = [./package.nix];

  # nvim-treesitter's `main` branch compiles every parser with this CLI and has
  # no fallback, so without it :TSUpdate and the install list in
  # config/lua/plugins/ui.lua fail. The CLI in turn needs a C compiler: macOS
  # has the Xcode command-line tools, but NixOS ships none, so Linux takes gcc.
  home.packages = [pkgs.tree-sitter] ++ lib.optional pkgs.stdenv.hostPlatform.isLinux pkgs.gcc;

  programs.zsh.initContent = ''
    vlist () {
      nvim -p $(rg -l "$1")
    }
  '';

  xdg.configFile."nvim".source = config.lib.dotfiles.link ./config;
}
