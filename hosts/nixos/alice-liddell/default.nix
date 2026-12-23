{
  system = "x86_64-linux";
  nixosImports = [./configuration.nix];
  username = "skyler";
  homeImports = [
    ../../../roles/home/gui.nix
    ../../../roles/home/personal.nix
    ../../../roles/home/personal-desktop.nix
    ../../../modules/home/mise
    ../../../modules/home/rmpc
    ../../../modules/home/rmpc/nas.nix
    ./home.nix
  ];
  # modules/home/linux-gui-pkgs.nix installs protonmail-desktop on every Linux
  # GUI host, and this overlay fixes its .desktop file.
  overlays = [(import ../../../overlays/protonmail-desktop.nix)];
}
