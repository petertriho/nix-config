{
  lib,
  stdenv,
  rustPlatform,
  fetchFromGitHub,
  makeWrapper,
  makeFontsConf,
  dejavu_fonts,
  noto-fonts,
  noto-fonts-color-emoji,
  stix-two,
}:
let
  # Upstream's Linux font set (its flake.nix). It gives the same GitHub-style
  # rendering on every host, including WSL, which has no desktop fonts.
  fontsConf = makeFontsConf {
    fontDirectories = [
      dejavu_fonts
      noto-fonts
      noto-fonts-color-emoji
      stix-two
    ];
  };
in
rustPlatform.buildRustPackage (finalAttrs: {
  pname = "mddog";
  version = "2.0.1-unstable-2026-12-22";

  src = fetchFromGitHub {
    owner = "qu8n";
    repo = "mddog";
    rev = "12b3115e7b8f8f225ea177751190a8eec1d5bc82";
    hash = "sha256-eFyhgB4nXSh1l2E3IR2xMbbynWXDUaG1ziuGaLbRYeM=";
  };

  cargoHash = "sha256-OGEklDsZ638WaAAKi77W7KuoJXJwV1EwYU1qqdfXR18=";

  nativeBuildInputs = lib.optionals stdenv.hostPlatform.isLinux [ makeWrapper ];

  # --set-default keeps a FONTCONFIG_FILE that the caller already set.
  postInstall = lib.optionalString stdenv.hostPlatform.isLinux ''
    wrapProgram $out/bin/mdd --set-default FONTCONFIG_FILE ${fontsConf}
  '';

  # Upstream's flake also disables tests. Its CI runs them with distro fonts
  # and Claude Code installed, and golden-file tests depend on those fonts.
  doCheck = false;

  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    HOME="$TMPDIR" $out/bin/mdd --version
    runHook postInstallCheck
  '';

  meta = with lib; {
    description = "Render Markdown in the terminal as a browser shows them, styled like GitHub by default";
    homepage = "https://github.com/qu8n/mddog";
    license = licenses.mit;
    maintainers = [ ];
    mainProgram = "mdd";
    platforms = platforms.linux ++ platforms.darwin;
  };
})
