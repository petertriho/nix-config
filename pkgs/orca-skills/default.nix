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
  version = "1.4.301-unstable-2026-12-09";

  src = fetchFromGitHub {
    owner = "stablyai";
    repo = "orca";
    rev = "a4833c2738f2963fc914a6fa347fb81adb69134b";
    sparseCheckout = [ "skills" ];
    hash = "sha256-DBdrkmQtvfRYbBafX04Ijfm5ZyOzPHswuUsGxMiYiz8=";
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
