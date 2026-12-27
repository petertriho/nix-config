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
    version = "0.1.0-unstable-2026-12-27";

    src = fetchFromGitHub {
      owner = "yayoi111";
      repo = "tmux-open-hints";
      rev = "813c4dc9e3f1461b96e5469deec18d71f5970c54";
      hash = "sha256-x4nkaZNRx66QPOAajq/1UFYj+zqdh0Odp5Wf64dydQk=";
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
  # jump.tmux runs scripts/install.sh each time tmux loads it, to download or
  # build the binary. The store is read-only and the binary is always current,
  # so check only that the binary exists.
  postPatch = ''
    substituteInPlace jump.tmux \
      --replace-fail 'if ! bin="$("$base/scripts/install.sh" "$source_build")"; then' \
        'bin="$base/bin/tmux-open-hints"; if [[ ! -x "$bin" ]]; then'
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
