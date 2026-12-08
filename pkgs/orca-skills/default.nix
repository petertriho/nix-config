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
  version = "1.4.298-unstable-2026-12-08";

  src = fetchFromGitHub {
    owner = "stablyai";
    repo = "orca";
    rev = "d9e00e45b08aa46a910256599bc713a52eebc388";
    sparseCheckout = [ "skills" ];
    hash = "sha256-I72k4iQj0T/B7/axwzclzl4YqnMqNz8uoOqcnrbV+8I=";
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
