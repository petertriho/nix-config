{
  lib,
  stdenvNoCC,
  fetchFromGitHub,
}:
stdenvNoCC.mkDerivation {
  pname = "anthropic-skills";
  version = "0-unstable-2026-12-01";

  src = fetchFromGitHub {
    owner = "anthropics";
    repo = "skills";
    rev = "6e83444ffacecd38b93d1be8381967de84a427f6";
    sha256 = "sha256-px3KMfWa5pJ5FhlQPANn7wN17Fk5kKzk/SjuBwoU7iU=";
  };

  dontBuild = true;

  installPhase = ''
    runHook preInstall

    install -d $out/share/anthropic-skills
    cp -r . $out/share/anthropic-skills/

    runHook postInstall
  '';

  meta = with lib; {
    description = "Anthropic skills repository";
    homepage = "https://github.com/anthropics/skills";
    license = licenses.mit;
    maintainers = [ ];
  };
}
