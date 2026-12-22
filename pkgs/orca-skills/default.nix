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
  version = "1.4.318-unstable-2026-12-22";

  src = fetchFromGitHub {
    owner = "stablyai";
    repo = "orca";
    rev = "ec2431473fdc8596b9e143bd796dbc544b4db686";
    sparseCheckout = [ "skills" ];
    hash = "sha256-s/XR68b8r3g4tmEhDvr6oYzpvFm2A0GAQtSHC9trH7A=";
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
