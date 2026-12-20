{
  outputs,
  lib,
  user,
  homePath,
  ...
}:
{
  imports = [
    outputs.homeManagerModules.helpers
    outputs.homeManagerModules.programs
    ../programs/ai
    ../programs/ai/cli-proxy-api.nix
    ../programs/cli/fish.nix
    ../programs/cli/leaf.nix
    ../programs/cli/rbw.nix
    ../programs/cli/scripts.nix
    ../programs/cli/starship.nix
    ../programs/cli/stylix.nix
    ../programs/cli/tmux.nix
    ../programs/cli/tools.nix
    ../programs/cli/vulnscan.nix
    ../programs/cli/yazi.nix
    ../programs/dev/devops.nix
    ../programs/dev/direnv.nix
    ../programs/dev/git.nix
    ../programs/dev/neovim.nix
  ];

  home = {
    username = user;
    homeDirectory = homePath;
    stateVersion = lib.mkDefault "26.05";
  };

  programs.home-manager.enable = true;
}
