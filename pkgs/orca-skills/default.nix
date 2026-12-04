{
  lib,
  stdenvNoCC,
  fetchFromGitHub,
}:
# The Orca app compiles its skill stubs into JavaScript, so read the published
# stubs from the upstream source instead. Each stub only tells the agent to
# load a guide from the installed `orca` binary, so a stub that is newer than
# the app still works.
stdenvNoCC.mkDerivation {
  pname = "orca-skills";
  version = "1.4.290-unstable-2026-12-04";

  src = fetchFromGitHub {
    owner = "stablyai";
    repo = "orca";
    rev = "bae06dcd75568fc2ac13ff76403526693cfcc912";
    sparseCheckout = [ "skills" ];
    hash = "sha256-4YxgJyP3QfocXKbP5ZLch+7IsismWdrz30/D8FKHrV8=";
  };

  dontBuild = true;

  installPhase = ''
    runHook preInstall

    install -d $out/share/orca
    cp -r skills $out/share/orca/

    runHook postInstall
  '';

  meta = with lib; {
    description = "Agent skill stubs for Orca, the agent development environment";
    homepage = "https://github.com/stablyai/orca";
    license = licenses.mit;
    maintainers = [ ];
  };
}
