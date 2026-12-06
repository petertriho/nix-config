{
  writeShellApplication,
  coreutils,
  jq,
  vulnix,
}:
writeShellApplication {
  name = "vulnscan";

  runtimeInputs = [
    coreutils
    jq
    vulnix
  ];

  text = builtins.readFile ./vulnscan.sh;

  meta = {
    description = "Scan installed Nix packages for known CVEs with vulnix";
    mainProgram = "vulnscan";
    inherit (vulnix.meta) platforms;
  };
}
