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
  version = "1.4.328-unstable-2026-12-31";

  src = fetchFromGitHub {
    owner = "stablyai";
    repo = "orca";
    rev = "20d5ff8edf73eef7e72a7f09605887d3aa32a62c";
    sparseCheckout = [ "skills" ];
    hash = "sha256-mnw/l7uvy2zBOj9+DpYYKWJQEzCZ+HL5NXBTclAOJdI=";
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
