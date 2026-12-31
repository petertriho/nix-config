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
  version = "1.4.329-unstable-2026-12-31";

  src = fetchFromGitHub {
    owner = "stablyai";
    repo = "orca";
    rev = "7c454c262cc708b2b477dc5dbac02dd7fb600266";
    sparseCheckout = [ "skills" ];
    hash = "sha256-Yznp5Nv8oAsXVIQyXHaKrQLbykiN8qesPRxHXWutM3s=";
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
