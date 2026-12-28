{
  lib,
  pkgs,
  ...
}: {
  # Linux-desktop-only packages. The importing role is the GUI gate, so no
  # `config.my.gui` check is needed — but `pkgs.stdenv.hostPlatform.isLinux` is still
  # required, because that role also reaches the Macs.
  home.packages = lib.optionals pkgs.stdenv.hostPlatform.isLinux (with pkgs; [
    arduino-ide
    audacity
    caffeine-ng
    calibre
    unstable.freefilesync
    insomnia
    jellyfin-desktop
    libnotify # notify-send, for the claude-code Notification hook banner
    libreoffice
    nextcloud-client
    obsidian
    pinentry-gnome3
    protonmail-desktop
    # nixpkgs pname "proton-vpn" doesn't match the project's metadata name,
    # so the new pythonMetadataCheckPhase fails. Drop once fixed upstream.
    (unstable.proton-vpn.overridePythonAttrs {dontCheckPythonMetadata = true;})
    rpi-imager
    signal-desktop
    slack
    veracrypt
    zoom-us
  ]);

  # proton-mail.png is actually SVG content; placing it in hicolor/scalable lets
  # GNOME find it reliably (pixmaps/ is not consistently searched from Nix profiles).
  xdg.dataFile."icons/hicolor/scalable/apps/proton-mail.svg" = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
    source = "${pkgs.protonmail-desktop}/share/pixmaps/proton-mail.png";
  };
}
