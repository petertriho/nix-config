{
  lib,
  buildNpmPackage,
  fetchFromGitHub,
  nodejs_24,
  stripNpmManifest,
  updateNpmLock,
}:
buildNpmPackage (finalAttrs: {
  pname = "pi-vimify";
  version = "pi-vimify-v0.9.0-unstable-2026-12-13";

  src = fetchFromGitHub {
    owner = "Bekaboo";
    repo = "pi-vimify";
    rev = "9a28ddabd79f219b685781dfbc72c76911d4d47d";
    hash = "sha256-tgjgsliUk4KoIw0KPz7rUMoXsRs7ZVxK1ZcELT6ZV/Y=";
  };

  # Pi loads the upstream TypeScript directly (pi.extensions =
  # ["./src/index.ts"]). Strip the development and Pi-injected peer dependency
  # trees while retaining upstream's package metadata, files list, and
  # pi.extensions entry. The vendored lockfile was generated from that
  # stripped manifest with npm scripts disabled and contains only the runtime
  # dependency (marked).
  #
  # This package tracks the main branch, but the composition tests in
  # dotfiles/pi/.pi/agent/extensions pin the npm release (pi-vimify@0.6.0) as a
  # devDependency. The two can drift: after a large update here, bump that
  # devDependency and run the extension tests again.
  postPatch = stripNpmManifest { lockfile = ./package-lock.json; };
  passthru.updateScript = updateNpmLock {
    inherit (finalAttrs)
      pname
      src
      postPatch
      npmDepsFetcherVersion
      ;
  };

  nodejs = nodejs_24;
  npmDepsHash = "sha256-tv8k3z9zaIgrHxqSyJb29mYzIxIDmZ27P9ZzbgSEuRg=";
  npmDepsFetcherVersion = 2;
  npmFlags = [ "--ignore-scripts" ];

  # No TypeScript build is needed: pi compiles the sources with jiti at load.
  # Skip the whole build phase, not only the npm build: stdenv's default
  # buildPhase would run `make`, whose first upstream target (`check`) runs
  # biome, a stripped dev dependency.
  dontNpmBuild = true;
  dontBuild = true;
  npmInstallFlags = [ "--omit=dev" ];

  # The unscoped package name installs directly at the path piPackageRoot uses:
  # $out/lib/node_modules/pi-vimify. npm pack respects upstream's files list
  # (src, README.md, CHANGELOG.md, LICENSE).

  meta = {
    description = "Vim interface for Pi: a transcript reader and a modal prompt editor";
    homepage = "https://github.com/Bekaboo/pi-vimify";
    license = lib.licenses.mit;
    platforms = [
      "x86_64-linux"
      "aarch64-linux"
      "x86_64-darwin"
      "aarch64-darwin"
    ];
  };
})
