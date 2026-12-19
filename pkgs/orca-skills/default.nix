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
  version = "1.4.314-unstable-2026-12-19";

  src = fetchFromGitHub {
    owner = "stablyai";
    repo = "orca";
    rev = "5a37ffb26e83a4b62579abffe097ea54415931a7";
    sparseCheckout = [ "skills" ];
    hash = "sha256-SzVDte66b4efqA1DdumNSAHBFu3MfaKsmP2pNiKM1KE=";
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
