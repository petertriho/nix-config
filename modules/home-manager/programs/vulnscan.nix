{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.programs.vulnscan;
  tomlFormat = pkgs.formats.toml { };
  whitelistFile = tomlFormat.generate "vulnix-whitelist.toml" cfg.whitelist;
in
{
  options.programs.vulnscan = {
    enable = lib.mkEnableOption "vulnscan, a CVE scanner for installed Nix packages";

    package = lib.mkPackageOption pkgs "vulnscan" { };

    whitelist = lib.mkOption {
      inherit (tomlFormat) type;
      default = { };
      example = lib.literalExpression ''
        {
          git = {
            cve = [ "CVE-2022-36882" ];
            comment = "Jenkins Git plugin, not git";
          };
        }
      '';
      description = ''
        vulnix whitelist rules that hide false positives. Each name is a
        `pname`, which matches all versions, or a `pname-version`. A rule
        without `cve` hides every CVE of the package, so always set `cve`.
      '';
    };

    finalPackage = lib.mkOption {
      type = lib.types.package;
      readOnly = true;
      internal = true;
      description = "The `vulnscan` package with the `whitelist` applied.";
    };
  };

  config = lib.mkIf cfg.enable {
    programs.vulnscan.finalPackage =
      if cfg.whitelist == { } then
        cfg.package
      else
        pkgs.symlinkJoin {
          name = "${cfg.package.name}-wrapped";
          paths = [ cfg.package ];
          nativeBuildInputs = [ pkgs.makeWrapper ];
          postBuild = ''
            wrapProgram "$out/bin/vulnscan" --add-flags "--whitelist ${whitelistFile}"
          '';
          inherit (cfg.package) meta;
        };

    home.packages = [ cfg.finalPackage ];
  };
}
