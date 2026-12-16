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
  version = "1.4.311-unstable-2026-12-16";

  src = fetchFromGitHub {
    owner = "stablyai";
    repo = "orca";
    rev = "b13cc2e17bd47b87e5857862fdc47844f8b5ba17";
    sparseCheckout = [ "skills" ];
    hash = "sha256-tB3d2IL5HzKHVQIIgM+xSdsfuq2ypEptPz2lraNmY8k=";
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
