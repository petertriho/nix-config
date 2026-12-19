{
  buildNpmPackage,
  fetchFromGitHub,
}:
buildNpmPackage {
  pname = "sort-package-json";
  version = "4.2.0-unstable-2026-12-18";
  src = fetchFromGitHub {
    owner = "keithamus";
    repo = "sort-package-json";
    rev = "a620cf55ff235ddc53cef2aa1f587515d819cf47";
    sha256 = "sha256-bF9Bm9uSTyfI5MXf6AcnZmpm7g8u/MRCT6Tdz6Zj5nk=";
  };
  npmDepsHash = "sha256-6EXgFwaULC8Y8gZ0+zN02o1IXIHjxIU4izqyLYEfp4E=";
  dontNpmBuild = true;
  postInstall = ''
    find -L $out -type l -print -delete
  '';
}
