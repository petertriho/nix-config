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
    ./secure-boot.nix
    ./hardware-configuration.nix
    ./nvidia.nix
    inputs.nixos-hardware.nixosModules.lenovo-thinkpad-t480
  ];

  t480.encryption = {
    # The install sets this UUID with `cryptsetup luksFormat --uuid` (#25).
    luksUuid = "979fec70-4b47-4a48-9f37-d87e8e11c8b6";
    # Read from /run/log/systemd/tpm2-measure.log after the first measured
    # passphrase unlock on 2026-12-07. Set it again after a reformat.
    volumeKeyId = "1db928fd04442e0fabdea476520933b42fc288eb557963569e811b24a3212130";
  };

  # #25 retains three boot generations. secure-boot.nix sets the same limit
  # for Lanzaboote.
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
