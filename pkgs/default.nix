{
  pkgs ? import <nixpkgs> { },
  inputs,
  ...
}:
with pkgs;
{
  anthropic-skills = callPackage ./anthropic-skills { };
  betterfox = callPackage ./betterfox { };
  bladebro = callPackage ./bladebro { };
  codexbar = callPackage ./codexbar { };
  cups-brother-mfc9335cdw = callPackage ./cups-brother-mfc9335cdw { };
  donsetch = callPackage ./donsetch { };
  effective-html = callPackage ./effective-html { };
  elephant-goldfish-model = callPackage ./elephant-goldfish-model { };
  figlet-fonts = callPackage ./figlet-fonts { };
  hallmark = callPackage ./hallmark { };
  keymods = callPackage ./keymods { };
  impeccable = callPackage ./impeccable { };
  mddog = callPackage ./mddog { };
  modern-web-guidance = callPackage ./modern-web-guidance { };
  nono-packs = callPackage ./nono-packs { };
  orca-skills = callPackage ./orca-skills { };
  portless = callPackage ./portless { };
  python-validity = callPackage ./python-validity { };
  sort-package-json = callPackage ./sort-package-json { };
  spotlight-exclude = callPackage ./spotlight-exclude { };
  strix = callPackage ./strix { };
  terraform-skill = callPackage ./terraform-skill { };
  vicinae = inputs.vicinae.packages.${stdenv.hostPlatform.system}.default;
  vim-custom = callPackage ./vim-custom { };
  visualize = callPackage ./visualize { };
  vulnscan = callPackage ./vulnscan { };
  write-better = callPackage ./write-better { };
}
