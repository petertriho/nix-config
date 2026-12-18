{
  lib,
  tmuxPlugins,
  makeWrapper,
  fzf,
  ...
}:
tmuxPlugins.mkTmuxPlugin {
  pluginName = "palette";
  version = "0.1.0";
  src = ./src;
  nativeBuildInputs = [ makeWrapper ];
  rtpFilePath = "palette.tmux";
  # The binding runs scripts/palette.sh in a new process, so a PATH set for
  # palette.tmux does not reach it. Pin fzf in the script that runs fzf.
  postInstall = ''
    wrapProgram $target/scripts/palette.sh \
      --prefix PATH : ${lib.makeBinPath [ fzf ]}
  '';
}
