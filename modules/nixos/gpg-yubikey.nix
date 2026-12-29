# Shared GPG + Yubikey smartcard support for NixOS hosts: pcscd (so gpg-agent
# can talk to the Yubikey over CCID) and the tools. No agent here:
# modules/home/gnupg runs it on home-manager hosts, and a system one would
# define the same user units. A host without home-manager enables its own.
{pkgs, ...}: {
  services.pcscd.enable = true;

  environment.systemPackages = with pkgs; [
    gnupg
    pinentry-curses
    yubikey-manager
    yubikey-personalization
  ];
}
