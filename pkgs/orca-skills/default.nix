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
  version = "1.4.324-unstable-2026-12-28";

  src = fetchFromGitHub {
    owner = "stablyai";
    repo = "orca";
    rev = "fc2019c10e52a504cbbb48383d95353763928fe9";
    sparseCheckout = [ "skills" ];
    hash = "sha256-SAUI0VV1d+U9vNbwHP/WyZ6nzE07KtZOe2939bti1Ew=";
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
