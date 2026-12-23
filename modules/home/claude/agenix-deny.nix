{
  lib,
  pkgs,
  ...
}: {
  # Decrypted agenix secrets. The read sandbox is deny-only, so agenix's
  # runtime dir is readable unless named. The wildcard stands in for the uid,
  # which home-manager does not know; on Linux a sandbox path may hold a
  # wildcard only after its first component.
  programs.claude-code.settings = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
    sandbox.filesystem.denyRead = ["/run/user/*/agenix.d"];
    # Both spellings: `agenix/` is a symlink into `agenix.d/<generation>/`.
    permissions.deny = [
      "Read(//run/user/*/agenix.d/**)"
      "Read(//run/user/*/agenix/**)"
    ];
  };
}
