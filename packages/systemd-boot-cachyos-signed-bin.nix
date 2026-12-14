{
  stdenvNoCC,
  version,
  src,
  zstd,
  lib,
}:
stdenvNoCC.mkDerivation {
  pname = "systemd-boot-cachyos-signed-bin";
  inherit version src;

  nativeBuildInputs = [ zstd ];

  buildCommand = ''
    mkdir -p $out
    tar --zstd -xOf $src usr/lib/systemd/boot/efi/systemd-bootx64.efi.signed > $out/systemd-bootx64.efi
  '';

  meta = {
    description = "systemd-boot signed with CachyOS EAC key";
    homepage = "https://wiki.cachyos.org/configuration/easy_anti_cheat";
    license = lib.licenses.lgpl21Plus;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = [ "x86_64-linux" ];
  };
}
