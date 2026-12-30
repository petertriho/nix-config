{ inputs, ... }:
let
  inherit (inputs) nixpkgs nixpkgs-stable nixpkgs-unstable;

  supportedSystems = [
    "x86_64-linux"
    "aarch64-darwin"
  ];

  nixpkgsConfig = {
    allowUnfree = true;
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
      inherit pkgs;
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
      };

    # Temporary fixes for nixpkgs packages. Link the upstream issue or PR in each
    # one, so that it is clear when to remove it.
    modifications = _final: _prev: { };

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
