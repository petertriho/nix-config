{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.programs.visualize;
  source = "${pkgs.visualize}/share/visualize";
in
{
  options.programs.visualize.enable = lib.mkEnableOption "Visualize interactive lesson skill";

  config = lib.mkIf cfg.enable {
    programs.ai.skills.visualize = { inherit source; };

    # Lessons import the engine through this link, so their build scripts keep
    # working after an update. The package patches the path into the scaffolder.
    home.file.".local/share/visualize".source = source;
  };
}
