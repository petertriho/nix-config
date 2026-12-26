{
  lib,
  tmuxPlugins,
  rustPlatform,
  fetchFromGitHub,
  ...
}:
let
  open-hints = rustPlatform.buildRustPackage {
    pname = "tmux-open-hints";
    version = "0.1.0-unstable-2026-12-25";

    src = fetchFromGitHub {
      owner = "yayoi111";
      repo = "tmux-open-hints";
      rev = "3b1fce93d56c8c5b0cf9844bcf24124981f1d59c";
      hash = "sha256-9vOFUQly+T9vSMwrNQsQo+oxlch0c7AgCy2wT8RUM1M=";
    };

    cargoHash = "sha256-AnhaXgNfbZT9Ggx8u2f0bh4gGtNyVKxZoakwxaLZme8=";

    meta = {
      description = "Open and copy terminal links and paths with inline keyboard hints in tmux";
      homepage = "https://github.com/yayoi111/tmux-open-hints";
      license = lib.licenses.mit;
      mainProgram = "tmux-open-hints";
      platforms = lib.platforms.unix;
    };
  };
in
tmuxPlugins.mkTmuxPlugin {
  pluginName = "open-hints";
  inherit (open-hints) version src;
  rtpFilePath = "jump.tmux";
  # jump.tmux runs make each time tmux loads it, to rebuild a stale binary. The
  # store is read-only and the binary is always current, so check only that the
  # binary exists.
  postPatch = ''
    substituteInPlace jump.tmux \
      --replace-fail 'if ! make -sq -C "$base" all; then' 'if [[ ! -x "$bin" ]]; then'
  '';
  postInstall = ''
    mkdir -p $target/bin
    ln -s ${lib.getExe open-hints} $target/bin/tmux-open-hints
  '';
}
# mkTmuxPlugin replaces `passthru` with its own updateScript.
// {
  inherit open-hints;
}
