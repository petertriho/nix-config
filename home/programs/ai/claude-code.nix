{
  lib,
  pkgs,
  ...
}:
{
  programs.claude-code = {
    enable = lib.mkDefault false;
    package = pkgs.llm-agents.claude-code;
    enableMcpIntegration = true;
  };
}
