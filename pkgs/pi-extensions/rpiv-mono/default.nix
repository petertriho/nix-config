{
  fetchFromGitHub,
}:
let
  src = fetchFromGitHub {
    owner = "juicesharp";
    repo = "rpiv-mono";
    rev = "226ec6e18f94dbed334a76ff907e1759d768b4bb"; # main HEAD, 2026-08-03
    hash = "sha256-Xo3PJEY8vLlmvyYuji47cyW3b6QyggsvvtqBgSGfzvA=";
  };
  version = "2.4.0-unstable-2026-08-03";
in
{
  inherit src version;
}
