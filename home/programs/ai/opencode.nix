{
  config,
  pkgs,
  ...
}:
let
  allowNixStore = action: {
    inherit action;
    resource = "/nix/store/**";
    effect = "allow";
  };
in
{
  home.file = {
    ".config/opencode/plugins/skills-sidebar".source =
      config.lib.meta.mkDotfilesSymlink "opencode/.config/opencode/plugins/skills-sidebar";
  };
  programs.opencode = {
    enable = true;
    # package = pkgs.unstable.opencode;
    package = pkgs.llm-agents.opencode;
    # The upstream integration renders the OpenCode 1 MCP shape.
    # modules/home-manager/programs/ai.nix renders `mcp.servers` instead.
    enableMcpIntegration = false;
    settings = {
      share = "manual";
      update = "disable";
      # snapshots = false;
      plugins = [
        # "@bastiangx/opencode-unmoji"
        # No OpenCode 2 release (checked 2026-12-06).
        # "@franlol/opencode-md-table-formatter"
        # "@mohak34/opencode-notifier"
        # "@slkiser/opencode-quota"
        # "@tarquinen/opencode-dcp"
      ];
      # Agent permission rules are ordered: the last matching rule wins.
      agents = {
        title.model = "openai/gpt-6-luna";
        plan.permissions = [
          {
            action = "edit";
            resource = "*";
            effect = "deny";
          }
          {
            action = "edit";
            resource = ".artifacts/**";
            effect = "allow";
          }
        ];
        build.permissions = map allowNixStore [
          "external_directory"
          "read"
          "glob"
        ];
      };
    };
    # cli.json stays writable. modules/home-manager/programs/opencode.nix
    # merges these keys into it.
    cli = {
      # Nix owns the whole array, also where no module adds a plugin.
      plugins = [
        # No OpenCode 2 release (checked 2026-12-06).
        # "@ishaksebsib/opencode-tree"
        # "@slkiser/opencode-quota"
        #   "oc-tps"
      ];
      diffs.wrap = "word";
      session = {
        sidebar = "auto";
        scrollbar = false;
        thinking = "hide";
      };
      animations = true;
    };
  };
  xdg.configFile = { };
  # // lib.mapAttrs' (
  #   name: _:
  #   lib.nameValuePair "opencode/agents/${name}" {
  #     source = config.lib.meta.mkDotfilesSymlink "opencode/.config/opencode/agents/${name}";
  #   }
  # ) (builtins.readDir ../../../dotfiles/opencode/.config/opencode/agents)
  # // lib.mapAttrs' (
  #   name: _:
  #   lib.nameValuePair "opencode/skills/${name}" {
  #     source = config.lib.meta.mkDotfilesSymlink "opencode/.config/opencode/skills/${name}";
  #   }
  # ) (builtins.readDir ../../../dotfiles/opencode/.config/opencode/skills);
}
