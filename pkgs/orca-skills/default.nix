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
  version = "1.4.284-unstable-2026-12-01";

  src = fetchFromGitHub {
    owner = "stablyai";
    repo = "orca";
    rev = "6852e96053fa24a121864e2a6665a293ab816f42";
    sparseCheckout = [ "skills" ];
    hash = "sha256-P0YTplLeoTpAHzjRLvnkbup7EkV11vkgODgZWXVeiBE=";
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
