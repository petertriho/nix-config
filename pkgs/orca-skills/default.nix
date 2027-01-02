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
  version = "1.4.329-unstable-2027-01-02";

  src = fetchFromGitHub {
    owner = "stablyai";
    repo = "orca";
    rev = "c5465c9ab0035af7bd595d69a24acebc8bf0b7fa";
    sparseCheckout = [ "skills" ];
    hash = "sha256-bmIu7bVph86RIgt3MCtH1Ui1G964wo8zaR33TkCnLsY=";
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
