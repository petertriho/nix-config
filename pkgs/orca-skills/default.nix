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
  version = "1.4.326-unstable-2026-12-29";

  src = fetchFromGitHub {
    owner = "stablyai";
    repo = "orca";
    rev = "056eb1870b97a90530789720b380fb3398a02f19";
    sparseCheckout = [ "skills" ];
    hash = "sha256-t/q/861ka6rpIGXHKzuwOVjVLXbbpUZx0lG3oJE6VMo=";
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
