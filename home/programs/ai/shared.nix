{ pkgs, ... }:
let
  llmAgents = with pkgs.llm-agents; [
    claude-history
    pi-acp
    tokscale
    # docker-sbx
    # terminal-browser
    # openspec
    # zat # code outline viewer
  ];
in
{
  home = {
    packages =
      with pkgs;
      [
        nodejs
        # Skill scripts run `python3` from PATH. Their modules must be part of
        # the interpreter: it does not read the profile's site-packages.
        (python3.withPackages (ps: [ ps.pyyaml ]))
        strix
        # tokscale
      ]
      ++ llmAgents;
    sessionVariables = {
      OPENSPEC_TELEMETRY = 0;
    };
  };
  programs = {
    ai.lsp = {
      bashls = {
        command = "bash-language-server";
        args = [ "start" ];
        filetypes = [
          "sh"
          "bash"
        ];
      };
      # basedpyright = {
      #   command = "basedpyright-langserver";
      #   args = [
      #     "--stdio"
      #   ];
      #   filetypes = [
      #     "python"
      #     "pyi"
      #   ];
      # };
      lua-lsp = {
        command = "lua-language-server";
        args = [ ];
        filetypes = [ "lua" ];
      };
      # Plain nixd: agents start servers with a static command, and nixd reads per-repo
      # settings only through `workspace/configuration`. Neovim adds those settings itself.
      nixd = {
        command = "nixd";
        args = [ ];
        filetypes = [ "nix" ];
      };
      pyrefly = {
        command = "pyrefly";
        args = [ "lsp" ];
        filetypes = [
          "python"
          "pyi"
        ];
      };
      terraformls = {
        command = "terraform-ls";
        args = [
          "serve"
        ];
        filetypes = [
          "terraform"
          "tf"
        ];
      };
      tsc = {
        command = "tsc";
        args = [
          "--lsp"
          "--stdio"
        ];
        filetypes = [
          "javascript"
          "javascriptreact"
          "typescript"
          "typescriptreact"
        ];
      };
      # vtsls = {
      #   command = "vtsls";
      #   args = [ "--stdio" ];
      #   filetypes = [
      #     "javascript"
      #     "javascriptreact"
      #     "typescript"
      #     "typescriptreact"
      #   ];
      # };
    };
    mcp = {
      enable = true;
      servers = {
        # atlassian = {
        #   url = "https://mcp.atlassian.com/v1/sse";
        #   type = "sse";
        #   headers = {
        #     Authorization = "Bearer {env:ATLASSIAN_API_TOKEN}";
        #   };
        #   disabled = true;
        # };
        # ck = {
        #   command = "ck";
        #   args = [ "--serve" ];
        #   disabled = true;
        # };
      };
    };
  };
}
