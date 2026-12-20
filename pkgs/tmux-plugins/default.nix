{ pkgs, ... }:
with pkgs;
{
  agent-wizard = callPackage ./agent-wizard { };
  cheatsheet = callPackage ./cheatsheet { };
  flash-tmux = callPackage ./flash-tmux { };
  palette = callPackage ./palette { };
  sessionist-fork = callPackage ./sessionist-fork { };
}
