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
  version = "1.4.316-unstable-2026-12-20";

  src = fetchFromGitHub {
    owner = "stablyai";
    repo = "orca";
    rev = "5beab923783d4e0036ddeccddfb7a78a0d800b3a";
    sparseCheckout = [ "skills" ];
    hash = "sha256-sKyLISWv1t1+uCkV1rZfj0fX5t95RKb9ESQr+Yj9aKw=";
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
