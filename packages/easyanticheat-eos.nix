{
  stdenvNoCC,
  version,
  src,
  lib,
}:
stdenvNoCC.mkDerivation {
  pname = "easyanticheat-eos";
  inherit version src;

  # not patched in case EAC starts to do integrity checks
  buildCommand = ''
    install -Dm755 $src $out/bin/easyanticheat_eos
  '';

  meta = {
    description = "Easy Anti-Cheat (Epic Online Services) service";
    homepage = "https://easy.ac";
    license = lib.licenses.unfree;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = [ "x86_64-linux" ];
    mainProgram = "easyanticheat_eos";
  };
}
