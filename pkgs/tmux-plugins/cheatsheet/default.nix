{
  lib,
  tmuxPlugins,
  fetchFromGitHub,
  makeWrapper,
  python3,
  ...
}:
tmuxPlugins.mkTmuxPlugin {
  pluginName = "cheatsheet";
  version = "1.1.0-unstable-2026-12-10";
  src = fetchFromGitHub {
    owner = "james1236";
    repo = "tmux-cheatsheet";
    rev = "34c23d03f60a3202515d23edb3ebeea5672d91e8";
    hash = "sha256-4OAWbih9EnOzUhQyLbT8wOZEmUiCLf6O0fVnD6vhwd4=";
  };
  nativeBuildInputs = [ makeWrapper ];
  rtpFilePath = "cheatsheet.tmux";
  # cheatsheet.tmux resolves python3 with `command -v` when tmux loads it and
  # writes that full path into the `prefix ?` binding. Without python3 it
  # binds the plain `list-keys -N` popup instead.
  postInstall = ''
    wrapProgram $target/cheatsheet.tmux \
      --prefix PATH : ${lib.makeBinPath [ python3 ]}
  '';
}
