{pkgs, ...}: let
  # npm is not a runtimeInput: the report should come from the project's own
  # node toolchain, the one on PATH.
  analyzeNpmDeps = pkgs.writeShellApplication {
    name = "analyze-npm-deps";
    runtimeInputs = [pkgs.jq pkgs.coreutils pkgs.gnugrep];
    text = builtins.readFile ./scripts/analyze-npm-deps.sh;
  };
in {
  home.packages = with pkgs; [
    nodejs
    pnpm
    analyzeNpmDeps
  ];

  programs.zsh.shellAliases = {
    ni = "npm install";
    nis = "npm install --save";
    nid = "npm install --save-dev";
    ns = "npm start";
    nr = "npm run";
    nt = "npm test";
  };
}
