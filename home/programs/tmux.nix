{
  pkgs,
  config,
  lib,
  ...
}:
let
  colors = config.lib.stylix.colors.withHashtag;
in
{
  home = {
    packages = with pkgs; [
      gitmux
      sesh
    ];
    file = {
      # %hidden keeps the variables out of the global environment of panes.
      ".tmux/stylix.tmux".text = ''
        %hidden stylix_bg="${colors.base00}"
        %hidden stylix_bg_alt="${colors.base01}"
        %hidden stylix_bg_darker="${colors.base10}"
        %hidden stylix_selection="${colors.base02}"
        %hidden stylix_comment="${colors.base03}"
        %hidden stylix_fg_alt="${colors.base04}"
        %hidden stylix_fg="${colors.base05}"
        %hidden stylix_fg_light="${colors.base06}"
        %hidden stylix_red="${colors.base08}"
        %hidden stylix_orange="${colors.base09}"
        %hidden stylix_yellow="${colors.base0A}"
        %hidden stylix_green="${colors.base0B}"
        %hidden stylix_cyan="${colors.base0C}"
        %hidden stylix_blue="${colors.base0D}"
        %hidden stylix_magenta="${colors.base0E}"

        ${builtins.readFile ../../dotfiles/tmux/.tmux/stylix.tmux}
      '';
      ".tmux/copy-mode-vi.tmux".source = config.lib.meta.mkDotfilesSymlink "tmux/.tmux/copy-mode-vi.tmux";
      # The palette plugin reads this file each time it opens, so edits apply without a switch.
      ".tmux/palette-commands.tsv".source =
        config.lib.meta.mkDotfilesSymlink "tmux/.tmux/palette-commands.tsv";
      ".gitmux.conf".source = config.lib.meta.mkDotfilesSymlink "tmux/.gitmux.conf";
    };
  };
  programs.agent-indicator.enable = false;
  programs.agent-wizard.enable = true;

  xdg.configFile."sesh".source = config.lib.meta.mkDotfilesSymlink "sesh/.config/sesh";

  programs.tmux = {
    enable = true;
    sensibleOnTop = false;
    terminal = "tmux-256color";
    plugins = with pkgs.tmuxPlugins; [
      {
        plugin = sensible;
        extraConfig =
          # tmux
          ''
            # TODO: remove when https://github.com/nix-community/home-manager/pull/4670 is added
            set -g prefix C-a

            # Theme
            source-file "~/.tmux/stylix.tmux"

            # Sesh
            bind-key -N "Sesh" "g" run-shell "sesh-connect-fzf"

            # Explorer
            bind-key -N "Explorer" "e" run-shell "tmux-popup-file-picker"
          '';
      }
      pain-control
      {
        plugin = sessionist-fork;
        extraConfig =
          # tmux
          ''
            set -g @sessionist-goto "G"
          '';
      }
      yank
      # {
      #   plugin = easy-motion;
      #   extraConfig =
      #     # tmux
      #     ''
      #       set -g @easy-motion-prefix "Space"
      #       set -g @easy-motion-verbose "true"
      #       set -g @easy-motion-default-motion "bd-f"
      #     '';
      # }
      {
        plugin = fingers;
        extraConfig =
          # tmux
          ''
            set -g @fingers-key "F"
            set -g @fingers-jump-key "J"
            set -g @fingers-pattern-0 '(sha256|sha384|sha512)-[A-Za-z0-9\+/]+={0,2}( +[!-~]*)?'
          '';
      }
      {
        plugin = fuzzback;
        extraConfig =
          # tmux
          ''
            set -g @fuzzback-bind "b"
            set -g @fuzzback-popup 1
            set -g @fuzzback-popup-size "80%"
          '';
      }
      {
        plugin = flash-tmux;
        extraConfig =
          # tmux
          ''
            set -g @flash-key "Space"
            set -g @flash-copy-key "Space"
          '';
      }
      # TODO: investigate why this needs to be put after sensible (cannot put in the hm module)
      # {
      #   plugin = agent-indicator;
      #   extraConfig =
      #     # tmux
      #     ''
      #       set -g @agent-indicator-icons 'claude=✻,codex=,opencode=󰚩,pi=󰏿,default=󰆍'
      #       set -g @agent-indicator-notification-enabled 'off'
      #     '';
      # }
      {
        plugin = agent-wizard;
        extraConfig =
          # tmux
          ''
            set -g @agent-wizard "i"
            set -g @agent-wizard-auto-install "off"
            # taw comes from home.packages, so the plugin leaves PATH alone.
            set -g @agent-wizard-path "off"
          '';
      }
      cheatsheet
      # prefix Enter opens the palette (@palette-key). It lists the prefix and
      # root bindings and the curated commands that home.file links above.
      palette
    ];
    extraConfig =
      let
        icons = {
          claude = "✻";
          codex = "";
          opencode = "󰚩";
          pi = "󰏿";
          git = "";
          nvim = "";
          vi = "";
          vim = "";
        };
        iconChain = lib.concatStringsSep "," (
          lib.mapAttrsToList (cmd: icon: "#{==:#{E:@auto_name_cmd},${cmd}},${icon} ") icons
        );
      in
      builtins.readFile ../../dotfiles/tmux/.tmux.conf
      # tmux
      + ''
        setw -g automatic-rename on
        # Nix wrappers run as ".foo-wrapped". "nono run" stays in the foreground,
        # so nono-agent-run stores the agent name in @nono_program.
        set -g @auto_name_cmd '#{?#{&&:#{==:#{pane_current_command},nono},#{@nono_program}},#{@nono_program},#{s/^\.(.+)-wrapped$/\1/:pane_current_command}}'
        set -g @auto_name_icon '#{?${iconChain},}'
        setw -g automatic-rename-format '#{=20:#{?#{m/r:^(bash|fish|sh|zsh)$,#{E:@auto_name_cmd}},#{b:pane_current_path},#{m/r:^(n?vim?|git)$,#{E:@auto_name_cmd}},#{E:@auto_name_icon}#{E:@auto_name_cmd} #{b:pane_current_path},#{E:@auto_name_icon}#{E:@auto_name_cmd}}}'
        bind-key -N "Auto-rename window" A setw -u automatic-rename
      '';
  };
}
