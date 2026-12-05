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
  version = "1.4.290-unstable-2026-12-05";

  src = fetchFromGitHub {
    owner = "stablyai";
    repo = "orca";
    rev = "59bb48502f53bddd420f22a58c61729ec2b58ae2";
    sparseCheckout = [ "skills" ];
    hash = "sha256-I820HOoH6palEVTJqggOHQV+YduBOiSgUVN0trtkQCg=";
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
