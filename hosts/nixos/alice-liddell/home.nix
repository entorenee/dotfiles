{
  config,
  lib,
  ...
}: {
  # A workstation keeps its checkout at ~/dotfiles/main, so config links stay
  # live instead of the NixOS default of store copies.
  my.dotfiles.mutable = true;

  # No friction deploy key on this host, so the claude-friction sync could only
  # fail. Delete with the friction-log module (dotfiles-di5.1).
  services.git-sync.enable = lib.mkForce false;

  # Hand-placed user identity, like hester-prynne's: the home-manager agenix
  # module cannot read the root-owned sshd host key.
  age.identityPaths = ["${config.home.homeDirectory}/.config/age/keys.txt"];
}
