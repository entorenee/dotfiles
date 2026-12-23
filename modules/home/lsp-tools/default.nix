{pkgs, ...}: {
  # The LSP servers and linters nvim starts (nvim/config/lua/plugins/lsp.lua,
  # and nvim-lint in editor.lua). Not Mason: its prebuilt binaries cannot run
  # on NixOS. Formatters for conform.nvim live in modules/home/formatters.
  home.packages = with pkgs; [
    # LSP servers
    lua-language-server # lua_ls
    nil # nil_ls
    tailwindcss-language-server # tailwindcss
    typescript-language-server # ts_ls
    vscode-langservers-extracted # html, cssls, jsonls

    # Linters (nvim-lint)
    actionlint # .github/workflows, via editor.lua's path branch
    checkmake # make
    eslint_d # js/ts
    htmlhint # html
    sqlfluff # sql
  ];
}
