{
  # A workstation keeps its checkout at ~/dotfiles/main, so config links stay
  # live instead of the NixOS default of store copies.
  my.dotfiles.mutable = true;
}
