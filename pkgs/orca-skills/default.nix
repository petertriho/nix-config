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
  version = "1.4.282-unstable-2026-11-29";

  src = fetchFromGitHub {
    owner = "stablyai";
    repo = "orca";
    rev = "002d0a6029621b329aae6201a9c4f011e3248d89";
    sparseCheckout = [ "skills" ];
    hash = "sha256-Kym9Zq/zF+vFVVpMsLdL5QLXZx2YmoOZ0Xy9FTGgUNY=";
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
