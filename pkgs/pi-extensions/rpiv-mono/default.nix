{
  fetchFromGitHub,
}:
let
  src = fetchFromGitHub {
    owner = "juicesharp";
    repo = "rpiv-mono";
    rev = "7c669d0837cd08497dc34c53a7a17fdfa1a949ee"; # main HEAD, 2026-11-26
    hash = "sha256-hmPAfdiw4M1/c6rRFPJNLJ4KZFyY17ukXg3APDNrPrM=";
  };
  version = "2.16.0-unstable-2026-11-26";
in
{
  inherit src version;
}
