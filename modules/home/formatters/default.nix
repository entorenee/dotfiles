{pkgs, ...}: {
  # The binaries conform.nvim shells out to on save, and that `make fmt` runs.
  # nvim's LSP servers and linters live in modules/home/lsp-tools.
  #
  # modules/home/yamlfmt is separate only because it also deploys a config file;
  # which tier both belong to is decided in roles/home/base.nix.
  home.packages = with pkgs; [
    alejandra # nix
    prettier # markdown, json, css, html, js/ts
    shfmt # sh, bash, zsh
    stylua # lua
    taplo # toml
  ];
}
