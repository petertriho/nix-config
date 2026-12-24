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
  version = "2.0.3-unstable-2026-12-24";

  src = fetchFromGitHub {
    owner = "qu8n";
    repo = "mddog";
    rev = "2b63b37c208bc9350ec1fa3dfedca6e7e0f9b5dc";
    hash = "sha256-u0+1IReu2p99wbxT/xWkeZysdnMDNNFHW/7BiDAsTZ0=";
  };

  cargoHash = "sha256-VbexZhj3tJf2I89ffBsRggQOLoV6TIr4kN0q66LKgfY=";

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
