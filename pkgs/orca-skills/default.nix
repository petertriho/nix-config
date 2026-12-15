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
  version = "1.4.310-unstable-2026-12-15";

  src = fetchFromGitHub {
    owner = "stablyai";
    repo = "orca";
    rev = "d7ecfc4e6d7c5ac4495ac0b08ace1de2dfaece0a";
    sparseCheckout = [ "skills" ];
    hash = "sha256-tUbrn7u7tYKhn3KsjVgvVhNBFLhLbCIfaiHg/xD3WTY=";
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
