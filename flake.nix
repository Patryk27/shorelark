{
  description = "Simulation of evolution, powered by neural networks, genetic algorithms and high school math.";

  inputs = {
    naersk = {
      url = "github:nix-community/naersk";

      inputs = {
        nixpkgs = {
          follows = "nixpkgs";
        };
      };
    };

    napalm = {
      url = "github:nix-community/napalm";

      inputs = {
        nixpkgs = {
          follows = "nixpkgs";
        };
      };
    };

    nixpkgs = {
      url = "github:nixos/nixpkgs/nixos-unstable";
    };

    rust-overlay = {
      url = "github:oxalica/rust-overlay";

      inputs = {
        nixpkgs = {
          follows = "nixpkgs";
        };
      };
    };

    utils = {
      url = "github:numtide/flake-utils";
    };
  };

  outputs =
    {
      self,
      naersk,
      napalm,
      nixpkgs,
      rust-overlay,
      utils,
    }:
    utils.lib.eachDefaultSystem (
      system:
      let
        pkgs = import nixpkgs {
          inherit system;

          overlays = [
            rust-overlay.overlays.default
          ];
        };

        rust = (pkgs.rust-bin.fromRustupToolchainFile ./rust-toolchain).override {
          targets = [ "wasm32-unknown-unknown" ];
        };

        naersk' = pkgs.callPackage naersk {
          cargo = rust;
          rustc = rust;
        };

        napalm' = pkgs.callPackage napalm {
          #
        };

        # ---

        shorelarkWasm' = naersk'.buildPackage {
          src = ./.;
          copyLibs = true;
          CARGO_BUILD_TARGET = "wasm32-unknown-unknown";
        };

        shorelarkWasmManifest = pkgs.writeText "package.json" ''
          {
            "name": "lib-simulation-wasm",
            "module": "lib_simulation_wasm.js",
            "types": "lib_simulation_wasm.d.ts"
          }
        '';

        shorelarkWasm = pkgs.runCommand "shorelark-wasm" { } ''
          mkdir $out
          cd $out

          ${pkgs.binaryen}/bin/wasm-opt \
              --strip-debug \
              -O4 \
              ${shorelarkWasm'}/lib/lib_simulation_wasm.wasm \
              -o lib_simulation_wasm.wasm

          cp ${shorelarkWasmManifest} package.json

          ${pkgs.wasm-bindgen-cli}/bin/wasm-bindgen \
              lib_simulation_wasm.wasm \
              --out-dir .
        '';

        package = napalm'.buildPackage ./www {
          installPhase = ''
            # Inside `package.json`, our `lib-simulation-wasm` is included via
            # `file:../libs` - this causes `napalm` to create a broken symlink
            # (as `../libs` doesn't exist here anymore), which we have to fix:
            rm node_modules/lib-simulation-wasm
            ln -s ${shorelarkWasm} node_modules/lib-simulation-wasm

            npm run build

            mv dist $out
          '';
        };

        app = utils.lib.mkApp {
          drv = pkgs.writeShellScriptBin "app" ''
            ${pkgs.php}/bin/php -S localhost:8080 -t ${package}
          '';
        };

      in
      {
        defaultApp = app;
        defaultPackage = package;
      }
    );
}
