{ pkgs, ... }:
with pkgs;
{
  agent-wizard = callPackage ./agent-wizard { };
  cheatsheet = callPackage ./cheatsheet { };
  flash-tmux = callPackage ./flash-tmux { };
  open-hints = callPackage ./open-hints { };
  palette = callPackage ./palette { };
  sessionist-fork = callPackage ./sessionist-fork { };
}
