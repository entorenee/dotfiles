{
  lib,
  pkgs,
  ...
}: {
  # What every NixOS host is, whatever the hardware. Board-specific policy lives
  # in a role that imports this one (roles/nixos/pi.nix for the Raspberry Pis).

  environment.systemPackages = with pkgs; [neovim tmux];

  nix.settings.experimental-features = ["nix-command" "flakes"];

  # The release the machine was first installed with, so a host installed later
  # overrides it from its own configuration.nix.
  system.stateVersion = lib.mkDefault "26.05";
}
