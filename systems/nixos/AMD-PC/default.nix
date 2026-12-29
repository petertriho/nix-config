{ inputs, ... }:
let
  keymaps = import ../../../modules/system/kanata/keymaps.nix;
in
{
  imports = [
    ../desktop
    ./hardware-configuration.nix
    ./lg-buddy.nix
    ../../../modules/system/openlinkhub.nix
  ];

  # Enable native Wayland because Firefox does not have repaint lag on the
  # fractionally scaled LG output.
  # set-environment reaches login shells, and niri imports it into the
  # systemd user manager, so vicinae-launched apps see it too.
  environment.sessionVariables.MOZ_ENABLE_WAYLAND = "1";

  # font = "iosevka";

  programs.steam.enable = true;

  services.input-remapper.enable = true;
  services.openlinkhub.enable = true;

  services.udev.extraRules = ''
    # Allow browser WebHID configurators to open the MAD 68 Pro R.
    KERNEL=="hidraw*", SUBSYSTEM=="hidraw", ATTRS{idVendor}=="373b", ATTRS{idProduct}=="10d4", MODE="0660", GROUP="users"

    # Allow browser WebHID configurators to open the Womier SK75 TMR.
    KERNEL=="hidraw*", SUBSYSTEM=="hidraw", ATTRS{idVendor}=="3151", ATTRS{idProduct}=="5030", MODE="0660", GROUP="users"

    # Allow browser WebHID configurators to open the Womier SK75 TMR 2.4G dongle.
    KERNEL=="hidraw*", SUBSYSTEM=="hidraw", ATTRS{idVendor}=="3151", ATTRS{idProduct}=="5038", MODE="0660", GROUP="users"
  '';

  services.kanata.keyboards = {
    mad68pror = {
      devices = [
        "/dev/input/by-id/usb-Shenzhen_Yizhita_Technology_Co.__Ltd._MAD_68_Pro_R_2024-04-25-event-kbd"
      ];
      extraDefCfg = "process-unmapped-keys yes";
      config = keymaps.mad68pror;
    };

    sk75tmr = {
      devices = [
        "/dev/input/by-id/usb-_SK75_TMR-event-kbd"
        "/dev/input/by-id/usb-_2.4G_Wireless_Keyboard-event-kbd"
      ];
      extraDefCfg = "process-unmapped-keys yes";
      config = keymaps.sk75tmr;
    };
  };

  system.stateVersion = "25.11";
}
