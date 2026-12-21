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
  version = "1.4.316-unstable-2026-12-21";

  src = fetchFromGitHub {
    owner = "stablyai";
    repo = "orca";
    rev = "6523e5ee2db706264e3cd34210a9301a3ff432ea";
    sparseCheckout = [ "skills" ];
    hash = "sha256-Up3vXbtZ72L5JJlRu3HTyOuK72KcIEmc8Eru/JH8agA=";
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
