{
  config,
  lib,
  pkgs,
  ...
}:
let
  user = config.system.primaryUser;
  # Activation adds these paths to Search Privacy but does not remove other
  # entries. Remove an entry in System Settings > Spotlight > Search Privacy.
  excludedPaths = map (path: "${config.homePath}/${path}") [
    ".claude"
    "Projects"
    "Work"
    "go"
  ];
in
{
  system = {
    activationScripts.postActivation.text = lib.mkAfter ''
      echo >&2 "adding Spotlight Search Privacy exclusions..."
      # A failed exclusion must not stop the rest of the activation.
      launchctl asuser "$(id -u -- ${lib.escapeShellArg user})" \
        sudo --user=${lib.escapeShellArg user} -- \
        ${lib.getExe pkgs.spotlight-exclude} ${lib.escapeShellArgs excludedPaths} \
        || echo >&2 "warning: could not update the Spotlight Search Privacy list"
    '';
    defaults.CustomUserPreferences = {
      # 2 turns off "Help Apple Improve Search".
      "com.apple.assistant.support"."Search Queries Data Sharing Status" = 2;
      # This rule turns off "Show related content". macOS replaces the whole array.
      "com.apple.Spotlight".EnabledPreferenceRules = [ "Custom.relatedContents" ];
    };
  };
}
