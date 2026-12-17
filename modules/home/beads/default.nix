{pkgs, ...}: {
  # The bd CLI and the formulas any repo can pour. Nothing here is tied to an AI
  # tool; Claude's hooks and permissions for bd stay in modules/home/claude.
  home.packages = [
    pkgs.unstable.beads # stable 26.05 lags (1.0.x) behind its Dolt-era releases
  ];

  # bd's user search path, so every repo resolves these. Repo-specific formulas
  # stay in that repo's .beads/formulas.
  home.file.".beads/formulas".source = ./formulas;

  # This prevents failing builds in CIs which monitor every branch.
  # The data itself lives in `refs/dolt/data` and is unaffected.
  home.sessionVariables.DOLT_REMOTE_INFO_BRANCH = "";
}
