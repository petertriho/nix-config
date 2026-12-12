{
  config,
  lib,
  pkgs,
  ...
}:
let
  niriSettings = config.wayland.windowManager.niri.settings;
  colors = config.lib.stylix.colors.withHashtag;
  quickshellOsd = command: [
    "quickshell"
    "ipc"
    "call"
    "quickshell-osd"
    command
  ];
  workspaceBinds = lib.mergeAttrsList (
    builtins.genList (
      i:
      let
        ws = i + 1;
        key = if ws == 10 then "0" else toString ws;
      in
      {
        "Mod+${key}".focus-workspace = ws;
        "Mod+Ctrl+${key}".move-column-to-workspace = ws;
        "Mod+Shift+${key}".move-window-to-workspace = {
          _args = [ ws ];
          _props.focus = true;
        };
      }
    ) 10
  );
  # The which-key overlay shows these labels on the modifier rows, like which-key groups.
  # A layer without a label shows its bind count.
  whichKeyGroups = {
    "Mod+Alt" = "monitor: focus";
    "Mod+Alt+Ctrl" = "monitor: move column";
    "Mod+Alt+Shift" = "monitor: move window";
    "Mod+Alt+Ctrl+Shift" = "monitor: move workspace";
    "Mod+Ctrl" = "column/workspace";
    "Mod+Ctrl+Shift" = "move column/workspace";
    "Mod+Shift" = "move";
  };
  # A bind is { _props = { ... }; <action> = <value>; }. The overlay reads the action as
  # { <action> = [ args ]; }, with the properties, such as { focus = true; }, first.
  whichKeyAction =
    bind:
    let
      name = lib.head (lib.attrNames (removeAttrs bind [ "_props" ]));
      value = bind.${name};
    in
    {
      ${name} =
        if builtins.isAttrs value then
          lib.optional ((value._props or { }) != { }) value._props ++ value._args or [ ]
        else
          lib.toList value;
    };
  # hotkey-overlay-title=null hides a bind from the hotkey overlay.
  isHidden =
    bind: (bind._props or { }) ? hotkey-overlay-title && bind._props.hotkey-overlay-title == null;
in
{
  # The keymods reader reports Super as Mod, so the which-key overlay supports only Super.
  assertions = [
    {
      assertion = builtins.elem (niriSettings.input.mod-key or null) [
        null
        "Super"
      ];
      message = "The Quickshell which-key overlay supports only Super as the niri mod key.";
    }
  ];

  # The Quickshell which-key overlay lists these binds. It makes the titles and merges
  # the rows (modules/WhichKey/whichKeyHelpers.js), so this file keeps the raw actions.
  xdg.configFile."niri/which-key-binds.json".text = builtins.toJSON {
    binds = lib.mapAttrsToList (key: bind: {
      inherit key;
      action = whichKeyAction bind;
      title = bind._props.hotkey-overlay-title or null;
    }) (lib.filterAttrs (_: bind: !(isHidden bind)) niriSettings.binds);
    groups = whichKeyGroups;
  };

  # The NixOS niri module sets gnome-keyring as the Secret portal.
  services.gnome-keyring.enable = true;

  wayland.windowManager.niri = {
    enable = true;
    package = pkgs.niri-unstable;
    # The NixOS programs.niri module installs niri's systemd user units.
    systemd.enable = false;
    settings = {
      input = {
        keyboard = {
          xkb.layout = "us";
          numlock = { };
        };
        touchpad = {
          tap = { };
          dwt = { };
          natural-scroll = { };
          drag = true;
        };
        # focus-follows-mouse._props.max-scroll-amount = "0%";
      };

      layout = {
        # The focus ring draws in the gap around the window. Keep gaps at least the ring
        # width, or the ring draws over the neighbouring window.
        gaps = 4;
        center-focused-column = "on-overflow";
        background-color = colors.base00;
        focus-ring = {
          width = 2;
          active-color = colors.base0D;
          inactive-color = colors.base03;
          urgent-color = colors.base08;
        };
        # Full-width columns leave no room outside the window, so an outside indicator
        # draws off-screen.
        tab-indicator = {
          place-within-column = { };
          hide-when-single-tab = { };
        };
        preset-column-widths._children = [
          { proportion = 0.33333; }
          { proportion = 0.5; }
          { proportion = 0.66667; }
          { proportion = 1.0; }
        ];
        default-column-width.proportion = 1.0;
      };

      prefer-no-csd = { };

      gestures.hot-corners.off = { };

      screenshot-path = "~/Pictures/Screenshots/Screenshot from %Y-%m-%d %H-%M-%S.png";

      binds = {
        # Niri's Mod+left/right mouse move/resize gestures are built in, so no bind is needed.

        # System/Hardware Keys
        "Print".screenshot._props.show-pointer = false;
        "Ctrl+Print".screenshot-screen._props.show-pointer = false;
        "Alt+Print".screenshot-window._props.show-pointer = true;
        "XF86AudioMute" = {
          _props.allow-when-locked = true;
          spawn = quickshellOsd "volumeMute";
        };
        "XF86AudioLowerVolume" = {
          _props.allow-when-locked = true;
          spawn = quickshellOsd "volumeDown";
        };
        "XF86AudioRaiseVolume" = {
          _props.allow-when-locked = true;
          spawn = quickshellOsd "volumeUp";
        };
        # quickshell-osd has no mic handler, so this mutes without an OSD.
        "XF86AudioMicMute" = {
          _props.allow-when-locked = true;
          spawn = [
            "wpctl"
            "set-mute"
            "@DEFAULT_AUDIO_SOURCE@"
            "toggle"
          ];
        };
        "XF86MonBrightnessDown" = {
          _props.allow-when-locked = true;
          spawn = quickshellOsd "brightnessDown";
        };
        "XF86MonBrightnessUp" = {
          _props.allow-when-locked = true;
          spawn = quickshellOsd "brightnessUp";
        };
        "XF86AudioPlay" = {
          _props.allow-when-locked = true;
          spawn = [
            "playerctl"
            "play-pause"
          ];
        };
        "XF86AudioPause" = {
          _props.allow-when-locked = true;
          spawn = [
            "playerctl"
            "play-pause"
          ];
        };
        "XF86AudioStop" = {
          _props.allow-when-locked = true;
          spawn = [
            "playerctl"
            "stop"
          ];
        };
        "XF86AudioPrev" = {
          _props.allow-when-locked = true;
          spawn = [
            "playerctl"
            "previous"
          ];
        };
        "XF86AudioNext" = {
          _props.allow-when-locked = true;
          spawn = [
            "playerctl"
            "next"
          ];
        };

        # System Actions
        # Lock through logind so hypridle's lock_cmd guard stops a second hyprlock.
        "Mod+Escape" = {
          _props = {
            allow-inhibiting = false;
            repeat = false;
            hotkey-overlay-title = "Lock Screen";
          };
          spawn = [
            "loginctl"
            "lock-session"
          ];
        };
        "Mod+Ctrl+Escape" = {
          _props.hotkey-overlay-title = "Toggle Shortcuts Inhibit";
          toggle-keyboard-shortcuts-inhibit = { };
        };
        "Mod+Shift+E".quit = { };
        "Mod+Shift+Slash".show-hotkey-overlay = { };
        "Mod+O" = {
          _props.repeat = false;
          toggle-overview = { };
        };
        "Mod+B" = {
          _props = {
            repeat = false;
            hotkey-overlay-title = "Toggle Notification Center";
          };
          spawn = [
            "quickshell"
            "ipc"
            "call"
            "quickshell-notifications"
            "toggle"
          ];
        };
        "Mod+I" = {
          _props = {
            repeat = false;
            hotkey-overlay-title = "Toggle Caffeine";
          };
          spawn = [
            "quickshell"
            "ipc"
            "call"
            "quickshell-caffeine"
            "toggle"
          ];
        };

        # Launch
        "Mod+Space" = {
          _props = {
            repeat = false;
            hotkey-overlay-title = "Open Launcher";
          };
          spawn = [
            "sh"
            "-c"
            "vicinae vicinae://toggle"
          ];
        };
        "Mod+Return" = {
          _props = {
            repeat = false;
            hotkey-overlay-title = "Open Terminal";
          };
          spawn = [ "ghostty" ];
        };
        "Mod+E" = {
          _props = {
            repeat = false;
            hotkey-overlay-title = "Open File Manager";
          };
          spawn = [ "nautilus" ];
        };
        "Mod+T" = {
          _props = {
            repeat = false;
            hotkey-overlay-title = "Open Browser";
          };
          spawn = [ "firefox" ];
        };
        "Mod+V" = {
          _props = {
            repeat = false;
            hotkey-overlay-title = "Clipboard History";
          };
          spawn = [
            "sh"
            "-c"
            "vicinae vicinae://launch/clipboard/history"
          ];
        };

        # Window: Misc
        # Leave Mod+Tab and Alt+Tab unbound so niri's built-in recent-windows switcher handles them.
        "Mod+Q" = {
          _props.repeat = false;
          close-window = { };
        };
        "Mod+F".maximize-column = { };
        "Mod+M" = {
          _props.hotkey-overlay-title = "Maximize Window to Edges";
          maximize-window-to-edges = { };
        };
        "Mod+Ctrl+F" = {
          _props.hotkey-overlay-title = "Expand Column to Available Width";
          expand-column-to-available-width = { };
        };
        "Mod+Shift+F" = {
          _props.hotkey-overlay-title = "Fullscreen Window";
          fullscreen-window = { };
        };
        "Mod+Ctrl+Shift+F" = {
          _props.hotkey-overlay-title = "Toggle Windowed Fullscreen";
          toggle-windowed-fullscreen = { };
        };
        "Mod+C".center-column = { };
        "Mod+Ctrl+C" = {
          _props.hotkey-overlay-title = "Center Visible Columns";
          center-visible-columns = { };
        };
        "Mod+Shift+C".center-window = { };
        # A bind takes one action, so niri msg runs the two actions in order.
        "Mod+A" = {
          _props = {
            repeat = false;
            hotkey-overlay-title = "Set Column Width to 2/3 and Center";
          };
          spawn = [
            "sh"
            "-c"
            "niri msg action set-column-width 66.667% && niri msg action center-column"
          ];
        };

        # Niri has no submaps. These keep the useful window-mode actions directly reachable.
        "Mod+Slash" = {
          _props = {
            repeat = false;
            hotkey-overlay-title = "Switch Windows";
          };
          spawn = [
            "sh"
            "-c"
            "vicinae vicinae://launch/wm/switch-windows"
          ];
        };
        "Mod+Shift+Space".toggle-window-floating = { };
        "Mod+Shift+V".switch-focus-between-floating-and-tiling = { };
        "Mod+BracketLeft".consume-or-expel-window-left = { };
        "Mod+BracketRight".consume-or-expel-window-right = { };
        "Mod+Comma".consume-window-into-column = { };
        "Mod+Period".expel-window-from-column = { };
        "Mod+W" = {
          _props.hotkey-overlay-title = "Toggle Tabbed Column";
          toggle-column-tabbed-display = { };
        };
        "Mod+R".switch-preset-column-width = { };
        "Mod+Shift+R".switch-preset-column-width-back = { };
        "Mod+Ctrl+R".reset-window-height = { };
        "Mod+Ctrl+Shift+R" = {
          _props.hotkey-overlay-title = "Switch Preset Window Heights";
          switch-preset-window-height = { };
        };
        "Mod+Minus".set-column-width = "-10%";
        "Mod+Equal".set-column-width = "+10%";
        "Mod+Shift+Minus".set-window-height = "-10%";
        "Mod+Shift+Equal".set-window-height = "+10%";

        # Window: Focus
        "Mod+Ctrl+H".focus-column-first = { };
        "Mod+Ctrl+L".focus-column-last = { };
        "Mod+Home".focus-column-first = { };
        "Mod+End".focus-column-last = { };
        "Mod+H".focus-column-left = { };
        "Mod+J".focus-window-down = { };
        "Mod+K".focus-window-up = { };
        "Mod+L".focus-column-right = { };
        "Mod+Left".focus-column-left = { };
        "Mod+Down".focus-window-down = { };
        "Mod+Up".focus-window-up = { };
        "Mod+Right".focus-column-right = { };

        # Window: Move
        "Mod+Ctrl+Shift+H".move-column-to-first = { };
        "Mod+Ctrl+Shift+L".move-column-to-last = { };
        "Mod+Ctrl+Shift+Home".move-column-to-first = { };
        "Mod+Ctrl+Shift+End".move-column-to-last = { };
        "Mod+Shift+H".move-column-left = { };
        "Mod+Shift+J".move-window-down = { };
        "Mod+Shift+K".move-window-up = { };
        "Mod+Shift+L".move-column-right = { };
        "Mod+Shift+Left".move-column-left = { };
        "Mod+Shift+Down".move-window-down = { };
        "Mod+Shift+Up".move-window-up = { };
        "Mod+Shift+Right".move-column-right = { };

        # Scroll Navigation
        "Mod+WheelScrollDown" = {
          _props.cooldown-ms = 150;
          focus-workspace-down = { };
        };
        "Mod+WheelScrollUp" = {
          _props.cooldown-ms = 150;
          focus-workspace-up = { };
        };
        "Mod+WheelScrollRight".focus-column-right = { };
        "Mod+WheelScrollLeft".focus-column-left = { };
        # For wheels without horizontal scroll.
        "Mod+Shift+WheelScrollDown".focus-column-right = { };
        "Mod+Shift+WheelScrollUp".focus-column-left = { };

        # Workspace: Focus
        "Mod+N".focus-workspace-down = { };
        "Mod+P".focus-workspace-up = { };
        "Mod+Page_Down".focus-workspace-down = { };
        "Mod+Page_Up".focus-workspace-up = { };
        "Mod+Grave" = {
          _props.hotkey-overlay-title = "Switch to Previous Workspace";
          focus-workspace-previous = { };
        };

        # Workspace: Move Window
        "Mod+Shift+N".move-window-to-workspace-down._props.focus = true;
        "Mod+Shift+P".move-window-to-workspace-up._props.focus = true;
        "Mod+Shift+Page_Down".move-window-to-workspace-down._props.focus = true;
        "Mod+Shift+Page_Up".move-window-to-workspace-up._props.focus = true;

        # Workspace: Move Column
        "Mod+Ctrl+N".move-column-to-workspace-down = { };
        "Mod+Ctrl+P".move-column-to-workspace-up = { };
        "Mod+Ctrl+Page_Down".move-column-to-workspace-down = { };
        "Mod+Ctrl+Page_Up".move-column-to-workspace-up = { };

        # Workspace: Reorder
        "Mod+Ctrl+Shift+N".move-workspace-down = { };
        "Mod+Ctrl+Shift+P".move-workspace-up = { };
        "Mod+Ctrl+Shift+Page_Down".move-workspace-down = { };
        "Mod+Ctrl+Shift+Page_Up".move-workspace-up = { };

        # Matches AeroSpace alt-shift-m.
        "Mod+Shift+M".move-workspace-to-monitor-next = { };

        # Monitor binds use Mod+Alt because bare Alt binds are global and take keys such as
        # Alt+Left and Alt+H from apps.

        # Monitor: Focus
        "Mod+Alt+H".focus-monitor-left = { };
        "Mod+Alt+J".focus-monitor-down = { };
        "Mod+Alt+K".focus-monitor-up = { };
        "Mod+Alt+L".focus-monitor-right = { };
        "Mod+Alt+Left".focus-monitor-left = { };
        "Mod+Alt+Down".focus-monitor-down = { };
        "Mod+Alt+Up".focus-monitor-up = { };
        "Mod+Alt+Right".focus-monitor-right = { };
        "Mod+Alt+N".focus-monitor-next = { };
        "Mod+Alt+P".focus-monitor-previous = { };

        # Monitor: Move Window
        "Mod+Alt+Shift+H".move-window-to-monitor-left = { };
        "Mod+Alt+Shift+J".move-window-to-monitor-down = { };
        "Mod+Alt+Shift+K".move-window-to-monitor-up = { };
        "Mod+Alt+Shift+L".move-window-to-monitor-right = { };
        "Mod+Alt+Shift+Left".move-window-to-monitor-left = { };
        "Mod+Alt+Shift+Down".move-window-to-monitor-down = { };
        "Mod+Alt+Shift+Up".move-window-to-monitor-up = { };
        "Mod+Alt+Shift+Right".move-window-to-monitor-right = { };
        "Mod+Alt+Shift+N".move-window-to-monitor-next = { };
        "Mod+Alt+Shift+P".move-window-to-monitor-previous = { };

        # Monitor: Move Column
        "Mod+Alt+Ctrl+H".move-column-to-monitor-left = { };
        "Mod+Alt+Ctrl+J".move-column-to-monitor-down = { };
        "Mod+Alt+Ctrl+K".move-column-to-monitor-up = { };
        "Mod+Alt+Ctrl+L".move-column-to-monitor-right = { };
        "Mod+Alt+Ctrl+Left".move-column-to-monitor-left = { };
        "Mod+Alt+Ctrl+Down".move-column-to-monitor-down = { };
        "Mod+Alt+Ctrl+Up".move-column-to-monitor-up = { };
        "Mod+Alt+Ctrl+Right".move-column-to-monitor-right = { };
        "Mod+Alt+Ctrl+N".move-column-to-monitor-next = { };
        "Mod+Alt+Ctrl+P".move-column-to-monitor-previous = { };

        # Monitor: Move Workspace
        "Mod+Alt+Ctrl+Shift+H".move-workspace-to-monitor-left = { };
        "Mod+Alt+Ctrl+Shift+J".move-workspace-to-monitor-down = { };
        "Mod+Alt+Ctrl+Shift+K".move-workspace-to-monitor-up = { };
        "Mod+Alt+Ctrl+Shift+L".move-workspace-to-monitor-right = { };
        "Mod+Alt+Ctrl+Shift+Left".move-workspace-to-monitor-left = { };
        "Mod+Alt+Ctrl+Shift+Down".move-workspace-to-monitor-down = { };
        "Mod+Alt+Ctrl+Shift+Up".move-workspace-to-monitor-up = { };
        "Mod+Alt+Ctrl+Shift+Right".move-workspace-to-monitor-right = { };
        "Mod+Alt+Ctrl+Shift+N".move-workspace-to-monitor-next = { };
        "Mod+Alt+Ctrl+Shift+P".move-workspace-to-monitor-previous = { };
      }
      // workspaceBinds;
    };
  };
}
