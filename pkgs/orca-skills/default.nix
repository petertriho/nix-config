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
  version = "1.4.305-unstable-2026-12-11";

  src = fetchFromGitHub {
    owner = "stablyai";
    repo = "orca";
    rev = "a46db0f39170a2cb3a58f3c2633ef6e75c42004b";
    sparseCheckout = [ "skills" ];
    hash = "sha256-v2X58RPlswgOmpAulKNs5Ws3TjYqRGUYasM0/PLtoAA=";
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
