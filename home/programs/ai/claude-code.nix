{
  lib,
  pkgs,
  ...
}:
{
  programs.claude-code = {
    enable = lib.mkDefault false;
    package = pkgs.llm-agents.claude-code;
    # The upstream integration renders every shared server.
    # modules/home-manager/programs/ai.nix renders `mcpServers` instead and obeys
    # `programs.ai.mcp.<name>.clients."claude-code".enable`.
    enableMcpIntegration = false;
  };
}
