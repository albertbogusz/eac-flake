{
  description = "Play Easy Anti-Cheat Linux v2 games on NixOS";

  inputs.nixpkgs.url = "https://channels.nixos.org/nixpkgs-unstable/nixexprs.tar.zst";

  outputs =
    {
      nixpkgs,
      ...
    }:
    let
      system = "x86_64-linux";
      inherit (nixpkgs) lib;
      pkgs = nixpkgs.legacyPackages.${system};
    in
    {
      nixosModules.default = ./modules;
      overlays.default = final: _: import ./packages final;
      formatter.${system} = pkgs.nixfmt-tree;

      apps.${system} = rec {
        default = update;

        update = {
          type = "app";
          meta.description = "Repins sources.json to what Epic and CachyOS currently serve";

          program = lib.getExe (
            pkgs.writeShellApplication {
              name = "update";
              runtimeInputs = with pkgs; [
                binutils
                coreutils
                curl
                gawk
                gnugrep
                gnutar
                jq
                zstd
              ];
              text = builtins.readFile ./update.sh;
            }
          );
        };
      };
    };
}
