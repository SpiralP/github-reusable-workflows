{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
  };

  outputs = { nixpkgs, ... }:
    let
      inherit (nixpkgs) lib;

      makePackages = (pkgs: {
        release-success = pkgs.writeShellApplication {
          name = "release-success";
          runtimeInputs = with pkgs; [
            coreutils
          ];
          text = builtins.readFile ./release-success.sh;
        };

        replace-versions = pkgs.writeShellApplication {
          name = "replace-versions";
          runtimeInputs = with pkgs; [
            coreutils
            git
            gnugrep
            sd
          ];
          text = builtins.readFile ./replace-versions.sh;
        };

        build-and-download = pkgs.writeShellApplication {
          name = "build-and-download";
          runtimeInputs = with pkgs; [
            coreutils
            findutils
            gh
            git
          ];
          text = builtins.readFile ./build-and-download.sh;
        };

        semantic-release = pkgs.writeShellApplication {
          name = "semantic-release";
          runtimeInputs = with pkgs; [
            coreutils
            gh
            jq
          ];
          runtimeEnv =
            let
              nodeModules = pkgs.importNpmLock.buildNodeModules {
                inherit (pkgs) nodejs;
                npmRoot = lib.sourceByRegex ./. [
                  "^package-lock\.json$"
                  "^package\.json$"
                ];
              };
            in
            {
              NODE_PATH = "${nodeModules}/node_modules";
              # A bare `./file` path resolves inside the flake's git source and
              # is left out of the output closure, so cache/GC on CI can drop it
              # (cat fails: no such file). writeText gives each file its own
              # closure-tracked store path.
              BASE_CONFIG_PATH = pkgs.writeText "semantic-release.json" (builtins.readFile ./semantic-release.json);
              MERGE_JQ_PATH = pkgs.writeText "merge.jq" (builtins.readFile ./merge.jq);
            };
          text = builtins.readFile ./semantic-release.sh;
        };

        update-nix-hashes = pkgs.writeShellApplication {
          name = "update-nix-hashes";
          runtimeInputs = with pkgs; [
            coreutils
            gnugrep
            nix
            prefetch-npm-deps
            sd
          ];
          text = builtins.readFile ./update-nix-hashes.sh;
        };
      });
    in
    builtins.foldl' lib.recursiveUpdate { } (builtins.map
      (system:
        let
          pkgs = import nixpkgs {
            inherit system;
          };
          packages = makePackages pkgs;
          packagesWithDefault = packages // {
            default = pkgs.linkFarmFromDrvs "default" (builtins.attrValues packages);
          };
        in
        {
          devShells.${system} = packagesWithDefault;
          packages.${system} = packagesWithDefault;
        })
      lib.systems.flakeExposed);
}
