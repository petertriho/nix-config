{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.programs.rea;
  skillsDir = "${cfg.package}/lib/node_modules/rea-agents/skills";
  availableSkills = lib.filterAttrs (_: type: type == "directory") (builtins.readDir skillsDir);
in
{
  options.programs.rea = {
    enable = lib.mkEnableOption "REA reverse-engineering CLI, MCP server, and skills";
    package = lib.mkPackageOption pkgs [ "llm-agents" "rea" ] { };
  };

  config = lib.mkIf cfg.enable {
    home.packages = [ cfg.package ];

    programs.ai = {
      # Rendered to the shared XDG MCP file and the native MCP config of Pi and
      # OpenCode. Claude Code opts out below.
      mcp.rea = {
        command = lib.getExe' cfg.package "rea";
        args = [ "mcp" ];
        clients."claude-code".enable = false;
      };

      skills = lib.mapAttrs (name: _: {
        source = "${skillsDir}/${name}";
        clients = {
          opencode.enable = true;
          claude-code.enable = false;
          codex.enable = false;
          pi.enable = true;
        };
      }) availableSkills;
    };
  };
}
