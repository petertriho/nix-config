{
  inputs,
  lib,
  pkgs,
  ...
}:
{
  imports = [
    ../base.nix
    ./audio.nix
    ./bluetooth.nix
    ./bootloader.nix
    ./greetd.nix
    ./i18n.nix
    ./keyboard.nix
    ./keymods.nix
    ./networking.nix
    ./niri.nix
    # inputs.nix-flatpak.nixosModules.nix-flatpak
  ];

  services = {
    desktopManager = {
      gnome.enable = false;
      plasma6.enable = false;
      cosmic.enable = false;
    };
    xserver = {
      enable = false;
      xkb = {
        layout = "au";
        variant = "";
      };
    };
    gnome.gnome-keyring.enable = true;
    gvfs.enable = true;
    # Discover printers with `ippfind` or at http://localhost:631/admin after rebuilding.
    avahi = {
      enable = true;
      nssmdns4 = true;
      openFirewall = true;
    };
    # flatpak = {
    #   enable = true;
    #   remotes = [
    #     {
    #       name = "flathub";
    #       location = "https://dl.flathub.org/repo/flathub.flatpakrepo";
    #     }
    #   ];
    #   packages = [ ];
    # };
    fwupd.enable = true;
    printing = {
      enable = true;
      drivers = [ pkgs.cups-brother-mfc9335cdw ];
    };
  };

  # openresolv sends SIGHUP to the PID in /run/avahi-daemon/pid. A SIGHUP during
  # startup kills avahi and leaves the file, which the hardened unit cannot remove.
  systemd.services.avahi-daemon.serviceConfig.ExecStartPre =
    "+${pkgs.coreutils}/bin/rm -f /run/avahi-daemon/pid";

  # security.pam.services.login.enableGnomeKeyring = true;

  # Vicinae finds this wrapper by name. It needs the capability to paste from the
  # clipboard history and to expand snippets.
  security.wrappers.vicinae-input-server = {
    source = "${pkgs.vicinae}/libexec/vicinae/vicinae-input-server";
    capabilities = "cap_dac_override+ep";
    owner = "root";
    group = "root";
  };

  # Every profile stays installed so apps outside Nix can use any of them.
  fonts.packages = lib.unique (
    lib.concatMap (profile: [
      profile.monospace.package
      profile.sansSerif.package
    ]) (lib.attrValues (import ../../base/font-profiles.nix { inherit pkgs; }))
  );

  environment.systemPackages = with pkgs; [
    baobab # disk usage analyzer
    dconf-editor # graphical dconf settings editor
    file-roller # archive manager
    gnome-calculator # calculator
    gnome-disk-utility # disk and partition manager
    loupe # image viewer
    nautilus # file manager
    networkmanagerapplet # NetworkManager tray applet
    pwvucontrol # PipeWire volume control
    seahorse # GNOME keyring/password manager
  ];

  environment.sessionVariables = {
    NIXOS_OZONE_WL = "1";
  };
}
