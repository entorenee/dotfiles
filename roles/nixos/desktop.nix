{pkgs, ...}: {
  # A graphical NixOS workstation, whatever the hardware. Machine truth --
  # hostname, timezone, locale, disks -- belongs on the host, not here.
  imports = [./base.nix];

  # GNOME is Wayland-only, so no services.xserver.enable: it would only add an
  # Xorg nothing starts. Xwayland comes with the session either way.
  services.displayManager.gdm.enable = true;
  services.desktopManager.gnome.enable = true;

  environment.gnome.excludePackages = with pkgs; [gnome-tour gnome-user-docs];

  # `make rebuild` is how a workstation rebuilds itself.
  environment.systemPackages = [pkgs.gnumake];

  # gpg-agent (modules/home/gnupg) owns SSH_AUTH_SOCK on every home-manager
  # host. gnome-keyring's agent would claim it for the graphical session.
  services.gnome.gcr-ssh-agent.enable = false;

  # The home gnupg module disables gnupg's own CCID driver, so the Yubikey is
  # reached through pcscd. No system gpg-agent: home-manager runs the user's.
  services.pcscd.enable = true;

  services.pipewire = {
    enable = true;
    alsa.enable = true;
    pulse.enable = true;
  };
  security.rtkit.enable = true;

  # hub and uptime take useDHCP on a fixed wire; a workstation may move networks.
  networking.networkmanager.enable = true;

  hardware.graphics.enable = true;
}
