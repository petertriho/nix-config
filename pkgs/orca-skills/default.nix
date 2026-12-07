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
  version = "1.4.295-unstable-2026-12-07";

  src = fetchFromGitHub {
    owner = "stablyai";
    repo = "orca";
    rev = "3ae9c4a1a8e552738a447105b5b49560c376ffbe";
    sparseCheckout = [ "skills" ];
    hash = "sha256-iao6Q+ETsLwkb9yNXA3IRve0pNXu+f9LX5SFImmbIsY=";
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
