{
  version,
  lib,
  stdenvNoCC,
  src,
  kmod,
  zstd,
  headers,
  stdenv,
  linux,
  # NixOS passes features, kernelPatches and randstructSeed, which a prebuilt kernel ignores
  ...
}:
let
  modDirVersion = "${version}-cachyos-eac";
in
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "linux-cachyos-eac-bin";
  inherit version src;

  outputs = [
    "out"
    "dev"
    "modules"
  ];

  nativeBuildInputs = [
    kmod
    zstd
  ];

  buildCommand = ''
    mods=$modules/lib/modules/${modDirVersion}

    mkdir -p $out $modules/lib $dev/lib
    tar --zstd -xf $src -C $modules/lib --strip-components=2 usr/lib/modules
    tar --zstd -xf ${headers} -C $dev/lib --strip-components=2 usr/lib/modules

    mv $mods/vmlinuz $out/bzImage
    ln -s $dev/lib/modules/${modDirVersion}/build/vmlinux $dev/vmlinux

    rm -f $mods/pkgbase
    # needed when merging extra module packages, empty since modules already CachyOS-signed
    touch $mods/modules.cer
    depmod -b $modules ${modDirVersion}
  '';

  passthru =
    let
      baseVersion = lib.head (lib.splitString "-" version);
    in
    {
      inherit modDirVersion stdenv;
      inherit (linux) config features;

      configfile = "${finalAttrs.finalPackage.dev}/lib/modules/${modDirVersion}/build/.config";
      target = "bzImage";
      buildDTBs = false;
      kernelOlder = lib.versionOlder baseVersion;
      kernelAtLeast = lib.versionAtLeast baseVersion;
    };

  meta = {
    description = "CachyOS kernel signed with CachyOS EAC key";
    homepage = "https://wiki.cachyos.org/configuration/easy_anti_cheat";
    license = lib.licenses.gpl2Only;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = [ "x86_64-linux" ];
  };
})
