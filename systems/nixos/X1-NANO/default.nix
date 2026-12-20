{
  inputs,
  ...
}:
{
  imports = [
    ../laptop
    # ./fingerprint.nix
    ./hardware-configuration.nix
    inputs.nixos-hardware.nixosModules.lenovo-thinkpad-x1-nano-gen1
  ];

  services.kanata.keyboards.thinkpad = {
    devices = [
      "/dev/input/by-path/platform-i8042-serio-0-event-kbd"
    ];
    extraDefCfg = "process-unmapped-keys yes";
    config = (import ../../../modules/system/kanata/keymaps.nix).thinkpad;
  };

  system.stateVersion = "25.11";
}
