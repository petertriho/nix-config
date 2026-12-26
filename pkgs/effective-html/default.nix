{
  lib,
  stdenvNoCC,
  fetchFromGitHub,
}:
stdenvNoCC.mkDerivation {
  pname = "effective-html";
  version = "0-unstable-2026-12-24";

  src = fetchFromGitHub {
    owner = "plannotator";
    repo = "effective-html";
    rev = "f285e00857e393b07c3f7bdfddc811161c36d1ec";
    hash = "sha256-LqTPRMFe02wFA3Yw788rGy0QH2RXJc4YUXZI1J/gl5w=";
  };

  dontBuild = true;

  installPhase = ''
    runHook preInstall

    install -d $out/share/effective-html
    cp -r skills $out/share/effective-html/

    runHook postInstall
  '';

  meta = with lib; {
    description = "HTML design skills for AI coding agents";
    homepage = "https://github.com/plannotator/effective-html";
    license = licenses.mit;
    maintainers = [ ];
  };
}
