{
  config,
  lib,
  ...
}:
{
  # Each profile only names the agent it wraps; the grants it needs are
  # contributed by the modules that own the underlying files.
  programs.nono = {
    enable = true;
    # Tracked target of the `skills-sidebar` plugin directory symlink declared
    # in opencode.nix.
    agentFilesystem.opencode.read = [
      "$HOME/.nix-config/dotfiles/opencode/.config/opencode/plugins"
    ];
    profiles = {
      claude-nix = lib.mkIf config.programs.claude-code.enable {
        agent = "claude";
        extends = "nono-claude-base";
        description = "Claude profile with read access to out-of-store Nix configuration targets";
        abbr = "nnc";
      };
      pi-nix = {
        agent = "pi";
        extends = "nono-pi-base";
        description = "Pi profile with minimal access to out-of-store Nix configuration targets";
        abbr = "nnp";
      };
      opencode-nix = {
        agent = "opencode";
        extends = "nono-opencode-base";
        description = "OpenCode profile with read access to out-of-store Nix configuration targets";
        abbr = "nno";
      };
    };
  };
}
