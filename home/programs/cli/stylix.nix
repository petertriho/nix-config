{ config, lib, ... }:
{
  stylix.targets = {
    bat.enable = true;
    btop.enable = true;
    fish = {
      enable = true;
      colors.override = config.lib.stylix.colors.override {
        base04 = config.lib.stylix.colors.base05;
      };
    };
    fzf.enable = true;
    gitui.enable = true;
    lazygit.enable = true;
    opencode.enable = true;
    starship.enable = true;
    vivid = {
      enable = true;
      colors.override = config.lib.stylix.colors.override {
        base0F = config.lib.stylix.colors.base0D;
      };
    };
    yazi.enable = true;

    neovim.enable = false;
    tmux.enable = false;
    ghostty.enable = false;
    wezterm.enable = false;
    vim.enable = false;
    firefox.enable = false;
  };

  programs.opencode = {
    # The Stylix target still selects its theme through the OpenCode 1
    # `tui.theme`, which OpenCode 2 ignores. The theme file itself works in
    # OpenCode 2, so select it in cli.json.
    tui = lib.mkForce { };
    cli.theme.name = lib.mkIf (config.stylix.enable && config.stylix.targets.opencode.enable) "stylix";
  };
}
