# codex from nixpkgs-unstable; needs the base overlay overlays/unstable.nix.
final: _prev: {
  inherit (final.unstable) codex;
}
