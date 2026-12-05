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
    ./hardware-configuration.nix
    ./nvidia.nix
    inputs.nixos-hardware.nixosModules.lenovo-thinkpad-t480
  ];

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
