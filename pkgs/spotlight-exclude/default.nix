{
  lib,
  stdenv,
}:
stdenv.mkDerivation {
  pname = "spotlight-exclude";
  version = "0.1.0";

  src = ./spotlight-exclude.c;
  dontUnpack = true;

  buildPhase = ''
    runHook preBuild
    $CC -O2 -Wall -o spotlight-exclude "$src" -framework CoreFoundation
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    install -Dm755 spotlight-exclude "$out/bin/spotlight-exclude"
    runHook postInstall
  '';

  meta = {
    description = "Add folders to the macOS Spotlight Search Privacy list";
    mainProgram = "spotlight-exclude";
    platforms = lib.platforms.darwin;
  };
}
