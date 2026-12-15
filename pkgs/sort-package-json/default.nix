{
  buildNpmPackage,
  fetchFromGitHub,
}:
buildNpmPackage {
  pname = "sort-package-json";
  version = "4.1.0-unstable-2026-12-14";
  src = fetchFromGitHub {
    owner = "keithamus";
    repo = "sort-package-json";
    rev = "8d75c794b5b2b915a14be99aaff6e1c0af4f85b0";
    sha256 = "sha256-hFc8HmnYCyi8+jFSfYgFik17TdcA/y9NNc4+LXK0224=";
  };
  npmDepsHash = "sha256-6EXgFwaULC8Y8gZ0+zN02o1IXIHjxIU4izqyLYEfp4E=";
  dontNpmBuild = true;
  postInstall = ''
    find -L $out -type l -print -delete
  '';
}
