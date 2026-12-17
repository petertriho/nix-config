{
  buildNpmPackage,
  fetchFromGitHub,
}:
buildNpmPackage {
  pname = "sort-package-json";
  version = "4.1.0-unstable-2026-12-17";
  src = fetchFromGitHub {
    owner = "keithamus";
    repo = "sort-package-json";
    rev = "12a29084ce44462c647ae4b20f3c8b9c11148537";
    sha256 = "sha256-ft8j8CjDLSWSUsQ6fRqrbrJOvY4hGEF0lpd4y2tzn/k=";
  };
  npmDepsHash = "sha256-6EXgFwaULC8Y8gZ0+zN02o1IXIHjxIU4izqyLYEfp4E=";
  dontNpmBuild = true;
  postInstall = ''
    find -L $out -type l -print -delete
  '';
}
