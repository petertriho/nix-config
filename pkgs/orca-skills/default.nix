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
  version = "1.4.309-unstable-2026-12-14";

  src = fetchFromGitHub {
    owner = "stablyai";
    repo = "orca";
    rev = "6f6427435e6c656d983f53e7b0e533da37790d7d";
    sparseCheckout = [ "skills" ];
    hash = "sha256-dIwvjcmIwAo3Dvs66vrlNIOpp1iRqVlnUF0lp6r0ELY=";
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
