{ pkgs, ... }:
{
  environment.systemPackages = with pkgs; [
    kanata
  ];

  hardware.keyboard.qmk = {
    enable = true;
    keychronSupport = true;
  };

  # Hosts add their own keyboards to `services.kanata.keyboards`.
  services.kanata.enable = true;
}
