{
  imports = [
    ./hardware-configuration.nix
    ../../../roles/nixos/desktop.nix
  ];

  networking.hostName = "alice-liddell";
  time.timeZone = "America/Los_Angeles";
  i18n.defaultLocale = "en_US.UTF-8";

  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;

  # Unlike the Pis, users.mutableUsers stays at its default of true: this box
  # keeps the passwords set on it with `passwd`, for the GDM login and sudo.
  users.users.skyler = {
    isNormalUser = true;
    description = "Skyler Lemay";
    extraGroups = ["wheel" "networkmanager"];
    openssh.authorizedKeys.keyFiles = [
      ../../../modules/home/ssh/public-ssh-keys/id_rsa_yubikey_personal.pub
    ];
  };

  # On for a desk machine because agenix's age.identityPaths defaults to
  # services.openssh.hostKeys; without sshd there is no host key to decrypt
  # with. Hardened the same way as hub and uptime.
  services.openssh = {
    enable = true;
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "no";
    };
  };

  # Carried over from the installer's configuration.
  services.printing.enable = true;
}
