{
  lib,
  config,
  pkgs,
  ...
}:
lib.mkIf pkgs.stdenv.hostPlatform.isDarwin {
  xdg.configFile."karabiner".source = config.lib.dotfiles.link ./config;
}
