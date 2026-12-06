{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.programs.opencode;

  # The llm-agents binary package ships no JSON schemas. The checks run only
  # when the configured package provides them.
  schemas = if cfg.package == null then { } else cfg.package.passthru.jsonschema or { };

  # OpenCode 1 keys. The OpenCode 2 config schema still accepts them, so only
  # this check catches them in the native OpenCode 2 configuration.
  v1Keys = lib.filter (
    key:
    lib.elem key [
      "agent"
      "autoshare"
      "autoupdate"
      "command"
      "layout"
      "mode"
      "permission"
      "plugin"
      "provider"
      "reference"
      "small_model"
      "snapshot"
      "tools"
    ]
  ) (lib.attrNames cfg.settings);
  mcpSettings = cfg.settings.mcp or { };
  v1McpKeys = lib.subtractLists [ "servers" "timeout" ] (lib.attrNames mcpSettings);
  enabledMcpServers = lib.attrNames (
    lib.filterAttrs (_: server: server ? enabled) (mcpSettings.servers or { })
  );

  cliFormat = lib.hm.generators.mkDAGOrderedJsonFormat {
    inherit pkgs;
    schema = schemas.cli or null;
  };
  cliJson = cliFormat.generate "opencode-cli.json" (
    {
      "$schema" = "https://opencode.ai/v2/cli.json";
    }
    // cfg.cli
  );
in
{
  # Augments the upstream `programs.opencode` module for OpenCode 2.
  #
  # opencode.json belongs to the background service and stays a read-only
  # store link. cli.json belongs to the terminal client, which rewrites it
  # from the TUI. The upstream read-only link is disabled, and
  # `mkMutableJsonConfig` merges the declared keys into the real file on every
  # switch: declared keys win, declared arrays replace the arrays in the file,
  # and undeclared keys stay. An unparseable file fails the switch and stays
  # unchanged.
  #
  # Do not use the upstream `mutableSettings` option. It passes the declared
  # cli.json keys in OPENCODE_CLI_CONFIG_CONTENT, a session variable that only
  # new login sessions get.
  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = v1Keys == [ ];
        message = "programs.opencode.settings uses OpenCode 1 keys: ${lib.concatStringsSep ", " v1Keys}. Use the native OpenCode 2 keys, see https://opencode.ai/docs/migrate-v1.";
      }
      {
        assertion = v1McpKeys == [ ] && enabledMcpServers == [ ];
        message = "programs.opencode.settings.mcp uses the OpenCode 1 shape (keys: ${lib.concatStringsSep ", " v1McpKeys}; servers with `enabled`: ${lib.concatStringsSep ", " enabledMcpServers}). Declare servers under mcp.servers, with `disabled = true` for a disabled server.";
      }
      {
        assertion = !cfg.enableMcpIntegration;
        message = "programs.opencode.enableMcpIntegration renders the OpenCode 1 MCP shape. modules/home-manager/programs/ai.nix renders programs.mcp.servers into mcp.servers.";
      }
    ];

    programs.opencode.validateFiles.config = lib.mkDefault (schemas ? config);

    xdg.configFile."opencode/cli.json".enable = lib.mkIf (cfg.cli != { }) false;

    home.activation.opencodeMutableCli = lib.mkIf (cfg.cli != { }) (
      lib.hm.dag.entryAfter [ "linkGeneration" ] (
        config.lib.meta.mkMutableJsonConfig {
          path = "${config.xdg.configHome}/opencode/cli.json";
          staticSettings = cliJson;
        }
      )
    );
  };
}
