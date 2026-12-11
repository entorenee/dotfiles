{pkgs, ...}: let
  # docker comes from the host's engine, so it is not a runtimeInput. xargs is
  # the host's too: macOS and GNU xargs both take -r.
  dockerClean = pkgs.writeShellApplication {
    name = "docker-clean";
    text = builtins.readFile ./scripts/docker-clean.sh;
  };

  dreload = pkgs.writeShellApplication {
    name = "dreload";
    text = builtins.readFile ./scripts/dreload.sh;
  };
in {
  home.packages = [dockerClean dreload];

  programs.zsh.shellAliases = {
    dc = "docker compose";
    dcu = "docker compose up -d";
    dcd = "docker compose down";
    dcl = "docker compose logs -f";
    dce = "docker compose ps --filter status=exited";
  };
}
