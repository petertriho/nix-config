{ config, ... }:
{
  imports = [
    ./base.nix
    # ../programs/desktop/alacritty.nix
    ../programs/desktop/ghostty.nix
    # ../programs/dev/colima.nix
    # ../programs/desktop/wezterm.nix
  ];

  home.file.".hushlogin".text = "";

  # The Homebrew cask installs the app, so Nix manages only the skills.
  programs.orca = {
    enable = true;
    package = null;
  };

  xdg.configFile = {
    "aerospace".source = config.lib.meta.mkDotfilesSymlink "aerospace/.config/aerospace";
    "rift".source = config.lib.meta.mkDotfilesSymlink "rift/.config/rift";
  };
}
