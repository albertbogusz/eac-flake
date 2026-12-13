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
  kernel = name: build ./linux-cachyos-eac.nix name { headers = fetch "${name}-headers"; };
in
rec {
  easyanticheat-eos = package "easyanticheat-eos";
  cachyos-eac-signing-key = package "cachyos-eac-signing-key";
  systemd-boot-cachyos-signed = package "systemd-boot-cachyos-signed";

  linux-cachyos-eac = kernel "linux-cachyos-eac";
  linuxPackages_cachyos-eac = linuxPackagesFor linux-cachyos-eac;

  linux-cachyos-eac-x86_64-v3 = kernel "linux-cachyos-eac-x86_64-v3";
  linuxPackages_cachyos-eac-x86_64-v3 = linuxPackagesFor linux-cachyos-eac-x86_64-v3;
}
