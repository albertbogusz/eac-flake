{
  stdenvNoCC,
  version,
  src,
  zstd,
}:
stdenvNoCC.mkDerivation {
  pname = "cachyos-eac-signing-key";
  inherit version src;

  nativeBuildInputs = [ zstd ];

  buildCommand = ''
    mkdir -p $out
    tar --zstd -xf $src -C $out --strip-components=3 usr/share/cachyos-eac/cachyos-eac-ca.der usr/share/cachyos-eac/cachyos-eac-ca.crt
  '';

  meta.description = "CachyOS EAC CA certificate";
}
