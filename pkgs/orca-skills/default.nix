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
  version = "1.4.308-unstable-2026-12-13";

  src = fetchFromGitHub {
    owner = "stablyai";
    repo = "orca";
    rev = "c9874ba0110f507e323f6403de7e417762121a80";
    sparseCheckout = [ "skills" ];
    hash = "sha256-L2Ghf5mfMDF8vgHTI5eLylQ6vHm34uZMhvGfgyG1Ms0=";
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
