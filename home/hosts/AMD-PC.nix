{
  config,
  lib,
  pkgs,
  ...
}:
let
  inputRemapperAutoload = pkgs.writeShellScript "input-remapper-autoload" ''
    sleep 3
    ${pkgs.input-remapper}/bin/input-remapper-control --command autoload
  '';
in
{
  imports = [
    ../profiles/desktop.nix
    ../programs/gaming.nix
  ];
  home = {
    packages = with pkgs; [
      amdgpu_top
    ];
  };
  xdg.configFile."input-remapper-2/config.json".source =
    config.lib.meta.mkDotfilesSymlink "input-remapper-2/config.json";
  xdg.configFile."input-remapper-2/presets/ELECOM TrackBall Mouse DEFT Pro TrackBall/new preset.json".source =
    config.lib.meta.mkDotfilesSymlink "input-remapper-2/presets/ELECOM TrackBall Mouse DEFT Pro TrackBall/new preset.json";
  services.hypridle.settings.listener = lib.mkForce [
    {
      timeout = 3600;
      on-timeout = "loginctl lock-session";
    }
    {
      timeout = 3900;
      on-timeout = "${pkgs.lg-buddy}/bin/lg-buddy screen-off; ${pkgs.niri-unstable}/bin/niri msg action power-off-monitors";
      on-resume = "${pkgs.niri-unstable}/bin/niri msg action power-on-monitors; ${pkgs.lg-buddy}/bin/lg-buddy screen-on";
    }
  ];
  programs = {
    claude-code = {
      enable = true;
      # cliProxyApi.enable = true;
    };
    rea.enable = true;
  };
  wayland.windowManager.niri.settings = {
    input.trackball = {
      accel-profile = "adaptive";
      scroll-method = "on-button-down";
      scroll-button = 274;
    };
    _children = [
      { spawn-at-startup = "${inputRemapperAutoload}"; }
      {
        output = {
          _args = [ "HDMI-A-1" ];
          focus-at-startup = { };
          position._props = {
            x = 0;
            y = 0;
          };
          scale = 1.25;
          mode = "3840x2160@120.000";
          # Variable refresh rate stays off. To turn it on, add `variable-refresh-rate = { };`.
        };
      }
      {
        output = {
          _args = [ "DP-2" ];
          position._props = {
            x = 3072;
            y = 0;
          };
          scale = 2;
          transform = "90";
        };
      }
    ];
  };
}
