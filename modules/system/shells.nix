{
  pkgs,
  lib,
  ...
}:
let
  interactiveShellInit =
    # sh
    ''
      if [[ $(${pkgs.procps}/bin/ps -p $PPID -o "comm=") != "fish" && -z ''${BASH_EXECUTION_STRING} && -z ''${ZSH_EXECUTION_STRING} ]]
       then
         case $- in
           *l*)
             LOGIN_OPTION='--login'
             ;;
           *)
             LOGIN_OPTION=""
             ;;
         esac
         exec ${pkgs.fish}/bin/fish $LOGIN_OPTION
      fi
    '';
in
{
  programs.bash.interactiveShellInit = lib.mkIf pkgs.stdenv.hostPlatform.isLinux interactiveShellInit;
  programs.zsh.interactiveShellInit = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin interactiveShellInit;
  # Orca builds the environment of a chat agent from `$SHELL -ilc '<probe>'`.
  # The probe prints the environment between __ORCA_LOGIN_SHELL_ENV_*__
  # markers. Run that probe in fish, so chat agents get the fish variables,
  # as Orca terminal panes do. The hook is in /etc/zprofile, so it also works
  # if Orca drops `-i`. If Orca changes the marker, the probe runs in zsh
  # again, and chat agents lose only the fish variables.
  programs.zsh.loginShellInit =
    lib.mkIf pkgs.stdenv.hostPlatform.isDarwin
      # sh
      ''
        if [[ -o login && $ZSH_EXECUTION_STRING == *__ORCA_LOGIN_SHELL_ENV_START__* ]]; then
          exec ${pkgs.fish}/bin/fish --login --command "$ZSH_EXECUTION_STRING"
        fi
      '';
  programs.fish.enable = true;
}
