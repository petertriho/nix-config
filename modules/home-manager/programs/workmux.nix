{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.programs.workmux;
in
{
  options.programs.workmux = {
    enable = lib.mkEnableOption "workmux";
    package = lib.mkPackageOption pkgs.llm-agents "workmux" {
      pkgsText = "pkgs.llm-agents";
    };
  };

  config = lib.mkIf cfg.enable (
    lib.mkMerge [
      {
        home.packages = [ cfg.package ];
        xdg.configFile."workmux/config.yaml".source =
          config.lib.meta.mkDotfilesSymlink "workmux/.config/workmux/config.yaml";

        # Every harness runs workmux status hooks, so these grants are shared.
        # The state dir is appended to on each hook; the config is an
        # out-of-store symlink that no agent profile would otherwise reach, and
        # a denied read is silent — workmux just falls back to its defaults.
        programs.nono.sharedFilesystem = {
          allow = [ "$HOME/.local/state/workmux" ];
          read_file = [ "$HOME/.config/workmux/config.yaml" ];
        };
      }
      (lib.mkIf config.programs.opencode.enable {
        # OpenCode 2 loads `index.ts` as the server part and `tui.ts` as the TUI
        # part of a plugin directory.
        xdg.configFile."opencode/plugins/workmux-status".source =
          "${cfg.package.src}/resources/opencode/v2/workmux-status";
      })
      (lib.mkIf config.programs.pi-coding-agent.enable {
        home.file."${config.programs.pi-coding-agent.configDir}/extensions/workmux-status.ts".source =
          "${cfg.package.src}/resources/pi/extensions/workmux-status.ts";
      })
      (lib.mkIf config.programs.claude-code.enable {
        programs.claude-code.settings.hooks =
          let
            # Paseo and Orca agents read the same settings.json. Skip them, so
            # they never set the status of a tmux window. A clean environment
            # is not enough: without TMUX_PANE, workmux can find a window from
            # the working directory. Orca sets ORCA_TERMINAL_HANDLE in its
            # terminals and ORCA_AGENT_SESSION_ID in its chats. A tmux server
            # started in an Orca terminal inherits ORCA_TERMINAL_HANDLE, so an
            # agent in a tmux pane still reports.
            setStatus = status: {
              hooks = [
                {
                  type = "command";
                  command = ''[ -n "''${PASEO_AGENT_ID:-}" ] || { [ -z "''${TMUX_PANE:-}" ] && [ -n "''${ORCA_TERMINAL_HANDLE:-}''${ORCA_AGENT_SESSION_ID:-}" ]; } || workmux set-window-status ${status}'';
                }
              ];
            };
          in
          {
            Notification = [
              ((setStatus "waiting") // { matcher = "permission_prompt|elicitation_dialog"; })
            ];
            PostToolUse = [ (setStatus "working") ];
            UserPromptSubmit = [ (setStatus "working") ];
            Stop = [ (setStatus "done") ];
          };
      })
    ]
  );
}
