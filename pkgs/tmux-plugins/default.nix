{ pkgs, ... }:
with pkgs;
let
  pythonInputs = python3.withPackages (
    p: with p; [
      libtmux
      pip
    ]
  );
in
{
  agent-wizard = callPackage ./agent-wizard { };
  cheatsheet = callPackage ./cheatsheet { };
  easy-motion = callPackage ./easy-motion { inherit pkgs pythonInputs; };
  flash-tmux = callPackage ./flash-tmux { };
  palette = callPackage ./palette { };
  sessionist-fork = callPackage ./sessionist-fork { };
}
