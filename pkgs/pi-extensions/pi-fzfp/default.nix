{
  lib,
  stdenv,
  fetchFromGitHub,
}:
stdenv.mkDerivation {
  pname = "pi-fzfp";
  version = "0-unstable-2026-12-23";

  src = fetchFromGitHub {
    owner = "burneikis";
    repo = "pi-fzfp";
    rev = "a065e70719240521662152ca8e0595654c8f5176";
    hash = "sha256-EZU6pRSxNl5SYW2w2l4M5FYKnBaC50qGx4l/xY7ft10=";
  };

  dontBuild = true;

  # pi-fzfp ships raw TypeScript (pi.extensions = ["./index.ts"]) that pi loads
  # directly, and its package.json declares NO `dependencies` at all — only
  # peerDependencies (@earendil-works/pi-coding-agent, @earendil-works/pi-tui),
  # both of which pi injects at runtime. buildNpmPackage would therefore install
  # nothing, so a plain copy is sufficient and correct.
  #
  # At runtime it shells out to `fd` and `fzf`, discovered via a pure-filesystem
  # PATH walk. Those binaries are provided globally by home/programs/cli/tools.nix
  # (fd) and stylix.nix (fzf.enable) — intentionally NOT duplicated in pi's
  # extraPackages. If absent, pi-fzfp silently delegates to the built-in provider.
  #
  # Upstream's `files` field spells out the runtime set; provider.test.ts and
  # package-lock.json are dev-only. The install path matches pi's piPackageRoot
  # helper, which resolves lib/node_modules/<pname>.
  installPhase = ''
    runHook preInstall

    packageRoot=$out/lib/node_modules/pi-fzfp
    mkdir -p "$packageRoot"
    cp package.json index.ts provider.ts README.md LICENSE "$packageRoot/"

    runHook postInstall
  '';

  meta = {
    description = "Fuzzy file picker for pi — fzf-powered @file autocomplete";
    homepage = "https://github.com/burneikis/pi-fzfp";
    license = lib.licenses.mit;
    platforms = [
      "x86_64-linux"
      "aarch64-linux"
      "x86_64-darwin"
      "aarch64-darwin"
    ];
  };
}
