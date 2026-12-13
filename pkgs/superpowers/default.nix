{
  lib,
  stdenvNoCC,
  fetchFromGitHub,
}:
stdenvNoCC.mkDerivation {
  pname = "superpowers";
  version = "7.1.0-unstable-2026-12-12";

  src = fetchFromGitHub {
    owner = "obra";
    repo = "superpowers";
    rev = "522986dabe61efd8bee711a6ffe30df679cf6195";
    sha256 = "sha256-uAzQlxQtuWLyT1XQqm/NOSzkT5TXpQgWLH+tUWMiXSM=";
  };

  dontBuild = true;

  installPhase = ''
    runHook preInstall

    install -d $out/share/superpowers
    cp -r . $out/share/superpowers/

    runHook postInstall
  '';

  meta = with lib; {
    description = "Agentic skills framework and software development methodology";
    homepage = "https://github.com/obra/superpowers";
    license = licenses.mit;
    maintainers = [ ];
  };
}
