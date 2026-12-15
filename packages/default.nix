pkgs:
let
  inherit (pkgs)
    lib
    fetchurl
    callPackage
    linuxPackagesFor
    ;

  sources = lib.importJSON ../sources.json;

  fetch = name: fetchurl { inherit (sources.${name}) urls sha256; };

  build =
    file: name: args:
    callPackage file (
      {
        inherit (sources.${name}) version;
        src = fetch name;
      }
      // args
    );

  package = name: build ./${name}.nix name { };
  kernel = name: build ./linux-cachyos-eac-bin.nix name { headers = fetch "${name}-headers"; };
in
rec {
  easyanticheat-eos = package "easyanticheat-eos";
  cachyos-eac-signing-key = package "cachyos-eac-signing-key";
  systemd-boot-cachyos-eac-bin = package "systemd-boot-cachyos-eac-bin";

  linux-cachyos-eac-bin = kernel "linux-cachyos-eac-bin";
  linuxPackages_cachyos-eac = linuxPackagesFor linux-cachyos-eac-bin;

  linux-cachyos-eac-x86_64-v3-bin = kernel "linux-cachyos-eac-x86_64-v3-bin";
  linuxPackages_cachyos-eac-x86_64-v3 = linuxPackagesFor linux-cachyos-eac-x86_64-v3-bin;

  linux-cachyos-eac-x86_64-v4-bin = kernel "linux-cachyos-eac-x86_64-v4-bin";
  linuxPackages_cachyos-eac-x86_64-v4 = linuxPackagesFor linux-cachyos-eac-x86_64-v4-bin;

  linux-cachyos-eac-znver4-bin = kernel "linux-cachyos-eac-znver4-bin";
  linuxPackages_cachyos-eac-znver4 = linuxPackagesFor linux-cachyos-eac-znver4-bin;
}
