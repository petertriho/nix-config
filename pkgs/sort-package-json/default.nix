{
  buildNpmPackage,
  fetchFromGitHub,
}:
buildNpmPackage {
  pname = "sort-package-json";
  version = "4.2.1-unstable-2026-12-21";
  src = fetchFromGitHub {
    owner = "keithamus";
    repo = "sort-package-json";
    rev = "e9297d90816905c0421ca540eb42dcce8c2957f4";
    sha256 = "sha256-0VXg/IoYYxclMN2nCaClU7aZd9w2jzuH477O/8vJqY8=";
  };
  npmDepsHash = "sha256-6EXgFwaULC8Y8gZ0+zN02o1IXIHjxIU4izqyLYEfp4E=";
  dontNpmBuild = true;
  postInstall = ''
    find -L $out -type l -print -delete
  '';
}
