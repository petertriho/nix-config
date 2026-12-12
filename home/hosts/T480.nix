{ pkgs, ... }: {
  imports = [
    ../profiles/desktop.nix
    ../programs/easyeffects.nix
    ../programs/intel-gpu.nix
  ];
  home.packages = with pkgs; [
    cura-appimage
  ];
  # wayland.windowManager.niri.settings._children = [
  #   { output = { _args = [ "eDP-1" ]; scale = 1; }; }
  # ];
  programs.claude-code = {
    enable = true;
  };
}
