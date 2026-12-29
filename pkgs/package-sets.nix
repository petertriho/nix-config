{ inputs, ... }:
let
  inherit (inputs) nixpkgs nixpkgs-stable nixpkgs-unstable;

  supportedSystems = [
    "x86_64-linux"
    "aarch64-darwin"
  ];

  nixpkgsConfig = {
    allowUnfree = true;
    allowBroken = true;
  };

  stableFor =
    system:
    import nixpkgs-stable {
      inherit system;
      config = nixpkgsConfig;
    };

  unstableFor =
    system:
    import nixpkgs-unstable {
      inherit system;
      config = nixpkgsConfig;
    };

  customPackages =
    pkgs:
    import ./default.nix {
      inherit pkgs inputs;
    };

  customPluginPackages = pkgs: {
    chrome-extensions = import ./chrome-extensions { inherit pkgs; };
    fish-plugins = import ./fish-plugins { inherit pkgs; };
    pi-extensions = import ./pi-extensions { inherit pkgs; };
    tmux-plugins = import ./tmux-plugins { inherit pkgs; };
    vicinae-extensions = import ./vicinae-extensions { inherit pkgs; };
  };

  overlays = {
    additions =
      final: prev:
      customPackages final
      // {
        chromeExtensions = (prev.chromeExtensions or { }) // import ./chrome-extensions { pkgs = final; };
        fishPlugins = (prev.fishPlugins or { }) // import ./fish-plugins { pkgs = final; };
        piExtensions = (prev.piExtensions or { }) // import ./pi-extensions { pkgs = final; };
        tmuxPlugins = (prev.tmuxPlugins or { }) // import ./tmux-plugins { pkgs = final; };
        vicinaeExtensions =
          (prev.vicinaeExtensions or { }) // import ./vicinae-extensions { pkgs = final; };
        llm-agents = inputs.llm-agents.packages.${final.stdenv.hostPlatform.system};
        nix-auth = inputs.nix-auth.packages.${final.stdenv.hostPlatform.system}.default;
      };

    modifications = final: prev: {
      # cargoSetupHook forces system libraries (NixOS/nixpkgs#537108), for example
      # LIBGIT2_NO_VENDOR=1, LIBSQLITE3_SYS_USE_PKG_CONFIG=1, and
      # AWS_LC_SYS_USE_SYSTEM=1. These nixpkgs packages do not provide the library.
      lstr = prev.lstr.overrideAttrs (old: {
        buildInputs = (old.buildInputs or [ ]) ++ [ final.libgit2 ];
      });

      # devenv pins Nix 2.35, which does not compile with the libgit2 2.0 that
      # nixComponents_git uses. Remove after NixOS/nixpkgs#606791 is available.
      devenv = prev.devenv.override {
        nixVersions = final.nixVersions // {
          nixComponents_git = final.nixVersions.nixComponents_git.overrideScope (
            _: _: { inherit (final) libgit2; }
          );
        };
      };

      # Clang 23 build fix from NixOS/nixpkgs@58bb696fd7. lib.unique drops these
      # patches when nixpkgs already applies them.
      gnustep-base = prev.gnustep-base.overrideAttrs (old: {
        patches = final.lib.unique (
          (old.patches or [ ])
          ++ [
            (final.fetchpatch {
              url = "https://github.com/gnustep/libs-base/commit/bace6f54fd5fb882cb3adc79c87cc82d5c6d9c70.patch";
              hash = "sha256-+dYOpMulyB2A4O2yILrE0EhrerEmhmN1jY4xwgdxcYo=";
            })
            (final.fetchpatch {
              url = "https://github.com/gnustep/libs-base/commit/4a61eee44f537e5f83f68d447c29a6e5b6e40fdc.patch";
              hash = "sha256-f3v4JxHnUnIoyfecXx4B051OKyWXLLpHrUZbP9N4WYI=";
            })
          ]
        );
      });

      # Clang 23 build fix for Darwin from NixOS/nixpkgs#608337. lib.unique drops
      # the flag when nixpkgs already sets it.
      zig_0_16 = prev.zig_0_16.overrideAttrs (
        old:
        final.lib.optionalAttrs final.stdenv.hostPlatform.isDarwin {
          cmakeFlags = final.lib.unique (
            (old.cmakeFlags or [ ])
            ++ [ (final.lib.cmakeFeature "CMAKE_C_FLAGS" "-Wno-error=incompatible-pointer-types") ]
          );
        }
      );

      # build.rs writes the man page relative to OUT_DIR, so its location depends on
      # the Cargo build directory layout. nixpkgs expects the older layout.
      television = prev.television.overrideAttrs (old: {
        postInstall =
          builtins.replaceStrings
            [ "target/${final.stdenv.hostPlatform.rust.cargoShortTarget}/assets/tv.1" ]
            [ ''"$(find target -path '*/assets/tv.1' -print -quit)"'' ]
            old.postInstall;
      });

      # Fixed upstream in NixOS/nixpkgs@eeae8a6c12.
      zizmor = prev.zizmor.overrideAttrs (old: {
        buildInputs = (old.buildInputs or [ ]) ++ [ final.aws-lc ];
        nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ [ final.pkg-config ];
      });

      pythonPackagesExtensions = prev.pythonPackagesExtensions or [ ] ++ [
        (_final: prev': {
          autoflake = prev'.autoflake.overridePythonAttrs (
            old:
            final.lib.optionalAttrs (old.version == "2.4.0") {
              # The PyPI 2.4.0 archive omits the tests required by pytestCheckHook.
              src = final.fetchFromGitHub {
                owner = "PyCQA";
                repo = "autoflake";
                tag = "v${old.version}";
                hash = "sha256-Th2MyC6Yu+OLF7WZCG1e5VQqBIGz6Eaxx2dTaEpqTtA=";
              };
            }
          );

          ssort = prev'.ssort.overridePythonAttrs (old: {
            postPatch = (old.postPatch or "") + ''
              python scripts/freeze_version.py ${old.version}
            '';
          });
        })
      ];
    };

    stable = final: prev: {
      stable = stableFor final.stdenv.hostPlatform.system;
    };

    unstable = final: prev: {
      unstable = unstableFor final.stdenv.hostPlatform.system;
    };
  };

  overlayList = with overlays; [
    additions
    modifications
    stable
    unstable
  ];

  pkgsFor =
    system:
    import nixpkgs {
      inherit system;
      config = nixpkgsConfig;
      overlays = overlayList;
    };

  packagesFor =
    system:
    let
      pkgs = pkgsFor system;
    in
    customPackages pkgs // customPluginPackages pkgs;
in
{
  inherit
    supportedSystems
    nixpkgsConfig
    overlays
    overlayList
    stableFor
    unstableFor
    pkgsFor
    packagesFor
    ;
}
