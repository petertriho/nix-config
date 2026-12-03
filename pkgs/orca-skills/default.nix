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
  version = "1.4.287-unstable-2026-12-03";

  src = fetchFromGitHub {
    owner = "stablyai";
    repo = "orca";
    rev = "e97a30d2b2cb63a814d1ed860719f2e1252c46b9";
    sparseCheckout = [ "skills" ];
    hash = "sha256-SZIQ8MYtIH6detRdwZGFhztMqn6zNembxJ4CDX29bns=";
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
