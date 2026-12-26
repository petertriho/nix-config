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
  version = "2.1.0-unstable-2026-12-25";

  src = fetchFromGitHub {
    owner = "qu8n";
    repo = "mddog";
    rev = "376c148abcfb478580de5f655c4a697eec498152";
    hash = "sha256-45iX5WnrCq26U+HjAAXNy9gMV7xXM70t2PBByYZWkFg=";
  };

  cargoHash = "sha256-Dn6Mj3m8xO2ANRFGYPYLNO4HlBacESJ9Ak30c8xgkCU=";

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
