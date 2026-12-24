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
  version = "1.4.321-unstable-2026-12-24";

  src = fetchFromGitHub {
    owner = "stablyai";
    repo = "orca";
    rev = "fcc437ede3848b4c279fcfa32b338511ef7cf416";
    sparseCheckout = [ "skills" ];
    hash = "sha256-9TXt8VdKPB1uC5mkExW1FAz4COw8hE++Q8rYsfnqBXY=";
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
