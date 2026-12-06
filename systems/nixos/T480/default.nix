{
  inputs,
  lib,
  ...
}:
{
  # auto-cpufreq retired in favor of TLP. Kept for reference.
  # nixpkgs.overlays = [ inputs.auto-cpufreq.overlays.default ];
  # systemd.services.auto-cpufreq.path = [ pkgs.gawk ];

  imports = [
    ../laptop
    # ./fingerprint.nix
    ./encryption.nix
    ./hardware-configuration.nix
    ./nvidia.nix
    inputs.nixos-hardware.nixosModules.lenovo-thinkpad-t480
  ];

  # The install sets this UUID with `cryptsetup luksFormat --uuid` (#25).
  t480.encryption.luksUuid = "979fec70-4b47-4a48-9f37-d87e8e11c8b6";

  # Each generation copies its initrd, about 216 MB with the NVIDIA modules,
  # to the 2 GiB ESP. secure-boot.nix sets the same limit for Lanzaboote.
  boot.loader.systemd-boot.configurationLimit = 3;

  services.throttled.enable = lib.mkForce false;

  services.kanata.keyboards.thinkpad = {
    devices = [
      "/dev/input/by-path/platform-i8042-serio-0-event-kbd"
    ];
    extraDefCfg = "process-unmapped-keys yes";
    config = (import ../../../modules/system/kanata/keymaps.nix).thinkpad;
  };

  specialisation = {
    powersave.configuration = {
      system.nixos.tags = [ "powersave" ];
      disabledModules = [ ./nvidia.nix ];
    };
  };

  system.stateVersion = "25.11";
}
