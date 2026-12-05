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
  version = "1.4.291-unstable-2026-12-05";

  src = fetchFromGitHub {
    owner = "stablyai";
    repo = "orca";
    rev = "167e7b0677dcb46508462ba6ac6be8e2217f77f6";
    sparseCheckout = [ "skills" ];
    hash = "sha256-eyzIJcQR2tO0oTCpv7ySaDOmpxv2zq4OeQ5NaYERjTM=";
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
