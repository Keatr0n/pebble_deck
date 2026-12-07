{
  description = "pebble_deck - a terminal-inspired Pebble watchface";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-utils.url = "github:numtide/flake-utils";
    pebble.url = "github:pebble-dev/pebble.nix";
  };

  outputs = { self, nixpkgs, flake-utils, pebble, ... }:
    flake-utils.lib.eachDefaultSystem (system:
      let
        pkgs = nixpkgs.legacyPackages.${system};

        # pebble.nix is still on pebble-tool 5.0.40, and only 5.1+ with pypkjs 3 can run plugins
        # in the emulator. Drop this overlay once it catches up.
        pebblePkgs = import pebble.inputs.nixpkgs {
          inherit system;
          overlays = [
            pebble.overlays.default
            (final: prev:
              let
                quickjs-ng = final.python3Packages.buildPythonPackage rec {
                  pname = "quickjs-ng";
                  version = "0.17.0.2";

                  src = final.fetchPypi {
                    pname = "quickjs_ng";
                    inherit version;
                    hash = "sha256-Q9LkgnIghyGnquqOPwLUuTGPEu8gzE9UIbWdmkcHBu8=";
                  };

                  pyproject = true;
                  build-system = [ final.python3Packages.setuptools ];
                };

                # pebble-tool 5.3 needs libpebble2 0.0.36, and pebble.nix has 0.0.31. Both
                # pypkjs and pebble-tool get the new one, since two copies in one closure fail
                # the build.
                libpebble2 = final.python3Packages.libpebble2.overridePythonAttrs (old: rec {
                  version = "0.0.36";

                  src = final.fetchPypi {
                    pname = "libpebble2";
                    inherit version;
                    hash = "sha256-eqXHxS/hqwamDR2wSKiUEpHaTqR8LUPZANf8y+hPTBU=";
                  };
                });

                withNewLibpebble2 = map (dep: if dep.pname or "" == "libpebble2" then libpebble2 else dep);
              in
              {
                pypkjs = prev.pypkjs.overridePythonAttrs (old: rec {
                  version = "3.1.0";

                  src = final.fetchPypi {
                    pname = "pypkjs";
                    inherit version;
                    hash = "sha256-gAAdgwcwHK6TyTxig+Ui/pAkfr9IAZ8xe0pBKWae8cc=";
                  };

                  propagatedBuildInputs =
                    withNewLibpebble2 (builtins.filter (dep: dep.pname or "" != "stpyv8") old.propagatedBuildInputs)
                    ++ [ quickjs-ng ];
                });

                pebble-tool = prev.pebble-tool.overridePythonAttrs (old: rec {
                  version = "5.3.0";

                  src = final.fetchPypi {
                    pname = "pebble_tool";
                    inherit version;
                    hash = "sha256-Fov0XHzk4rv68W0vxOfO7j+j5b1Fx7B12nS+ec/SHAs=";
                  };

                  propagatedBuildInputs = withNewLibpebble2 old.propagatedBuildInputs;
                });
              })
          ];
        };

        pebbleEnv = pebblePkgs.callPackage "${pebble}/buildTools/pebbleEnv.nix" { };
      in
      {
        devShells.default = pebbleEnv {
          packages = with pkgs; [
            gnumake
            # pebble-tool 5.1+ builds each SDK's venv with uv
            uv
          ];

          shellHook = ''
            if [ -f package.json ] && [ ! -d node_modules ]; then
              echo "Installing npm dependencies..."
              npm install
            fi
            export PEBBLE_EMULATOR='emery'
            echo "Pebble dev environment loaded. Use 'pebble build' to compile."
          '';
        };
      });
}
